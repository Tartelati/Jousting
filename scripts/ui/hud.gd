extends Control

const ArcadeFont = preload("res://scripts/ui/arcade_font.gd")

const ARCADE_YELLOW := Color(1.0, 0.94, 0.23, 1.0)
const ARCADE_GREEN := Color(0.24, 0.96, 0.36, 1.0)
const ARCADE_WHITE := Color(1.0, 1.0, 1.0, 1.0)

# Wave 1 banner timing (Atari ST layout):
#   0.0s -> "WAVE  1" / "PREPARE TO JOUST"
#   1.5s -> "BUZZARD BAIT!" pops in lower down + SFX sting
#   3.8s -> all lines snap off cleanly as enemies materialize
const WAVE1_BAIT_DELAY := 1.5
const WAVE1_BANNER_DURATION := 3.8
const NORMAL_BANNER_DURATION := 2.2
const SURVIVAL_BANNER_DURATION := 2.2
const POPUP_DURATION := 0.85

# Dictionaries to hold references for each player's HUD elements
var score_labels := {}
var lives_containers := {}
var life_indicators := {}

# Retro Atari ST banner labels (built in _ready, snapped visible/hidden cleanly)
var _wave_banner_box: VBoxContainer
var _wave_title_label: Label
var _wave_subtitle_label: Label
var _wave_extra_label: Label
var _buzzard_bait_label: Label
var _survival_bonus_label: Label
var _banner_token: int = 0
var _survival_token: int = 0

var _pixel_font_hud: FontFile
var _pixel_font_banner: FontFile
var _pixel_font_popup: FontFile


func _ready():
	_pixel_font_hud = ArcadeFont.get_font(2)
	_pixel_font_banner = ArcadeFont.get_font(2)
	_pixel_font_popup = ArcadeFont.get_font(2)

	# Dynamically find all player HUD containers (P1HudLives, P2HudLives, etc.)
	for i in range(1, 5):
		var lives_path = "P%dHudLives/LivesContainer" % i
		var score_path = "P%dHudScore/ScoreLabel" % i
		if has_node(lives_path):
			lives_containers[i] = get_node(lives_path)
			life_indicators[i] = []
			for child in lives_containers[i].get_children():
				if child is TextureRect:
					child.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
					life_indicators[i].append(child)
			life_indicators[i].sort_custom(func(a, b): return a.name < b.name)
		if has_node(score_path):
			var lbl: Label = get_node(score_path)
			_apply_arcade_label_style(lbl, _pixel_font_hud, 16, ARCADE_YELLOW, true)
			score_labels[i] = lbl

	_build_wave_banners()

	# Connect to ScoreManager signals
	if not ScoreManager.is_connected("score_changed", _on_score_changed):
		ScoreManager.connect("score_changed", _on_score_changed)
	if not ScoreManager.is_connected("lives_changed", _on_lives_changed):
		ScoreManager.connect("lives_changed", _on_lives_changed)
	if not ScoreManager.is_connected("bonus_awarded", _on_bonus_awarded):
		ScoreManager.connect("bonus_awarded", _on_bonus_awarded)
	if ScoreManager.has_signal("score_popup_requested") and not ScoreManager.is_connected("score_popup_requested", _on_score_popup_requested):
		ScoreManager.connect("score_popup_requested", _on_score_popup_requested)

	# Initialize HUD for all players
	for i in score_labels.keys():
		_on_score_changed(i, ScoreManager.get_score(i))
	for i in life_indicators.keys():
		_on_lives_changed(i, ScoreManager.get_lives(i))


func _apply_arcade_label_style(label: Label, font: FontFile, font_size: int, color: Color, with_outline: bool = false) -> void:
	label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if with_outline:
		label.add_theme_color_override("font_outline_color", Color.BLACK)
		label.add_theme_constant_override("outline_size", 2)


