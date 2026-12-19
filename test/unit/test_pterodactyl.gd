extends GutTest
# ============================================================
# Unit tests for the Pterodactyl boss:
#  - Scene & sprite sheet animation setup
#  - Horizontal lunge trigger when aligned with player
#  - Strict open-mouth weak-spot vs deadly body/closed-beak
#  - 1000-point boss defeat reward & Wave 8 spawning
#  - Pterodactyl SFX stream resolution
# ============================================================

const PteroScene = preload("res://scenes/entities/pterodactyl.tscn")
const PlayerScene = preload("res://scenes/entities/player.tscn")
const WaveManagerScript = preload("res://scripts/managers/wave_manager.gd")


func _make_player(pos: Vector2, facing_right: bool) -> CharacterBody2D:
	var p := PlayerScene.instantiate()
	p.player_index = 1
	p.global_position = pos
	add_child_autofree(p)
	p.is_respawning = false
	p.is_invincible = false
	p.is_alive = true
	p.animated_sprite.flip_h = not facing_right
	return p


func test_pterodactyl_scene_builds_fly_and_lunge_animations():
	var ptero := PteroScene.instantiate()
	add_child_autofree(ptero)

	assert_true(ptero.is_in_group("enemies"))
	assert_true(ptero.is_in_group("pterodactyls"))
	assert_true(ptero.sprite.sprite_frames.has_animation("fly"))
	assert_true(ptero.sprite.sprite_frames.has_animation("lunge"))
	assert_eq(ptero.points_value, 1000)
	assert_not_null(ptero.get_node_or_null("CollisionShape2D"), "pterodactyl has physics collider for platforms")
	assert_eq(ptero.collision_mask, 2, "pterodactyl collides with environment/platforms (layer 2)")


func test_pterodactyl_lunges_horizontally_when_player_aligned_ahead():
	var ptero := PteroScene.instantiate()
	ptero.direction = 1
	ptero.global_position = Vector2(200, 220)
	add_child_autofree(ptero)
	ptero._lunge_cooldown = 0.0

	# Too far away (> 195px): stays cruising
	var player := _make_player(Vector2(450, 224), false)
	ptero._process_cruising(0.016)
	assert_eq(ptero.current_state, ptero.State.CRUISING, "player 250px away is beyond reduced lunge range")

	# Within reduced lunge range (160px): triggers horizontal lunge
	player.global_position = Vector2(360, 224)
	ptero._process_cruising(0.016)
	assert_eq(ptero.current_state, ptero.State.LUNGING, "aligned player within 195px triggers horizontal lunge")
	assert_eq(ptero.velocity.x, ptero.lunge_speed)
	assert_eq(ptero.velocity.y, 0.0)


func test_closed_mouth_and_body_kill_player_while_open_mouth_headon_defeats_boss():
	ScoreManager.reset_all_players()

	# 1. Cruising (closed mouth): cannot defeat even head-on -> kills player
	var ptero_closed := PteroScene.instantiate()
	ptero_closed.direction = 1
	ptero_closed.global_position = Vector2(200, 220)
	add_child_autofree(ptero_closed)
	var p1 := _make_player(Vector2(235, 222), false)
	assert_false(ptero_closed.can_be_defeated_by(p1), "closed mouth cannot be defeated")
	ptero_closed._on_mouth_body_entered(p1)
	assert_false(p1.is_alive, "touching cruising pterodactyl kills player")

	# 2. Lunging, player stomping from above onto body -> kills player (no cheese stomp)
	var ptero_body := PteroScene.instantiate()
	ptero_body.direction = 1
	ptero_body.global_position = Vector2(200, 220)
	add_child_autofree(ptero_body)
	ptero_body.start_lunge()
	var p2 := _make_player(Vector2(195, 185), false)
	assert_false(ptero_body.can_be_defeated_by(p2), "attacking from above/behind does not count as mouth hit")
	ptero_body._on_body_kill_body_entered(p2)
	assert_false(p2.is_alive, "body contact kills player")

	# 3. Lunging, player jousting head-on into open crimson mouth -> defeats boss for 1000 pts!
	var ptero_lunge := PteroScene.instantiate()
	ptero_lunge.direction = 1
	ptero_lunge.global_position = Vector2(200, 220)
	add_child_autofree(ptero_lunge)
	ptero_lunge.start_lunge()
	var p3 := _make_player(Vector2(236, 222), false)
	p3.velocity = Vector2(-120, 0)
	assert_true(ptero_lunge.can_be_defeated_by(p3), "head-on aligned lance hit into open mouth succeeds")

	var score_before := ScoreManager.get_score(1)
	ptero_lunge._on_mouth_body_entered(p3)
	assert_eq(ptero_lunge.current_state, ptero_lunge.State.DEAD, "pterodactyl defeated")
	assert_true(ptero_lunge.is_queued_for_deletion())
	assert_true(p3.is_alive, "player survives successful mouth joust")
	assert_eq(ScoreManager.get_score(1), score_before + 1000, "awards 1000 boss points")


func test_wave_8_triggers_pterodactyl_wave_and_sfx_streams_exist():
	var level := Node.new()
	add_child_autofree(level)
	var wm := Node.new()
	wm.set_script(WaveManagerScript)
	level.add_child(wm)

	wm.start_wave(8)
	assert_true(wm.is_pterodactyl_wave, "Wave 8 is a Pterodactyl Wave")
	assert_eq(wm.pterodactyls_pending, 1)

	var ptero: Node = wm.spawn_pterodactyl()
	assert_not_null(ptero)
	assert_true(ptero.is_in_group("pterodactyls"))

	SoundManager.set_sfx_pack("normal")
	for key in ["en27_ptero_screech", "en28_ptero_lunge", "en29_ptero_defeat"]:
		assert_not_null(SoundManager._resolve_stream(key), "normal pack has stream for %s" % key)
