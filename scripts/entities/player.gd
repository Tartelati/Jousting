extends CharacterBody2D

@export var player_index: int = 1
@export var debug_input: bool = false # Toggle for input debugging

# --- States Enum ---
enum State { IDLE, WALKING, FLYING, BRAKING, DEFEATED } # Added BRAKING state

# --- State Variables ---
var current_state : State = State.IDLE
var previous_state = State.IDLE # Track previous state for transitions

# --- Movement Parameters ---
@export_group("Movement")
@export var speed_values : Array[float] = [0.0, 100.0, 150.0, 200.0] # Index 0 = Idle, 1-3 = Speed Levels
var current_speed_level : int = 0

# Use project gravity by default, can be overridden in inspector
@export var gravity : float = ProjectSettings.get_setting("physics/2d/default_gravity", 800.0)
@export var flap_force : float = -300.0 # Negative value for upward force
@export var max_fall_speed: float = 400.0 # Keep max fall speed
@export var brake_duration_per_level : float = 20.0 / 60.0 # ~20 frames at 60fps

@export_group("Collision")
@export var joust_bounce_velocity: float = -250.0 # Bounce after winning joust
@export var side_collision_bounce_x: float = 200.0 # Horizontal bounce velocity on side collision
@export var side_collision_bounce_y: float = -100.0 # Vertical bounce velocity on side collision
@export var collision_y_threshold: float = 10.0 # Y-velocity difference threshold for joust win/loss

@export_group("Screen Wrap")
@export var screen_wrap_buffer: float = 10.0

@export_group("Respawn")
@export var respawn_delay: float = 2.0
@export var invincibility_grace_time: float = 1.0 # Brief invincibility after the spawn animation

@export_group("Defeat Flight")
@export var defeated_fly_speed: float = 360.0 # Horizontal speed of the knightless bird (constant)
@export var defeated_sine_amplitude: float = 140.0 # Vertical bob amplitude of the flight
@export var defeated_sine_frequency: float = 5.0 # Vertical bob frequency (rad/s)

var device: int = -1 # Device ID: -1 for keyboard, 0+ for controllers

# --- Node References (Update paths as needed in the editor) ---
@onready var combat_area: Area2D = $CombatArea # Keep existing combat area reference
@onready var collection_area: Area2D = $CollectionArea # Keep existing collection area reference
@onready var stomp_area: Area2D = $StompArea # Keep existing stomp area reference
@onready var vulnerable_area: Area2D = $VulnerableArea
@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D


# --- Internal Variables ---
var defeated_time := 0.0
var is_respawning: bool = false
var defeated_fly_direction : int = 1
var defeated_fly_time : float = 0.0
var is_invincible := false
var is_alive := true
var brake_timer : float = 0.0
var direction_during_brake : int = 0
var hold_change_timer: float = 0.0 # Timer for hold input speed changes
@export var hold_change_interval: float = 0.2 # Time interval for hold changes
var invincibility_grace_timer: Timer # Post-spawn invincibility grace
var original_collision_layer: int = 0 # Restored on respawn after the death flight zeroes it
var original_collision_mask: int = 0 # Restored on respawn after the death flight zeroes it
var is_network_puppet: bool = false # True for remote-owned player (P2 on Host, P1 on Client)

# --- Initialization ---
func _ready():
	hold_change_timer = hold_change_interval # Initialize timer
	add_to_group("players") # Keep player in group
	original_collision_layer = collision_layer # Remember layer before death flight zeroes it
	original_collision_mask = collision_mask # Remember the mask before the death flight zeroes it
	set_state(State.IDLE) # Initialize state properly

	# Post-spawn invincibility grace timer (created before the spawn animation
	# so _finish_respawn() can always start it)
	invincibility_grace_timer = Timer.new()
	invincibility_grace_timer.one_shot = true
	invincibility_grace_timer.wait_time = invincibility_grace_time
	invincibility_grace_timer.timeout.connect(func(): is_invincible = false)
	add_child(invincibility_grace_timer)

	# Initial spawn: materialize animation + invincibility (also used on respawn)
	_begin_spawn_animation()

	# Group checks for debugging
	debug_groups()
	
	# Validate input system on startup
	validate_input_system()

	if collection_area:
		collection_area.add_to_group("player_collectors")
	if stomp_area:
		stomp_area.add_to_group("player_stomp_areas")
	if vulnerable_area:
		vulnerable_area.add_to_group("player_vulnerable_areas")
		vulnerable_area.connect("area_entered", _on_vulnerable_area_area_entered)

	# On online clients, Host is authoritative for all combat, eggs, and lava.
	if NetworkManager and NetworkManager.is_client():
		_disable_authority_areas_for_client()

	GameLog.debug("[DEBUG] Player %s assigned device: %s" % [player_index, device])

func setup_device(device_id: int):
	device = device_id
	var device_type = "Keyboard" if device == -1 else "Controller%d" % device
	var actions = get_input_actions()
	GameLog.debug("[DEBUG] Player%d assigned %s (device=%d): left='%s', right='%s', flap='%s'" % [player_index, device_type, device, actions["left"], actions["right"], actions["flap"]])
	
	# Validate MultiplayerInput is available
	if not MultiplayerInput:
		printerr("[ERROR] MultiplayerInput not found! Enable the multiplayer_input plugin in Project Settings.")

# Helper function to validate input system health
func validate_input_system() -> bool:
	if not MultiplayerInput:
		printerr("[ERROR] Player%d: MultiplayerInput plugin not available" % player_index)
		return false
	
	var actions = get_input_actions()
	for action_key in actions:
		var action_name = actions[action_key]
		if not InputMap.has_action(action_name):
			printerr("[ERROR] Player%d: Input action '%s' not found in InputMap" % [player_index, action_name])
			return false
	
	GameLog.info("[INFO] Player%d: Input system validation passed" % player_index)
	return true

