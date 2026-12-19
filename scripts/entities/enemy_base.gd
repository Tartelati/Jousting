extends CharacterBody2D

signal spawn_animation_finished

enum State {FLYING, WALKING, EGG, HATCHING, DEAD}

@export_group("Movement")
@export var gravity: float = 600.0
@export var flap_force: float = -250.0
@export var move_speed: float = 100.0
@export var walk_speed: float = 100.0
@export var max_walk_time: float = 3.0  # Max time walking before trying to fly
@export var egg_fall_speed: float = 200.0

@export_group("Egg Physics")
@export var egg_bounce_damping: float = 0.7  # How much velocity is retained after bounce (0.0 = no bounce, 1.0 = perfect bounce)
@export var egg_horizontal_damping: float = 0.8  # Horizontal velocity damping on ground bounce
@export var egg_min_bounce_velocity: float = 50.0  # Minimum velocity needed to bounce
@export var egg_settling_threshold: float = 10.0  # Velocity below which egg stops bouncing
@export var air_catch_bonus_multiplier: float = 2.0  # Bonus multiplier for air catches

@export_group("AI Behavior")
@export var random_flap_chance: float = 0.02 # Chance per physics frame (flying)
@export var random_dir_change_chance_flying: float = 0.005 # Chance per physics frame
@export var random_dir_change_chance_walking: float = 0.01 # Chance per physics frame
@export var random_fly_chance_walking: float = 0.01 # Chance per physics frame

@export_group("Collision & Interaction")
@export var points_value: int = 500
@export var collision_y_threshold: float = 10.0 # Threshold for player joust check
@export var enemy_bounce_velocity_x: float = 100.0
@export var enemy_bounce_velocity_y: float = -50.0

@export_group("Ground Check (Walking)")
@export var ground_check_distance_ahead: float = 20.0
@export var ground_check_distance_down: float = 30.0
@export var lava_avoid_margin: float = 105.0 # Keep flying enemies above the lava pit

# Internal State
var current_state = State.FLYING
var is_invincible := false
var previous_state = null
var direction = 1
var walk_time = 0.0
var enemy_kind := "basic" # "basic", "hunter" or "shadow_lord"
var _footstep_timer := 0.0

# The hatching/waving frames come from a 32px-tall sheet, so their content
# sits higher than the walk/spawn frames (61px). Nudge those animations down
# so the bird's feet stay where the enemy/egg stood.
const HATCH_ANIM_OFFSET_Y := 18.0

# Play an enemy animation, compensating per-animation frame-height
# differences so every animation shares the same feet baseline.
func _play_animation(anim_name: String) -> void:
	if not enemy_animation:
		return
	enemy_animation.position.y = HATCH_ANIM_OFFSET_Y if (anim_name == "hatching" or anim_name == "waving") else 0.0
	enemy_animation.play(anim_name)

func _flap_sfx_key() -> String:
	if enemy_kind == "hunter":
		return "en03_hunter_flap"
	if enemy_kind == "shadow_lord":
		return "en04_shadowlord_flap"
	return "en02_basic_flap"

func _footstep_sfx_key() -> String:
	if enemy_kind == "hunter":
		return "en09_hunter_footstep"
	if enemy_kind == "shadow_lord":
		return "en10_shadowlord_footstep"
	return "en08_basic_footstep"

func _defeat_sfx_key() -> String:
	if enemy_kind == "hunter":
		return "en14_hunter_defeat"
	if enemy_kind == "shadow_lord":
		return "en15_shadowlord_defeat"
	return "en13_basic_defeat"

func _hatch_loop_key() -> String:
	return "enemy_hatch_%d" % get_instance_id()

func _fly_loop_key() -> String:
	return "enemy_fly_%d" % get_instance_id()

func _fly_loop_sfx_key() -> String:
	if enemy_kind == "hunter":
		return "en06_hunter_fly_loop"
	if enemy_kind == "shadow_lord":
		return "en07_shadowlord_fly_loop"
	return "en05_basic_fly_loop"

func _update_flying_loop() -> void:
	if current_state == State.FLYING and not is_spawning and current_state != State.DEAD:
		SoundManager.play_loop(_fly_loop_key(), _fly_loop_sfx_key())
	else:
		SoundManager.stop_loop(_fly_loop_key())

func _exit_tree() -> void:
	SoundManager.stop_loop(_hatch_loop_key())
	SoundManager.stop_loop(_fly_loop_key())

