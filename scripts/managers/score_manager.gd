extends Node

# Signals
signal score_changed(player_index: int, new_score: int)
signal high_score_changed(new_high_score)
signal lives_changed(player_index: int, new_lives: int)
signal bonus_awarded(player_index: int, bonus_amount: int, bonus_type: String, world_position: Vector2)  # NEW with world position
signal score_popup_requested(player_index: int, points_amount: int, world_position: Vector2)

const DEFAULT_LIVES := 3
const MAX_HIGH_SCORES := 5
const EXTRA_LIFE_STEP := 20000
const EGG_POINT_SEQUENCE := [250, 500, 750, 1000]
const AIR_CATCH_BONUS := 500

# Properties
var scores = {}
var lives = {}
var high_scores = [
	{"name": "David Lacassagne", "score": 999_999_999}
]
var max_lives = 5
# Track last score threshold for extra life per player
var last_life_score = {}
# Track consecutive eggs collected per player during the current wave (250->500->750->1000)
var egg_streaks = {}

func _ready():
	load_high_scores()

func try_submit_high_score(player_score: int, player_name: String) -> bool:
	# Always keep David at the top
	if player_name == "David Lacassagne":
		return false

	# Add new score and sort
	high_scores.append({"name": player_name, "score": player_score})

	# Sort: David always first, then by score descending
	high_scores.sort_custom(func(a, b):
		if a.name == "David Lacassagne":
			return true
		if b.name == "David Lacassagne":
			return false
		return a.score > b.score
	)

	# Limit to top MAX_HIGH_SCORES
	if high_scores.size() > MAX_HIGH_SCORES:
		high_scores = high_scores.slice(0, MAX_HIGH_SCORES)

	save_high_scores()
	return true

func save_high_scores():
	var save_file = FileAccess.open("user://high_scores.save", FileAccess.WRITE)
	if save_file:
		save_file.store_var(high_scores)

func load_high_scores():
	if FileAccess.file_exists("user://high_scores.save"):
		var save_file = FileAccess.open("user://high_scores.save", FileAccess.READ)
		if save_file:
			high_scores = save_file.get_var()
	# Always ensure David is at the top
	if not high_scores or high_scores[0].name != "David Lacassagne":
		high_scores.insert(0, {"name": "David Lacassagne", "score": 999_999_999})
	# Limit to MAX_HIGH_SCORES
	if high_scores.size() > MAX_HIGH_SCORES:
		high_scores = high_scores.slice(0, MAX_HIGH_SCORES)

func add_score(player_index: int, points_to_add: int):
	if not scores.has(player_index):
		scores[player_index] = 0
	if not lives.has(player_index):
		lives[player_index] = DEFAULT_LIVES
	if not last_life_score.has(player_index):
		last_life_score[player_index] = 0

	scores[player_index] += points_to_add
	emit_signal("score_changed", player_index, scores[player_index])
	SoundManager.play_sfx("fb01_score_tick")

	# Award extra life every EXTRA_LIFE_STEP (20,000) points, up to max_lives
	var prev_threshold = last_life_score[player_index]
	var new_threshold = int(scores[player_index] / EXTRA_LIFE_STEP)
	if new_threshold > int(prev_threshold / EXTRA_LIFE_STEP):
		if lives[player_index] < max_lives:
			lives[player_index] += 1
			emit_signal("lives_changed", player_index, lives[player_index])
			SoundManager.play_sfx("fb03_extra_life")
			if NetworkManager and NetworkManager.is_host():
				NetworkManager.broadcast_sfx("fb03_extra_life")
		last_life_score[player_index] = new_threshold * EXTRA_LIFE_STEP

	if NetworkManager and NetworkManager.is_host():
		NetworkManager.broadcast_score_and_lives(player_index, scores[player_index], lives[player_index])

	update_high_scores(player_index)

func update_high_scores(player_index):
	var player_score = scores[player_index]
	var player_name = "Player %d" % player_index

	# Remove any existing entry for this player (except David)
	high_scores = high_scores.filter(func(entry): return entry.name != player_name)

	# Add this player's score if it's not the joke entry
	if player_name != "David Lacassagne":
		high_scores.append({"name": player_name, "score": player_score})

	# Sort descending, keep David at the top
	high_scores.sort_custom(func(a, b):
		if a.name == "David Lacassagne":
			return true
		if b.name == "David Lacassagne":
			return false
		return a.score > b.score
	)

	# Limit to top MAX_HIGH_SCORES (including David)
	if high_scores.size() > MAX_HIGH_SCORES:
		high_scores = high_scores.slice(0, MAX_HIGH_SCORES)

func reset_score(player_index: int):
	scores[player_index] = 0
	emit_signal("score_changed", player_index, 0)