# --- State Management Helper ---
func set_state(new_state: State):
	if current_state == new_state: return # Avoid redundant transitions

	previous_state = current_state
	current_state = new_state
	GameLog.debug("Player entering state:  %s" % [State.keys()[current_state]]) # Debugging

	# Logic executed ONLY on entering a state
	match new_state:
		State.IDLE:
			stop_audio()
			animated_sprite.play("P%d_Idle" % player_index)
			hold_change_timer = hold_change_interval # Reset hold timer
		State.WALKING:
			play_walking_audio()
			animated_sprite.play("P%d_Walk" % player_index)
			hold_change_timer = hold_change_interval # Reset hold timer
		State.FLYING:
			play_flying_audio()
			animated_sprite.play("P%d_Fly" % player_index)
			hold_change_timer = hold_change_interval # Reset hold timer
		State.BRAKING:
			SoundManager.stop_loop(_loop_key("player_walk"))
			SoundManager.play_sfx("pl07_brake_start")
			animated_sprite.play("P%d_Brake" % player_index)
			hold_change_timer = hold_change_interval # Reset hold timer
		State.DEFEATED:
			stop_audio()
			SoundManager.play_sfx("pl23_player_death")
			animated_sprite.play("P%d_defeated" % player_index)

func get_input_actions():
	if NetworkManager and NetworkManager.is_online() and not is_network_puppet:
		return {"left": "move_left", "right": "move_right", "flap": "flap"}
	if player_index == 1:
		return {"left": "move_left", "right": "move_right", "flap": "flap"}
	elif player_index == 2:
		return {"left": "p2_move_left", "right": "p2_move_right", "flap": "p2_flap"}
	elif player_index == 3:
		return {"left": "p3_move_left", "right": "p3_move_right", "flap": "p3_flap"}
	elif player_index == 4:
		return {"left": "p4_move_left", "right": "p4_move_right", "flap": "p4_flap"}
	else:
		return {"left": "move_left", "right": "move_right", "flap": "flap"} # fallback

func get_input_this_frame() -> Dictionary:
	var actions = get_input_actions()
	var input_data = {
		"direction": MultiplayerInput.get_axis(device, actions["left"], actions["right"]),
		"flap_just_pressed": MultiplayerInput.is_action_just_pressed(device, actions["flap"]),
		"flap_held": MultiplayerInput.is_action_pressed(device, actions["flap"])
	}
	
	# Debug output (enable debug_input in inspector for testing)
	if debug_input and (input_data["direction"] != 0 or input_data["flap_just_pressed"]):
		GameLog.debug("[DEBUG] Player%d input: dir=%s, flap_press=%s (device=%d)" % [player_index, input_data["direction"], input_data["flap_just_pressed"], device])
	
	return input_data

# --- Main Physics Loop ---
func _physics_process(delta):
	if is_network_puppet:
		# On Host, P2's defeated fly-away & respawn timer still runs authoritatively.
		if NetworkManager and NetworkManager.is_host() and not is_alive and current_state == State.DEFEATED:
			defeated_fly_time += delta
			defeated_time += delta
			velocity.y = defeated_sine_amplitude * sin(defeated_fly_time * defeated_sine_frequency)
			move_and_slide()
			var viewport_rect = get_viewport_rect().size
			if (defeated_fly_direction == 1 and global_position.x > viewport_rect.x + 60) or \
				(defeated_fly_direction == -1 and global_position.x < -60) or defeated_time > 4.0:
				if not is_respawning:
					is_respawning = true
					call_deferred("_start_respawn_timer")
		return

	# --- Input Handling ---
	var input_data = get_input_this_frame()
	var direction_input = input_data["direction"]
	var flap_input_just_pressed = input_data["flap_just_pressed"]
	var flap_input_held = input_data["flap_held"]

	if not is_alive:
		if current_state == State.DEFEATED:
			defeated_fly_time += delta
			defeated_time += delta
			# Knightless bird flies off-screen with a sine-wave bob (no gravity)
			velocity.y = defeated_sine_amplitude * sin(defeated_fly_time * defeated_sine_frequency)
			move_and_slide()
			# Once off-screen (or after a safety timeout), trigger the respawn
			var viewport_rect = get_viewport_rect().size
			if (defeated_fly_direction == 1 and global_position.x > viewport_rect.x + 60) or \
				(defeated_fly_direction == -1 and global_position.x < -60) or defeated_time > 4.0:
					if NetworkManager and NetworkManager.is_client():
						visible = false
					elif not is_respawning:
						is_respawning = true
						call_deferred("_start_respawn_timer")
		return

	if is_respawning:
		return

	# 2. Apply Gravity
	if not is_on_floor() or current_state == State.FLYING:
		velocity.y += gravity * delta
		velocity.y = min(velocity.y, max_fall_speed) # Apply max fall speed
	elif is_on_floor() and current_state != State.FLYING:
		# Ensure player stays grounded when walking/idle unless flapping
		velocity.y = max(velocity.y, 0) # Prevent accumulating negative velocity on floor

	# 3. Handle State Logic
	match current_state:
		State.IDLE:
			handle_idle_state(delta, direction_input, flap_input_just_pressed)
		State.WALKING:
			handle_walking_state(delta, direction_input, flap_input_just_pressed)
		State.FLYING:
			handle_flying_state(delta, direction_input, flap_input_just_pressed, flap_input_held)
		State.BRAKING:
			handle_braking_state(delta, direction_input)

	# 4. Apply Movement and Handle Collisions
	move_and_slide()

	# 5. Handle Specific Collision Responses (after move_and_slide)
	handle_collisions() # Check for wall bumps etc.

	# 6. Check for Automatic State Transitions (like landing)
	check_automatic_transitions()

	# 7. Update Audio based on current state and velocity/speed level
	update_audio()

	# 8. Screen Wrapping (moved after move_and_slide to use updated position)
	screen_wrapping()

func _start_respawn_timer():
	GameLog.debug("[DEBUG] _start_respawn_timer called")
	await get_tree().create_timer(respawn_delay).timeout
	respawn()

# --- State Logic Functions ---
func handle_idle_state(delta, direction_input, flap_input_just_pressed):
	# Stop horizontal movement completely in idle
	velocity.x = move_toward(velocity.x, 0, 5000 * delta) # Apply high friction

	# Transition to Walking
	if direction_input != 0:
		transition_to_walking(direction_input)

	# Transition to Flying
	elif flap_input_just_pressed:
		transition_to_flying()