# NEW: Egg state variables
var egg_has_touched_ground := false  # Track if egg has hit ground (for bonus)
var egg_is_bouncing := false  # Track if egg is currently bouncing
var egg_bounce_count := 0  # Track number of bounces

# References
@onready var hatch_timer = $HatchTimer
@onready var combat_area = $CombatArea # Main body collision
@onready var egg_area = $EggArea # For player collecting egg
@onready var egg_sprite = $EggSprite
@onready var vulnerable_area = $VulnerableArea # For player stomping enemy
@onready var stomp_area = $StompArea
@onready var enemy_animation: AnimatedSprite2D = $AnimatedSprite2D
var ground_raycast: RayCast2D # Declare variable for the raycast
var is_spawning := true
var _spawn_finished_emitted := false

func _ready():
	add_to_group("enemies")
	# Keep vocal/flap identity in sync with the scene even where a scene
	# currently reuses another enemy script.
	if scene_file_path.ends_with("shadowlord.tscn"):
		enemy_kind = "shadow_lord"
	elif scene_file_path.ends_with("enemy_hunter.tscn"):
		enemy_kind = "hunter"
	elif scene_file_path.ends_with("enemy_bounder.tscn"):
		enemy_kind = "basic"
	SoundManager.play_sfx("en01_enemy_spawn")
	
	# Create and configure the ground check raycast once
	ground_raycast = RayCast2D.new()
	add_child(ground_raycast) # Add it as a child node
	ground_raycast.target_position = Vector2(0, ground_check_distance_down)
	ground_raycast.enabled = true # Ensure it's enabled
	
	is_invincible = true
	_play_animation("spawn")
	enemy_animation.connect("animation_finished", Callable(self, "_on_enemy_animation_finished"))
	
	if hatch_timer:
		hatch_timer.connect("timeout", _on_hatch_timer_timeout)

	# Initialize with random direction
	direction = 1 if randf() > 0.5 else -1
	
	# Add areas to groups and connect signals
	if combat_area:
		combat_area.add_to_group("enemy_combat_areas") # Add area to group
		if not combat_area.is_connected("area_entered", _on_combat_area_area_entered):
			combat_area.connect("area_entered", _on_combat_area_area_entered)
	if vulnerable_area:
		vulnerable_area.add_to_group("enemy_vulnerable_areas") # Add area to group
		if not vulnerable_area.is_connected("area_entered", _on_vulnerable_area_area_entered):
			vulnerable_area.connect("area_entered", _on_vulnerable_area_area_entered)
	if stomp_area:
		stomp_area.add_to_group("enemy_stomp_areas")
		# Note: stomp_area doesn't need signal connection - it's detected by players

	
	# Connect egg area signal and add it to group
	if egg_area:
		egg_area.add_to_group("egg_collection_zones") # Add area to group
		egg_area.connect("area_entered", _on_egg_area_area_entered)
		egg_area.set_deferred("monitoring", false)  # Start disabled

func _emit_spawn_finished() -> void:
	if _spawn_finished_emitted:
		return
	_spawn_finished_emitted = true
	spawn_animation_finished.emit()

func _on_enemy_animation_finished():
	if enemy_animation.animation == "spawn":
		is_spawning = false
		is_invincible = false
		_emit_spawn_finished()
		# Don't override egg state if this enemy was converted mid-spawn (egg wave)
		if current_state == State.FLYING or current_state == State.WALKING:
			current_state = State.WALKING
	if enemy_animation.animation == "hatching":
		SoundManager.play_sfx("en21_enemy_waving_call")
		_play_animation("waving") # Play waving animation after hatching

