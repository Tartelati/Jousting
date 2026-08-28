extends GutTest
# ============================================================
# Unit tests for the bonus egg wave (every 5th wave).
# Verifies the wave spawns entities in EGG state (not flying
# enemies) — regression test for the "eggs appear as enemies"
# bug where defeat() bailed on the spawn-invincibility guard.
# ============================================================

func _build_egg_wave_harness():
	# Minimal parent that mirrors the level structure WaveManager expects:
	# EggSpawnPoints child with Marker2D children.
	var parent = Node2D.new()
	parent.name = "TestLevel"
	var egg_spawns = Node2D.new()
	egg_spawns.name = "EggSpawnPoints"
	for i in range(4):
		var marker = Marker2D.new()
		marker.name = "Marker2D%d" % i
		marker.position = Vector2(100 + i * 60, 80)
		egg_spawns.add_child(marker)
	parent.add_child(egg_spawns)

	var wave_manager = Node.new()
	wave_manager.name = "WaveManager"
	wave_manager.set_script(load("res://scripts/managers/wave_manager.gd"))
	parent.add_child(wave_manager)
	return parent


func test_egg_wave_spawns_eggs_not_enemies():
	var parent = _build_egg_wave_harness()
	add_child_autofree(parent)
	var wm = parent.get_node("WaveManager")

	wm.start_wave(5)

	assert_true(wm.is_egg_wave, "wave 5 must be flagged as an egg wave")
	await wait_seconds(0.5)  # let call_deferred("defeat", ...) run

	var enemies = get_tree().get_nodes_in_group("enemies")
	assert_gt(enemies.size(), 0, "egg wave should have spawned entities")

	var non_eggs = []
	for enemy in enemies:
		if enemy.current_state != enemy.State.EGG:
			non_eggs.append(enemy.name)
		enemy.queue_free()  # clean up so other tests / orphan counts stay sane

	assert_eq(non_eggs.size(), 0, "all spawned entities must be EGG state, got: %s" % str(non_eggs))


func test_defeat_converts_enemy_to_egg_during_spawn():
	# Direct guard check: clearing is_spawning must let defeat() convert the
	# freshly-spawned enemy into an egg (this was the original bug).
	var enemy_scene = load("res://scenes/entities/enemy_base.tscn")
	var enemy = enemy_scene.instantiate()
	add_child_autofree(enemy)
	await wait_seconds(0.1)

	enemy.is_spawning = false
	enemy.defeat(1, false, Vector2.ZERO)

	assert_eq(enemy.current_state, enemy.State.EGG, "defeat() should set EGG state")
	assert_true(enemy.egg_sprite.visible, "egg sprite should be visible")
	assert_false(enemy.enemy_animation.visible, "enemy animation should be hidden")
	enemy.queue_free()
