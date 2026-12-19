extends Area2D

func _ready():
	# Add to hazards group for easy access
	add_to_group("hazards")
	SoundManager.play_loop("lava_ambient", "hz01_lava_ambient")

	connect("body_entered", _on_body_entered)

func _exit_tree():
	SoundManager.stop_loop("lava_ambient")

func _on_body_entered(body):
	if body.is_in_group("players"):
		SoundManager.play_sfx("hz02_lava_player_sizzle")
		body.die()
	elif body.is_in_group("enemies") and body.has_method("defeat"):
		SoundManager.play_sfx("hz03_lava_enemy_sizzle")
		# Hazard kill: convert to egg but don't award score. player_index is
		# required by defeat() and is only used for scoring (lava is not a
		# player kill).
		body.defeat(1, false)
