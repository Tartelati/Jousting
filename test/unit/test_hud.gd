extends GutTest
# ============================================================
# Unit tests for the Atari ST HUD layout, wave banners,
# survival bonus banner, and yellow pixel score popups.
# ============================================================

const HudScene = preload("res://scenes/ui/hud.tscn")
const WaveManagerScript = preload("res://scripts/managers/wave_manager.gd")


func test_hud_has_no_top_wave_label_and_styles_yellow_pixel_score():
	var hud := HudScene.instantiate()
	add_child_autofree(hud)

	assert_null(hud.get_node_or_null("MarginContainer/VBoxContainer/TopRow/WaveLabel"), "top Wave: 1 header removed")
	var score_lbl: Label = hud.get_node("P1HudScore/ScoreLabel")
	assert_not_null(score_lbl.get_theme_font("font"), "P1 score uses custom pixel font")
	assert_eq(score_lbl.get_theme_color("font_color"), hud.ARCADE_YELLOW, "P1 score uses arcade yellow")


func test_wave_banner_lines_match_atari_st_wording():
	var hud := HudScene.instantiate()
	add_child_autofree(hud)

	var w1: Dictionary = hud.get_wave_banner_lines(1)
	assert_eq(w1["title"], "WAVE  1")
	assert_eq(w1["subtitle"], "PREPARE TO JOUST")
	assert_true(w1["buzzard_bait"])

	var w2: Dictionary = hud.get_wave_banner_lines(2)
	assert_eq(w2["title"], "WAVE  2")
	assert_eq(w2["subtitle"], "SURVIVAL WAVE")
	assert_false(w2["buzzard_bait"])

	var w3: Dictionary = hud.get_wave_banner_lines(3)
	assert_eq(w3["title"], "WAVE  3")
	assert_eq(w3["subtitle"], "")

	var w5: Dictionary = hud.get_wave_banner_lines(5)
	assert_eq(w5["title"], "WAVE  5")
	assert_eq(w5["subtitle"], "EGG WAVE")

	var w8: Dictionary = hud.get_wave_banner_lines(8)
	assert_eq(w8["title"], "WAVE  8")
	assert_eq(w8["subtitle"], "PTERODACTYL WAVE")
	assert_eq(w8["extra"], "BEWARE OF THE UNBEATABLE? PTERODACTYL")


func test_wave_1_banner_shows_immediately_and_delays_buzzard_bait():
	var hud := HudScene.instantiate()
	add_child_autofree(hud)

	hud._on_wave_started(1)
	var box: Control = hud.get_node("WaveBannerBox")
	var title: Label = hud.get_node("WaveBannerBox/WaveTitleLabel")
	var sub: Label = hud.get_node("WaveBannerBox/WaveSubtitleLabel")
	var bait: Label = hud.get_node("BuzzardBaitLabel")

	assert_true(box.visible, "Wave 1 banner visible immediately")
	assert_eq(title.text, "WAVE  1")
	assert_eq(sub.text, "PREPARE TO JOUST")
	assert_false(bait.visible, "BUZZARD BAIT! is delayed after PREPARE TO JOUST")


func test_survival_bonus_banner_and_score_popup():
	var hud := HudScene.instantiate()
	add_child_autofree(hud)

	hud.show_survival_bonus(3000)
	var surv: Label = hud.get_node("SurvivalBonusLabel")
	assert_true(surv.visible)
	assert_eq(surv.text, "COLLECT 3000 SURVIVAL POINTS")
	assert_eq(surv.get_theme_color("font_color"), hud.ARCADE_YELLOW)

	var before := hud.get_child_count()
	hud.show_score_popup(500, Vector2(300, 250))
	assert_eq(hud.get_child_count(), before + 1, "floating score popup added")
	var popup: Label = hud.get_child(hud.get_child_count() - 1) as Label
	assert_eq(popup.text, "500")
	assert_eq(popup.get_theme_font_size("font_size"), 16, "floating score popup uses crisp 16px pixel size")
	assert_eq(popup.get_theme_color("font_color"), hud.ARCADE_YELLOW)

	# Air-catch bonus popup should render in bright arcade green.
	hud._on_bonus_awarded(1, 100, "Air Catch", Vector2(320, 220))
	var air_popup: Label = hud.get_child(hud.get_child_count() - 1) as Label
	assert_eq(air_popup.text, "100")
	assert_eq(air_popup.get_theme_color("font_color"), hud.ARCADE_GREEN, "Air Catch bonus popup is green")


func test_setup_wave_manager_connection_is_idempotent():
	var hud := HudScene.instantiate()
	add_child_autofree(hud)
	var wm := Node.new()
	wm.set_script(WaveManagerScript)
	add_child_autofree(wm)

	hud.setup_wave_manager_connection(wm)
	hud.setup_wave_manager_connection(wm)
	assert_true(wm.is_connected("wave_started", hud._on_wave_started))
	assert_true(wm.is_connected("survival_bonus_awarded", hud._on_survival_bonus_awarded))
