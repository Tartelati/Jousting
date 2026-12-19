extends GutTest

const TEST_PORT := 17777

var _enemy_scene := preload("res://scenes/entities/enemy_base.tscn")
var _player_scene := preload("res://scenes/entities/player.tscn")
var _lobby_scene := preload("res://scenes/ui/online_lobby.tscn")


func before_each() -> void:
	NetworkManager.shutdown()
	NetworkManager.consume_disconnect_reason()
	NetworkManager.friendly_fire = true


func after_each() -> void:
	NetworkManager.shutdown()
	NetworkManager.consume_disconnect_reason()
	NetworkManager.friendly_fire = true


func test_default_state_is_offline() -> void:
	assert_false(NetworkManager.is_online(), "Should start offline")
	assert_false(NetworkManager.is_host())
	assert_false(NetworkManager.is_client())
	assert_eq(NetworkManager.get_local_player_index(), 1)
	assert_true(NetworkManager.is_friendly_fire_enabled(), "Offline PvP stays enabled")


func test_host_and_shutdown_lifecycle() -> void:
	var err := NetworkManager.host_game(TEST_PORT, false)
	assert_eq(err, OK, "Hosting ENet server on test port should succeed")
	assert_true(NetworkManager.is_online())
	assert_true(NetworkManager.is_host())
	assert_false(NetworkManager.has_remote_peer())
	assert_eq(NetworkManager.get_local_player_index(), 1)

	NetworkManager.shutdown("Test disconnect")
	assert_false(NetworkManager.is_online())
	assert_eq(NetworkManager.consume_disconnect_reason(), "Test disconnect")
	assert_eq(NetworkManager.consume_disconnect_reason(), "", "Disconnect reason should clear after consume")


func test_friendly_fire_toggle_respects_online_mode() -> void:
	var err := NetworkManager.host_game(TEST_PORT + 1, false)
	assert_eq(err, OK)
	NetworkManager.set_friendly_fire(false)
	assert_false(NetworkManager.is_friendly_fire_enabled(), "Online FF toggle should disable PvP")
	NetworkManager.set_friendly_fire(true)
	assert_true(NetworkManager.is_friendly_fire_enabled())
	NetworkManager.shutdown()
	NetworkManager.friendly_fire = false
	assert_true(NetworkManager.is_friendly_fire_enabled(), "Offline mode ignores online FF flag")


func test_entity_snapshot_sync_and_egg_state() -> void:
	var host_level := Node2D.new()
	var client_level := Node2D.new()
	add_child_autofree(host_level)
	add_child_autofree(client_level)

	var enemy := _enemy_scene.instantiate()
	host_level.add_child(enemy)
	enemy.global_position = Vector2(320, 210)
	enemy.current_state = enemy.State.EGG

	var net_id := NetworkManager.register_host_entity(enemy, NetworkManager.EntityKind.BOUNDER)
	assert_gt(net_id, 0)

	var snapshot := NetworkManager.build_entities_snapshot()
	assert_eq(snapshot.size(), 1, "Snapshot should contain 1 registered entity")

	NetworkManager.apply_entities_snapshot(snapshot, client_level)
	assert_eq(client_level.get_child_count(), 1, "Client should spawn 1 puppet")

	var puppet := client_level.get_child(0) as Node2D
	assert_almost_eq(puppet.global_position.x, 320.0, 0.1)
	assert_almost_eq(puppet.global_position.y, 210.0, 0.1)
	assert_false(puppet.is_physics_processing(), "Client puppet must not run local physics")

	var egg_sprite := puppet.get_node_or_null("EggSprite") as CanvasItem
	var anim_sprite := puppet.get_node_or_null("AnimatedSprite2D") as CanvasItem
	if egg_sprite and anim_sprite:
		assert_true(egg_sprite.visible, "EggSprite should be visible in EGG state")
		assert_false(anim_sprite.visible, "AnimatedSprite2D should be hidden in EGG state")

	# Empty snapshot despawns removed entities cleanly
	NetworkManager.apply_entities_snapshot([], client_level)
	await get_tree().process_frame
	assert_eq(client_level.get_child_count(), 0, "Despawned entity should be removed on client")


func test_client_local_p2_uses_standard_p1_actions() -> void:
	NetworkManager.role = NetworkManager.Role.CLIENT
	var p2 := _player_scene.instantiate()
	p2.player_index = 2
	p2.is_network_puppet = false
	add_child_autofree(p2)

	var actions: Dictionary = p2.get_input_actions()
	assert_eq(actions["left"], "move_left")
	assert_eq(actions["right"], "move_right")
	assert_eq(actions["flap"], "flap")


func test_score_manager_apply_remote_state() -> void:
	ScoreManager.reset_all_players()
	ScoreManager.apply_remote_state(2, 4250, 2)
	assert_eq(ScoreManager.get_score(2), 4250)
	assert_eq(ScoreManager.get_lives(2), 2)


func test_online_lobby_scene_instantiates() -> void:
	var lobby := _lobby_scene.instantiate()
	add_child_autofree(lobby)
	assert_not_null(lobby.get_node_or_null("%HostButton"))
	assert_not_null(lobby.get_node_or_null("%JoinButton"))
	assert_not_null(lobby.get_node_or_null("%MyIpLabel"))
	assert_not_null(lobby.get_node_or_null("%CopyIpButton"))
	assert_not_null(lobby.get_node_or_null("%FriendlyFireToggle"))
	assert_not_null(lobby.get_node_or_null("%StartMatchButton"))
