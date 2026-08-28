extends GutTest
# ============================================================
# Player-vs-player interaction tests.
# Verifies: falling onto another player's head kills them with
# the full death treatment (DEFEATED state + knightless bird
# animation), the attacker bounces up like vs an enemy, and
# stomping enemies still bounces (enemy group-name fix).
# ============================================================

func test_player_stomps_player():
	var player_scene = load("res://scenes/entities/player.tscn")
	var p1 = player_scene.instantiate()
	var p2 = player_scene.instantiate()
	p1.player_index = 1
	p2.player_index = 2
	p1.setup_device(-1)
	p2.setup_device(-1)
	add_child_autofree(p1)
	add_child_autofree(p2)
	ScoreManager.reset_lives(1)
	ScoreManager.reset_lives(2)
	p1.global_position = Vector2(400, 200)
	p2.global_position = Vector2(400, 240)

	# P1 (above) falls onto P2's head: P1's stomp area overlaps P2's
	# vulnerable area, so P2's handler kills P2 — same as vs an enemy.
	# (Clear spawn invincibility first so the handler is the thing under test.)
	p2.is_invincible = false
	p2._on_vulnerable_area_area_entered(p1.stomp_area)

	assert_false(p2.is_alive, "the lower player should die when stomped from above")
	assert_eq(p2.current_state, p2.State.DEFEATED, "victim enters DEFEATED state")
	assert_eq(p2.animated_sprite.animation, "P2_defeated", "victim shows the knightless-bird death animation")
	assert_ne(p2.velocity.x, 0.0, "victim's bird should launch sideways")

	# The attacker bounces up after a successful stomp
	p1._on_stomp_area_area_entered(p2.vulnerable_area)
	assert_lt(p1.velocity.y, 0.0, "attacker should bounce upward after the stomp")


func test_stomping_enemy_bounces():
	var player_scene = load("res://scenes/entities/player.tscn")
	var enemy_scene = load("res://scenes/entities/enemy_base.tscn")
	var p1 = player_scene.instantiate()
	var enemy = enemy_scene.instantiate()
	p1.player_index = 1
	p1.setup_device(-1)
	add_child_autofree(p1)
	add_child_autofree(enemy)
	p1.global_position = Vector2(400, 300)
	enemy.global_position = Vector2(400, 340)
	enemy.is_spawning = false

	p1._on_stomp_area_area_entered(enemy.vulnerable_area)
	assert_lt(p1.velocity.y, 0.0, "player should bounce after stomping an enemy")
