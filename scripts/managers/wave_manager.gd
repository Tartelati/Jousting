extends Node

signal wave_started(wave_number)
signal wave_completed(wave_number)
signal survival_bonus_awarded(bonus_points: int)

const SURVIVAL_BONUS_POINTS := 3000
const WAVE1_INTRO_DELAY := 2.6
const NORMAL_INTRO_DELAY := 1.4
const PTERODACTYL_STALL_TIME := 45.0
const EGG_WAVE_COUNT := 12

# Official Atari/Williams Joust wave compositions: {basic, hunter, shadow_lord}
# Keeps enemy counts tight (3..6 early, max 8 late) and scales via enemy tier.
const WAVE_ROSTERS := {
	1: {"basic": 3, "hunter": 0, "shadow_lord": 0},
	2: {"basic": 4, "hunter": 0, "shadow_lord": 0},
	3: {"basic": 6, "hunter": 0, "shadow_lord": 0},
	4: {"basic": 3, "hunter": 3, "shadow_lord": 0},
	6: {"basic": 3, "hunter": 3, "shadow_lord": 0},
	7: {"basic": 2, "hunter": 4, "shadow_lord": 0},
	8: {"basic": 0, "hunter": 6, "shadow_lord": 0},
}

# Wave configuration
var current_wave = 0
var enemies_per_wave_base = 3
var enemies_per_wave_increment = 2
var enemies_remaining = 0
var _wave_spawn_queue: Array[int] = [] # 0 = basic, 1 = hunter, 2 = shadow_lord
var wave_in_progress = false
var is_survival_wave = false
var is_pterodactyl_wave = false
var pterodactyls_pending: int = 0
var intro_delay_remaining: float = 0.0
var wave_elapsed_time: float = 0.0
var _stall_pterodactyl_spawned: bool = false
var _player_died_during_wave: bool = false
var _last_seen_lives := {}

# Enemy scenes
var enemy_basic_scene = preload("res://scenes/entities/enemy_base.tscn")
var enemy_hunter_scene = preload("res://scenes/entities/enemy_hunter.tscn")
var shadowlord_scene = preload("res://scenes/entities/shadowlord.tscn")
var pterodactyl_scene = preload("res://scenes/entities/pterodactyl.tscn")

# Spawn parameters
var spawn_timer = 0
var is_egg_wave = false # Flag for bonus waves
var spawn_interval = 1.5
var spawn_points = []

func _ready():
	add_to_group("wave_manager")
# Find all spawn points in the level
	spawn_points.clear()
	var parent = get_parent()
	if parent:
		_find_spawn_points_recursive(parent)
	if ScoreManager and not ScoreManager.is_connected("lives_changed", _on_player_lives_changed):
		ScoreManager.connect("lives_changed", _on_player_lives_changed)

func _on_player_lives_changed(player_index: int, new_lives: int) -> void:
	var prev_lives: int = _last_seen_lives.get(player_index, ScoreManager.DEFAULT_LIVES)
	_last_seen_lives[player_index] = new_lives
	if wave_in_progress and new_lives < prev_lives:
		_player_died_during_wave = true
		
func _find_spawn_points_recursive(node):
	for child in node.get_children():
		if child.is_in_group("SpawnPoints"):
			spawn_points.append(child)
		_find_spawn_points_recursive(child)

