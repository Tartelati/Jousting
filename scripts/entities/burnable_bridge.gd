extends StaticBody2D
## ============================================================
## BurnableBridge — the full-width wooden bridge over the lava.
##
## Owns the "bridge burns down" set-piece that the WaveManager
## triggers once, at the start of wave 3:
##
##   * two GPUParticles2D flame fronts crawl inward from the left
##     and right screen edges toward the centre island,
##   * a dissolve/char shader on the bridge strip follows the
##     fronts (assets/shaders/bridge_burn.gdshader),
##   * collision is split into segments at runtime; each segment
##     dies once its column is fully behind a front, so players can
##     no longer land on burned planks mid-sequence.
##
## Public API used by the WaveManager:
##   is_present()    -> true while the bridge can be stood on / seen
##   start_burn()    -> plays the full burn (async, _process driven)
##   hide_instant()  -> instantly removed (used for non-bonus waves
##                      after wave 3, when no re-burn should play)
##   restore()       -> instantly back (used on bonus waves, wave % 5)
##
## Signals: burnt (bridge finished collapsing), restored.
## ============================================================

signal burnt
signal restored

const BRIDGE_SHADER_PATH := "res://assets/shaders/bridge_burn.gdshader"
const BRIDGE_STRIP_W := 800.0   # px, world-space width of the strip
# Overshoot burn_front past burn_stop_uv by the shader's max collapse depth so
# the last planks finish crumbling cleanly right up to GroundBase with no pop.
const BURN_COLLAPSE_TAIL_UV := 0.068
# Stop emitting slightly before progress == 1.0 so live flames/embers die out
# naturally before _finish_burn() hides the node.
const FX_EMIT_STOP_PROGRESS := 0.82

## How long the two flames take to crawl from the edges to the centre island.
@export_range(1.0, 10.0, 0.25) var burn_duration := 4.0
## Left front stops at this UV coordinate (right front mirrors at 1 - value).
@export_range(0.02, 0.49, 0.01) var burn_stop_uv := 0.2
## How many collision segments the bridge is split into at runtime.
@export_range(4, 48, 1) var segment_count := 18
## Global multiplier for particle sizes (tune on your screen).
@export_range(0.25, 3.0, 0.05) var fx_scale := 1.0

var _sprite: Sprite2D
var _material: ShaderMaterial
var _original_collision: CollisionShape2D
var _segments: Array[CollisionShape2D] = []
var _segment_bounds: Array[Vector2] = []   # x0, x1 of each segment (body-local)

var _flame_fx: Array[GPUParticles2D] = []  # [left front, right front]
var _ember_fx: Array[GPUParticles2D] = []  # [left falling cinders, right falling cinders]
var _ash_fx: Array[GPUParticles2D] = []    # [left rising pixel ash, right rising pixel ash]
var _fx_emitting := false

var _burning := false
var _burnt := false
var _burn_progress := 0.0
var _surface_y := 0.0   # body-local y of the strip top where flames sit


func _ready() -> void:
	_sprite = get_node_or_null("Sprite2D") as Sprite2D
	_original_collision = get_node_or_null("CollisionShape2D") as CollisionShape2D
	if _sprite:
		_surface_y = _sprite.position.y - 5.0
		var mat := ShaderMaterial.new()
		var shader := load(BRIDGE_SHADER_PATH) as Shader
		if shader:
			mat.shader = shader
			mat.set_shader_parameter("burn_front", 0.0)
			_sprite.material = mat
			_material = mat
	_build_segments()
	_build_fx()
	visible = true


func _process(delta: float) -> void:
	if not _burning:
		return
	_burn_progress += delta / maxf(burn_duration, 0.01)
	if _burn_progress >= 1.0:
		_burn_progress = 1.0
		_sync_front()
		_finish_burn()
	else:
		_sync_front()


# ---------------- Public API (called by WaveManager) ----------------

func is_present() -> bool:
	return visible


func start_burn() -> void:
	if _burning or _burnt or not visible:
		return
	_burning = true
	_burn_progress = 0.0
	SoundManager.play_sfx("hz05_bridge_ignition")
	SoundManager.play_loop("bridge_burn", "hz06_bridge_fire_loop")
	# Swap the authoring collision box for the per-segment compound so the
	# collapse can remove land progressively while the flames pass.
	if _original_collision:
		_original_collision.disabled = true
	for s in _segments:
		s.disabled = false
	_show_fx(true)
	_sync_front()


func hide_instant() -> void:
	_burning = false
	_burnt = true
	SoundManager.stop_loop("bridge_burn")
	_show_fx(false)
	_disable_all_collision()
	visible = false
	_material_reset_front()