func handle_walking_state(delta, direction_input, flap_input_just_pressed):
	# Check for Flying Transition first
	if flap_input_just_pressed:
		transition_to_flying()
		return
	
	if not is_on_floor():
		set_state(State.FLYING)
		return # Exit this function immediately since we're no longer walking

	var actions = get_input_actions()
	var walking_speed_animation = {1: 1, 2: 1.4, 3: 1.8}
	var move_left_pressed = MultiplayerInput.is_action_just_pressed(device, actions["left"])
	var move_right_pressed = MultiplayerInput.is_action_just_pressed(device, actions["right"])
	var direction_just_pressed = move_left_pressed or move_right_pressed
	var target_velocity_x = 0.0

	if direction_input != 0:
		var facing_right = not animated_sprite.flip_h
		var input_is_right = direction_input > 0
		var input_matches_facing = (facing_right and input_is_right) or (not facing_right and not input_is_right)
		var original_facing_direction = 1.0 if facing_right else -1.0 # Store original direction

		if direction_just_pressed:
			if input_matches_facing:
				# Accelerate (Initial Press)
				current_speed_level = min(current_speed_level + 1, 3)
				animated_sprite.play("P%d_Walk" % player_index, walking_speed_animation[current_speed_level])
				target_velocity_x = original_facing_direction * speed_values[current_speed_level]
				hold_change_timer = hold_change_interval # Reset timer on initial press
			else:
				# --- Start Braking (Initial Press) ---
				direction_during_brake = int(original_facing_direction)
				current_speed_level = max(current_speed_level - 1, 0)
				brake_timer = brake_duration_per_level
				set_state(State.BRAKING)
				velocity.x = direction_during_brake * speed_values[current_speed_level]
				return # Exit handle_walking_state for this frame
		elif MultiplayerInput.is_action_pressed(device, actions["left"]) or MultiplayerInput.is_action_pressed(device, actions["right"]): # Check if holding
			if input_matches_facing:
				# --- Holding Logic (Acceleration) ---
				hold_change_timer -= delta
				if hold_change_timer <= 0:
					current_speed_level = min(current_speed_level + 1, 3)
					hold_change_timer = hold_change_interval # Reset timer
					GameLog.debug("[DEBUG] Walk Accel (Hold): New Level:  %s" % [current_speed_level]) # DEBUG
			# Note: Holding opposite direction is handled by BRAKING state logic

		# Update sprite flip based on input (always happens if input != 0)
		animated_sprite.flip_h = direction_input < 0
		# Target velocity is calculated based on the current speed level and the direction the sprite is NOW facing
		target_velocity_x = (1.0 if not animated_sprite.flip_h else -1.0) * speed_values[current_speed_level]

	else: # No direction input
		hold_change_timer = hold_change_interval # Reset hold timer when input released
		# Stop horizontal movement if speed level is 0
		if current_speed_level == 0:
			target_velocity_x = 0.0
			# Transition to idle if velocity is near zero
			if is_zero_approx(velocity.x):
				transition_to_idle()
		else:
			# Keep moving at current speed level if input released (classic feel)
			target_velocity_x = (1.0 if not animated_sprite.flip_h else -1.0) * speed_values[current_speed_level]


	velocity.x = target_velocity_x # Instant speed change

	# Reset hold timer if input direction changes or is released
	if MultiplayerInput.is_action_just_released(device, actions["left"]) or MultiplayerInput.is_action_just_released(device, actions["right"]) or direction_input == 0:
		hold_change_timer = hold_change_interval

	# Check if fallen off an edge
	# If not on floor, gravity will take over (handled in _physics_process).
	# State remains WALKING (conceptually, falling after walking)
	# until flap is pressed or landing occurs.

func handle_flying_state(delta, direction_input, flap_input_just_pressed, flap_input_held):
	# Store original facing direction and movement direction
	var was_facing_right = not animated_sprite.flip_h
	var original_move_direction = sign(velocity.x)
	
	var actions = get_input_actions()
	
	# Fly animation if not floor / falling
	if not is_on_floor():
		animated_sprite.play("P%d_Fly" % player_index)
	
	# Flap animation triggered if flap input pressed or just pressed
	if flap_input_held:
		animated_sprite.play("P%d_Flap2" % player_index)
	else:
		animated_sprite.play("P%d_Fly" % player_index)
	
	# If stopped horizontally, use facing direction as the 'original' move direction
	if is_zero_approx(original_move_direction):
		original_move_direction = 1.0 if was_facing_right else -1.0

	# 1. Handle Sprite Flipping
	if direction_input != 0:
		# If direction input is held, face that direction
		animated_sprite.flip_h = direction_input < 0
	elif not is_zero_approx(velocity.x):
		# If no direction input, but moving horizontally, face movement direction
		animated_sprite.flip_h = velocity.x < 0
	# Else (no input and not moving horizontally), keep current facing direction

	# 2. Handle Flap Input (Vertical force & Horizontal logic)
	if flap_input_just_pressed:
		# Apply vertical force
		velocity.y = flap_force
		SoundManager.play_sfx("pl12_flap_midair")

		# --- Initial Speed Change on Flap Press ---
		if direction_input != 0:
			var input_is_right = direction_input > 0
			var input_is_opposite = (original_move_direction > 0 and not input_is_right) or (original_move_direction < 0 and input_is_right)

			if input_is_opposite: # Decelerate
				current_speed_level = max(current_speed_level - 1, 0)
				velocity.x = original_move_direction * speed_values[current_speed_level]
				GameLog.debug("[DEBUG] Flying Decel (Press): New Level:  %s" % [current_speed_level]) # DEBUG
			else: # Accelerate
				current_speed_level = min(current_speed_level + 1, 3)
				var current_facing_direction = 1.0 if not animated_sprite.flip_h else -1.0
				velocity.x = current_facing_direction * speed_values[current_speed_level]
				GameLog.debug("[DEBUG] Flying Accel (Press): New Level:  %s" % [current_speed_level]) # DEBUG

			hold_change_timer = hold_change_interval # Reset timer after initial press change
		else:
			# Flap only (no direction input) - Maintain current horizontal velocity
			GameLog.debug("[DEBUG] Applying Flying Vel (Flap Only): Maintaining VelX= %s" % [velocity.x]) # DEBUG
			hold_change_timer = hold_change_interval # Reset timer

	# 3. Handle Hold Logic (Only if Flapping AND Holding Direction)
	elif MultiplayerInput.is_action_pressed(device, actions["flap"]) and direction_input != 0:
		# --- Holding Logic (Acceleration/Deceleration) ---
		hold_change_timer -= delta
		if hold_change_timer <= 0:
			var input_is_right = direction_input > 0
			# Need to re-check original move direction relative to current input
			var current_original_move_direction = sign(velocity.x)
			if is_zero_approx(current_original_move_direction):
				current_original_move_direction = 1.0 if not animated_sprite.flip_h else -1.0

			var input_is_opposite = (current_original_move_direction > 0 and not input_is_right) or (current_original_move_direction < 0 and input_is_right)

			if input_is_opposite: # Decelerate
				current_speed_level = max(current_speed_level - 1, 0)
				velocity.x = current_original_move_direction * speed_values[current_speed_level]
				GameLog.debug("[DEBUG] Flying Decel (Hold): New Level:  %s" % [current_speed_level]) # DEBUG
			else: # Accelerate
				current_speed_level = min(current_speed_level + 1, 3)
				var current_facing_direction = 1.0 if not animated_sprite.flip_h else -1.0
				velocity.x = current_facing_direction * speed_values[current_speed_level]
				GameLog.debug("[DEBUG] Flying Accel (Hold): New Level:  %s" % [current_speed_level]) # DEBUG

			hold_change_timer = hold_change_interval # Reset timer after hold change

	# 4. Reset Hold Timer if Flap Released or No Direction Input while Flapping
	if MultiplayerInput.is_action_just_released(device, actions["flap"]) or (MultiplayerInput.is_action_pressed(device, actions["flap"]) and direction_input == 0):
		hold_change_timer = hold_change_interval


