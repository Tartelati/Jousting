extends GutTest
# ============================================================
# Regression tests for enemy scene integrity and hunter AI
# facing behavior (issue #22 / #11).
# ============================================================

const HunterScene = preload("res://scenes/entities/enemy_hunter.tscn")
const BounderScene = preload("res://scenes/entities/enemy_bounder.tscn")


func test_hunter_updates_facing_when_chasing_right_then_left():
	var hunter := HunterScene.instantiate()
	hunter.global_position = Vector2(200, 200)
	add_child_autofree(hunter)
	hunter.is_spawning = false

	var target := Node2D.new()
	target.global_position = Vector2(400, 200)
	add_child_autofree(target)
	hunter.target = target

	hunter.process_flying(0.016)
	assert_eq(hunter.direction, 1, "hunter moves right toward target on the right")
	assert_false(hunter.enemy_animation.flip_h, "hunter faces right when moving right")

	target.global_position = Vector2(50, 200)
	hunter.process_flying(0.016)
	assert_eq(hunter.direction, -1, "hunter reverses left toward target on the left")
	assert_true(hunter.enemy_animation.flip_h, "hunter faces left when moving left")


func test_bounder_scene_has_combat_vulnerable_and_stomp_areas():
	var bounder := BounderScene.instantiate()
	add_child_autofree(bounder)

	assert_not_null(bounder.get_node_or_null("CombatArea"), "bounder has CombatArea")
	assert_not_null(bounder.get_node_or_null("VulnerableArea"), "bounder has VulnerableArea")
	assert_not_null(bounder.get_node_or_null("StompArea"), "bounder has StompArea")
	assert_true(bounder.get_node("CombatArea").is_in_group("enemy_combat_areas"))
	assert_true(bounder.get_node("VulnerableArea").is_in_group("enemy_vulnerable_areas"))
	assert_true(bounder.get_node("StompArea").is_in_group("enemy_stomp_areas"))
