extends GutTest
# ============================================================
# Player death + respawn flow tests.
# Verifies: death animation (P%d_defeated), spawn/respawn
# animation (P%d_spawn) + invincibility during it, and the
# transition back to idle. Regression tests for the missing
# death animation and broken spawn animation + invincibility.
# ============================================================

func test_player_death_and_respawn_flow():
	var player_scene = load("res://scenes/entities/player.tscn")
	var player = player_scene.instantiate()
	add_child_autofree(player)
	player.setup_device(-1)
	ScoreManager.reset_lives(1)
	ScoreManager.reset_score(1)

	# Initial spawn: the materialize animation plays, then idle
	await wait_seconds(3.2)
	assert_false(player.is_respawning, "initial spawn animation should have completed")
	assert_eq(player.animated_sprite.animation, "P1_Idle", "player should show idle after spawning")

	# Death: DEFEATED state + defeat animation
	player.die()
	assert_false(player.is_alive, "player should be dead after die()")
	assert_eq(player.current_state, player.State.DEFEATED, "state should be DEFEATED")
	assert_eq(player.animated_sprite.animation, "P1_defeated", "defeat animation should play")
	assert_ne(player.velocity.x, 0.0, "defeated player should fly sideways")

	# Respawn: after the death delay the spawn animation plays with invincibility
	await wait_seconds(2.5)
	assert_true(player.is_alive, "player should respawn after the death delay")
	assert_true(player.is_respawning, "respawn should be in progress")
	assert_true(player.is_invincible, "player should be invincible during the spawn animation")
	assert_eq(player.animated_sprite.animation, "P1_spawn", "spawn animation should be playing")

	# Spawn animation finishes -> back to idle
	await wait_seconds(3.0)
	assert_false(player.is_respawning, "spawn animation should have finished")
	assert_eq(player.animated_sprite.animation, "P1_Idle", "player should return to idle after spawning")