func handle_braking_state(delta, direction_input):
	# 1. If not on floor, immediately transition to flying
	if not is_on_floor():
		set_state(State.FLYING)
		return
	
	var actions = get_input_actions()
	
	# 2. If flap is pressed, immediately transition to flying
	if MultiplayerInput.is_action_just_pressed(device, actions["flap"]):
		transition_to_flying()
		return

	# Apply velocity based on the direction we were going when brake started
	# Ensure direction_during_brake is treated as float for multiplication
	velocity.x = float(direction_during_brake) * speed_values[current_speed_level]

	# Tick down timer
	brake_timer -= delta

	# Check for state change conditions
	if brake_timer <= 0:
		# Brake duration for this level finished
		# Check if the opposite direction is *still held* using is_action_pressed
		var opposite_direction_action = actions["left"] if direction_during_brake > 0 else actions["right"]
		var opposite_direction_pressed = MultiplayerInput.is_action_pressed(device, opposite_direction_action)

		if opposite_direction_pressed:
			if current_speed_level > 0:
				# --- Continue Braking (Loop) ---
				current_speed_level = max(current_speed_level - 1, 0)
				brake_timer = brake_duration_per_level # Reset timer for next level
				GameLog.debug("[DEBUG] Brake Loop: New Level:  %s" % [current_speed_level]) # DEBUG
				# Velocity for next frame will be calculated at the start of the next handle_braking_state call
			else:
				# Braked to Speed 0, start walking in the new direction
				# Use the actual input axis value to determine the new walking direction
				var new_direction_input = MultiplayerInput.get_axis(device, actions["left"], actions["right"])
				transition_to_walking(new_direction_input)
		else:
			# Opposite key released during brake
			if current_speed_level == 0:
				transition_to_idle()
			else:
				# Transition back to walking, maintaining current speed and original brake direction
				transition_to_walking(float(direction_during_brake)) # Pass direction as float

	# Allow cancelling brake by pressing original direction again
	elif direction_input != 0 and sign(direction_input) == direction_during_brake:
		# If player presses original direction again, cancel brake immediately
		transition_to_walking(float(direction_during_brake)) # Pass direction as float

# --- Collision Handling ---

func handle_collisions():
	for i in range(get_slide_collision_count()):
		var collision = get_slide_collision(i)
		if not collision: continue # Skip if collision data is invalid

		var collider = collision.get_collider()
		if not collider: continue

		# Player vs Player collision
		if collider.is_in_group("players"):
		   # Example: Bounce both players away from each other
			var direction_to_other = sign(global_position.x - collider.global_position.x)
			if direction_to_other == 0: direction_to_other = 1
			velocity.x = direction_to_other * side_collision_bounce_x
			velocity.y = side_collision_bounce_y
			animated_sprite.flip_h = velocity.x < 0
			current_speed_level = max(current_speed_level - 1, 0)
			SoundManager.play_sfx("cb04_side_bounce_player")
		   # Optionally, also affect the other player if you want
			break

		# Check for wall bumps while walking
		if current_state == State.WALKING and (collider.is_in_group("Platform") or collider.is_in_group("players") or collider.is_in_group("enemies")):
			if abs(collision.get_normal().x) > 0.7: # Hit a vertical wall
				GameLog.debug("Player hit wall while walking")
				animated_sprite.flip_h = !animated_sprite.flip_h # Change direction
				velocity.x = 0 # Stop horizontal movement against wall
				current_speed_level = max(current_speed_level - 1, 0)
				if current_speed_level == 0:
					transition_to_idle()
				else:
					# Apply new velocity based on reduced speed level and new direction
					var facing_direction = 1.0 if not animated_sprite.flip_h else -1.0
					velocity.x = facing_direction * speed_values[current_speed_level]

				SoundManager.play_sfx("pl17_wall_bump")
				break # Handle only one wall collision per frame

# --- Automatic State Transitions ---