func _physics_process(delta):
	# Handle screen wrapping
	screen_wrapping()
	
	if previous_state != current_state:
		#GameLog.debug("Enemy %s state changed: %s -> %s" % [name, str(previous_state), str(current_state)])
		previous_state = current_state

	if is_spawning:
		velocity = Vector2.ZERO
		return

	_update_flying_loop()

	match current_state:
		State.FLYING:
			process_flying(delta)
			# Ensure egg area is disabled in flying state
			if egg_area: egg_area.monitoring = false
			# Ensure combat area is enabled in flying state
			if combat_area: combat_area.monitoring = true
		State.WALKING:
			process_walking(delta)
			if enemy_animation and enemy_animation.animation != "walk":
				#GameLog.debug("Enemy %s: Switching to walk animation" % name)
				_play_animation("walk")
			# Ensure egg area is disabled in walking state
			if egg_area: egg_area.monitoring = false
			# Ensure combat area is enabled in walking state
			if combat_area: combat_area.monitoring = true
		State.EGG:
			process_egg(delta)
			# Ensure combat area is disabled in egg state
			if combat_area: combat_area.monitoring = false
			# Egg area monitoring is handled in process_egg()
		State.HATCHING:
			# Handled by animation and timer
			# Ensure both areas are disabled during hatching
			if combat_area: combat_area.monitoring = false
			if egg_area: egg_area.monitoring = true # Should be monitorable to be collected
		State.DEAD:
			queue_free()

	# --- Add Fall Guardrail ---
	# Check if enemy fell off the screen
	var viewport_height = get_viewport_rect().size.y
	var death_y_threshold = viewport_height + 50 # Kill if 50 pixels below screen bottom
	
	if global_position.y > death_y_threshold and current_state != State.DEAD:
		GameLog.debug("Enemy %s fell off screen. Removing." % name) # Optional debug
		SoundManager.play_sfx("en19_enemy_despawn")
		queue_free() # Remove the enemy


func screen_wrapping():
	var viewport_rect = get_viewport_rect().size
	
	# Create a larger buffer for wrapping
	var buffer = 10  # Increased buffer size
	
	# Check if player is about to go off the left edge
	if global_position.x < buffer:
		# Immediately teleport to right side with same velocity
		global_position.x = viewport_rect.x - buffer
		# No need to change velocity, keep momentum
	
	# Check if player is about to go off the right edge
	elif global_position.x > viewport_rect.x - buffer:
	# Immediately teleport to left side with same velocity
		global_position.x = buffer
	# No need to change velocity, keep momentum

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


func _avoid_lava() -> void:
	# Keep flying enemies from dipping into the lava pit at the bottom of the screen.
	var viewport_height := get_viewport_rect().size.y
	if viewport_height <= 0.0:
		return
	var avoid_y := viewport_height - lava_avoid_margin
	if global_position.y >= avoid_y and velocity.y > -20.0:
		velocity.y = flap_force
		SoundManager.play_sfx(_flap_sfx_key())

func process_flying(delta):
	_play_animation("fly")
	# Apply gravity
	velocity.y += gravity * delta

	# Random flapping
	if randf() < random_flap_chance:
		velocity.y = flap_force
		SoundManager.play_sfx(_flap_sfx_key())

	# Horizontal movement
	velocity.x = direction * move_speed

	# Change direction occasionally
	if randf() < random_dir_change_chance_flying:
		direction *= -1
		if enemy_animation: enemy_animation.flip_h = (direction < 0)
		
	_avoid_lava()
	var just_hit_floor = false
	var vertical_velocity_before_move = velocity.y # Store velocity before move_and_slide

	move_and_slide()

	# Transition to walking state if on floor and vertical velocity is small (not falling/bouncing)
	if is_on_floor() and abs(velocity.y) < 1.0 and current_state == State.FLYING:
		current_state = State.WALKING
		walk_time = 0
		_footstep_timer = 0.0
		SoundManager.play_sfx("en25_enemy_landing")
		if enemy_animation:
			_play_animation("walk")


func process_walking(delta):
	_play_animation("walk")
	# Walking behavior
	walk_time += delta
	_footstep_timer -= delta
	if _footstep_timer <= 0.0:
		_footstep_timer = 0.36
		SoundManager.play_sfx(_footstep_sfx_key())

	# Apply gravity to keep on ground
	velocity.y = 5  # Small downward force to stay on platform

	# Horizontal movement
	if direction < 0:
		if enemy_animation: enemy_animation.flip_h = true
		
	velocity.x = direction * walk_speed
	
	# Handle screen wrapping
	screen_wrapping()

	# After walking for some time, try to fly again
	if walk_time > max_walk_time || randf() < random_fly_chance_walking:
		current_state = State.FLYING
		velocity.y = flap_force  # Initial flap to get airborne
		SoundManager.play_sfx("en11_enemy_takeoff")
		# Update animation to flying (would use proper animation in full implementation)
		if enemy_animation:
			_play_animation("fly")

	move_and_slide()

	# Turn around when blocked by a wall (e.g., the raised edge of an
	# adjacent platform) instead of pushing into it forever
	if is_on_wall():
		direction *= -1
		if enemy_animation: enemy_animation.flip_h = (direction < 0)

	# If we're not on floor anymore (walked off edge), switch to flying
	if not is_on_floor():
		current_state = State.FLYING
		# Update animation to flying
		if enemy_animation:
			_play_animation("fly")

