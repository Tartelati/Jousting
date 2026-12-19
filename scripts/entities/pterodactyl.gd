extends CharacterBody2D
## Pterodactyl Boss (inspired by Atari ST / Williams Joust).
##
## Behavior:
##  - Cruises briskly across the playfield, weaving vertically toward the
##    nearest player while passing freely through platforms and buzzards.
##  - When aligned near a player's height in front of it, opens its beak wide
##    and lunges horizontally at high speed.
##  - Nearly invincible: touching its body, back, wings, or closed beak kills
##    the player (cannot be stomped from above like normal enemies).
##  - Vulnerable ONLY to a head-on horizontal lance hit straight into its
##    open crimson mouth during a lunge, awarding 1000 points.

signal defeated(player_index: int)

enum State { CRUISING, LUNGING, DEAD }

const SHEET_PATH := "res://assets/sprites/pterodactyl_sheet.png"
const FRAME_W := 112
const FRAME_H := 96

@export_group("Movement")
@export var cruise_speed: float = 195.0
@export var lunge_speed: float = 340.0
@export var vertical_track_speed: float = 95.0
@export var sine_amplitude: float = 32.0
@export var sine_frequency: float = 3.2
@export var min_altitude_y: float = 72.0
@export var lava_margin_y: float = 125.0

@export_group("Lunge")
@export var lunge_trigger_x: float = 195.0
@export var lunge_trigger_y: float = 48.0
@export var lunge_duration: float = 0.65
@export var lunge_cooldown_time: float = 1.6

@export_group("Combat")
@export var points_value: int = 1000
@export var mouth_y_tolerance: float = 24.0

var current_state: State = State.CRUISING
var direction: int = 1  # 1 = right, -1 = left
var _lunge_timer: float = 0.0
var _lunge_cooldown: float = 0.6
var _flight_time: float = 0.0
var _screech_timer: float = 4.5

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var body_kill_area: Area2D = $BodyKillArea
@onready var mouth_weak_spot: Area2D = $MouthWeakSpot


func _ready() -> void:
	add_to_group("enemies")
	add_to_group("pterodactyls")

	# Collide with environment/platforms (layer 2) so the Pterodactyl cannot
	# pass through ledges, while letting player/buzzard combat run via Areas.
	collision_layer = 4
	collision_mask = 2

	if sprite and sprite.sprite_frames == null:
		sprite.sprite_frames = _build_sprite_frames()
	if sprite:
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.play("fly")

	_sync_facing()

	if mouth_weak_spot:
		mouth_weak_spot.body_entered.connect(_on_mouth_body_entered)
	if body_kill_area:
		body_kill_area.body_entered.connect(_on_body_kill_body_entered)

	SoundManager.play_sfx("en27_ptero_screech")


func _build_sprite_frames() -> SpriteFrames:
	var sf := SpriteFrames.new()
	var tex := load(SHEET_PATH) as Texture2D
	if tex == null:
		return sf

	sf.add_animation("fly")
	sf.set_animation_speed("fly", 8.0)
	sf.set_animation_loop("fly", true)
	for frame_idx in [0, 1, 2, 1]:
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = Rect2(frame_idx * FRAME_W, 0, FRAME_W, FRAME_H)
		sf.add_frame("fly", atlas)

	sf.add_animation("lunge")
	sf.set_animation_speed("lunge", 10.0)
	sf.set_animation_loop("lunge", true)
	var lunge_atlas := AtlasTexture.new()
	lunge_atlas.atlas = tex
	lunge_atlas.region = Rect2(3 * FRAME_W, 0, FRAME_W, FRAME_H)
	sf.add_frame("lunge", lunge_atlas)

	return sf


func _sync_facing() -> void:
	if sprite:
		sprite.flip_h = (direction < 0)
	if mouth_weak_spot:
		mouth_weak_spot.position = Vector2(40.0 * direction, 4.0)
	if body_kill_area:
		body_kill_area.position = Vector2(-6.0 * direction, 2.0)


func _physics_process(delta: float) -> void:
	if current_state == State.DEAD:
		return

	_flight_time += delta
	_lunge_cooldown = maxf(0.0, _lunge_cooldown - delta)
	_screech_timer -= delta
	if _screech_timer <= 0.0:
		_screech_timer = randf_range(5.5, 9.0)
		SoundManager.play_sfx("en27_ptero_screech")

	match current_state:
		State.CRUISING:
			_process_cruising(delta)
		State.LUNGING:
			_process_lunging(delta)

	move_and_slide()
	_handle_platform_collisions()
	_screen_wrapping()
	_clamp_altitude()


func _handle_platform_collisions() -> void:
	# Rebound/steer cleanly off platforms and ceiling instead of passing through.
	if is_on_wall():
		direction *= -1
		_sync_facing()
		velocity.x = direction * cruise_speed
		if current_state == State.LUNGING:
			current_state = State.CRUISING
			_lunge_cooldown = lunge_cooldown_time
			if sprite:
				sprite.play("fly")
	if is_on_floor():
		velocity.y = -vertical_track_speed
		if current_state == State.LUNGING:
			current_state = State.CRUISING
			_lunge_cooldown = lunge_cooldown_time
			if sprite:
				sprite.play("fly")
	elif is_on_ceiling():
		velocity.y = vertical_track_speed
		if current_state == State.LUNGING:
			current_state = State.CRUISING
			_lunge_cooldown = lunge_cooldown_time
			if sprite:
				sprite.play("fly")