func check_automatic_transitions():
	# Check for landing while in Flying state
	# If we are flying and detect being on the floor, transition to walking.
	if current_state == State.FLYING and is_on_floor():
			# GameLog.debug("Landing detected: Transitioning to WALKING") # Debug print
		SoundManager.play_sfx("pl16_landing")
		transition_to_walking()

# --- State Transition Functions ---

func transition_to_idle():
	if current_state == State.IDLE: return
	set_state(State.IDLE)
	current_speed_level = 0
	# Let friction handle stopping in handle_idle_state

func transition_to_walking(initial_direction = 0.0):
	if current_state == State.WALKING: return
	set_state(State.WALKING)

	if previous_state == State.IDLE:
		current_speed_level = 1
		if initial_direction != 0.0:
			animated_sprite.flip_h = initial_direction < 0
			velocity.x = initial_direction * speed_values[current_speed_level]
	elif previous_state == State.FLYING or previous_state == State.BRAKING: # Also handle transition from BRAKING
		# Speed level preserved from flying/braking state
		var facing_direction = 1.0 if not animated_sprite.flip_h else -1.0
		# If initial_direction is provided (e.g., from braking finish), use that
		if initial_direction != 0.0:
			facing_direction = sign(initial_direction)
			animated_sprite.flip_h = facing_direction < 0
		velocity.x = facing_direction * speed_values[current_speed_level]


	velocity.y = 0 # Ensure vertical velocity is zeroed

func transition_to_flying():
	if current_state == State.FLYING: return
	set_state(State.FLYING)

	if previous_state == State.IDLE:
		current_speed_level = 0
		velocity.x = 0

	# Apply initial flap force ONLY if transitioning from a grounded state
	if previous_state == State.IDLE or previous_state == State.WALKING or previous_state == State.BRAKING:
		velocity.y = flap_force
		# Play flap sound here as well, since handle_flying_state might not run before landing check
		SoundManager.play_sfx("pl11_flap_takeoff")


# --- Audio Implementation ---

func _loop_key(loop_name: String) -> String:
	return "%s_%d" % [loop_name, player_index]

func update_audio():
	# Walking loop: one recording per speed level.
	var walk_loop := _loop_key("player_walk")
	if current_state == State.WALKING and current_speed_level > 0 and is_on_floor():
		var step_key := "pl03_footstep_1"
		if current_speed_level == 2:
			step_key = "pl04_footstep_2"
		elif current_speed_level >= 3:
			step_key = "pl05_footstep_3"
		SoundManager.play_loop(walk_loop, step_key)
	else:
		SoundManager.stop_loop(walk_loop)

	# Flying loop.
	var fly_loop := _loop_key("player_fly")
	if current_state == State.FLYING:
		SoundManager.play_loop(fly_loop, "pl14_flying_loop")
	else:
		SoundManager.stop_loop(fly_loop)

	# Brake / skid loop.
	var brake_loop := _loop_key("player_brake")
	if current_state == State.BRAKING:
		SoundManager.play_loop(brake_loop, "pl08_brake_loop")
	else:
		SoundManager.stop_loop(brake_loop)

func play_walking_audio():
	SoundManager.stop_loop(_loop_key("player_fly"))
	# Actual play handled by update_audio

func play_flying_audio():
	SoundManager.stop_loop(_loop_key("player_walk"))
	# Actual play handled by update_audio

func stop_audio():
	SoundManager.stop_loop(_loop_key("player_walk"))
	SoundManager.stop_loop(_loop_key("player_fly"))
	SoundManager.stop_loop(_loop_key("player_brake"))

func _exit_tree():
	stop_audio()

# --- Screen Wrapping ---
func screen_wrapping():
	var viewport_rect = get_viewport_rect().size
	if global_position.x < -screen_wrap_buffer: # Check beyond buffer
		global_position.x = viewport_rect.x + screen_wrap_buffer
		SoundManager.play_sfx("pl19_screen_wrap")
	elif global_position.x > viewport_rect.x + screen_wrap_buffer:
		global_position.x = -screen_wrap_buffer
		SoundManager.play_sfx("pl19_screen_wrap")


# --- Combat / Interaction Logic ---

func _on_combat_area_area_entered(area):
	if not is_alive or is_invincible:
		return
	if NetworkManager and NetworkManager.is_client():
		return

	# Player vs Enemy Collision
	if area.is_in_group("enemy_combat_areas"):
		var enemy = area.get_parent()
		if not enemy or not enemy.is_in_group("enemies"): return # Use Enemy group

		# Skip if enemy is in egg/hatching state
		if "current_state" in enemy and "State" in enemy and \
			(enemy.current_state == enemy.State.EGG or enemy.current_state == enemy.State.HATCHING):
			return

		# --- Joust Logic ---
		var enemy_velocity_y = enemy.velocity.y if "velocity" in enemy else 0.0
		var relative_velocity_y = velocity.y - enemy_velocity_y
		# Who is on top? (origin y comparison)
		var player_above = global_position.y < enemy.global_position.y

		if player_above and relative_velocity_y > collision_y_threshold:
			# Player is on top and coming DOWN onto the enemy -> player wins.
			# Decided by relative vertical velocity, NOT by hurtbox overlap
			# (which can be wonky and unfairly kill the player going for a stomp).
			GameLog.debug("Player won joust (falling onto enemy)")
			if enemy.has_method("defeat"):
				enemy.defeat(player_index, true, velocity)
			velocity.y = joust_bounce_velocity # Bounce on successful stomp
			SoundManager.play_sfx("cb01_joust_player_wins")
			if NetworkManager and NetworkManager.is_host() and player_index == 2:
				NetworkManager.send_p2_bounce(velocity, "cb01_joust_player_wins")

		elif not player_above and relative_velocity_y < -collision_y_threshold:
			# Enemy is on top and coming DOWN onto the player -> enemy wins.
			# (If the player's stomp area actually touched the enemy first,
			# the enemy is already an egg and this handler returned earlier.)
			GameLog.debug("Player lost joust (enemy coming down)")
			SoundManager.play_sfx("cb02_joust_enemy_wins")
			die()

		else:
			# --- Side Collision / Bounce (no winner) ---
			GameLog.debug("Side collision player vs enemy")
			var direction_to_enemy = sign(global_position.x - enemy.global_position.x)
			if direction_to_enemy == 0: direction_to_enemy = 1

			# Player bounces
			velocity.x = direction_to_enemy * side_collision_bounce_x
			velocity.y = side_collision_bounce_y
			animated_sprite.flip_h = velocity.x < 0
			current_speed_level = max(current_speed_level - 1, 0)
			if current_speed_level == 0:
				transition_to_idle()
			else: # Need to ensure state is correct if bounced while flying/idle
				if current_state == State.FLYING: # If bounced while flying, stay flying? Or force walk?
					pass # Keep flying state, velocity updated
				else: # If bounced while idle or walking
					transition_to_walking(sign(velocity.x))


			# Tell enemy to handle bounce
			if enemy.has_method("handle_bounce"):
				enemy.handle_bounce(-direction_to_enemy, side_collision_bounce_x, side_collision_bounce_y)

			SoundManager.play_sfx("cb03_side_bounce_enemy")
			if NetworkManager and NetworkManager.is_host() and player_index == 2:
				NetworkManager.send_p2_bounce(velocity, "cb03_side_bounce_enemy")

	# Player vs Platform Collision (Handled by handle_collisions using move_and_slide results)
	# elif area.is_in_group("Platform"):
	#	 pass # Wall bump logic is now in handle_collisions


