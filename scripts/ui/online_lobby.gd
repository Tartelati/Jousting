extends Control
## OnlineLobby — Host/Join lobby overlay for 2-player online Joust sessions.

signal closed

@onready var status_label: Label = %StatusLabel
@onready var my_ip_label: Label = %MyIpLabel
@onready var copy_ip_button: Button = %CopyIpButton
@onready var mode_panel: VBoxContainer = %ModePanel
@onready var host_port_input: LineEdit = %HostPortInput
@onready var host_button: Button = %HostButton
@onready var join_ip_input: LineEdit = %JoinIpInput
@onready var join_port_input: LineEdit = %JoinPortInput
@onready var join_button: Button = %JoinButton

@onready var room_panel: VBoxContainer = %RoomPanel
@onready var room_title_label: Label = %RoomTitleLabel
@onready var network_info_label: Label = %NetworkInfoLabel
@onready var upnp_label: Label = %UpnpLabel
@onready var p1_slot_label: Label = %P1SlotLabel
@onready var p2_slot_label: Label = %P2SlotLabel
@onready var friendly_fire_toggle: CheckButton = %FriendlyFireToggle
@onready var start_match_button: Button = %StartMatchButton
@onready var back_button: Button = %BackButton


func _ready() -> void:
	host_port_input.text = str(NetworkManager.get_saved_port())
	join_ip_input.text = NetworkManager.get_saved_ip()
	join_port_input.text = str(NetworkManager.get_saved_port())

	host_button.pressed.connect(_on_host_pressed)
	join_button.pressed.connect(_on_join_pressed)
	copy_ip_button.pressed.connect(_on_copy_ip_pressed)
	friendly_fire_toggle.toggled.connect(_on_friendly_fire_toggled)
	start_match_button.pressed.connect(_on_start_match_pressed)
	back_button.pressed.connect(_on_back_pressed)

	if SoundManager:
		for btn in [host_button, join_button, copy_ip_button, start_match_button, back_button]:
			SoundManager.wire_button(btn)

	NetworkManager.peer_joined.connect(_on_peer_joined)
	NetworkManager.peer_left.connect(_on_peer_left)
	NetworkManager.connection_succeeded.connect(_on_connection_succeeded)
	NetworkManager.connection_failed.connect(_on_connection_failed)
	NetworkManager.lobby_settings_updated.connect(_on_lobby_settings_updated)
	NetworkManager.upnp_status_changed.connect(_on_upnp_status_changed)
	NetworkManager.public_ip_updated.connect(_on_public_ip_updated)

	NetworkManager.fetch_public_ip()
	_refresh_my_ip_display(NetworkManager.public_ip)
	_show_mode_select()


func _exit_tree() -> void:
	if NetworkManager:
		if NetworkManager.peer_joined.is_connected(_on_peer_joined):
			NetworkManager.peer_joined.disconnect(_on_peer_joined)
		if NetworkManager.peer_left.is_connected(_on_peer_left):
			NetworkManager.peer_left.disconnect(_on_peer_left)
		if NetworkManager.connection_succeeded.is_connected(_on_connection_succeeded):
			NetworkManager.connection_succeeded.disconnect(_on_connection_succeeded)
		if NetworkManager.connection_failed.is_connected(_on_connection_failed):
			NetworkManager.connection_failed.disconnect(_on_connection_failed)
		if NetworkManager.lobby_settings_updated.is_connected(_on_lobby_settings_updated):
			NetworkManager.lobby_settings_updated.disconnect(_on_lobby_settings_updated)
		if NetworkManager.upnp_status_changed.is_connected(_on_upnp_status_changed):
			NetworkManager.upnp_status_changed.disconnect(_on_upnp_status_changed)
		if NetworkManager.public_ip_updated.is_connected(_on_public_ip_updated):
			NetworkManager.public_ip_updated.disconnect(_on_public_ip_updated)


func _show_mode_select(message: String = "") -> void:
	mode_panel.visible = true
	room_panel.visible = false
	host_button.disabled = false
	join_button.disabled = false
	status_label.text = message
	back_button.text = "Back"


func _show_host_room(port: int) -> void:
	mode_panel.visible = false
	room_panel.visible = true
	room_title_label.text = "HOSTING ONLINE MATCH"
	var ips := ", ".join(NetworkManager.get_local_ipv4_addresses())
	network_info_label.text = "LAN IP: %s  |  Port: %d" % [ips, port]
	upnp_label.visible = true
	upnp_label.text = NetworkManager.upnp_status
	p1_slot_label.text = "Player 1 (Gold): YOU (Host)"
	p2_slot_label.text = "Player 2 (Blue): Waiting for player..."
	friendly_fire_toggle.disabled = false
	friendly_fire_toggle.set_pressed_no_signal(NetworkManager.friendly_fire)
	_update_friendly_fire_text(NetworkManager.friendly_fire)
	start_match_button.visible = true
	start_match_button.disabled = not NetworkManager.has_remote_peer()
	status_label.text = "Share your IP & port with Player 2."
	back_button.text = "Cancel Hosting"


