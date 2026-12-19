extends Control

signal resume
signal options
signal quit

func _ready():
	# Connect button signals
	$VBoxContainer/ResumeButton.connect("pressed", _on_resume_pressed)
	$VBoxContainer/OptionsButton.connect("pressed", _on_options_pressed)
	$VBoxContainer/QuitButton.connect("pressed", _on_quit_pressed)

	var sound_manager = get_node("/root/SoundManager")
	for button in [$VBoxContainer/ResumeButton, $VBoxContainer/OptionsButton, $VBoxContainer/QuitButton]:
		sound_manager.wire_button(button)

	if NetworkManager and NetworkManager.is_online():
		$VBoxContainer/QuitButton.text = "Leave Match"

func _on_resume_pressed():
	emit_signal("resume")

func _on_options_pressed():
	emit_signal("options")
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
	get_node("/root/SoundManager").play_sfx("ui10_quit_menu")
	emit_signal("quit")