func _on_stomp_area_area_entered(area):
	if not is_alive: return
	if NetworkManager and NetworkManager.is_client(): return

	if area.is_in_group("enemy_vulnerable_areas"):
		var enemy = area.get_parent()
		if not enemy or not enemy.is_in_group("enemies"): return

		# Skip if enemy is already defeated
		if "current_state" in enemy and "State" in enemy and \
			(enemy.current_state == enemy.State.EGG or enemy.current_state == enemy.State.HATCHING or enemy.current_state == enemy.State.DEAD):
			return

		GameLog.debug("Player stomp successful (signal)")
		velocity.y = joust_bounce_velocity # Apply bounce on successful stomp
		SoundManager.play_sfx("cb01_joust_player_wins")
		if NetworkManager and NetworkManager.is_host() and player_index == 2:
			NetworkManager.send_p2_bounce(velocity, "cb01_joust_player_wins")
		# Enemy handles its own defeat via its _on_vulnerable_area_area_entered signal

	elif area.is_in_group("player_vulnerable_areas"):
		# Player-vs-player stomp: falling onto another player's head kills them
		# when Friendly Fire is ON; otherwise both players safely bounce apart.
		var other_player = area.get_parent()
		if not other_player or other_player == self or not other_player.is_in_group("players"):
			return
		var ff_on = true if not NetworkManager else NetworkManager.is_friendly_fire_enabled()
		velocity.y = joust_bounce_velocity
		var sfx = "cb05_pvp_stomp_kill" if ff_on else "cb03_side_bounce_enemy"
		SoundManager.play_sfx(sfx)
		if NetworkManager and NetworkManager.is_host() and player_index == 2:
			NetworkManager.send_p2_bounce(velocity, sfx)

func _on_vulnerable_area_area_entered(area):
	if not is_alive or is_invincible:
		return
	if NetworkManager and NetworkManager.is_client():
		return
		
	if area.is_in_group("enemy_stomp_areas"):
		var enemy = area.get_parent()
		if not enemy or not enemy.is_in_group("enemies"): return

		# Eggs must not kill the player: ignore stomp areas on defeated eggs
		# (covers the frame window before the egg's areas are deferred off)
		if "current_state" in enemy and "State" in enemy and \
			(enemy.current_state == enemy.State.EGG or enemy.current_state == enemy.State.HATCHING):
			return

		GameLog.debug("Player was stomped by enemy!")
		SoundManager.play_sfx("cb02_joust_enemy_wins")
		die() # Or lose_life(player_index)

	# Check for player stomp areas (player vs player) 
	elif area.is_in_group("player_stomp_areas"):
		var other_player = area.get_parent()
		if not other_player or not other_player.is_in_group("players"): return
		if other_player == self: return # Don't stomp yourself

		var ff_on = true if not NetworkManager else NetworkManager.is_friendly_fire_enabled()
		if not ff_on:
			var push_dir = sign(global_position.x - other_player.global_position.x)
			if push_dir == 0: push_dir = 1
			velocity.x = push_dir * side_collision_bounce_x
			velocity.y = side_collision_bounce_y
			SoundManager.play_sfx("cb03_side_bounce_enemy")
			if NetworkManager and NetworkManager.is_host() and player_index == 2:
				NetworkManager.send_p2_bounce(velocity, "cb03_side_bounce_enemy")
			return

		GameLog.debug("Player stomped another player!")
		SoundManager.play_sfx("cb05_pvp_stomp_kill")
		die()

func debug_groups():
	GameLog.debug("[DEBUG] Player%d Groups:" % player_index)
	GameLog.debug("  - Self in 'players':  %s" % [is_in_group("players")])
	if stomp_area:
		GameLog.debug("  - StompArea in 'player_stomp_areas':  %s" % [stomp_area.is_in_group("player_stomp_areas")])
	if vulnerable_area:
		GameLog.debug("  - VulnerableArea in 'vulnerable_areas':  %s" % [vulnerable_area.is_in_group("player_vulnerable_areas")])
	if collection_area:
		GameLog.debug("  - CollectionArea in 'player_collectors':  %s" % [collection_area.is_in_group("player_collectors")])

func _on_collection_area_area_entered(area):
	if not is_alive: return
	if NetworkManager and NetworkManager.is_client(): return

	# Collect Eggs
	if area.is_in_group("egg_collection_zones"):
		var parent = area.get_parent()
		if parent and parent.is_in_group("enemies") and "current_state" in parent and "State" in parent and parent.has_method("collect_egg"):
			if parent.current_state == parent.State.EGG or parent.current_state == parent.State.HATCHING:
				GameLog.debug("Player collected egg")
				parent.collect_egg(player_index)

	# Add logic for other collectibles here


# --- Death and Respawn ---

