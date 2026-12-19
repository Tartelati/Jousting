extends Node
## NetworkManager — Online 2-player session coordinator (ENetMultiplayerPeer).
##
## Architecture (Hybrid Authority):
##  - Host (Peer 1 / Player 1): Authoritative over WaveManager, enemies,
##    Pterodactyl, RescueBirds, eggs, lava, bridge burn, combat outcomes,
##    scores, lives, and game-over flow.
##  - Client (Peer N / Player 2): Simulates Player 2 movement/flapping locally
##    for zero-latency feel and streams P2 transform/animation/state to Host.
##    Host sends authoritative bounce/death/respawn RPCs and 30 Hz world
##    entity snapshots to Client.

const DEFAULT_PORT := 7777
const MAX_CLIENTS := 1
const SYNC_INTERVAL := 1.0 / 30.0
const WRAP_SNAP_DISTANCE := 200.0
const CONFIG_PATH := "user://online_prefs.cfg"

enum Role { OFFLINE, HOST, CLIENT }
enum EntityKind { BOUNDER = 0, HUNTER = 1, SHADOW_LORD = 2, PTERODACTYL = 3, RESCUE_BIRD = 4 }

signal peer_joined(peer_id: int)
signal peer_left(peer_id: int, reason: String)
signal connection_succeeded()
signal connection_failed(reason: String)
signal lobby_settings_updated(friendly_fire: bool)
signal upnp_status_changed(status_text: String)
signal public_ip_updated(ip: String)
signal match_started()
signal session_ended(reason: String)

var role: Role = Role.OFFLINE
var remote_peer_id: int = 0
var friendly_fire: bool = true
var last_disconnect_reason: String = ""
var upnp_status: String = ""
var public_ip: String = ""
var active_port: int = DEFAULT_PORT

var _sync_accum: float = 0.0
var _next_entity_id: int = 1
var _host_entities: Dictionary = {}   # int -> { "node": Node2D, "kind": int }
var _client_entities: Dictionary = {} # int -> Node2D
var _entity_scenes: Dictionary = {}

var _upnp: UPNP = null
var _upnp_mapped_port: int = 0
var _upnp_thread: Thread = null
var _ip_http: HTTPRequest = null
var _is_leaving_gracefully: bool = false
var _host_scene_ready: bool = false
var _client_scene_ready: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_entity_scenes = {
		EntityKind.BOUNDER: preload("res://scenes/entities/enemy_base.tscn"),
		EntityKind.HUNTER: preload("res://scenes/entities/enemy_hunter.tscn"),
		EntityKind.SHADOW_LORD: preload("res://scenes/entities/shadowlord.tscn"),
		EntityKind.PTERODACTYL: preload("res://scenes/entities/pterodactyl.tscn"),
		EntityKind.RESCUE_BIRD: preload("res://scenes/entities/rescue_bird.tscn"),
	}


func _exit_tree() -> void:
	_cleanup_upnp()


# =============================================================================
# Role & Status Helpers
# =============================================================================

func is_online() -> bool:
	return role != Role.OFFLINE


func is_host() -> bool:
	return role == Role.HOST


func is_client() -> bool:
	return role == Role.CLIENT


func has_remote_peer() -> bool:
	return is_online() and remote_peer_id != 0


func get_local_player_index() -> int:
	return 2 if role == Role.CLIENT else 1


func is_friendly_fire_enabled() -> bool:
	if not is_online():
		return true
	return friendly_fire


func consume_disconnect_reason() -> String:
	var msg := last_disconnect_reason
	last_disconnect_reason = ""
	return msg


# =============================================================================
# Connection Preferences (Last IP / Port)
# =============================================================================

func get_saved_ip() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		return str(cfg.get_value("online", "last_ip", "127.0.0.1"))
	return "127.0.0.1"


func get_saved_port() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		return int(cfg.get_value("online", "last_port", DEFAULT_PORT))
	return DEFAULT_PORT


func save_connection_prefs(ip: String, port: int) -> void:
	var cfg := ConfigFile.new()
	cfg.load(CONFIG_PATH)
	cfg.set_value("online", "last_ip", ip.strip_edges())
	cfg.set_value("online", "last_port", port)
	cfg.save(CONFIG_PATH)