func _process(delta):
	if NetworkManager and NetworkManager.is_client():
		return
	if wave_in_progress and not is_egg_wave:
		if intro_delay_remaining > 0.0:
			intro_delay_remaining = maxf(0.0, intro_delay_remaining - delta)
			return

		wave_elapsed_time += delta

		if pterodactyls_pending > 0:
			spawn_pterodactyl()
			pterodactyls_pending -= 1

		if not _stall_pterodactyl_spawned and wave_elapsed_time >= PTERODACTYL_STALL_TIME:
			_stall_pterodactyl_spawned = true
			spawn_pterodactyl()

		if enemies_remaining > 0:
			# Handle enemy spawning
			spawn_timer += delta
			if spawn_timer >= spawn_interval:
				spawn_enemy()
				spawn_timer = 0
	
	# Check if wave is complete
	if wave_in_progress:
		var enemies_in_scene = get_tree().get_nodes_in_group("enemies").size()
		if is_egg_wave:
			# FIX 2: Egg wave ends when no enemies are left in the scene (they get removed when collected)
			GameLog.debug("[DEBUG] Egg wave check - enemies in scene: %d" % enemies_in_scene)
			if enemies_in_scene == 0:
				GameLog.info("Egg wave complete - all eggs collected or hatched!")
				wave_finished()
		else:
			# Normal wave ends when enemies_remaining is 0 AND no enemies/pterodactyls remain
			if enemies_remaining == 0 and pterodactyls_pending == 0 and enemies_in_scene == 0:
				GameLog.info("Normal wave complete condition met.")
				wave_finished()


func start_wave(wave_number = -1):
	is_egg_wave = false # Reset flag
	is_survival_wave = false
	is_pterodactyl_wave = false
	pterodactyls_pending = 0
	wave_elapsed_time = 0.0
	_stall_pterodactyl_spawned = false
	_player_died_during_wave = false
	ScoreManager.reset_egg_streaks()
	if wave_number > 0:
		current_wave = wave_number
	else:
		current_wave += 1
	
	GameLog.debug("Starting Wave %d" % current_wave) # DEBUG
	
	# --- Platform Management FIRST ---
	_update_platform_states(current_wave)
	_update_bridge_state(current_wave)
	# -------------------------
	
	# --- Check for Egg Wave ---
	if current_wave > 0 and current_wave % 5 == 0:
		is_egg_wave = true
		intro_delay_remaining = 0.0
		_start_egg_wave()
		emit_signal("wave_started", current_wave)
		SoundManager.play_sfx("fb07_egg_wave_start")
		if NetworkManager and NetworkManager.is_host():
			NetworkManager.broadcast_wave_started(current_wave, true, false, false)
		return
	# --------------------------
	
	# --- Normal / Survival / Pterodactyl Enemy Wave Setup ---
	is_survival_wave = (current_wave == 2 or (current_wave > 2 and current_wave % 5 == 2))
	is_pterodactyl_wave = (current_wave >= 8 and (current_wave - 8) % 5 == 0)
	if is_pterodactyl_wave:
		pterodactyls_pending = 1 if current_wave < 13 else 2
	_wave_spawn_queue = _build_wave_spawn_queue(current_wave)
	enemies_remaining = _wave_spawn_queue.size()
	spawn_interval = max(0.75, 1.5 - (current_wave - 1) * 0.08)
	spawn_timer = 0.0
	intro_delay_remaining = WAVE1_INTRO_DELAY if current_wave == 1 else NORMAL_INTRO_DELAY

	if not wave_in_progress:
		wave_in_progress = true
		emit_signal("wave_started", current_wave)
		SoundManager.play_sfx("fb05_wave_start")
		if NetworkManager and NetworkManager.is_host():
			NetworkManager.broadcast_wave_started(current_wave, false, is_survival_wave, is_pterodactyl_wave)

	# Spawning is driven incrementally by _process() -> spawn_enemy(), which
	# respects spawn_interval, platform-disabled markers, and can_spawn().
	

