extends CanvasLayer

var player_index := 1

# Only show in development builds
func _ready():
	# Visible only when debug mode is enabled in Project Settings
	# (game/debug_mode) AND we're in an editor/debug context, so release
	# exports never ship the debug panel.
	if ProjectSettings.get_setting("game/debug_mode", false) and (OS.has_feature("editor") or OS.is_debug_build()):
		$DebugPanel.visible = true
	else:
		$DebugPanel.visible = false

	# Prevent debug buttons from keeping keyboard focus so pressing Space to
	# flap never re-triggers "Next Wave" or "Defeat All Enemies".
	for btn_path in ["DebugPanel/VBoxContainer/DefeatAll", "DebugPanel/VBoxContainer/NextWave"]:
		var btn := get_node_or_null(btn_path) as Control
		if btn:
			btn.focus_mode = Control.FOCUS_NONE


func set_player_index(idx):
	player_index = idx


func _clear_active_enemies() -> void:
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy):
			continue
		if enemy.has_method("kill_in_lava"):
			enemy.kill_in_lava()
		else:
			enemy.queue_free()


func _on_defeat_all_pressed():
	var enemies = get_tree().get_nodes_in_group("enemies")
	var defeated_enemies = []
	for enemy in enemies:
		if not is_instance_valid(enemy):
			continue
		if enemy.has_method("defeat"):
			enemy.defeat(player_index)
			if enemy.has_method("collect_egg"):
				defeated_enemies.append(enemy)
		elif enemy.has_method("kill_in_lava"):
			enemy.kill_in_lava()
		else:
			enemy.queue_free()

	if defeated_enemies.size() > 0:
		await get_tree().create_timer(0.1).timeout
		for enemy_ref in defeated_enemies:
			if is_instance_valid(enemy_ref):
				var can_collect = false
				if enemy_ref.has_meta("current_state"):
					if enemy_ref.get_meta("current_state") == 2:
						can_collect = true
				elif "current_state" in enemy_ref:
					if enemy_ref.current_state == enemy_ref.State.EGG:
						can_collect = true

				if can_collect and enemy_ref.has_method("collect_egg"):
					enemy_ref.collect_egg(player_index)

	GameLog.debug("DEBUG: Defeat All Enemies button processed.")


func _on_next_wave_pressed():
	var wave_manager = find_wave_manager()
	if not wave_manager or not wave_manager.has_method("start_wave"):
		printerr("DEBUG: Couldn't find wave manager or start_wave method!")
		return

	# Clear leftover enemies/eggs/pterodactyls from the skipped wave so the
	# next wave starts cleanly.
	_clear_active_enemies()

	var next_wave: int = int(wave_manager.current_wave) + 1
	wave_manager.wave_in_progress = false
	wave_manager.enemies_remaining = 0
	if "pterodactyls_pending" in wave_manager:
		wave_manager.pterodactyls_pending = 0
	wave_manager.start_wave(next_wave)
	GameLog.info("DEBUG: Jumped to wave %d" % next_wave)


func find_wave_manager():
	# 1. Direct lookup via GameManager.active_level (most reliable in gameplay)
	if GameManager and is_instance_valid(GameManager.active_level):
		var wm = GameManager.active_level.get_node_or_null("WaveManager")
		if wm:
			return wm

	# 2. Search by group
	var nodes = get_tree().get_nodes_in_group("wave_manager")
	if nodes.size() > 0:
		return nodes[0]

	# 3. Fallback to searching common paths in the active scene
	var current_scene = get_tree().current_scene
	if not current_scene:
		return null

	for path in ["CurrentScene/Level/WaveManager", "Level/WaveManager", "WaveManager"]:
		var node = current_scene.get_node_or_null(path)
		if node:
			return node

	var found = current_scene.find_child("WaveManager", true, false)
	if found:
		return found

	printerr("DEBUG: Wave Manager node not found by group or common paths.")
	return null