func _build_wave_banners() -> void:
	# Centered horizontally in the black gap below platform1 (~y=168) and above
	# platform5 (~y=361), matching the Atari ST Joust layout.
	_wave_banner_box = VBoxContainer.new()
	_wave_banner_box.name = "WaveBannerBox"
	_wave_banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_banner_box.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_wave_banner_box.offset_top = 196.0
	_wave_banner_box.offset_bottom = 290.0
	_wave_banner_box.add_theme_constant_override("separation", 6)
	_wave_banner_box.visible = false
	add_child(_wave_banner_box)

	_wave_title_label = Label.new()
	_wave_title_label.name = "WaveTitleLabel"
	_wave_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_arcade_label_style(_wave_title_label, _pixel_font_banner, 16, ARCADE_WHITE)
	_wave_banner_box.add_child(_wave_title_label)

	_wave_subtitle_label = Label.new()
	_wave_subtitle_label.name = "WaveSubtitleLabel"
	_wave_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_arcade_label_style(_wave_subtitle_label, _pixel_font_banner, 16, ARCADE_WHITE)
	_wave_banner_box.add_child(_wave_subtitle_label)

	_wave_extra_label = Label.new()
	_wave_extra_label.name = "WaveExtraLabel"
	_wave_extra_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_arcade_label_style(_wave_extra_label, _pixel_font_banner, 16, ARCADE_WHITE)
	_wave_extra_label.visible = false
	_wave_banner_box.add_child(_wave_extra_label)

	# "BUZZARD BAIT!" sits ~2-3 line heights lower, right above platform5.
	_buzzard_bait_label = Label.new()
	_buzzard_bait_label.name = "BuzzardBaitLabel"
	_buzzard_bait_label.text = "BUZZARD BAIT!"
	_buzzard_bait_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_buzzard_bait_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_buzzard_bait_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_buzzard_bait_label.offset_top = 304.0
	_buzzard_bait_label.offset_bottom = 330.0
	_apply_arcade_label_style(_buzzard_bait_label, _pixel_font_banner, 16, ARCADE_WHITE)
	_buzzard_bait_label.visible = false
	add_child(_buzzard_bait_label)

	# Survival bonus banner sits in bright yellow between platform5 and GroundBase.
	_survival_bonus_label = Label.new()
	_survival_bonus_label.name = "SurvivalBonusLabel"
	_survival_bonus_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_survival_bonus_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_survival_bonus_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_survival_bonus_label.offset_top = 432.0
	_survival_bonus_label.offset_bottom = 458.0
	_apply_arcade_label_style(_survival_bonus_label, _pixel_font_banner, 16, ARCADE_YELLOW)
	_survival_bonus_label.visible = false
	add_child(_survival_bonus_label)


func setup_wave_manager_connection(wave_manager: Node) -> void:
	if wave_manager == null or not is_instance_valid(wave_manager):
		return
	if not wave_manager.is_connected("wave_started", _on_wave_started):
		wave_manager.connect("wave_started", _on_wave_started)
	if wave_manager.has_signal("survival_bonus_awarded") and not wave_manager.is_connected("survival_bonus_awarded", _on_survival_bonus_awarded):
		wave_manager.connect("survival_bonus_awarded", _on_survival_bonus_awarded)


func show_player_hud(player_index: int):
	var lives_node_name = "P%dHudLives" % player_index
	var score_node_name = "P%dHudScore" % player_index
	if has_node(lives_node_name):
		get_node(lives_node_name).visible = true
	if has_node(score_node_name):
		get_node(score_node_name).visible = true


func update_lives(player_index: int, lives: int):
	if life_indicators.has(player_index):
		for i in range(life_indicators[player_index].size()):
			life_indicators[player_index][i].visible = i < lives


func update_score(player_index: int, score: int):
	if score_labels.has(player_index):
		score_labels[player_index].text = str(score)


func show_score_popup(points_amount: int, world_position: Vector2 = Vector2.ZERO, color: Color = ARCADE_YELLOW) -> void:
	if points_amount <= 0:
		return
	var popup := Label.new()
	popup.text = str(points_amount)
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_arcade_label_style(popup, _pixel_font_popup, 16, color, true)

	var screen_position := world_position
	if world_position != Vector2.ZERO:
		var viewport := get_viewport()
		if viewport:
			screen_position = viewport.get_canvas_transform() * world_position
		var text_w := float(popup.text.length() * ArcadeFont.GLYPH_W * 2)
		screen_position.x -= text_w * 0.5
		screen_position.y -= 24.0
	else:
		screen_position = Vector2(380.0, 260.0)

	popup.position = screen_position.round()
	add_child(popup)

	# Authentic crisp hold, then instant snap-off (child Timer frees cleanly with popup).
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = POPUP_DURATION
	timer.autostart = true
	timer.timeout.connect(popup.queue_free)
	popup.add_child(timer)


