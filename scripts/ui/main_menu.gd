extends Control

signal start_game
signal show_options
signal quit_game

func _ready():
	# Connect button signals
	$VBoxContainer/StartGameButton.connect("pressed", _on_start_game_pressed)
	$VBoxContainer/OnlineButton.connect("pressed", _on_online_pressed)
	$VBoxContainer/OptionsButton.connect("pressed", _on_options_pressed)
	$VBoxContainer/QuitButton.connect("pressed", _on_quit_pressed)

	var sound_manager = get_node("/root/SoundManager")
	for button in [$VBoxContainer/StartGameButton, $VBoxContainer/OnlineButton, $VBoxContainer/OptionsButton, $VBoxContainer/QuitButton]:
		sound_manager.wire_button(button)

	# Show disconnect notice if returning from an online session
	var notice_label = $VBoxContainer.get_node_or_null("NoticeLabel")
	if notice_label and NetworkManager:
		var reason = NetworkManager.consume_disconnect_reason()
		if reason != "":
			notice_label.text = reason
			notice_label.visible = true

	# Start background music
	sound_manager.play_music("menu")

func _on_start_game_pressed():
	if NetworkManager and NetworkManager.is_online():
		NetworkManager.shutdown()
	# Stop the music when starting the game
	get_node("/root/SoundManager").stop_music()
	# Call GameManager directly instead of emitting a signal
	GameManager.start_game()
	# emit_signal("start_game") # No longer needed

func _on_online_pressed():
	var notice_label = $VBoxContainer.get_node_or_null("NoticeLabel")
	if notice_label:
		notice_label.visible = false
	var sound_manager = get_node("/root/SoundManager")
	sound_manager.play_sfx("ui04_options_open")
	var lobby = load("res://scenes/ui/online_lobby.tscn").instantiate()
	add_child(lobby)
	lobby.connect("closed", func():
		sound_manager.play_sfx("ui05_options_close")
		lobby.queue_free()
	)

func _on_options_pressed():
	emit_signal("show_options")
	var sound_manager = get_node("/root/SoundManager")
	sound_manager.play_sfx("ui04_options_open")

	# Create and show options menu
	var options_menu = load("res://scenes/ui/options_menu.tscn").instantiate()
	add_child(options_menu)
	options_menu.connect("closed", func():
		sound_manager.play_sfx("ui05_options_close")
		options_menu.queue_free()
	)

func _on_quit_pressed():
	emit_signal("quit_game")
	get_tree().quit()
