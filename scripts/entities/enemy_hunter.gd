extends "res://scripts/entities/enemy_base.gd"
## Silver/White Hunter knight:
##  - Noticeably faster than Bounders (near player speed).
##  - Actively hunts the nearest alive player and flaps to climb slightly above
##    the player's height to contest jousts.
##  - Reverses mid-air decisively to intercept, with a slight classic altitude
##    dip on sharp mid-air direction changes.
##  - Hatches into a Shadow Lord if left uncollected.

var target: Node2D = null
var _flap_cooldown: float = 0.0


func _ready():
	enemy_kind = "hunter"
	super._ready()
	points_value = 750
	move_speed = 160.0
	walk_speed = 130.0
	flap_force = -270.0


func process_flying(delta):
	_play_animation("fly")
	screen_wrapping()
	_flap_cooldown = maxf(0.0, _flap_cooldown - delta)

	# Re-acquire nearest alive player if no valid target (preserves explicit test target).
	if target == null or not is_instance_valid(target) or ("is_alive" in target and not target.is_alive):
		target = _find_nearest_alive_player()

	# Apply gravity
	velocity.y += gravity * delta

	if target != null and is_instance_valid(target):
		# Hunter aims slightly ABOVE the player (-14px) to win jousts.
		var desired_y: float = target.global_position.y - 14.0
		if global_position.y > desired_y and velocity.y > -40.0 and _flap_cooldown <= 0.0:
			velocity.y = flap_force
			_flap_cooldown = 0.22
			SoundManager.play_sfx(_flap_sfx_key())

		# Decisively turn toward the player; sharp mid-air turns dip altitude slightly.
		var prev_dir: int = direction
		if target.global_position.x < global_position.x - 20.0:
			direction = -1
		elif target.global_position.x > global_position.x + 20.0:
			direction = 1
		if direction != prev_dir:
			velocity.y += 50.0 # Classic Hunter mid-air turn altitude dip
		enemy_animation.flip_h = (direction < 0)
	else:
		# Patrol if no alive player target
		if randf() < 0.03:
			velocity.y = flap_force
			SoundManager.play_sfx(_flap_sfx_key())
		if randf() < 0.01:
			direction *= -1
			enemy_animation.flip_h = (direction < 0)

	velocity.x = move_toward(velocity.x, direction * move_speed, 420.0 * delta)

	_avoid_lava()

	if current_state == State.FLYING and is_on_floor():
		current_state = State.WALKING
		walk_time = 0
		_footstep_timer = 0.0
		SoundManager.play_sfx("en25_enemy_landing")

	move_and_slide()
