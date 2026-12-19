extends GutTest
# ============================================================
# Unit tests for WaveManager and SpawnManager.
# Lock in wave progression, platform state management,
# single-path enemy spawning (issue #9/#10), and spawn refresh.
# ============================================================

const WaveManager = preload("res://scripts/managers/wave_manager.gd")

var level: Node
var wave_mgr: Node


class MockSpawnPoint:
	extends Marker2D
	var available := true

	func can_spawn() -> bool:
		return available


# Stub of the BurnableBridge script: records which transition the WaveManager
# asked for, so tests can assert the *decisions* without running the burn.
class FakeBridge:
	extends StaticBody2D

	var calls: Array[String] = []
	var present := true

	func is_present() -> bool:
		return present

	func start_burn() -> void:
		calls.append("start_burn")
		present = false

	func hide_instant() -> void:
		calls.append("hide_instant")
		present = false

	func restore() -> void:
		calls.append("restore")
		present = true


func before_each():
	SpawnManager.clear_queue()
	SpawnManager.spawn_points.clear()

	level = Node.new()
	level.name = "Level"
	level.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child_autofree(level)
	_build_platforms(level)

	wave_mgr = WaveManager.new()
	level.add_child(wave_mgr)


func after_each():
	SpawnManager.clear_queue()
	SpawnManager.spawn_points.clear()


func _build_platforms(parent: Node) -> void:
	var platforms := Node2D.new()
	platforms.name = "Platforms"
	parent.add_child(platforms)
	platforms.add_child(_make_platform("platform1", "SpawnPoint4"))
	platforms.add_child(_make_platform("platform2", ""))
	platforms.add_child(_make_platform("platform3", "SpawnPoint1"))
	platforms.add_child(_make_platform("platform4", "SpawnPoint3"))



func _add_fake_bridge() -> FakeBridge:
	var bridge := FakeBridge.new()
	bridge.name = "BurnableBridge"
	level.get_node("Platforms").add_child(bridge)
	return bridge
func _make_platform(pname: String, spawn_name: String) -> StaticBody2D:
	var p := StaticBody2D.new()
	p.name = pname
	var sprite := Sprite2D.new()
	sprite.name = "Sprite"
	p.add_child(sprite)
	var col := CollisionShape2D.new()
	col.name = "Collision"
	p.add_child(col)
	if spawn_name != "":
		var marker := Marker2D.new()
		marker.name = spawn_name
		p.add_child(marker)
	return p


# ---------------- Wave progression ----------------

func test_start_wave_sets_wave_number_and_base_enemy_count():
	wave_mgr.start_wave(1)

	assert_eq(wave_mgr.current_wave, 1)
	assert_eq(wave_mgr.enemies_remaining, 3, "wave 1 = base of 3 enemies")


func test_start_wave_enemy_count_matches_official_atari_table():
	wave_mgr.start_wave(1)
	assert_eq(wave_mgr.enemies_remaining, 3, "wave 1 = 3 Bounders")
	wave_mgr.start_wave(2)
	assert_eq(wave_mgr.enemies_remaining, 4, "wave 2 = 4 Bounders")
	wave_mgr.start_wave(3)
	assert_eq(wave_mgr.enemies_remaining, 6, "wave 3 = 6 Bounders")
	wave_mgr.start_wave(4)
	assert_eq(wave_mgr.enemies_remaining, 6, "wave 4 = 3 Bounders + 3 Hunters")
	wave_mgr.start_wave(8)
	assert_eq(wave_mgr.enemies_remaining, 6, "wave 8 = 6 Hunters (+ 1 Pterodactyl)")
	wave_mgr.start_wave(14)
	assert_lte(wave_mgr.enemies_remaining, 8, "late waves stay capped at 8 riders max")


func test_start_wave_increments_when_no_number_given():
	wave_mgr.current_wave = 2
	wave_mgr.start_wave()

	assert_eq(wave_mgr.current_wave, 3)


func test_start_wave_sets_progress_and_emits_wave_started():
	var emitted: Array = []
	wave_mgr.wave_started.connect(func(n): emitted.append(n))

	wave_mgr.start_wave(2)

	assert_true(wave_mgr.wave_in_progress)
	assert_eq(emitted, [2])


func test_wave_5_is_an_egg_wave():
	wave_mgr.start_wave(5)

	assert_true(wave_mgr.is_egg_wave, "wave % 5 == 0 triggers the egg wave")
	assert_eq(wave_mgr.enemies_remaining, 0, "egg waves spawn no direct enemies")


# ---------------- Platform state management ----------------

func test_platform1_disabled_from_wave3():
	wave_mgr.start_wave(3)

	var p1 := level.get_node("Platforms/platform1") as StaticBody2D
	assert_false(p1.visible, "platform1 hidden at wave 3")
	assert_true((p1.get_node("Collision") as CollisionShape2D).disabled, "platform1 collision off at wave 3")