func check_ground_ahead():
	# Use the pre-configured raycast
	if not is_instance_valid(ground_raycast): return false # Safety check
	ground_raycast.position.x = direction * ground_check_distance_ahead # Update position based on direction
	ground_raycast.force_raycast_update() # Force update for immediate result
	return ground_raycast.is_colliding()

func _on_combat_area_area_entered(area):
	if current_state != State.FLYING and current_state != State.WALKING:
		return # Only handle collisions when active (not when EGG, HATCHING, or DEAD)
		
	# Check if colliding with another enemy's combat area
	if area.is_in_group("enemy_combat_areas"):
		var other_enemy = area.get_parent()
		if not other_enemy or other_enemy == self or not other_enemy.is_in_group("enemies"):
			return # Ignore self-collision or non-enemy parents
		
		# NEW: Ignore collisions with eggs
		if "current_state" in other_enemy and (other_enemy.current_state == State.EGG or other_enemy.current_state == State.HATCHING or other_enemy.current_state == State.DEAD):
			return # Don't collide with eggs/hatching/dead enemies
			
		# Play the collision sound once (only the lower instance id speaks).
		if get_instance_id() < other_enemy.get_instance_id():
			SoundManager.play_sfx("en17_enemy_collision")

		# If both enemies are walking, just change directions
		if current_state == State.WALKING and "current_state" in other_enemy and other_enemy.current_state == State.WALKING:
			direction *= -1
			if enemy_animation: enemy_animation.flip_h = (direction < 0)
		else:
			# For flying enemies, use the bounce behavior
			var bounce_direction = sign(global_position.x - other_enemy.global_position.x)
			if bounce_direction == 0: bounce_direction = 1 # Avoid zero direction
			velocity.x = bounce_direction * enemy_bounce_velocity_x
			velocity.y = enemy_bounce_velocity_y

func process_egg(delta):
	# Apply gravity
	velocity.y += gravity * delta
	
	# Apply horizontal damping over time (air resistance)
	velocity.x = move_toward(velocity.x, 0, 20 * delta)
	
	move_and_slide()
	
	# Handle bouncing when hitting the ground
	if is_on_floor():
		if not egg_has_touched_ground:
			egg_has_touched_ground = true
			GameLog.debug("[DEBUG] Egg %s touched ground for first time" % name)
		
		# Check if we should bounce
		if abs(velocity.y) > egg_min_bounce_velocity and egg_bounce_count < 5:  # Limit bounces
			var bounce_key := "eg02_egg_bounce_soft"
			if egg_bounce_count >= 3:
				bounce_key = "eg04_egg_bounce_hard"
			elif egg_bounce_count >= 1:
				bounce_key = "eg03_egg_bounce_medium"
			SoundManager.play_sfx(bounce_key)
			# Apply bounce
			velocity.y = -velocity.y * egg_bounce_damping
			velocity.x *= egg_horizontal_damping  # Reduce horizontal velocity on bounce
			egg_is_bouncing = true
			egg_bounce_count += 1
			GameLog.debug("[DEBUG] Egg %s bounce #%d, new velocity: %s" % [name, egg_bounce_count, velocity])
		else:
			# Stop bouncing - egg has settled
			if egg_is_bouncing:
				egg_is_bouncing = false
				velocity = Vector2.ZERO
				SoundManager.play_sfx("eg05_egg_settle")
				GameLog.debug("[DEBUG] Egg %s settled after %d bounces" % [name, egg_bounce_count])
			
			# NEW: Always try to start hatching timer when settled (with debug)
			if hatch_timer:
				if hatch_timer.is_stopped():
					current_state = State.HATCHING
					hatch_timer.start()
					SoundManager.play_loop(_hatch_loop_key(), "eg06_egg_hatch_timer")
					GameLog.debug("[DEBUG] Egg %s started hatching timer (%.1fs)" % [name, hatch_timer.wait_time])
				else:
					GameLog.debug("[DEBUG] Egg %s hatch timer already running (%.1fs remaining)" % [name, hatch_timer.time_left])
			else:
				printerr("[ERROR] Egg %s has no hatch timer!" % name)
	
	# Enable Egg Collection when in Egg state
	if egg_area:
		egg_area.monitoring = true
		egg_area.monitorable = true
		vulnerable_area.monitoring = false