func get_local_ipv4_addresses() -> Array[String]:
	var out: Array[String] = []
	for addr in IP.get_local_addresses():
		if addr.find(":") != -1:
			continue
		if addr.begins_with("127.") or addr.begins_with("169.254."):
			continue
		out.append(addr)
	if out.is_empty():
		out.append("127.0.0.1")
	return out


func fetch_public_ip() -> void:
	if public_ip != "":
		emit_signal("public_ip_updated", public_ip)
		return
	if _ip_http and is_instance_valid(_ip_http):
		return
	_ip_http = HTTPRequest.new()
	_ip_http.timeout = 4.0
	add_child(_ip_http)
	_ip_http.request_completed.connect(_on_public_ip_response)
	var err := _ip_http.request("https://api.ipify.org")
	if err != OK:
		_ip_http.queue_free()
		_ip_http = null
		emit_signal("public_ip_updated", "")


func _on_public_ip_response(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if _ip_http and is_instance_valid(_ip_http):
		_ip_http.queue_free()
	_ip_http = null
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		var ip_text := body.get_string_from_utf8().strip_edges()
		if ip_text.is_valid_ip_address():
			public_ip = ip_text
			emit_signal("public_ip_updated", public_ip)
			return
	emit_signal("public_ip_updated", public_ip)


# =============================================================================
# Host / Join / Shutdown Lifecycle
# =============================================================================

func host_game(port: int = DEFAULT_PORT, attempt_upnp: bool = true) -> Error:
	shutdown()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		GameLog.error("NetworkManager: Failed to host on port %d (err=%d)" % [port, err])
		return err

	multiplayer.multiplayer_peer = peer
	role = Role.HOST
	remote_peer_id = 0
	active_port = port
	last_disconnect_reason = ""
	_is_leaving_gracefully = false
	_connect_multiplayer_signals()

	GameLog.info("NetworkManager: Hosting ENet server on port %d" % port)
	if attempt_upnp:
		_start_upnp_async(port)
	else:
		upnp_status = "UPnP: Skipped"
		emit_signal("upnp_status_changed", upnp_status)
	return OK


func join_game(ip: String, port: int = DEFAULT_PORT) -> Error:
	var clean_ip := ip.strip_edges()
	if clean_ip.is_empty():
		return ERR_INVALID_PARAMETER

	shutdown()
	save_connection_prefs(clean_ip, port)

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(clean_ip, port)
	if err != OK:
		GameLog.error("NetworkManager: Failed to create ENet client for %s:%d (err=%d)" % [clean_ip, port, err])
		return err

	multiplayer.multiplayer_peer = peer
	role = Role.CLIENT
	remote_peer_id = 0
	active_port = port
	last_disconnect_reason = ""
	_is_leaving_gracefully = false
	_connect_multiplayer_signals()

	GameLog.info("NetworkManager: Connecting to %s:%d..." % [clean_ip, port])
	return OK


func leave_session(notify_peer: bool = true) -> void:
	if not is_online():
		return
	_is_leaving_gracefully = true
	if notify_peer and has_remote_peer():
		var msg := "Host left the match." if is_host() else "Player 2 left the match."
		_rpc_peer_leaving.rpc(msg)
	shutdown()


func shutdown(reason: String = "") -> void:
	_disconnect_multiplayer_signals()
	_cleanup_upnp()

	if multiplayer and multiplayer.multiplayer_peer:
		if not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
			multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

	var was_online := role != Role.OFFLINE
	role = Role.OFFLINE
	remote_peer_id = 0
	upnp_status = ""
	_sync_accum = 0.0
	clear_entity_tracking()

	if reason != "":
		last_disconnect_reason = reason
		emit_signal("session_ended", reason)
	elif was_online:
		emit_signal("session_ended", "")


func clear_entity_tracking() -> void:
	_next_entity_id = 1
	_host_entities.clear()
	_client_entities.clear()
	_host_scene_ready = false
	_client_scene_ready = false


func notify_gameplay_scene_ready() -> void:
	if is_host():
		_host_scene_ready = true
		_try_host_begin_wave_one()
	elif is_client():
		_rpc_client_scene_ready.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_client_scene_ready() -> void:
	if not is_host():
		return
	_client_scene_ready = true
	_try_host_begin_wave_one()


func _try_host_begin_wave_one() -> void:
	if not is_host() or not _host_scene_ready or not _client_scene_ready:
		return
	_host_scene_ready = false
	_client_scene_ready = false
	if GameManager and is_instance_valid(GameManager.active_level):
		var wm: Node = GameManager.active_level.get_node_or_null("WaveManager")
		if wm:
			wm.start_wave(1)


func _connect_multiplayer_signals() -> void:
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	if not multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.connect(_on_connected_to_server)
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	if not multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		multiplayer.server_disconnected.connect(_on_server_disconnected)


func _disconnect_multiplayer_signals() -> void:
	if not multiplayer:
		return
	if multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.disconnect(_on_peer_connected)
	if multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.disconnect(_on_peer_disconnected)
	if multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.disconnect(_on_connected_to_server)
	if multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.disconnect(_on_connection_failed)
	if multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		multiplayer.server_disconnected.disconnect(_on_server_disconnected)


# =============================================================================
# UPnP (Non-blocking background attempt)
# =============================================================================

func _start_upnp_async(port: int) -> void:
	_cleanup_upnp()
	upnp_status = "UPnP: Checking router..."
	emit_signal("upnp_status_changed", upnp_status)
	_upnp_thread = Thread.new()
	var err := _upnp_thread.start(_upnp_worker.bind(port))
	if err != OK:
		_upnp_thread = null
		upnp_status = "UPnP: Unavailable (use LAN / port forward)"
		emit_signal("upnp_status_changed", upnp_status)


func _upnp_worker(port: int) -> void:
	var upnp := UPNP.new()
	var discover_err := upnp.discover(1500, 2, "InternetGatewayDevice")
	var status := "UPnP: Unavailable (LAN / manual port forward)"
	var mapped := 0
	if discover_err == UPNP.UPNP_RESULT_SUCCESS and upnp.get_gateway() and upnp.get_gateway().is_valid_gateway():
		var map_err := upnp.add_port_mapping(port, port, "JoustRemake", "UDP")
		if map_err == UPNP.UPNP_RESULT_SUCCESS:
			var ext_ip := upnp.query_external_address()
			mapped = port
			if ext_ip != "" and ext_ip.is_valid_ip_address():
				status = "UPnP: Active (%s:%d)" % [ext_ip, port]
				call_deferred("_set_public_ip_from_upnp", ext_ip)
			else:
				status = "UPnP: Port %d mapped" % port
		else:
			upnp = null
	else:
		upnp = null
	call_deferred("_on_upnp_finished", upnp, mapped, status)


func _on_upnp_finished(upnp: UPNP, mapped_port: int, status: String) -> void:
	if _upnp_thread:
		_upnp_thread.wait_to_finish()
		_upnp_thread = null
	if role != Role.HOST:
		if upnp and mapped_port > 0:
			upnp.delete_port_mapping(mapped_port, "UDP")
		return
	_upnp = upnp
	_upnp_mapped_port = mapped_port
	upnp_status = status
	emit_signal("upnp_status_changed", upnp_status)


func _set_public_ip_from_upnp(ext_ip: String) -> void:
	if ext_ip.is_valid_ip_address():
		public_ip = ext_ip
		emit_signal("public_ip_updated", public_ip)


func _cleanup_upnp() -> void:
	if _upnp_thread:
		_upnp_thread.wait_to_finish()
		_upnp_thread = null
	if _upnp and _upnp_mapped_port > 0:
		_upnp.delete_port_mapping(_upnp_mapped_port, "UDP")
	_upnp = null
	_upnp_mapped_port = 0


# =============================================================================
# Multiplayer Signal Callbacks
# =============================================================================

func _on_peer_connected(id: int) -> void:
	if is_host():
		remote_peer_id = id
		GameLog.info("NetworkManager: Player 2 connected (peer %d)" % id)
		_rpc_sync_lobby_settings.rpc_id(id, friendly_fire)
		emit_signal("peer_joined", id)


func _on_peer_disconnected(id: int) -> void:
	if is_host() and id == remote_peer_id:
		var reason := "Player 2 disconnected."
		GameLog.info("NetworkManager: %s (peer %d)" % [reason, id])
		remote_peer_id = 0
		emit_signal("peer_left", id, reason)
		if GameManager and GameManager.current_state != GameManager.GameState.MAIN_MENU:
			shutdown(reason)
			GameManager.show_main_menu()


func _on_connected_to_server() -> void:
	if is_client():
		remote_peer_id = 1
		GameLog.info("NetworkManager: Connected to Host")
		emit_signal("connection_succeeded")


func _on_connection_failed() -> void:
	var reason := "Could not connect to Host."
	GameLog.info("NetworkManager: %s" % reason)
	shutdown()
	emit_signal("connection_failed", reason)


func _on_server_disconnected() -> void:
	if _is_leaving_gracefully:
		return
	var reason := last_disconnect_reason if last_disconnect_reason != "" else "Host disconnected."
	GameLog.info("NetworkManager: %s" % reason)
	shutdown(reason)
	if GameManager:
		GameManager.show_main_menu()


# =============================================================================
# Lobby & Match Flow RPCs
# =============================================================================

func set_friendly_fire(enabled: bool) -> void:
	friendly_fire = enabled
	emit_signal("lobby_settings_updated", friendly_fire)
	if is_host() and has_remote_peer():
		_rpc_sync_lobby_settings.rpc_id(remote_peer_id, friendly_fire)


func request_start_match() -> bool:
	if not is_host() or not has_remote_peer():
		return false
	_rpc_start_match.rpc(friendly_fire)
	return true


func request_rematch() -> bool:
	return request_start_match()


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_lobby_settings(ff_enabled: bool) -> void:
	friendly_fire = ff_enabled
	emit_signal("lobby_settings_updated", friendly_fire)


@rpc("authority", "call_local", "reliable")
func _rpc_start_match(ff_enabled: bool) -> void:
	friendly_fire = ff_enabled
	clear_entity_tracking()
	emit_signal("match_started")
	if GameManager:
		GameManager.start_game()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_peer_leaving(reason: String) -> void:
	last_disconnect_reason = reason
	GameLog.info("NetworkManager: Remote peer leaving (%s)" % reason)
	if is_host():
		remote_peer_id = 0
		if GameManager and GameManager.current_state != GameManager.GameState.MAIN_MENU:
			shutdown(reason)
			GameManager.show_main_menu()
		else:
			emit_signal("peer_left", 0, reason)
	else:
		shutdown(reason)
		if GameManager:
			GameManager.show_main_menu()


# =============================================================================
# Gameplay Sync Loop (30 Hz)
# =============================================================================

func _physics_process(delta: float) -> void:
	if not is_online() or not has_remote_peer():
		return
	if not GameManager or GameManager.current_state != GameManager.GameState.PLAYING:
		return

	_sync_accum += delta
	if _sync_accum < SYNC_INTERVAL:
		return
	_sync_accum = 0.0

	if is_host():
		_host_send_tick()
	elif is_client():
		_client_send_tick()


func _host_send_tick() -> void:
	var p1 := _get_player_by_index(1)
	if p1 and is_instance_valid(p1):
		var anim_name := ""
		var flip_h := false
		if p1.animated_sprite:
			anim_name = str(p1.animated_sprite.animation)
			flip_h = p1.animated_sprite.flip_h
		_rpc_sync_p1_state.rpc_id(
			remote_peer_id,
			p1.global_position,
			p1.velocity,
			anim_name,
			flip_h,
			int(p1.current_state),
			p1.is_alive,
			p1.is_invincible,
			p1.is_respawning,
			p1.visible
		)

	var snapshot := build_entities_snapshot()
	_rpc_sync_entities.rpc_id(remote_peer_id, snapshot)


func _client_send_tick() -> void:
	var p2 := _get_player_by_index(2)
	if p2 and is_instance_valid(p2) and p2.is_alive and not p2.is_respawning:
		var anim_name := ""
		var flip_h := false
		if p2.animated_sprite:
			anim_name = str(p2.animated_sprite.animation)
			flip_h = p2.animated_sprite.flip_h
		_rpc_sync_p2_state.rpc_id(
			1,
			p2.global_position,
			p2.velocity,
			anim_name,
			flip_h,
			int(p2.current_state)
		)


func _get_player_by_index(idx: int) -> Node:
	if not GameManager:
		return null
	for p in GameManager.player_nodes:
		if p and is_instance_valid(p) and p.player_index == idx:
			return p
	return null


# =============================================================================
# Player Sync RPCs
# =============================================================================

@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync_p1_state(
	pos: Vector2,
	vel: Vector2,
	anim_name: String,
	flip_h: bool,
	state_int: int,
	alive: bool,
	invincible: bool,
	respawning: bool,
	vis: bool
) -> void:
	var p1 := _get_player_by_index(1)
	if p1 and is_instance_valid(p1) and p1.has_method("apply_remote_state"):
		p1.apply_remote_state(pos, vel, anim_name, flip_h, state_int, alive, invincible, respawning, vis)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_sync_p2_state(
	pos: Vector2,
	vel: Vector2,
	anim_name: String,
	flip_h: bool,
	state_int: int
) -> void:
	if not is_host():
		return
	var p2 := _get_player_by_index(2)
	if p2 and is_instance_valid(p2) and p2.is_alive and not p2.is_respawning:
		if p2.has_method("apply_remote_client_movement"):
			p2.apply_remote_client_movement(pos, vel, anim_name, flip_h, state_int)


func send_p2_bounce(new_velocity: Vector2, sfx_name: String = "") -> void:
	if is_host() and has_remote_peer():
		_rpc_p2_apply_bounce.rpc_id(remote_peer_id, new_velocity, sfx_name)


func send_p2_die(fly_direction: int, death_pos: Vector2) -> void:
	if is_host() and has_remote_peer():
		_rpc_p2_die.rpc_id(remote_peer_id, fly_direction, death_pos)


func send_p2_respawn(spawn_pos: Vector2) -> void:
	if is_host() and has_remote_peer():
		_rpc_p2_respawn.rpc_id(remote_peer_id, spawn_pos)


func send_p2_permanently_dead() -> void:
	if is_host() and has_remote_peer():
		_rpc_p2_permanently_dead.rpc_id(remote_peer_id)


@rpc("authority", "call_remote", "reliable")
func _rpc_p2_apply_bounce(new_velocity: Vector2, sfx_name: String) -> void:
	var p2 := _get_player_by_index(2)
	if p2 and is_instance_valid(p2) and p2.is_alive:
		p2.velocity = new_velocity
		if p2.animated_sprite and abs(new_velocity.x) > 1.0:
			p2.animated_sprite.flip_h = new_velocity.x < 0
	if sfx_name != "" and SoundManager:
		SoundManager.play_sfx(sfx_name)


@rpc("authority", "call_remote", "reliable")
func _rpc_p2_die(fly_direction: int, death_pos: Vector2) -> void:
	var p2 := _get_player_by_index(2)
	if p2 and is_instance_valid(p2) and p2.has_method("apply_authoritative_die"):
		p2.apply_authoritative_die(fly_direction, death_pos)


@rpc("authority", "call_remote", "reliable")
func _rpc_p2_respawn(spawn_pos: Vector2) -> void:
	var p2 := _get_player_by_index(2)
	if p2 and is_instance_valid(p2) and p2.has_method("apply_authoritative_respawn"):
		p2.apply_authoritative_respawn(spawn_pos)


@rpc("authority", "call_remote", "reliable")
func _rpc_p2_permanently_dead() -> void:
	var p2 := _get_player_by_index(2)
	if p2 and is_instance_valid(p2) and p2.has_method("set_permanently_dead"):
		p2.set_permanently_dead()


# =============================================================================
# Host-Authoritative World Entity Snapshot Sync
# =============================================================================

func register_host_entity(node: Node2D, kind: int) -> int:
	if not is_instance_valid(node):
		return 0
	var net_id := _next_entity_id
	_next_entity_id += 1
	_host_entities[net_id] = {"node": node, "kind": kind}
	node.set_meta("net_id", net_id)
	return net_id


func unregister_host_entity(net_id: int) -> void:
	_host_entities.erase(net_id)


func build_entities_snapshot() -> Array:
	var snapshot: Array = []
	var dead_ids: Array = []

	for net_id in _host_entities.keys():
		var entry: Dictionary = _host_entities[net_id]
		var node: Node2D = entry["node"]
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			dead_ids.append(net_id)
			continue

		var kind: int = entry["kind"]
		var vel := Vector2.ZERO
		if "velocity" in node:
			vel = node.velocity

		var anim_name := ""
		var flip_h := false
		var sprite := node.get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
		if sprite:
			anim_name = str(sprite.animation)
			flip_h = sprite.flip_h

		var state_int := 0
		if "current_state" in node:
			state_int = int(node.current_state)

		snapshot.append([
			net_id,
			kind,
			node.global_position.x,
			node.global_position.y,
			vel.x,
			vel.y,
			anim_name,
			flip_h,
			state_int,
			node.visible,
			node.modulate.a
		])

	for id in dead_ids:
		_host_entities.erase(id)

	return snapshot


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync_entities(snapshot: Array) -> void:
	if not is_client():
		return
	if not GameManager or not is_instance_valid(GameManager.active_level):
		return
	apply_entities_snapshot(snapshot, GameManager.active_level)


func apply_entities_snapshot(snapshot: Array, level_node: Node) -> void:
	if not is_instance_valid(level_node):
		return

	var seen_ids: Dictionary = {}
	for item in snapshot:
		if not (item is Array) or item.size() < 11:
			continue
		var net_id: int = int(item[0])
		var kind: int = int(item[1])
		var target_pos := Vector2(float(item[2]), float(item[3]))
		var target_vel := Vector2(float(item[4]), float(item[5]))
		var anim_name: String = str(item[6])
		var flip_h: bool = bool(item[7])
		var state_int: int = int(item[8])
		var vis: bool = bool(item[9])
		var alpha: float = float(item[10])

		seen_ids[net_id] = true

		var node: Node2D = _client_entities.get(net_id, null)
		if not is_instance_valid(node):
			node = _spawn_client_puppet(kind, target_pos, level_node)
			if not node:
				continue
			_client_entities[net_id] = node
			node.global_position = target_pos
		else:
			if node.global_position.distance_to(target_pos) > WRAP_SNAP_DISTANCE:
				node.global_position = target_pos
			else:
				node.global_position = node.global_position.lerp(target_pos, 0.55)

		if "velocity" in node:
			node.velocity = target_vel
		if "current_state" in node:
			node.current_state = state_int
		node.visible = vis
		node.modulate.a = alpha

		var sprite := node.get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
		var egg_sprite := node.get_node_or_null("EggSprite") as CanvasItem
		var is_egg_state := (kind <= EntityKind.SHADOW_LORD and state_int == 2) # EnemyBase.State.EGG
		if egg_sprite:
			egg_sprite.visible = is_egg_state
		if sprite:
			sprite.visible = not is_egg_state
			sprite.flip_h = flip_h
			if not is_egg_state and anim_name != "" and sprite.sprite_frames and sprite.sprite_frames.has_animation(anim_name):
				if node.has_method("_play_animation"):
					if sprite.animation != anim_name or not sprite.is_playing():
						node._play_animation(anim_name)
				elif sprite.animation != anim_name or not sprite.is_playing():
					sprite.play(anim_name)

	# Remove despawned entities
	var to_remove: Array = []
	for existing_id in _client_entities.keys():
		if not seen_ids.has(existing_id):
			to_remove.append(existing_id)
	for remove_id in to_remove:
		var old_node: Node = _client_entities[remove_id]
		_client_entities.erase(remove_id)
		if is_instance_valid(old_node):
			old_node.queue_free()


func _spawn_client_puppet(kind: int, pos: Vector2, level_node: Node) -> Node2D:
	var scene: PackedScene = _entity_scenes.get(kind, null)
	if not scene:
		return null
	var node := scene.instantiate() as Node2D
	if not node:
		return null

	node.global_position = pos
	node.set_meta("network_puppet", true)
	level_node.add_child(node)

	# Disable all local simulation, collision, and timers on client puppets
	node.set_physics_process(false)
	node.set_process(false)
	if node is CollisionObject2D:
		node.collision_layer = 0
		node.collision_mask = 0
	for child in node.get_children():
		if child is Area2D:
			child.monitoring = false
			child.monitorable = false
		elif child is Timer:
			child.stop()
	return node


# =============================================================================
# World Event / HUD / Audio RPCs (Host -> Client)
# =============================================================================

func broadcast_wave_started(wave_number: int, is_egg: bool, is_survival: bool, is_ptero: bool) -> void:
	if is_host() and has_remote_peer():
		_rpc_wave_started.rpc_id(remote_peer_id, wave_number, is_egg, is_survival, is_ptero)


func broadcast_survival_bonus(bonus_points: int) -> void:
	if is_host() and has_remote_peer():
		_rpc_survival_bonus.rpc_id(remote_peer_id, bonus_points)


func broadcast_score_and_lives(player_index: int, new_score: int, new_lives: int) -> void:
	if is_host() and has_remote_peer():
		_rpc_score_and_lives.rpc_id(remote_peer_id, player_index, new_score, new_lives)


func broadcast_score_popup(player_index: int, points: int, world_pos: Vector2, is_bonus: bool = false, bonus_type: String = "") -> void:
	if is_host() and has_remote_peer():
		_rpc_score_popup.rpc_id(remote_peer_id, player_index, points, world_pos, is_bonus, bonus_type)


func broadcast_sfx(sfx_name: String) -> void:
	if is_host() and has_remote_peer():
		_rpc_play_sfx.rpc_id(remote_peer_id, sfx_name)


func broadcast_game_over(p1_score: int, p2_score: int) -> void:
	if is_host() and has_remote_peer():
		_rpc_game_over.rpc_id(remote_peer_id, p1_score, p2_score)


@rpc("authority", "call_remote", "reliable")
func _rpc_wave_started(wave_number: int, is_egg: bool, is_survival: bool, is_ptero: bool) -> void:
	if not is_client() or not GameManager or not is_instance_valid(GameManager.active_level):
		return
	var wm: Node = GameManager.active_level.get_node_or_null("WaveManager")
	if wm and wm.has_method("apply_remote_wave_start"):
		wm.apply_remote_wave_start(wave_number, is_egg, is_survival, is_ptero)


@rpc("authority", "call_remote", "reliable")
func _rpc_survival_bonus(bonus_points: int) -> void:
	if not is_client() or not GameManager or not is_instance_valid(GameManager.active_level):
		return
	var wm: Node = GameManager.active_level.get_node_or_null("WaveManager")
	if wm:
		wm.emit_signal("survival_bonus_awarded", bonus_points)


@rpc("authority", "call_remote", "reliable")
func _rpc_score_and_lives(player_index: int, new_score: int, new_lives: int) -> void:
	if not is_client() or not ScoreManager:
		return
	if ScoreManager.has_method("apply_remote_state"):
		ScoreManager.apply_remote_state(player_index, new_score, new_lives)


@rpc("authority", "call_remote", "reliable")
func _rpc_score_popup(player_index: int, points: int, world_pos: Vector2, is_bonus: bool, bonus_type: String) -> void:
	if not is_client() or not ScoreManager:
		return
	if is_bonus:
		ScoreManager.emit_signal("bonus_awarded", player_index, points, bonus_type, world_pos)
	else:
		ScoreManager.emit_signal("score_popup_requested", player_index, points, world_pos)


@rpc("authority", "call_remote", "reliable")
func _rpc_play_sfx(sfx_name: String) -> void:
	if SoundManager and sfx_name != "":
		SoundManager.play_sfx(sfx_name)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(p1_score: int, p2_score: int) -> void:
	if not is_client():
		return
	if ScoreManager and ScoreManager.has_method("apply_remote_state"):
		ScoreManager.apply_remote_state(1, p1_score, 0)
		ScoreManager.apply_remote_state(2, p2_score, 0)
	if GameManager:
		GameManager.game_over()