func die():
	GameLog.debug("[DEBUG] Player%d die() called" % player_index)
	
	if not is_alive:
		return # Already dead
	
	# The knight disappears on collision: the sprite switches to the
	# knightless bird (P%d_defeated) and it flies off-screen with a
	# constant-speed, sine-wave flight. Respawn (or permanent death)
	# happens once the bird has left the screen (see _physics_process).
	is_alive = false
	defeated_fly_time = 0.0
	defeated_time = 0.0
	# Fly toward the NEAREST screen edge: die on the left half -> fly right
	# (facing right), die on the right half -> fly left (facing left).
	var viewport_rect = get_viewport_rect().size
	defeated_fly_direction = 1 if global_position.x < viewport_rect.x / 2.0 else -1
	velocity = Vector2(defeated_fly_direction * defeated_fly_speed, 0.0)
	animated_sprite.flip_h = defeated_fly_direction < 0
	# Disable all physics & combat/collection interaction while the knightless
	# bird flies off-screen so it cannot kill enemies, collect eggs, or carry
	# enemies on its back.
	collision_layer = 0
	collision_mask = 0
	if combat_area:
		combat_area.set_deferred("monitoring", false)
		combat_area.set_deferred("monitorable", false)
	if stomp_area:
		stomp_area.set_deferred("monitoring", false)
		stomp_area.set_deferred("monitorable", false)
	if vulnerable_area:
		vulnerable_area.set_deferred("monitoring", false)
		vulnerable_area.set_deferred("monitorable", false)
	if collection_area:
		collection_area.set_deferred("monitoring", false)
		collection_area.set_deferred("monitorable", false)
	set_state(State.DEFEATED)
	SoundManager.play_sfx("pl24_bird_flyaway")
	
	# Lose a life
	ScoreManager.lose_life(player_index)
	var remaining_lives = ScoreManager.get_lives(player_index)
	GameLog.debug("[DEBUG] Player%d has %d lives remaining" % [player_index, remaining_lives])
	if NetworkManager and NetworkManager.is_host() and player_index == 2:
		NetworkManager.send_p2_die(defeated_fly_direction, global_position)

# NEW: Function to handle permanent death
func set_permanently_dead():
	GameLog.debug("[DEBUG] Player%d set to permanently dead" % player_index)
	is_alive = false
	SoundManager.play_sfx("pl25_final_death")
	set_state(State.DEFEATED)
	
	# Hide the player completely
	visible = false
	set_collision_layer_value(1, false)  # Remove from player collision layer
	set_collision_mask_value(2, false)   # Stop colliding with environment
	
	# Disable all areas (deferred: setting monitorable during a physics signal callback is blocked)
	if stomp_area:
		stomp_area.monitoring = false
		stomp_area.set_deferred("monitorable", false)
	if vulnerable_area:
		vulnerable_area.monitoring = false
		vulnerable_area.set_deferred("monitorable", false)
	if collection_area:
		collection_area.monitoring = false
		collection_area.set_deferred("monitorable", false)
	
	# Stop all input processing
	set_physics_process(false)
	set_process_input(false)
	if NetworkManager and NetworkManager.is_host() and player_index == 2:
		NetworkManager.send_p2_permanently_dead()
	
	GameLog.debug("[DEBUG] Player%d permanently disabled" % player_index)

func respawn():
	# Check if player has lives before respawning
	var remaining_lives = ScoreManager.get_lives(player_index)
	if remaining_lives <= 0:
		GameLog.debug("[DEBUG] Player%d cannot respawn - no lives left" % player_index)
		set_permanently_dead()
		return
	
	GameLog.debug("[DEBUG] Player%d respawn called (lives: %d)" % [player_index, remaining_lives])
	is_alive = true
	is_invincible = true
	is_respawning = true
	set_state(State.IDLE)
	
	# Make player visible again
	visible = true
	
	# Re-enable physics and input
	set_physics_process(true)
	set_process_input(true)
	
	# Find a safe spawn point
	var spawn_point = find_safe_spawn_point()
	if spawn_point:
		global_position = spawn_point.global_position
		GameLog.debug("[DEBUG] Player%d respawned at safe spawn point: %s" % [player_index, spawn_point.name])
	else:
		# Fallback to center-bottom if no safe spawn points
		global_position = Vector2(get_viewport_rect().size.x / 2, get_viewport_rect().size.y - 100)
		GameLog.debug("[DEBUG] Player%d respawned at fallback position (no safe spawn points)" % player_index)
   
	velocity = Vector2.ZERO
	
	# Restore collision
	collision_layer = original_collision_layer if original_collision_layer != 0 else 1
	collision_mask = original_collision_mask # Restore the full mask zeroed during the death flight
	
	# Re-enable all areas
	if combat_area:
		combat_area.monitoring = true
		combat_area.monitorable = true
	if stomp_area:
		stomp_area.monitoring = true
		stomp_area.monitorable = true
	if vulnerable_area:
		vulnerable_area.monitoring = true
		vulnerable_area.monitorable = true
	if collection_area:
		collection_area.monitoring = true
		collection_area.monitorable = true
	
	# Handle respawn (materialize) animation + invincibility
	_begin_spawn_animation()
	if NetworkManager and NetworkManager.is_host() and player_index == 2:
		NetworkManager.send_p2_respawn(global_position)

func _begin_spawn_animation():
	# Materialize animation: the player is invincible (and frozen) while it plays.
	is_respawning = true
	is_invincible = true
	SoundManager.play_sfx("pl01_player_spawn")
	var spawn_anim_name = "P%d_spawn" % player_index
	if animated_sprite.sprite_frames.has_animation(spawn_anim_name):
		animated_sprite.play(spawn_anim_name)
		GameLog.debug("[DEBUG] Playing spawn animation: %s" % spawn_anim_name)
		if not animated_sprite.is_connected("animation_finished", Callable(self, "_on_respawn_animation_finished")):
			animated_sprite.connect("animation_finished", Callable(self, "_on_respawn_animation_finished"))
	else:
		# No spawn animation available; finish immediately (brief grace still applies)
		GameLog.debug("[DEBUG] No spawn animation found ('%s'), finishing respawn immediately" % spawn_anim_name)
		_finish_respawn()