func _update_platform_states(wave_num):
	# --- DEBUG: Check Parent ---
	var parent_node = get_parent()
	if not parent_node:
		printerr("WaveManager: Cannot update platforms, parent is null!")
		return
	GameLog.debug("[DEBUG Platform Update] WaveManager parent: %s" % parent_node.name)
	# ---------------------------

	var platforms_node = parent_node.get_node_or_null("Platforms")
	if not platforms_node:
		printerr("WaveManager: 'Platforms' node not found under parent %s!" % parent_node.name)
		return

	var reset_all = (wave_num > 0 and wave_num % 5 == 0)

	for p in platforms_node.get_children():
		# Ensure 'p' itself is a valid node before proceeding
		if not is_instance_valid(p):
			continue
			
		# Assuming platform structure is StaticBody2D -> Sprite2D, CollisionPolygon2D/CollisionShape2D
		if not p is StaticBody2D:
			continue
		# BurnableBridge animates its own disappear (burn at wave 3, hidden on
		# non-bonus waves) — never toggle it through the generic platform loop.
		if p.name == "BurnableBridge":
			continue

		# Find Sprite and Collision nodes more robustly
		var sprite_node = null
		var collision_shape_node = null # Can be Polygon or Shape

		for child in p.get_children():
			if child is Sprite2D and not sprite_node: # Find first Sprite2D
				sprite_node = child
			elif child is CollisionPolygon2D and not collision_shape_node: # Find first CollisionPolygon2D
				collision_shape_node = child
			elif child is CollisionShape2D and not collision_shape_node: # Fallback to CollisionShape2D
				collision_shape_node = child
			# Break early if both found
			if sprite_node and collision_shape_node:
				break
		
		# Check if BOTH nodes were found
		if not is_instance_valid(sprite_node):
			continue
		if not is_instance_valid(collision_shape_node):
			continue

		# --- Determine Target State ---
		var target_enabled = true # Default state for platforms 1, 3, 5 etc.
		if reset_all:
			target_enabled = true # Enable all on reset waves
		else:
			# Apply specific disabling logic for non-reset waves
			if p.name == "platform1" and wave_num >= 3:
				target_enabled = false
			elif p.name == "platform2" and wave_num >= 4:
				target_enabled = false
		# -----------------------------
				
		# --- Apply State ---
		# Apply visibility to the StaticBody itself (or sprite if preferred )
		if p.visible != target_enabled:
			p.visible = target_enabled
			SoundManager.play_sfx("env11_platform_reappear" if target_enabled else "env10_platform_vanish")
			
		# Apply collision state (disabled = true means NO collision)
		if collision_shape_node.disabled == target_enabled:
			collision_shape_node.disabled = not target_enabled

		# NEW: Disable spawn points when platform is disabled
		_update_platform_spawn_points(p, target_enabled)

# NEW: Helper function to manage spawn points on platforms
func _update_platform_spawn_points(platform_node: StaticBody2D, enabled: bool):
	# Find spawn points by their specific names based on platform
	var spawn_point_name = ""
	match platform_node.name:
		"platform1":
			spawn_point_name = "SpawnPoint4"
		"platform3": 
			spawn_point_name = "SpawnPoint1"
		"platform4":
			spawn_point_name = "SpawnPoint3"
		"GroundBase":
			spawn_point_name = "SpawnPoint2"
		_:
			return # No spawn points on this platform
	
	var spawn_point = platform_node.get_node_or_null(spawn_point_name)
	if spawn_point and spawn_point is Marker2D:
		# Disable/hide the spawn point with its platform so neither enemies nor
		# players can spawn on a vanished platform.
		spawn_point.visible = enabled
		if enabled:
			spawn_point.process_mode = Node.PROCESS_MODE_INHERIT
			GameLog.debug("[DEBUG] Enabled spawn point: %s on platform: %s" % [spawn_point_name, platform_node.name])
		else:
			spawn_point.process_mode = Node.PROCESS_MODE_DISABLED
			GameLog.debug("[DEBUG] Disabled spawn point: %s on platform: %s" % [spawn_point_name, platform_node.name])

func _update_bridge_state(wave_num: int) -> void:
	# BurnableBridge is present before wave 3 and only on bonus waves (every
	# 5th). It burns (with animation) the first time it has to vanish — wave 3.
	# Later removals after a bonus restore, and bonus-wave restores, are instant.
	var parent_node = get_parent()
	if not parent_node:
		return
	var bridge = parent_node.get_node_or_null("Platforms/BurnableBridge")
	if bridge == null or not bridge.has_method("is_present"):
		return
	var present := wave_num < 3 or wave_num % 5 == 0
	if present:
		if not bridge.is_present() and bridge.has_method("restore"):
			bridge.restore()
	elif bridge.is_present():
		if wave_num == 3 and bridge.has_method("start_burn"):
			bridge.start_burn()
		elif bridge.has_method("hide_instant"):
			bridge.hide_instant()

