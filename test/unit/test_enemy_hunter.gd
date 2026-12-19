extends GutTest
# ============================================================
# Regression tests for enemy scene integrity and hunter AI
# facing behavior (issue #22 / #11).
# ============================================================

const BaseEnemyScene = preload("res://scenes/entities/enemy_base.tscn")
const HunterScene = preload("res://scenes/entities/enemy_hunter.tscn")
const ShadowLordScene = preload("res://scenes/entities/shadowlord.tscn")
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


func test_enemy_tiers_have_distinct_speed_points_and_climb_above_player():
	var basic := BaseEnemyScene.instantiate()
	var hunter := HunterScene.instantiate()
	var shadow := ShadowLordScene.instantiate()
	add_child_autofree(basic)
	add_child_autofree(hunter)
	add_child_autofree(shadow)

	assert_eq(basic.points_value, 500)
	assert_eq(hunter.points_value, 750)
	assert_eq(shadow.points_value, 1500)
	assert_lt(basic.move_speed, hunter.move_speed, "Hunter is faster than Bounder")
	assert_lt(hunter.move_speed, shadow.move_speed, "Shadow Lord is faster than Hunter")

	# Both Hunter and Shadow Lord flap upward to climb ABOVE a level player target
	var target := Node2D.new()
	target.global_position = Vector2(300, 220)
	add_child_autofree(target)

	hunter.is_spawning = false
	hunter.global_position = Vector2(200, 220)
	hunter.velocity = Vector2.ZERO
	hunter.target = target
	hunter.process_flying(0.016)
	assert_lt(hunter.velocity.y, 0.0, "Hunter flaps upward to get above level player")

	shadow.is_spawning = false
	shadow.global_position = Vector2(200, 220)
	shadow.velocity = Vector2.ZERO
	shadow.target = target
	shadow.process_flying(0.016)
	assert_lt(shadow.velocity.y, 0.0, "Shadow Lord flaps upward to claim high ground above player")


func test_egg_hatch_promotes_bounder_to_hunter_and_hunter_to_shadow_lord():
	var container := Node2D.new()
	add_child_autofree(container)

	# Bounder egg hatches -> Hunter
	var basic := BaseEnemyScene.instantiate()
	basic.global_position = Vector2(250, 300)
	container.add_child(basic)
	basic.is_spawning = false
	basic.current_state = basic.State.HATCHING
	var promoted_hunter: Node = basic.rescue_from_hatching()
	assert_not_null(promoted_hunter)
	assert_eq(promoted_hunter.enemy_kind, "hunter", "Bounder egg promotes into Hunter")
	assert_eq(promoted_hunter.current_state, promoted_hunter.State.FLYING)
	assert_true(basic.is_queued_for_deletion())

	# Hunter egg hatches -> Shadow Lord
	promoted_hunter.current_state = promoted_hunter.State.HATCHING
	var promoted_shadow: Node = promoted_hunter.rescue_from_hatching()
	assert_not_null(promoted_shadow)
	assert_eq(promoted_shadow.enemy_kind, "shadow_lord", "Hunter egg promotes into Shadow Lord")
	assert_eq(promoted_shadow.current_state, promoted_shadow.State.FLYING)
	assert_true(promoted_hunter.is_queued_for_deletion())

	# Shadow Lord egg hatches -> stays Shadow Lord
	promoted_shadow.current_state = promoted_shadow.State.HATCHING
	var same_shadow: Node = promoted_shadow.rescue_from_hatching()
	assert_eq(same_shadow, promoted_shadow, "Shadow Lord stays Shadow Lord on hatch")
	assert_eq(same_shadow.enemy_kind, "shadow_lord")