# New function for area-based egg collection
func _on_egg_area_area_entered(area):
	# Get player_index from the area or its parent
	var player = area.get_parent()
	if player and "is_alive" in player and not player.is_alive:
		return
	var player_index = int(player.get("player_index")) if player and "player_index" in player else 1
	if (current_state == State.EGG or current_state == State.HATCHING) and area.is_in_group("player_collectors"):
		GameLog.info("Egg collected by player's collection area!")
		collect_egg(player_index)

func defeat(player_index: int, award_score := true, player_velocity: Vector2 = Vector2.ZERO):
	if is_spawning:
		return # Don't defeat if spawning

	if current_state == State.EGG or current_state == State.HATCHING or current_state == State.DEAD:
		return # Already defeated or dead

	current_state = State.EGG
	is_spawning = false # Ensure we are not in spawning state
	_emit_spawn_finished()
	SoundManager.play_sfx(_defeat_sfx_key())
	SoundManager.play_sfx("en16_enemy_to_egg")
	SoundManager.stop_loop(_hatch_loop_key())
	
	# NEW: Initialize egg physics state
	egg_has_touched_ground = false
	egg_is_bouncing = false
	egg_bounce_count = 0
	
	# NEW: Calculate egg velocity based on player's speed and direction
	var player_speed_factor = player_velocity.length() / 200.0  # Normalize player speed (200 = typical max speed)
	player_speed_factor = max(0.5, min(player_speed_factor, 2.0))  # Clamp between 0.5x and 2.0x
	
	# Apply player's horizontal momentum to egg
	velocity.x = player_velocity.x * 0.7  # 70% of player's horizontal velocity
	
	# Apply upward velocity based on player's speed (faster = more upward force)
	var base_upward_force = -150.0  # Base upward velocity
	velocity.y = base_upward_force * player_speed_factor
	
	# FIX: For egg waves, don't apply velocity (eggs should just fall)
	if player_velocity == Vector2.ZERO:
		velocity.x = randf_range(-50, 50)  # Small random horizontal velocity
		velocity.y = 0  # No initial vertical velocity for spawned eggs
	
	GameLog.debug("[DEBUG] Egg defeated with player velocity: %s, speed factor: %.2f, egg velocity: %s" % [player_velocity, player_speed_factor, velocity])
	
	if enemy_animation:
		enemy_animation.stop() # Stop spawn anim so its finished-handler can't override the egg state
		enemy_animation.visible = false
	if egg_sprite: egg_sprite.visible = true

	# Disable combat area
	if combat_area:
		combat_area.set_deferred("monitoring", false)
		combat_area.set_deferred("monitorable", false)
	
	# An egg must not stomp or be stomped: leaving the stomp area active
	# would let the freshly-kicked egg kill the player who just defeated it.
	# Both monitoring (does the egg detect) AND monitorable (can the egg be
	# detected by the player's vulnerable area) must go — otherwise the
	# player's own vulnerable area still sees the egg's stomp area.
	if stomp_area:
		stomp_area.set_deferred("monitoring", false)
		stomp_area.set_deferred("monitorable", false)
	if vulnerable_area:
		vulnerable_area.set_deferred("monitoring", false)
		vulnerable_area.set_deferred("monitorable", false)
	
	# Enable egg area for collection
	if egg_area:
		egg_area.set_deferred("monitoring", true)
		egg_area.set_deferred("monitorable", true)
	
	# Change collision layers for the main body
	set_collision_layer_value(3, false) # Turn off enemy layer
	set_collision_layer_value(4, true) # Turn on egg layer
	set_collision_mask_value(1, false) # Don't collide with player
	set_collision_mask_value(2, true) # Do collide with environment only
	set_collision_mask_value(3, false) # Don't collide with other enemies
	
	# Signal to score manager to add points (only if awarded)
	if award_score:
		ScoreManager.add_score(player_index, points_value)
		ScoreManager.emit_score_popup(player_index, points_value, global_position)
	
	GameLog.info("Enemy %s defeated" % name)

