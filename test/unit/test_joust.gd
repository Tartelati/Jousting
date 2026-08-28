extends GutTest
# ============================================================
# Joust decision tests (player vs enemy).
# The winner is decided by RELATIVE VERTICAL VELOCITY + who is
# on top — NOT by hurtbox overlap. This is a regression test for
# the "player goes for a stomp but gets killed instead" bug.
# ============================================================

func _make_player(pos: Vector2, vel: Vector2):
	var player_scene = load("res://scenes/entities/player.tscn")
	var p = player_scene.instantiate()
	p.player_index = 1
	p.setup_device(-1)
	add_child_autofree(p)
	p.global_position = pos
	p.velocity = vel
	p.is_invincible = false # not under test; clear spawn invincibility
	return p

func _make_enemy(pos: Vector2, vel: Vector2):
	var enemy_scene = load("res://scenes/entities/enemy_base.tscn")
	var e = enemy_scene.instantiate()
	add_child_autofree(e)
	e.global_position = pos
	e.velocity = vel
	e.is_spawning = false
	return e


func test_player_falling_onto_enemy_wins():
	# Player above, falling fast onto a stationary enemy. No area overlap is
	# simulated — the velocity decision alone must make the player win.
	var p = _make_player(Vector2(400, 200), Vector2(0, 300))
	var e = _make_enemy(Vector2(400, 240), Vector2.ZERO)
	ScoreManager.reset_lives(1)

	p._on_combat_area_area_entered(e.combat_area)

	assert_true(p.is_alive, "the falling player must survive the joust")
	assert_eq(e.current_state, e.State.EGG, "the enemy should be defeated into an egg")
	assert_lt(p.velocity.y, 0.0, "the player should bounce up after the stomp")


func test_enemy_falling_onto_player_kills_player():
	# Enemy above, falling onto a stationary player -> enemy wins.
	var p = _make_player(Vector2(400, 240), Vector2.ZERO)
	var e = _make_enemy(Vector2(400, 200), Vector2(0, 300))
	ScoreManager.reset_lives(1)

	p._on_combat_area_area_entered(e.combat_area)

	assert_false(p.is_alive, "a player under a falling enemy should die")
	assert_eq(p.current_state, p.State.DEFEATED, "the player should enter DEFEATED state")
	assert_ne(e.current_state, e.State.EGG, "the enemy should not be defeated")


func test_side_contact_is_a_bounce_not_a_kill():
	# Same height, no meaningful vertical velocity -> nobody dies, no defeat.
	var p = _make_player(Vector2(400, 220), Vector2(100, 0))
	var e = _make_enemy(Vector2(430, 220), Vector2.ZERO)
	ScoreManager.reset_lives(1)

	p._on_combat_area_area_entered(e.combat_area)

	assert_true(p.is_alive, "side contact must not kill the player")
	assert_ne(e.current_state, e.State.EGG, "side contact must not defeat the enemy")


func test_falling_past_enemy_from_below_does_not_kill():
	# Player BELOW the enemy but falling faster (diving under it): the enemy
	# is on top, but it isn't coming down onto the player -> no kill.
	var p = _make_player(Vector2(400, 260), Vector2(0, 300))
	var e = _make_enemy(Vector2(400, 220), Vector2(0, 50))
	ScoreManager.reset_lives(1)

	p._on_combat_area_area_entered(e.combat_area)

	assert_true(p.is_alive, "diving under an enemy from below should not kill the player")


func test_egg_stomp_area_does_not_kill_player():
	# A defeated enemy becomes an egg. Its stomp area must not kill the player
	# (regression: the egg's areas were monitoring-off but still monitorable,
	# so the PLAYER's vulnerable area detected them and killed the player
	# while trying to catch the egg).
	var p = _make_player(Vector2(400, 240), Vector2.ZERO)
	var e = _make_enemy(Vector2(400, 200), Vector2.ZERO)
	ScoreManager.reset_lives(1)
	e.defeat(1, false, Vector2.ZERO) # turn it into an egg
	assert_eq(e.current_state, e.State.EGG, "enemy should be an egg")

	# Even if the player's vulnerable area touches the egg's stomp area
	# (same-frame window before the deferred disable), the player must live.
	p._on_vulnerable_area_area_entered(e.stomp_area)
	assert_true(p.is_alive, "an egg's stomp area must not kill the player")


func test_egg_areas_fully_disabled_after_frame():
	# The egg must be inert: nothing it carries may be detected by the player.
	var e = _make_enemy(Vector2(400, 200), Vector2.ZERO)
	e.defeat(1, false, Vector2.ZERO)

	await wait_seconds(0.1) # let the set_deferred disables apply

	assert_false(e.stomp_area.monitoring, "egg stomp area should not detect")
	assert_false(e.stomp_area.monitorable, "egg stomp area should not be detectable")
	assert_false(e.vulnerable_area.monitoring, "egg vulnerable area should not detect")
	assert_false(e.vulnerable_area.monitorable, "egg vulnerable area should not be detectable")
	assert_false(e.combat_area.monitoring, "egg combat area should not detect")