func get_wave_roster(wave_num: int) -> Dictionary:
	if WAVE_ROSTERS.has(wave_num):
		return WAVE_ROSTERS[wave_num].duplicate()
	if wave_num > 0 and wave_num % 5 == 0:
		return {"basic": 0, "hunter": 0, "shadow_lord": 0}
	# Wave 9+: stay tactical (6..8 riders max) while scaling up Shadow Lords.
	var total := mini(8, 6 + int((wave_num - 8) / 3))
	var shadow_lords := mini(total - 2, maxi(1, int((wave_num - 7) / 2)))
	var hunters := total - shadow_lords
	return {"basic": 0, "hunter": hunters, "shadow_lord": shadow_lords}

func _build_wave_spawn_queue(wave_num: int) -> Array[int]:
	var roster := get_wave_roster(wave_num)
	var queue: Array[int] = []
	for _i in range(int(roster.get("basic", 0))):
		queue.append(0)
	for _i in range(int(roster.get("hunter", 0))):
		queue.append(1)
	for _i in range(int(roster.get("shadow_lord", 0))):
		queue.append(2)
	queue.shuffle()
	return queue

func spawn_enemy():
	if enemies_remaining <= 0 or spawn_points.size() == 0:
		return

	# Pull next planned enemy type from the official wave roster (or fallback if
	# spawn_enemy() is invoked directly without start_wave()).
	var enemy_type: int
	if not _wave_spawn_queue.is_empty():
		enemy_type = _wave_spawn_queue[0]
	else:
		enemy_type = 0 if current_wave < 4 else (randi() % 2 if current_wave < 9 else 1 + (randi() % 2))
	
	var enemy
	match enemy_type:
		0: enemy = enemy_basic_scene.instantiate()
		1: enemy = enemy_hunter_scene.instantiate()
		2: enemy = shadowlord_scene.instantiate()
		_:
			printerr("Invalid enemy type in spawn_enemy")
			return # Don't spawn if type is invalid

	# --- Choose a SAFE spawn position ---
	# 1. Filter spawn points to find those not blocked by the player
	var available_spawn_points = []
	for point in spawn_points:
		# Check if it's a Marker2D with the spawn_point script attached
		if point is Marker2D and point.has_method("can_spawn"):
			# NEW: Also check if the spawn point is enabled (not disabled by platform management)
			if point.process_mode != Node.PROCESS_MODE_DISABLED and point.can_spawn():
				available_spawn_points.append(point)


	# 2. Check if any spawn points are available
	if available_spawn_points.size() == 0:
		GameLog.debug("[DEBUG] No available spawn points (all disabled or blocked)")
		return # Skip spawning this cycle

	# 3. Choose a random spawn point from the *available* ones
	var spawn_index = randi() % available_spawn_points.size()
	var spawn_point = available_spawn_points[spawn_index]
	
	# Set enemy position (assuming chosen point is Marker2D now)
	enemy.global_position = spawn_point.global_position
	
	# Add enemy to the scene (WaveManager's parent is the level)
	get_parent().add_child(enemy)
	if NetworkManager and NetworkManager.is_host():
		NetworkManager.register_host_entity(enemy, enemy_type)
	if spawn_point.has_method("reserve_for_enemy"):
		spawn_point.reserve_for_enemy(enemy)
	if not _wave_spawn_queue.is_empty():
		_wave_spawn_queue.pop_front()
	enemies_remaining -= 1

func spawn_pterodactyl() -> Node:
	var parent_node := get_parent()
	if parent_node == null:
		return null
	var ptero := pterodactyl_scene.instantiate()
	var viewport_w := 800.0
	if get_viewport():
		viewport_w = get_viewport().get_visible_rect().size.x
	var from_left := randf() < 0.5
	ptero.direction = 1 if from_left else -1
	ptero.global_position = Vector2(-40.0 if from_left else viewport_w + 40.0, randf_range(150.0, 310.0))
	parent_node.add_child(ptero)
	if NetworkManager and NetworkManager.is_host():
		NetworkManager.register_host_entity(ptero, NetworkManager.EntityKind.PTERODACTYL)
	return ptero