func kill_in_lava() -> void:
	# Lava destroys enemies and eggs immediately without spawning an egg or awarding score.
	if current_state == State.DEAD:
		return
	current_state = State.DEAD
	is_spawning = false
	_emit_spawn_finished()
	SoundManager.stop_loop(_hatch_loop_key())
	SoundManager.stop_loop(_fly_loop_key())
	if combat_area:
		combat_area.set_deferred("monitoring", false)
		combat_area.set_deferred("monitorable", false)
	if egg_area:
		egg_area.set_deferred("monitoring", false)
		egg_area.set_deferred("monitorable", false)
	if stomp_area:
		stomp_area.set_deferred("monitoring", false)
		stomp_area.set_deferred("monitorable", false)
	if vulnerable_area:
		vulnerable_area.set_deferred("monitoring", false)
		vulnerable_area.set_deferred("monitorable", false)
	queue_free()

func collect_egg(player_index):
	if current_state == State.DEAD: return
	current_state = State.DEAD
	
	var base_egg_score: int = ScoreManager.claim_next_egg_points(player_index)
	var is_air_catch = not egg_has_touched_ground

	# Store the egg's world position before cleanup
	var egg_world_position = global_position

	# Add base score and show yellow egg points popup (250->500->750->1000)
	ScoreManager.add_score(player_index, base_egg_score)
	ScoreManager.emit_score_popup(player_index, base_egg_score, egg_world_position)
	
	# Add green mid-air catch bonus (+500) stacked cleanly above the base egg score
	if is_air_catch:
		ScoreManager.add_bonus_score(player_index, ScoreManager.AIR_CATCH_BONUS, "Air Catch", egg_world_position + Vector2(0, -18))
	
	# Disable both areas
	if combat_area:
		combat_area.set_deferred("monitoring", false)
	if egg_area:
		egg_area.set_deferred("monitoring", false)
		
	# Play collection sound through the central manager so it keeps playing
	# after this node is removed.
	SoundManager.stop_loop(_hatch_loop_key())
	SoundManager.play_sfx("eg08_egg_collect")

	queue_free()

func _on_vulnerable_area_area_entered(area):
	GameLog.debug("[DEBUG] %s vulnerable area entered by: %s" % [name, area.name])
	
	if is_spawning:
		GameLog.debug("[DEBUG] %s is spawning, ignoring stomp" % name)
		return # Don't allow stomping while spawn

	if area.is_in_group("player_stomp_areas"):
		var player = area.get_parent()
		if player and "is_alive" in player and not player.is_alive:
			return
		var player_index = int(player.get("player_index")) if player and "player_index" in player else 1
		GameLog.debug("[DEBUG] %s being stomped by Player%d" % [name, player_index])
		GameLog.debug("STOMP!!")
		if player and player.is_in_group("players"):
			# NEW: Pass player's velocity to defeat function
			defeat(player_index, true, player.velocity)
			player.velocity.y = player.joust_bounce_velocity
	else:
		GameLog.debug("[DEBUG] %s vulnerable area entered by non-player-stomp area: %s (groups: %s)" % [name, area.name, area.get_groups()])

func _on_hatch_timer_timeout():
	GameLog.debug("[DEBUG] Hatch timer timeout for %s (current state: %s)" % [name, current_state])
	if current_state != State.HATCHING: 
		GameLog.warn("[WARNING] Hatch timer fired but egg %s is not in HATCHING state!" % name)
		return # Only hatch if in hatching state
	SoundManager.stop_loop(_hatch_loop_key())
	SoundManager.play_sfx("eg07_egg_hatch_burst")

	if enemy_animation:
		if egg_sprite:
			egg_sprite.visible = false # Hide egg sprite
		enemy_animation.visible = true
		_play_animation("hatching") # Play hatching animation
		# Don't reconnect if already connected
		if not enemy_animation.is_connected("animation_finished", Callable(self, "_on_enemy_animation_finished")):
			enemy_animation.connect("animation_finished", Callable(self, "_on_enemy_animation_finished"))
	
	# Spawn rescue bird
	spawn_rescue_bird()
	GameLog.debug("[DEBUG] Egg %s started hatching process" % name)