func _process_cruising(delta: float) -> void:
	if sprite and sprite.animation != "fly":
		sprite.play("fly")

	var target := _find_nearest_alive_player()
	var target_vy := sin(_flight_time * sine_frequency) * sine_amplitude

	if target != null:
		var dy: float = target.global_position.y - global_position.y
		var dx: float = target.global_position.x - global_position.x
		target_vy += clampf(dy * 1.4, -vertical_track_speed, vertical_track_speed)

		# Trigger a horizontal lunge when the player is ahead and roughly level.
		var in_front := (dx * direction) > 28.0 and absf(dx) <= lunge_trigger_x
		if _lunge_cooldown <= 0.0 and in_front and absf(dy) <= lunge_trigger_y:
			start_lunge()
			return

	velocity.x = direction * cruise_speed
	velocity.y = move_toward(velocity.y, target_vy, 240.0 * delta)


func start_lunge() -> void:
	if current_state == State.DEAD:
		return
	current_state = State.LUNGING
	_lunge_timer = lunge_duration
	velocity = Vector2(direction * lunge_speed, 0.0)
	if sprite:
		sprite.play("lunge")
	SoundManager.play_sfx("en28_ptero_lunge")


func _process_lunging(delta: float) -> void:
	_lunge_timer -= delta
	velocity.x = direction * lunge_speed
	velocity.y = 0.0
	if _lunge_timer <= 0.0:
		current_state = State.CRUISING
		_lunge_cooldown = lunge_cooldown_time
		if sprite:
			sprite.play("fly")


func _find_nearest_alive_player() -> Node2D:
	var best: Node2D = null
	var best_dist := 1e9
	for p in get_tree().get_nodes_in_group("players"):
		if not is_instance_valid(p) or not (p is Node2D):
			continue
		if "is_alive" in p and not p.is_alive:
			continue
		var d := global_position.distance_to(p.global_position)
		if d < best_dist:
			best_dist = d
			best = p
	return best


func _screen_wrapping() -> void:
	var vw := get_viewport_rect().size.x
	if vw <= 0.0:
		return
	var margin := 48.0
	if global_position.x > vw + margin and direction > 0:
		global_position.x = -margin
	elif global_position.x < -margin and direction < 0:
		global_position.x = vw + margin


func _clamp_altitude() -> void:
	var vh := get_viewport_rect().size.y
	if vh <= 0.0:
		return
	var max_y := vh - lava_margin_y
	if global_position.y < min_altitude_y:
		global_position.y = min_altitude_y
		velocity.y = maxf(velocity.y, 0.0)
	elif global_position.y > max_y:
		global_position.y = max_y
		velocity.y = minf(velocity.y, 0.0)


func can_be_defeated_by(player: Node) -> bool:
	# Strict Joust weak-spot check:
	# 1. Pterodactyl must be lunging with its mouth open.
	# 2. Player must be in front of the Pterodactyl (beak side).
	# 3. Player must be aligned vertically with the open mouth.
	# 4. Player must be facing/jousting into the mouth (not fleeing away).
	if current_state != State.LUNGING:
		return false
	if player == null or not is_instance_valid(player):
		return false
	if "is_alive" in player and not player.is_alive:
		return false

	var dx: float = player.global_position.x - global_position.x
	if dx * direction <= 4.0:
		return false

	var mouth_y: float = mouth_weak_spot.global_position.y if mouth_weak_spot else global_position.y
	if absf(player.global_position.y - mouth_y) > mouth_y_tolerance:
		return false

	# Check player is facing toward the Pterodactyl (lance pointed into the mouth)
	var player_facing := 0
	var p_sprite = player.get_node_or_null("AnimatedSprite2D")
	if p_sprite and "flip_h" in p_sprite:
		player_facing = -1 if p_sprite.flip_h else 1
	if player_facing != 0 and player_facing == -direction:
		return true
	if "velocity" in player and (player.velocity.x * direction) < -10.0:
		return true
	return false


func _on_mouth_body_entered(body: Node) -> void:
	if current_state == State.DEAD or not body.is_in_group("players"):
		return
	if can_be_defeated_by(body):
		var p_idx: int = int(body.get("player_index")) if "player_index" in body else 1
		defeat_boss(p_idx, body)
	else:
		_kill_player(body)


func _on_body_kill_body_entered(body: Node) -> void:
	if current_state == State.DEAD or not body.is_in_group("players"):
		return
	# If the player hit the open mouth cleanly on this same frame, credit the kill.
	if can_be_defeated_by(body) and mouth_weak_spot and mouth_weak_spot.overlaps_body(body):
		var p_idx: int = int(body.get("player_index")) if "player_index" in body else 1
		defeat_boss(p_idx, body)
		return
	_kill_player(body)


func _kill_player(player: Node) -> void:
	if "is_invincible" in player and player.is_invincible:
		return
	if "is_alive" in player and not player.is_alive:
		return
	SoundManager.play_sfx("cb02_joust_enemy_wins")
	if player.has_method("die"):
		player.die()


func defeat_boss(player_index: int, player: Node = null) -> void:
	if current_state == State.DEAD:
		return
	current_state = State.DEAD

	if mouth_weak_spot:
		mouth_weak_spot.set_deferred("monitoring", false)
	if body_kill_area:
		body_kill_area.set_deferred("monitoring", false)

	if player and is_instance_valid(player) and "velocity" in player and "joust_bounce_velocity" in player:
		player.velocity.y = player.joust_bounce_velocity

	ScoreManager.add_score(player_index, points_value)
	ScoreManager.emit_score_popup(player_index, points_value, global_position)
	SoundManager.play_sfx("en29_ptero_defeat")
	defeated.emit(player_index)
	queue_free()


func kill_in_lava() -> void:
	if current_state == State.DEAD:
		return
	current_state = State.DEAD
	queue_free()
