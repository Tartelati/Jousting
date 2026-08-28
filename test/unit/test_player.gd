extends GutTest
# ============================================================
# Player death + respawn flow tests.
# Verifies: death animation (knightless bird P%d_defeated),
# sine-wave off-screen flight (no gravity), spawn/respawn
# animation (P%d_spawn) + invincibility, and the transition
# back to idle.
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

	# Death: knight disappears, knightless bird launches sideways
	player.global_position = Vector2(400, 300)
	player.die()
	assert_false(player.is_alive, "player should be dead after die()")
	assert_eq(player.current_state, player.State.DEFEATED, "state should be DEFEATED")
	assert_eq(player.animated_sprite.animation, "P1_defeated", "knightless-bird death animation should play")
	assert_ne(player.velocity.x, 0.0, "defeated bird should fly sideways")
	assert_eq(player.velocity.y, 0.0, "defeated bird should have no vertical launch (sine flight handles it)")

	# Bird flies off-screen (200 px/s from x=400 -> ~2.3s), then the 2s
	# respawn timer fires: spawn animation + invincibility begin
	await wait_seconds(5.0)
	assert_true(player.is_alive, "player should respawn after the bird exits the screen")
	assert_true(player.is_respawning, "respawn should be in progress")
	assert_true(player.is_invincible, "player should be invincible during the spawn animation")
	assert_eq(player.animated_sprite.animation, "P1_spawn", "spawn animation should be playing")

	# Spawn animation finishes -> back to idle
	await wait_seconds(3.0)
	assert_false(player.is_respawning, "spawn animation should have finished")
	assert_eq(player.animated_sprite.animation, "P1_Idle", "player should return to idle after spawning")
