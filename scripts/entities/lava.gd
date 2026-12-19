extends Area2D

func _ready():
	# Add to hazards group for easy access
	add_to_group("hazards")
	# Detect players (layer 1 = 1), enemies (layer 3 = 4), and eggs (layer 4 = 8).
	set_collision_mask_value(1, true)
	set_collision_mask_value(3, true)
	set_collision_mask_value(4, true)
	SoundManager.play_loop("lava_ambient", "hz01_lava_ambient")

	connect("body_entered", _on_body_entered)

func _exit_tree():
	SoundManager.stop_loop("lava_ambient")

func _on_body_entered(body):
	if NetworkManager and NetworkManager.is_client():
		return
	if body.is_in_group("players"):
		SoundManager.play_sfx("hz02_lava_player_sizzle")
		body.die()
	elif body.is_in_group("enemies"):
		SoundManager.play_sfx("hz03_lava_enemy_sizzle")
		# Lava kills enemies instantly and destroys eggs completely.
		if body.has_method("kill_in_lava"):
			body.kill_in_lava()
		else:
			body.queue_free()