func test_platform2_disabled_from_wave4():
	wave_mgr.start_wave(4)

	var p2 := level.get_node("Platforms/platform2") as StaticBody2D
	assert_true((p2.get_node("Collision") as CollisionShape2D).disabled, "platform2 collision off at wave 4")


func test_reset_wave_reenables_platforms():
	wave_mgr.start_wave(3)  # disables platform1
	wave_mgr.start_wave(5)  # wave % 5 == 0 resets all platforms

	var p1 := level.get_node("Platforms/platform1") as StaticBody2D
	assert_true(p1.visible, "reset wave restores platform1 visibility")
	assert_false((p1.get_node("Collision") as CollisionShape2D).disabled, "reset wave restores platform1 collision")



# ---------------- BurnableBridge wave logic ----------------

func test_bridge_present_before_wave3():
	var bridge := _add_fake_bridge()
	wave_mgr.start_wave(1)
	assert_true(bridge.present, "bridge present on wave 1")
	wave_mgr.start_wave(2)
	assert_true(bridge.present, "bridge present on wave 2")
	assert_eq(bridge.calls, [], "no transition asked before wave 3")


func test_bridge_burns_at_wave3():
	var bridge := _add_fake_bridge()
	wave_mgr.start_wave(3)
	assert_eq(bridge.calls, ["start_burn"], "wave 3 starts the burn set-piece")
	assert_false(bridge.present, "bridge gone after the wave-3 burn")


func test_bridge_stays_burnt_after_wave3_without_extra_calls():
	var bridge := _add_fake_bridge()
	wave_mgr.start_wave(3)
	wave_mgr.start_wave(4)
	assert_eq(bridge.calls, ["start_burn"], "no re-trigger while already gone")
	assert_false(bridge.present)


func test_bridge_restored_on_bonus_wave():
	var bridge := _add_fake_bridge()
	wave_mgr.start_wave(3)
	wave_mgr.start_wave(5)  # bonus wave resets platforms
	assert_eq(bridge.calls, ["start_burn", "restore"], "bonus wave restores the bridge")
	assert_true(bridge.present)


func test_bridge_hidden_instantly_after_bonus_wave():
	var bridge := _add_fake_bridge()
	wave_mgr.start_wave(3)
	wave_mgr.start_wave(5)
	bridge.calls.clear()
	wave_mgr.start_wave(6)
	assert_eq(bridge.calls, ["hide_instant"], "post-bonus removal is instant, no re-burn")
	assert_false(bridge.present)

# ---------------- Enemy spawning ----------------

func test_spawn_enemy_spawns_and_decrements():
	var point := MockSpawnPoint.new()
	level.add_child(point)
	wave_mgr.spawn_points = [point]
	wave_mgr.current_wave = 1
	wave_mgr.enemies_remaining = 3

	var children_before := level.get_child_count()
	wave_mgr.spawn_enemy()

	assert_eq(wave_mgr.enemies_remaining, 2, "spawn_enemy decrements the counter")
	assert_eq(level.get_child_count(), children_before + 1, "one enemy added to the level")
	assert_true(level.get_child(level.get_child_count() - 1).is_in_group("enemies"))

	# clean up the spawned enemy immediately
	level.get_child(level.get_child_count() - 1).free()


func test_spawn_enemy_skips_disabled_spawn_point():
	var point := MockSpawnPoint.new()
	point.available = false
	level.add_child(point)
	wave_mgr.spawn_points = [point]
	wave_mgr.current_wave = 1
	wave_mgr.enemies_remaining = 3

	var children_before := level.get_child_count()
	wave_mgr.spawn_enemy()

	assert_eq(wave_mgr.enemies_remaining, 3, "no spawn when the only point is unavailable")
	assert_eq(level.get_child_count(), children_before, "no enemy added")


func test_spawn_enemy_noop_with_no_spawn_points():
	wave_mgr.spawn_points = []
	wave_mgr.current_wave = 1
	wave_mgr.enemies_remaining = 2

	var children_before := level.get_child_count()
	wave_mgr.spawn_enemy()

	assert_eq(wave_mgr.enemies_remaining, 2)
	assert_eq(level.get_child_count(), children_before)


func test_start_wave_does_not_double_queue_in_spawn_manager():
	wave_mgr.start_wave(1)
	assert_eq(SpawnManager.spawn_queue.size(), 0, "WaveManager owns wave spawns directly without duplicating into SpawnManager")


func test_spawn_manager_refresh_discovers_spawn_points_in_tree():
	var point := MockSpawnPoint.new()
	point.add_to_group("SpawnPoints")
	level.add_child(point)

	SpawnManager.refresh_spawn_points()
	assert_true(SpawnManager.spawn_points.has(point), "refresh_spawn_points finds active SpawnPoints in scene tree")