func show_bonus_text(player_index: int, bonus_amount: int, world_position: Vector2 = Vector2.ZERO, bonus_type: String = ""):
	var popup_color := ARCADE_GREEN if bonus_type == "Air Catch" else ARCADE_YELLOW
	show_score_popup(bonus_amount, world_position, popup_color)
	GameLog.debug("[HUD] Showing score popup for Player %d: %d (%s) at world pos %s" % [player_index, bonus_amount, bonus_type, world_position])


func get_wave_banner_lines(wave_number: int) -> Dictionary:
	# Returns {title, subtitle, extra, buzzard_bait} matching the Atari ST layout.
	var title := "WAVE  %d" % wave_number
	var subtitle := ""
	var extra := ""
	var buzzard_bait := false

	if wave_number == 1:
		subtitle = "PREPARE TO JOUST"
		buzzard_bait = true
	elif wave_number > 0 and wave_number % 5 == 0:
		subtitle = "EGG WAVE"
	elif wave_number == 2 or (wave_number > 2 and wave_number % 5 == 2):
		subtitle = "SURVIVAL WAVE"
	elif wave_number >= 8 and (wave_number - 8) % 5 == 0:
		subtitle = "PTERODACTYL WAVE"
		extra = "BEWARE OF THE UNBEATABLE? PTERODACTYL"

	return {
		"title": title,
		"subtitle": subtitle,
		"extra": extra,
		"buzzard_bait": buzzard_bait,
	}


func _start_hud_timer(duration: float, callback: Callable) -> void:
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = duration
	timer.autostart = true
	timer.timeout.connect(func():
		callback.call()
		timer.queue_free()
	)
	add_child(timer)


func show_survival_bonus(bonus_amount: int) -> void:
	_survival_token += 1
	var token := _survival_token
	_survival_bonus_label.text = "COLLECT %d SURVIVAL POINTS" % bonus_amount
	_survival_bonus_label.visible = true
	SoundManager.play_sfx("fb10_survival_bonus")

	_start_hud_timer(SURVIVAL_BANNER_DURATION, func():
		if _survival_token == token:
			_survival_bonus_label.visible = false
	)


# Signal handlers
func _on_score_changed(player_index: int, new_score: int):
	update_score(player_index, new_score)


func _on_lives_changed(player_index: int, new_lives: int):
	update_lives(player_index, new_lives)


func _on_wave_started(wave_number: int):
	_banner_token += 1
	var token := _banner_token
	var lines := get_wave_banner_lines(wave_number)

	_wave_title_label.text = lines["title"]
	_wave_subtitle_label.text = lines["subtitle"]
	_wave_subtitle_label.visible = lines["subtitle"] != ""
	_wave_extra_label.text = lines["extra"]
	_wave_extra_label.visible = lines["extra"] != ""
	_wave_banner_box.visible = true
	_buzzard_bait_label.visible = false

	var duration := WAVE1_BANNER_DURATION if lines["buzzard_bait"] else NORMAL_BANNER_DURATION

	if lines["buzzard_bait"]:
		_start_hud_timer(WAVE1_BAIT_DELAY, func():
			if _banner_token == token:
				_buzzard_bait_label.visible = true
				SoundManager.play_sfx("fb09_buzzard_bait")
		)

	_start_hud_timer(duration, func():
		if _banner_token == token:
			_wave_banner_box.visible = false
			_buzzard_bait_label.visible = false
	)


func _on_bonus_awarded(player_index: int, bonus_amount: int, bonus_type: String, world_position: Vector2 = Vector2.ZERO):
	show_bonus_text(player_index, bonus_amount, world_position, bonus_type)


func _on_score_popup_requested(_player_index: int, points_amount: int, world_position: Vector2):
	show_score_popup(points_amount, world_position)


func _on_survival_bonus_awarded(bonus_points: int):
	show_survival_bonus(bonus_points)