func restore() -> void:
	_burning = false
	_burnt = false
	SoundManager.stop_loop("bridge_burn")
	SoundManager.play_sfx("hz09_bridge_restore")
	visible = true
	_show_fx(false)
	if _original_collision:
		_original_collision.disabled = false
	for s in _segments:
		s.disabled = true
	_material_reset_front()
	restored.emit()


# ---------------- Burn driver ----------------

func _sync_front() -> void:
	# Advance burn_front past burn_stop_uv by BURN_COLLAPSE_TAIL_UV so the last
	# planks finish crumbling right up to GroundBase before hide().
	var half := BRIDGE_STRIP_W * 0.5
	var max_shader_uv: float = minf(burn_stop_uv + BURN_COLLAPSE_TAIL_UV, 0.49)
	var fu: float = clampf(max_shader_uv * _burn_progress, 0.0, 0.5)
	var visual_fu: float = minf(fu, burn_stop_uv)
	var left_x: float = -half + BRIDGE_STRIP_W * visual_fu
	var right_x: float = -left_x

	if _material:
		_material.set_shader_parameter("burn_front", fu)

	if _flame_fx.size() == 2:
		_flame_fx[0].position.x = left_x - 4.0
		_flame_fx[1].position.x = right_x + 4.0
	if _ember_fx.size() == 2:
		_ember_fx[0].position.x = left_x - 8.0
		_ember_fx[1].position.x = right_x + 8.0
	if _ash_fx.size() == 2:
		_ash_fx[0].position.x = left_x - 14.0
		_ash_fx[1].position.x = right_x + 14.0

	# Stop spawning new particles near the end so live ones fizzle out naturally.
	if _fx_emitting and _burn_progress >= FX_EMIT_STOP_PROGRESS:
		_fx_emitting = false
		for p in _all_fx():
			p.emitting = false

	# Collapse segments whose whole column is behind a front.
	for i in _segments.size():
		var seg := _segments[i]
		if seg.disabled:
			continue
		var b := _segment_bounds[i]
		if left_x >= b.y or right_x <= b.x:
			seg.disabled = true
			SoundManager.play_sfx("hz07_bridge_plank_snap")


func _finish_burn() -> void:
	if not _burning:
		return
	_burning = false
	_burnt = true
	SoundManager.stop_loop("bridge_burn")
	SoundManager.play_sfx("hz08_bridge_collapse")
	_show_fx(false)
	_disable_all_collision()
	visible = false
	_material_reset_front()
	burnt.emit()


func _exit_tree() -> void:
	SoundManager.stop_loop("bridge_burn")

func _disable_all_collision() -> void:
	if _original_collision:
		_original_collision.disabled = true
	for s in _segments:
		s.disabled = true


func _material_reset_front() -> void:
	if _material:
		_material.set_shader_parameter("burn_front", 0.0)


# ---------------- Runtime construction ----------------

func _build_segments() -> void:
	if _original_collision == null:
		return
	var shp := _original_collision.shape as RectangleShape2D
	if shp == null:
		return
	var total_w: float = shp.size.x
	var half_w := total_w * 0.5
	var seg_w := total_w / float(segment_count)
	var x0: float = _original_collision.position.x - half_w
	var y_center: float = _original_collision.position.y
	for k in segment_count:
		var rect := RectangleShape2D.new()
		rect.size = Vector2(seg_w + 2.0, shp.size.y)  # +2px overlap kills seams
		var seg := CollisionShape2D.new()
		seg.name = "BurnSegment%d" % k
		seg.shape = rect
		seg.position = Vector2(x0 + seg_w * float(k) + seg_w * 0.5, y_center)
		seg.disabled = true
		add_child(seg)
		_segments.append(seg)
		_segment_bounds.append(Vector2(seg.position.x - seg_w * 0.5, seg.position.x + seg_w * 0.5))


func _all_fx() -> Array[GPUParticles2D]:
	return _flame_fx + _ember_fx + _ash_fx


func _build_fx() -> void:
	# Crisp, nearest-neighbor solid pixel blocks — no blurry radial gradients.
	var px_4 := _make_pixel_square_texture(4)
	var px_2 := _make_pixel_square_texture(2)

	_flame_fx = [_make_flame_emitter(px_4), _make_flame_emitter(px_4)]
	_ember_fx = [_make_ember_emitter(px_2), _make_ember_emitter(px_2)]
	_ash_fx = [_make_ash_emitter(px_2), _make_ash_emitter(px_2)]

	_flame_fx[0].position = Vector2(-400.0, _surface_y + 3.0)
	_flame_fx[1].position = Vector2(400.0, _surface_y + 3.0)
	_ember_fx[0].position = Vector2(-404.0, _surface_y + 8.0)
	_ember_fx[1].position = Vector2(404.0, _surface_y + 8.0)
	_ash_fx[0].position = Vector2(-412.0, _surface_y)
	_ash_fx[1].position = Vector2(412.0, _surface_y)

	for p in _all_fx():
		p.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(p)
		p.visible = false