func spawn_rescue_bird():
	var rescue_bird_scene = preload("res://scenes/entities/rescue_bird.tscn")
	var rescue_bird = rescue_bird_scene.instantiate()
	GameLog.debug("[DEBUG] Rescue bird instantiated:  %s" % [rescue_bird])

	# Determine which side to spawn from (left or right)
	var viewport_size = get_viewport_rect().size
	var spawn_y = global_position.y
	var spawn_x = 0.0
	var target_x = global_position.x

	# Spawn from the FURTHEST screen edge so the player has time to intercept the egg.
	if global_position.x < viewport_size.x / 2.0:
		# Egg is on the left half -> spawn rescue bird from the right edge
		spawn_x = viewport_size.x + 50
		rescue_bird.direction = -1
		GameLog.debug("[DEBUG] Rescue bird direction set to -1 (right to left, furthest edge)")
	else:
		# Egg is on the right half -> spawn rescue bird from the left edge
		spawn_x = -50
		rescue_bird.direction = 1
		GameLog.debug("[DEBUG] Rescue bird direction set to 1 (left to right, furthest edge)")


	rescue_bird.global_position = Vector2(spawn_x, spawn_y)
	rescue_bird.target_x = target_x
	rescue_bird.target_enemy = self
	GameLog.debug("[DEBUG] Rescue bird position:  %s  target_x:  %s" % [rescue_bird.global_position, target_x])


	var target_parent: Node = get_tree().current_scene if get_tree().current_scene else get_parent()
	if target_parent:
		target_parent.add_child(rescue_bird)
		if NetworkManager and NetworkManager.is_host():
			NetworkManager.register_host_entity(rescue_bird, NetworkManager.EntityKind.RESCUE_BIRD)

func _get_promoted_scene_path() -> String:
	# Official Joust egg-hatch promotion:
	#   Bounder ("basic") -> Hunter -> Shadow Lord -> Shadow Lord
	if enemy_kind == "basic":
		return "res://scenes/entities/enemy_hunter.tscn"
	if enemy_kind == "hunter":
		return "res://scenes/entities/shadowlord.tscn"
	return ""


func rescue_from_hatching() -> Node:
	if current_state != State.HATCHING:
		return null

	SoundManager.stop_loop(_hatch_loop_key())
	SoundManager.play_sfx("en22_enemy_rescued")

	# Promote Bounder -> Hunter and Hunter -> Shadow Lord on hatch!
	var promoted_path := _get_promoted_scene_path()
	if promoted_path != "" and get_parent() != null:
		var promoted_scene := load(promoted_path) as PackedScene
		if promoted_scene:
			var promoted := promoted_scene.instantiate()
			promoted.global_position = global_position
			promoted.direction = direction
			get_parent().add_child(promoted)
			if NetworkManager and NetworkManager.is_host():
				var promoted_kind := NetworkManager.EntityKind.HUNTER if enemy_kind == "basic" else NetworkManager.EntityKind.SHADOW_LORD
				NetworkManager.register_host_entity(promoted, promoted_kind)
			# Promoted knight immediately takes flight (skip initial spawn freeze).
			promoted.is_spawning = false
			promoted.is_invincible = false
			promoted.current_state = promoted.State.FLYING
			promoted.velocity = Vector2(promoted.direction * promoted.move_speed, promoted.flap_force * 0.6)
			if promoted.has_method("_emit_spawn_finished"):
				promoted._emit_spawn_finished()
			if promoted.has_method("_play_animation"):
				promoted._play_animation("fly")
			current_state = State.DEAD
			queue_free()
			return promoted

	# Shadow Lord stays Shadow Lord and resumes flying.
	current_state = State.FLYING
	_play_animation("fly") # Switch back to flying animation

	if enemy_animation: enemy_animation.visible = true
	if egg_sprite: egg_sprite.visible = false

	# Reset collision layers, etc.
	set_collision_layer_value(3, true) # Turn on enemy layer
	set_collision_layer_value(4, false) # Turn off egg layer
	set_collision_mask_value(1, true) # Collide with player again
	set_collision_mask_value(2, true) # Ensure it collides with environment

	if combat_area:
		combat_area.monitoring = true
		combat_area.monitorable = true
	if egg_area:
		egg_area.monitoring = false
		egg_area.monitorable = false

	# Restore vulnerable and stomp areas
	if vulnerable_area:
		vulnerable_area.set_collision_layer_value(7, true)
		vulnerable_area.set_collision_mask_value(6, true)
		vulnerable_area.monitoring = true
		vulnerable_area.monitorable = true
	if stomp_area:
		stomp_area.set_collision_layer_value(6, true)
		stomp_area.set_collision_mask_value(7, true)
		stomp_area.monitoring = true
		stomp_area.monitorable = true
	return self