func _on_respawn_animation_finished():
	GameLog.debug("[DEBUG] Animation '%s' finished for Player%d" % [animated_sprite.animation, player_index])
	if animated_sprite.animation == ("P%d_spawn" % player_index) and is_respawning:
		_finish_respawn()

func _finish_respawn():
	GameLog.debug("[DEBUG] Player%d respawn finished" % player_index)
	is_respawning = false
	set_state(State.IDLE)
	# set_state() early-returns when already IDLE (the spawn animation doesn't
	# change the state), so force the idle animation to replace the last spawn frame
	animated_sprite.play("P%d_Idle" % player_index)
	
	# Disconnect the animation signal to prevent future conflicts
	if animated_sprite.is_connected("animation_finished", Callable(self, "_on_respawn_animation_finished")):
		animated_sprite.disconnect("animation_finished", Callable(self, "_on_respawn_animation_finished"))
	
	# Short invincibility grace so the player can react after materializing
	invincibility_grace_timer.start()

func find_safe_spawn_point():
	# Spawn points are Marker2Ds in the level with spawn_point.gd attached
	# (they join the "SpawnPoints" group in _ready).
	var spawn_points = get_tree().get_nodes_in_group("SpawnPoints")
	if spawn_points.size() == 0:
		# Fallback: look for nodes with "spawn" in the name
		var all_markers = get_tree().get_nodes_in_group("spawn_markers")
		for marker in all_markers:
			if "player" in marker.name.to_lower() or "spawn" in marker.name.to_lower():
				spawn_points.append(marker)

	if spawn_points.size() == 0:
		GameLog.debug("[DEBUG] No spawn points found for Player%d" % player_index)
		return null

	# Filter out spawn points on deleted/hidden platforms FIRST so the player
	# can never respawn on a vanished platform.
	var enabled_points = []
	for point in spawn_points:
		if not (point is Marker2D):
			continue
		if point.process_mode == Node.PROCESS_MODE_DISABLED or not point.is_visible_in_tree():
			continue
		enabled_points.append(point)

	if enabled_points.size() == 0:
		GameLog.debug("[DEBUG] No active spawn points found for Player%d" % player_index)
		return null

	# Prefer enabled spawn points not currently blocked by a nearby player/enemy
	var candidates = []
	for point in enabled_points:
		if point.has_method("can_spawn") and not point.can_spawn():
			continue
		candidates.append(point)
	if candidates.size() == 0:
		candidates = enabled_points # All enabled points busy: fall back only to enabled ones

	# Pick the candidate FARTHEST from the nearest enemy (safest spawn)
	var enemies = get_tree().get_nodes_in_group("enemies")
	var best_point = candidates[0]
	var best_distance = -1.0
	for point in candidates:
		var nearest_enemy_dist = 1e9
		for enemy in enemies:
			if not is_instance_valid(enemy):
				continue
			var d = point.global_position.distance_to(enemy.global_position)
			if d < nearest_enemy_dist:
				nearest_enemy_dist = d
		if nearest_enemy_dist > best_distance:
			best_distance = nearest_enemy_dist
			best_point = point

	GameLog.debug("[DEBUG] Player%d spawns at %s (nearest enemy %.0f px)" % [player_index, best_point.name, best_distance])
	return best_point


# --- Online Multiplayer Sync Helpers ---

func _disable_authority_areas_for_client() -> void:
	for area in [combat_area, stomp_area, vulnerable_area, collection_area]:
		if area:
			area.set_deferred("monitoring", false)
			area.set_deferred("monitorable", false)


func apply_remote_state(
	pos: Vector2,
	vel: Vector2,
	anim_name: String,
	flip_h: bool,
	state_int: int,
	alive: bool,
	invincible: bool,
	respawning: bool,
	vis: bool
) -> void:
	if global_position.distance_to(pos) > 200.0:
		global_position = pos
	else:
		global_position = global_position.lerp(pos, 0.55)
	velocity = vel
	current_state = state_int as State
	is_alive = alive
	is_invincible = invincible
	is_respawning = respawning
	visible = vis
	if animated_sprite:
		animated_sprite.flip_h = flip_h
		if anim_name != "" and animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation(anim_name):
			if animated_sprite.animation != anim_name or not animated_sprite.is_playing():
				animated_sprite.play(anim_name)


func apply_remote_client_movement(
	pos: Vector2,
	vel: Vector2,
	anim_name: String,
	flip_h: bool,
	state_int: int
) -> void:
	if not is_alive or is_respawning:
		return
	if global_position.distance_to(pos) > 200.0:
		global_position = pos
	else:
		global_position = global_position.lerp(pos, 0.7)
	velocity = vel
	current_state = state_int as State
	if animated_sprite:
		animated_sprite.flip_h = flip_h
		if anim_name != "" and animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation(anim_name):
			if animated_sprite.animation != anim_name or not animated_sprite.is_playing():
				animated_sprite.play(anim_name)


func apply_authoritative_die(fly_dir: int, death_pos: Vector2) -> void:
	if not is_alive:
		return
	global_position = death_pos
	is_alive = false
	is_respawning = false
	defeated_fly_time = 0.0
	defeated_time = 0.0
	defeated_fly_direction = fly_dir
	velocity = Vector2(defeated_fly_direction * defeated_fly_speed, 0.0)
	if animated_sprite:
		animated_sprite.flip_h = defeated_fly_direction < 0
	collision_layer = 0
	collision_mask = 0
	_disable_authority_areas_for_client()
	set_state(State.DEFEATED)
	SoundManager.play_sfx("pl24_bird_flyaway")


func apply_authoritative_respawn(spawn_pos: Vector2) -> void:
	is_alive = true
	is_invincible = true
	is_respawning = true
	set_state(State.IDLE)
	visible = true
	set_physics_process(true)
	set_process_input(true)
	global_position = spawn_pos
	velocity = Vector2.ZERO
	collision_layer = original_collision_layer if original_collision_layer != 0 else 1
	collision_mask = original_collision_mask
	_disable_authority_areas_for_client()
	_begin_spawn_animation()