func _show_fx(on: bool) -> void:
	_fx_emitting = on
	for p in _all_fx():
		if on:
			p.visible = true
			p.emitting = true
			p.restart()
		else:
			p.emitting = false
			p.visible = false


func _make_pixel_square_texture(size_px: int) -> ImageTexture:
	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	return ImageTexture.create_from_image(img)


func _make_shrink_curve() -> CurveTexture:
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(0.55, 0.85))
	curve.add_point(Vector2(0.85, 0.45))
	curve.add_point(Vector2(1.0, 0.0))
	var tex := CurveTexture.new()
	tex.curve = curve
	return tex


func _make_flame_emitter(tex: Texture2D) -> GPUParticles2D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(11.0, 3.0, 0.0)
	pm.direction = Vector3(0.0, -1.0, 0.0)
	pm.spread = 22.0
	pm.initial_velocity_min = 32.0 * fx_scale
	pm.initial_velocity_max = 72.0 * fx_scale
	pm.gravity = Vector3(0.0, -20.0, 0.0)
	pm.damping_min = 12.0
	pm.damping_max = 28.0
	pm.scale_min = 0.75 * fx_scale
	pm.scale_max = 1.5 * fx_scale
	pm.scale_curve = _make_shrink_curve()

	# Stepped arcade fire ramp matched to lava.png & lava_wave.gdshader.
	var ramp := Gradient.new()
	ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 0.88])
	ramp.colors = PackedColorArray([
		Color(1.0, 0.94, 0.25, 1.0),   # bright arcade yellow core
		Color(1.0, 0.48, 0.08, 1.0),   # lava highlight orange
		Color(0.85, 0.11, 0.03, 1.0),  # lava crimson
		Color(0.35, 0.04, 0.02, 1.0),  # dark dying ember
	])
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	pm.color_ramp = ramp_tex

	var p := GPUParticles2D.new()
	p.texture = tex
	p.process_material = pm
	p.amount = 36
	p.lifetime = 0.42
	p.local_coords = false
	p.emitting = false
	return p


func _make_ember_emitter(tex: Texture2D) -> GPUParticles2D:
	# Crumbling charred/glowing pixel debris falling down into the lava pit.
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(10.0, 2.0, 0.0)
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 55.0
	pm.initial_velocity_min = 15.0 * fx_scale
	pm.initial_velocity_max = 50.0 * fx_scale
	pm.gravity = Vector3(0.0, 240.0, 0.0)
	pm.scale_min = 1.0 * fx_scale
	pm.scale_max = 2.0 * fx_scale
	pm.scale_curve = _make_shrink_curve()

	var ramp := Gradient.new()
	ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	ramp.offsets = PackedFloat32Array([0.0, 0.4, 0.75])
	ramp.colors = PackedColorArray([
		Color(1.0, 0.62, 0.14, 1.0),   # hot falling spark
		Color(0.85, 0.15, 0.04, 1.0),  # cooling red cinder
		Color(0.22, 0.09, 0.04, 1.0),  # charred wood fleck
	])
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	pm.color_ramp = ramp_tex

	var p := GPUParticles2D.new()
	p.texture = tex
	p.process_material = pm
	p.amount = 22
	p.lifetime = 0.48
	p.local_coords = false
	p.emitting = false
	return p


func _make_ash_emitter(tex: Texture2D) -> GPUParticles2D:
	# Sparse rising pixel sparks/ash replacing the giant translucent grey clouds.
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(10.0, 2.0, 0.0)
	pm.direction = Vector3(0.0, -1.0, 0.0)
	pm.spread = 32.0
	pm.initial_velocity_min = 24.0 * fx_scale
	pm.initial_velocity_max = 55.0 * fx_scale
	pm.gravity = Vector3(0.0, -10.0, 0.0)
	pm.damping_min = 6.0
	pm.damping_max = 16.0
	pm.scale_min = 1.0 * fx_scale
	pm.scale_max = 1.5 * fx_scale
	pm.scale_curve = _make_shrink_curve()

	var ramp := Gradient.new()
	ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	ramp.offsets = PackedFloat32Array([0.0, 0.45, 0.8])
	ramp.colors = PackedColorArray([
		Color(0.95, 0.32, 0.06, 1.0),  # glowing spark
		Color(0.32, 0.12, 0.08, 1.0),  # dark ember ash
		Color(0.18, 0.14, 0.12, 1.0),  # crisp charcoal pixel
	])
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	pm.color_ramp = ramp_tex

	var p := GPUParticles2D.new()
	p.texture = tex
	p.process_material = pm
	p.amount = 14
	p.lifetime = 0.55
	p.local_coords = false
	p.emitting = false
	return p