func lose_life(player_index: int):
	if not lives.has(player_index):
		lives[player_index] = DEFAULT_LIVES
	lives[player_index] -= 1
	emit_signal("lives_changed", player_index, lives[player_index])
	SoundManager.play_sfx("fb04_life_lost")
	if NetworkManager and NetworkManager.is_host():
		NetworkManager.broadcast_score_and_lives(player_index, get_score(player_index), lives[player_index])
		NetworkManager.broadcast_sfx("fb04_life_lost")

	# Only trigger game over if ALL active players have no lives left
	if lives[player_index] <= 0:
		GameLog.debug("[DEBUG] ScoreManager: Player %d has no lives left" % player_index)
		
		# Get all active players from GameManager instead of just lives.keys()
		var game_manager = get_node_or_null("/root/GameManager")
		if not game_manager:
			return
			
		var any_players_alive = false
		for player in game_manager.player_nodes:
			if player and is_instance_valid(player):
				var other_player_index = player.player_index
				if other_player_index != player_index:
					var other_player_lives = get_lives(other_player_index)
					if other_player_lives > 0:
						any_players_alive = true
						GameLog.debug("[DEBUG] ScoreManager: Player %d still has %d lives" % [other_player_index, other_player_lives])
						break

		if not any_players_alive:
			GameLog.debug("[DEBUG] ScoreManager: All players are out of lives, triggering game over")
			if NetworkManager and NetworkManager.is_host():
				NetworkManager.broadcast_game_over(get_score(1), get_score(2))
			game_manager.game_over()

func gain_life(player_index: int):
	if not lives.has(player_index):
		lives[player_index] = DEFAULT_LIVES
	if lives[player_index] < max_lives:
		lives[player_index] += 1
		emit_signal("lives_changed", player_index, lives[player_index])
		SoundManager.play_sfx("fb03_extra_life")

func reset_lives(player_index: int):
	lives[player_index] = DEFAULT_LIVES
	emit_signal("lives_changed", player_index, DEFAULT_LIVES)

func get_score(player_index: int) -> int:
	return scores.get(player_index, 0)

func get_lives(player_index: int) -> int:
	return lives.get(player_index, DEFAULT_LIVES)

func claim_next_egg_points(player_index: int) -> int:
	# Classic Joust escalating egg sequence: 250 -> 500 -> 750 -> 1000 (capped).
	var count: int = int(egg_streaks.get(player_index, 0))
	var idx := mini(count, EGG_POINT_SEQUENCE.size() - 1)
	egg_streaks[player_index] = count + 1
	return EGG_POINT_SEQUENCE[idx]

func reset_egg_streaks() -> void:
	egg_streaks.clear()

func emit_score_popup(player_index: int, points_amount: int, world_position: Vector2) -> void:
	if points_amount > 0:
		emit_signal("score_popup_requested", player_index, points_amount, world_position)
		if NetworkManager and NetworkManager.is_host():
			NetworkManager.broadcast_score_popup(player_index, points_amount, world_position, false, "")

func add_bonus_score(player_index: int, bonus_amount: int, bonus_type: String = "", world_position: Vector2 = Vector2.ZERO):
	if not scores.has(player_index):
		scores[player_index] = 0
	scores[player_index] += bonus_amount
	emit_signal("score_changed", player_index, scores[player_index])
	var sfx = "eg09_air_catch_bonus" if bonus_type == "Air Catch" else "fb02_bonus_pop"
	SoundManager.play_sfx(sfx)
	emit_signal("bonus_awarded", player_index, bonus_amount, bonus_type, world_position)
	if NetworkManager and NetworkManager.is_host():
		NetworkManager.broadcast_score_and_lives(player_index, scores[player_index], get_lives(player_index))
		NetworkManager.broadcast_score_popup(player_index, bonus_amount, world_position, true, bonus_type)
		NetworkManager.broadcast_sfx(sfx)
	GameLog.info("[ScoreManager] Player %d awarded %d bonus points (%s) at %s" % [player_index, bonus_amount, bonus_type, world_position])

func apply_remote_state(player_index: int, new_score: int, new_lives: int) -> void:
	scores[player_index] = new_score
	lives[player_index] = new_lives
	emit_signal("score_changed", player_index, new_score)
	emit_signal("lives_changed", player_index, new_lives)

func reset_all_players():
	# Reset all existing player data
	for player_index in scores.keys():
		scores[player_index] = 0
		lives[player_index] = DEFAULT_LIVES
		last_life_score[player_index] = 0
		emit_signal("score_changed", player_index, 0)
		emit_signal("lives_changed", player_index, DEFAULT_LIVES)
	
	# Also clear the dictionaries completely for a fresh start
	scores.clear()
	lives.clear()
	last_life_score.clear()
	egg_streaks.clear()
	
	GameLog.debug("[DEBUG] ScoreManager: All players reset")