func _show_client_room(connected: bool) -> void:
	mode_panel.visible = false
	room_panel.visible = true
	room_title_label.text = "JOINING ONLINE MATCH" if not connected else "CONNECTED TO HOST"
	network_info_label.text = "Host: %s:%d" % [join_ip_input.text.strip_edges(), _parse_port(join_port_input.text)]
	upnp_label.visible = false
	p1_slot_label.text = "Player 1 (Gold): Host"
	p2_slot_label.text = "Player 2 (Blue): YOU" if connected else "Player 2 (Blue): Connecting..."
	friendly_fire_toggle.disabled = true
	friendly_fire_toggle.set_pressed_no_signal(NetworkManager.friendly_fire)
	_update_friendly_fire_text(NetworkManager.friendly_fire)
	start_match_button.visible = false
	status_label.text = "Waiting for Host to start Wave 1..." if connected else "Connecting to Host..."
	back_button.text = "Disconnect"


func _parse_port(text: String) -> int:
	var p := int(text.strip_edges())
	if p < 1024 or p > 65535:
		return NetworkManager.DEFAULT_PORT
	return p


func _update_friendly_fire_text(enabled: bool) -> void:
	friendly_fire_toggle.text = "Friendly Fire (PvP): %s" % ("ON" if enabled else "OFF")


func _on_host_pressed() -> void:
	var port := _parse_port(host_port_input.text)
	host_port_input.text = str(port)
	var err := NetworkManager.host_game(port, true)
	if err != OK:
		status_label.text = "Failed to host on port %d (port already in use?)." % port
		return
	_show_host_room(port)


func _on_join_pressed() -> void:
	var ip := join_ip_input.text.strip_edges()
	if ip.is_empty():
		status_label.text = "Please enter a valid Host IP address."
		return
	var port := _parse_port(join_port_input.text)
	join_port_input.text = str(port)
	var err := NetworkManager.join_game(ip, port)
	if err != OK:
		status_label.text = "Failed to connect to %s:%d." % [ip, port]
		return
	_show_client_room(false)


func _on_friendly_fire_toggled(toggled_on: bool) -> void:
	if NetworkManager.is_host():
		NetworkManager.set_friendly_fire(toggled_on)
		_update_friendly_fire_text(toggled_on)


func _on_start_match_pressed() -> void:
	if SoundManager:
		SoundManager.stop_music()
	if not NetworkManager.request_start_match():
		status_label.text = "Waiting for Player 2 to connect first."


func _on_back_pressed() -> void:
	if NetworkManager.is_online():
		NetworkManager.leave_session(true)
		_show_mode_select("Disconnected.")
	else:
		emit_signal("closed")


func _on_peer_joined(_peer_id: int) -> void:
	if NetworkManager.is_host():
		p2_slot_label.text = "Player 2 (Blue): CONNECTED"
		start_match_button.disabled = false
		status_label.text = "Player 2 joined! Ready to start."
		if SoundManager:
			SoundManager.play_sfx("ui17_player_joined")


func _on_peer_left(_peer_id: int, reason: String) -> void:
	if NetworkManager.is_host():
		p2_slot_label.text = "Player 2 (Blue): Waiting for player..."
		start_match_button.disabled = true
		status_label.text = reason if reason != "" else "Player 2 left the lobby."


func _on_connection_succeeded() -> void:
	_show_client_room(true)
	if SoundManager:
		SoundManager.play_sfx("ui17_player_joined")


func _on_connection_failed(reason: String) -> void:
	_show_mode_select(reason)


func _on_lobby_settings_updated(ff_enabled: bool) -> void:
	friendly_fire_toggle.set_pressed_no_signal(ff_enabled)
	_update_friendly_fire_text(ff_enabled)


func _on_upnp_status_changed(status_text: String) -> void:
	if upnp_label:
		upnp_label.text = status_text


func _on_public_ip_updated(ip: String) -> void:
	_refresh_my_ip_display(ip)


func _refresh_my_ip_display(pub_ip: String) -> void:
	if not my_ip_label:
		return
	var lan_ips := NetworkManager.get_local_ipv4_addresses()
	var lan_text := lan_ips[0] if not lan_ips.is_empty() else "127.0.0.1"
	var internet_text := pub_ip if pub_ip != "" else "Unavailable"
	if pub_ip == "" and NetworkManager._ip_http != null:
		internet_text = "Looking up..."
	my_ip_label.text = "Internet IP: %s   |   LAN IP: %s" % [internet_text, lan_text]


func _on_copy_ip_pressed() -> void:
	var ip_to_copy := NetworkManager.public_ip
	if ip_to_copy == "":
		var lan_ips := NetworkManager.get_local_ipv4_addresses()
		ip_to_copy = lan_ips[0] if not lan_ips.is_empty() else "127.0.0.1"
	DisplayServer.clipboard_set(ip_to_copy)
	copy_ip_button.text = "Copied!"
	status_label.text = "Copied %s to clipboard." % ip_to_copy
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = 1.5
	timer.timeout.connect(func():
		if is_instance_valid(copy_ip_button):
			copy_ip_button.text = "Copy IP"
		timer.queue_free()
	)
	add_child(timer)
	timer.start()
