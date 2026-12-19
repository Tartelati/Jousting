extends GutTest
# ============================================================
# Unit tests for:
#  - Rescue bird spawning from the furthest screen edge
#  - SpawnPoint reservation during enemy spawn animation
#  - Lava collision mask, instant kill for enemies & eggs
#  - Enemy lava avoidance flap
# ============================================================

const EnemyBaseScene = preload("res://scenes/entities/enemy_base.tscn")
const SpawnPointScript = preload("res://scripts/entities/spawn_point.gd")
const LavaScript = preload("res://scripts/entities/lava.gd")


func _spawn_parent_for(enemy: Node) -> Node:
	return get_tree().current_scene if get_tree().current_scene else enemy.get_parent()


func test_rescue_bird_spawns_from_furthest_edge_when_egg_on_left():
	var enemy := EnemyBaseScene.instantiate()
	add_child_autofree(enemy)
	enemy.global_position = Vector2(120, 300)

	var parent := _spawn_parent_for(enemy)
	var before := parent.get_child_count()
	enemy.spawn_rescue_bird()
	assert_eq(parent.get_child_count(), before + 1)

	var bird := parent.get_child(parent.get_child_count() - 1)
	var viewport_w: float = enemy.get_viewport_rect().size.x
	assert_gt(bird.global_position.x, viewport_w, "left-side egg spawns rescue bird from right edge")
	assert_eq(bird.direction, -1, "rescue bird flies left from right edge")
	bird.queue_free()


func test_rescue_bird_spawns_from_furthest_edge_when_egg_on_right():
	var enemy := EnemyBaseScene.instantiate()
	add_child_autofree(enemy)
	enemy.global_position = Vector2(680, 300)

	var parent := _spawn_parent_for(enemy)
	var before := parent.get_child_count()
	enemy.spawn_rescue_bird()
	assert_eq(parent.get_child_count(), before + 1)

	var bird := parent.get_child(parent.get_child_count() - 1)
	assert_lt(bird.global_position.x, 0.0, "right-side egg spawns rescue bird from left edge")
	assert_eq(bird.direction, 1, "rescue bird flies right from left edge")
	bird.queue_free()


func test_spawn_point_blocks_while_enemy_is_spawning_then_releases():
	var sp := Marker2D.new()
	sp.set_script(SpawnPointScript)
	var zone := Area2D.new()
	sp.add_child(zone)
	add_child_autofree(sp)

	var enemy := EnemyBaseScene.instantiate()
	add_child_autofree(enemy)
	assert_true(enemy.is_spawning)
	assert_true(sp.can_spawn(), "point starts available")

	sp.reserve_for_enemy(enemy)
	assert_false(sp.can_spawn(), "point is blocked while enemy spawn animation is playing")

	enemy.is_spawning = false
	enemy._emit_spawn_finished()
	assert_true(sp.can_spawn(), "point unlocks once spawn animation finishes")


func test_lava_detects_players_enemies_and_eggs_and_destroys_them():
	var lava := Area2D.new()
	lava.set_script(LavaScript)
	add_child_autofree(lava)

	assert_true(lava.get_collision_mask_value(1), "lava detects players (layer 1)")
	assert_true(lava.get_collision_mask_value(3), "lava detects enemies (layer 3)")
	assert_true(lava.get_collision_mask_value(4), "lava detects eggs (layer 4)")

	# Live enemy touching lava dies immediately (not converted to egg)
	var enemy := EnemyBaseScene.instantiate()
	add_child_autofree(enemy)
	enemy.is_spawning = false
	lava._on_body_entered(enemy)
	assert_eq(enemy.current_state, enemy.State.DEAD, "enemy touching lava is killed instantly")
	assert_true(enemy.is_queued_for_deletion(), "enemy touching lava is queued for deletion")

	# Egg touching lava disappears completely
	var egg := EnemyBaseScene.instantiate()
	add_child_autofree(egg)
	egg.is_spawning = false
	egg.defeat(1, false, Vector2.ZERO)
	assert_eq(egg.current_state, egg.State.EGG)
	lava._on_body_entered(egg)
	assert_eq(egg.current_state, egg.State.DEAD, "egg touching lava is destroyed")
	assert_true(egg.is_queued_for_deletion(), "egg touching lava is queued for deletion")


func test_enemy_avoids_falling_into_lava():
	var enemy := EnemyBaseScene.instantiate()
	add_child_autofree(enemy)
	enemy.is_spawning = false
	enemy.current_state = enemy.State.FLYING
	enemy.global_position = Vector2(100, enemy.get_viewport_rect().size.y - 50.0)
	enemy.velocity = Vector2(50, 120)

	enemy._avoid_lava()
	assert_eq(enemy.velocity.y, enemy.flap_force, "flying enemy flaps upward to avoid lava")
