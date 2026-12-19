extends Control

signal restart
signal main_menu

@onready var score_label = $VBoxContainer/ScoreLabel
@onready var high_score_label = $VBoxContainer/HighScoreLabel


func _ready():
	# Set score values
	var score_manager = get_node("/root/ScoreManager")
	var is_online = NetworkManager != null and NetworkManager.is_online()
	var final_score = 0
	if is_online:
		var p1_score = score_manager.get_score(1)
		var p2_score = score_manager.get_score(2)
		final_score = score_manager.get_score(NetworkManager.get_local_player_index())
		if score_label:
			score_label.text = "P1: %d   |   P2: %d" % [p1_score, p2_score]
		if NetworkManager.is_client():
			$VBoxContainer/RestartButton.disabled = true
			$VBoxContainer/RestartButton.text = "Waiting for Host..."
			$VBoxContainer/MainMenuButton.text = "Leave Match"
		else:
			$VBoxContainer/RestartButton.text = "Play Again (Both)"
			$VBoxContainer/MainMenuButton.text = "End Session"
	else:
		for s in score_manager.scores.values():
			if s > final_score:
				final_score = s
	
	var qualifies = false
	if score_manager.high_scores.size() < score_manager.MAX_HIGH_SCORES:
		qualifies = true
	else:
		for i in range(1, score_manager.high_scores.size()): # skip David at 0
			if final_score > score_manager.high_scores[i].score:
				qualifies = true
				break
				
	if qualifies:
		$VBoxContainer/NameEntry.show()
		$VBoxContainer/SubmitNameButton.show()
		$VBoxContainer/SubmitNameButton.connect("pressed", _on_submit_name_pressed.bind(final_score))
	
	# Connect button signals
	$VBoxContainer/RestartButton.connect("pressed", _on_restart_pressed)
	$VBoxContainer/MainMenuButton.connect("pressed", _on_main_menu_pressed)
	$VBoxContainer/NameEntry.connect("text_changed", _on_name_text_changed)

	var sound_manager = get_node("/root/SoundManager")
	sound_manager.wire_button($VBoxContainer/RestartButton)
	sound_manager.wire_button($VBoxContainer/MainMenuButton)
	sound_manager.wire_button($VBoxContainer/SubmitNameButton)

	# Play game over music
	sound_manager.play_music("game_over")
	
	# Animate the game over screen
	modulate = Color(1, 1, 1, 0)  # Start transparent
	var tween = create_tween()
	tween.tween_property(self, "modulate", Color(1, 1, 1, 1), 1.0)

func _on_restart_pressed():
	get_node("/root/SoundManager").play_sfx("ui15_play_again")
	emit_signal("restart")

func _on_main_menu_pressed():
	get_node("/root/SoundManager").play_sfx("ui16_main_menu")
	emit_signal("main_menu")

func _on_name_text_changed(_new_text: String):
	get_node("/root/SoundManager").play_sfx("ui13_name_keystroke")

func _on_submit_name_pressed(final_score):
	var player_name = $VBoxContainer/NameEntry.text.strip_edges()
	if player_name == "":
		player_name = "Anonymous"
	var score_manager = get_node("/root/ScoreManager")
	var sound_manager = get_node("/root/SoundManager")
	var submitted = score_manager.try_submit_high_score(final_score, player_name)
	sound_manager.play_sfx("ui14_submit_confirm")
	if submitted:
		sound_manager.play_sfx("ui18_high_score")
	$VBoxContainer/NameEntry.hide()
	$VBoxContainer/SubmitNameButton.hide()
	# Optionally, refresh the high score display here
