extends "res://scripts/entities/enemy_base.gd"
## Blue Shadow Lord knight:
##  - Fastest and deadliest regular enemy (matches/exceeds player max speed).
##  - Relentlessly hunts the nearest alive player and aggressively climbs ABOVE
##    the player's lance height (-38px) with tight, inertia-defying mid-air
##    direction and altitude control.
##  - Worth 1,500 points on dismount; stays a Shadow Lord if uncollected egg hatches.

var target: Node2D = null
var _flap_cooldown: float = 0.0


func _ready():
	enemy_kind = "shadow_lord"
	super._ready()
	points_value = 1500
	move_speed = 210.0
	walk_speed = 165.0
	flap_force = -285.0
	# Visual differentiation comes from shadowlord.tscn's SpriteFrames.


func process_flying(delta):
	_play_animation("fly")
	_flap_cooldown = maxf(0.0, _flap_cooldown - delta)

	# Always lock onto the nearest alive player (preserves explicit test target).
	if target == null or not is_instance_valid(target) or ("is_alive" in target and not target.is_alive):
		target = _find_nearest_alive_player()

	# Slightly lighter effective gravity gives Shadow Lords uncanny mid-air poise.
	velocity.y += (gravity * 0.85) * delta

	if target != null and is_instance_valid(target):
		# Aggressively claim high ground well above the player's lance.
		var desired_y: float = maxf(68.0, target.global_position.y - 38.0)
		if global_position.y > desired_y and velocity.y > -70.0 and _flap_cooldown <= 0.0:
			velocity.y = flap_force
			_flap_cooldown = 0.14
			SoundManager.play_sfx(_flap_sfx_key())
		elif global_position.y < desired_y - 24.0:
			# Dive cleanly onto the player once above them.
			velocity.y = move_toward(velocity.y, 175.0, 340.0 * delta)

		# Snap direction with high agility and no altitude loss.
		if target.global_position.x < global_position.x - 14.0:
			direction = -1
		elif target.global_position.x > global_position.x + 14.0:
			direction = 1
		enemy_animation.flip_h = (direction < 0)
	else:
		if randf() < 0.04:
			velocity.y = flap_force
			SoundManager.play_sfx(_flap_sfx_key())
		if randf() < 0.015:
			direction *= -1
			enemy_animation.flip_h = (direction < 0)

	# Tight horizontal acceleration (bends inertia compared to Bounder/Hunter).
	velocity.x = move_toward(velocity.x, direction * move_speed, 780.0 * delta)

	screen_wrapping()
	_avoid_lava()

	if current_state == State.FLYING and is_on_floor() and absf(velocity.y) < 10.0:
		current_state = State.WALKING
		walk_time = 0
		_footstep_timer = 0.0
		SoundManager.play_sfx("en25_enemy_landing")

	move_and_slide()