func _start_egg_wave():
	GameLog.debug("Starting Egg Wave: %d" % current_wave)
	wave_in_progress = true
	enemies_remaining = 0 # No enemies to spawn directly
	SoundManager.play_sfx("eg01_egg_spawn")

	var egg_spawns_node = get_parent().get_node_or_null("EggSpawnPoints")
	if not egg_spawns_node:
		printerr("WaveManager: EggSpawnPoints node not found in parent! Cannot spawn eggs.")
		return
		
	var egg_spawn_markers = egg_spawns_node.get_children()
	if egg_spawn_markers.size() == 0:
		printerr("WaveManager: No Marker2D children found under EggSpawnPoints!")
		return

	var num_eggs_to_spawn = EGG_WAVE_COUNT
	GameLog.debug("[DEBUG] Number of eggs to spawn: %d" % num_eggs_to_spawn)

	for i in range(num_eggs_to_spawn):
		var random_marker = egg_spawn_markers.pick_random()
		if not random_marker is Marker2D:
			continue # Skip if not a marker

		# Instantiate the enemy_base scene
		var enemy_body = enemy_basic_scene.instantiate()
		if enemy_body:
			enemy_body.global_position = random_marker.global_position
			get_parent().add_child(enemy_body)
			if NetworkManager and NetworkManager.is_host():
				NetworkManager.register_host_entity(enemy_body, NetworkManager.EntityKind.BOUNDER)
			
			# Turn the freshly-spawned enemy into an egg immediately.
			# defeat() bails while is_spawning (spawn-invincibility guard), so clear it first.
			enemy_body.is_spawning = false
			enemy_body.call_deferred("defeat", 1, false, Vector2.ZERO)
			
			GameLog.debug("[DEBUG] Set enemy state to EGG for: %s" % enemy_body.name)
		else:
			printerr("[ERROR] Could not create enemy body")

	GameLog.debug("[DEBUG WaveManager _start_egg_wave] Spawned %d eggs for wave %d" % [num_eggs_to_spawn, current_wave])

func wave_finished():
	wave_in_progress = false
	if is_survival_wave and not _player_died_during_wave:
		if GameManager and GameManager.player_nodes.size() > 0:
			for player in GameManager.player_nodes:
				if player and is_instance_valid(player) and player.is_alive:
					ScoreManager.add_score(player.player_index, SURVIVAL_BONUS_POINTS)
		else:
			ScoreManager.add_score(1, SURVIVAL_BONUS_POINTS)
		emit_signal("survival_bonus_awarded", SURVIVAL_BONUS_POINTS)
		if NetworkManager and NetworkManager.is_host():
			NetworkManager.broadcast_survival_bonus(SURVIVAL_BONUS_POINTS)
	emit_signal("wave_completed", current_wave)
	SoundManager.play_sfx("fb06_wave_complete")
	if NetworkManager and NetworkManager.is_host():
		NetworkManager.broadcast_sfx("fb06_wave_complete")

	# Start next wave after a delay (with countdown ticks)
	for i in 3:
		await get_tree().create_timer(1.0).timeout
		SoundManager.play_sfx("fb08_next_wave_tick")
		if NetworkManager and NetworkManager.is_host():
			NetworkManager.broadcast_sfx("fb08_next_wave_tick")
	start_wave()


func apply_remote_wave_start(wave_number: int, is_egg: bool, is_survival: bool, is_ptero: bool) -> void:
	current_wave = wave_number
	is_egg_wave = is_egg
	is_survival_wave = is_survival
	is_pterodactyl_wave = is_ptero
	wave_in_progress = true
	_update_platform_states(current_wave)
	_update_bridge_state(current_wave)
	emit_signal("wave_started", current_wave)
	SoundManager.play_sfx("fb07_egg_wave_start" if is_egg else "fb05_wave_start")
