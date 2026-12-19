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
var _smoke_fx: Array[GPUParticles2D] = []  # [left trail, right trail]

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
	# left front: body-local x from -400 (screen edge) to the island edge.
	var half := BRIDGE_STRIP_W * 0.5
	var fu: float = clampf(burn_stop_uv * _burn_progress, 0.0, 0.5)
	var left_x: float = -half + BRIDGE_STRIP_W * fu
	var right_x: float = -left_x

	if _material:
		_material.set_shader_parameter("burn_front", fu)

	if _flame_fx.size() == 2:
		_flame_fx[0].position.x = left_x - 6.0
		_flame_fx[1].position.x = right_x + 6.0
	if _smoke_fx.size() == 2:
		_smoke_fx[0].position.x = left_x - 90.0
		_smoke_fx[1].position.x = right_x + 90.0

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


func _build_fx() -> void:
	# A soft white disc, tinted per-particle by each process material's ramp.
	var warm := _make_soft_texture(Color.WHITE, Color(1.0, 1.0, 1.0, 0.0))
	var grey := _make_soft_texture(Color(1.0, 1.0, 1.0, 0.95), Color(1.0, 1.0, 1.0, 0.0))

	_flame_fx = [_make_flame_emitter(warm), _make_flame_emitter(warm)]
	_smoke_fx = [_make_smoke_emitter(grey), _make_smoke_emitter(grey)]

	_flame_fx[0].position = Vector2(-400.0, _surface_y)
	_flame_fx[1].position = Vector2(400.0, _surface_y)
	_smoke_fx[0].position = Vector2(-490.0, _surface_y - 6.0)
	_smoke_fx[1].position = Vector2(490.0, _surface_y - 6.0)

	for p in _flame_fx + _smoke_fx:
		add_child(p)
		p.visible = false


func _show_fx(on: bool) -> void:
	for p in _flame_fx + _smoke_fx:
		if on:
			p.visible = true
			p.emitting = true
			p.restart()
		else:
			p.emitting = false
			p.visible = false


func _make_soft_texture(inner: Color, outer: Color) -> GradientTexture2D:
	var grad := Gradient.new()
	grad.set_color(0, inner)
	grad.set_color(1, outer)
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	return tex


func _make_flame_emitter(tex: Texture2D) -> GPUParticles2D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINT
	pm.direction = Vector3(0.0, -1.0, 0.0)
	pm.spread = 30.0
	pm.initial_velocity_min = 40.0 * fx_scale
	pm.initial_velocity_max = 95.0 * fx_scale
	pm.gravity = Vector3(0.0, 60.0, 0.0)
	pm.damping_min = 0.4
	pm.damping_max = 1.6
	pm.scale_min = 0.5 * fx_scale
	pm.scale_max = 1.7 * fx_scale
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.55, 1.0])
	ramp.colors = PackedColorArray([
		Color(1.0, 0.95, 0.7, 1.0),    # white-hot core
		Color(1.0, 0.65, 0.2, 1.0),
		Color(0.9, 0.28, 0.05, 0.9),
		Color(0.35, 0.06, 0.01, 0.0),
	])
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	pm.color_ramp = ramp_tex

	var p := GPUParticles2D.new()
	p.texture = tex
	p.process_material = pm
	p.amount = 70
	p.lifetime = 0.9
	p.local_coords = false
	p.emitting = false
	return p


func _make_smoke_emitter(tex: Texture2D) -> GPUParticles2D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINT
	pm.direction = Vector3(0.0, -1.0, 0.0)
	pm.spread = 20.0
	pm.initial_velocity_min = 12.0
	pm.initial_velocity_max = 30.0
	pm.gravity = Vector3(0.0, 10.0, 0.0)
	pm.damping_min = 0.2
	pm.damping_max = 1.0
	pm.scale_min = 1.2 * fx_scale
	pm.scale_max = 3.0 * fx_scale
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	ramp.colors = PackedColorArray([
		Color(0.35, 0.33, 0.32, 0.55),
		Color(0.28, 0.26, 0.24, 0.3),
		Color(0.2, 0.19, 0.18, 0.0),
	])
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	pm.color_ramp = ramp_tex

	var p := GPUParticles2D.new()
	p.texture = tex
	p.process_material = pm
	p.amount = 22
	p.lifetime = 1.8
	p.local_coords = false
	p.emitting = false
	return p
