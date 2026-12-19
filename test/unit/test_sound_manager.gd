extends GutTest
# ============================================================
# Unit tests for the centralized SoundManager and the
# Options-menu SFX style selector (Normal / Mouth).
# ============================================================

const CFG_PATH := "user://audio_settings.cfg"
const OptionsMenuScene := preload("res://scenes/ui/options_menu.tscn")

var _cfg_existed := false
var _cfg_bytes := PackedByteArray()
var _orig_pack := "normal"
var _orig_master := 1.0
var _orig_music := 0.8
var _orig_sfx := 1.0

func before_each():
	_cfg_existed = FileAccess.file_exists(CFG_PATH)
	if _cfg_existed:
		_cfg_bytes = FileAccess.get_file_as_bytes(CFG_PATH)
	_orig_pack = SoundManager.sfx_pack
	_orig_master = SoundManager.master_volume
	_orig_music = SoundManager.music_volume
	_orig_sfx = SoundManager.sfx_volume
	SoundManager.sfx_pack = "normal"

func after_each():
	# Restore in-memory state and the original settings file so tests do not
	# alter a real player's saved preferences.
	SoundManager.sfx_pack = _orig_pack
	SoundManager.master_volume = _orig_master
	SoundManager.music_volume = _orig_music
	SoundManager.sfx_volume = _orig_sfx
	SoundManager.stop_all_sfx()
	if _cfg_existed:
		var f := FileAccess.open(CFG_PATH, FileAccess.WRITE)
		if f:
			f.store_buffer(_cfg_bytes)
			f.close()
	elif FileAccess.file_exists(CFG_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG_PATH))

func test_set_sfx_pack_accepts_normal_and_mouth():
	SoundManager.set_sfx_pack("normal")
	assert_eq(SoundManager.sfx_pack, "normal")
	SoundManager.set_sfx_pack("mouth")
	assert_eq(SoundManager.sfx_pack, "mouth")

func test_set_sfx_pack_rejects_unknown_values():
	SoundManager.set_sfx_pack("normal")
	SoundManager.set_sfx_pack("kazoo")
	assert_eq(SoundManager.sfx_pack, "normal", "unknown pack falls back to normal")

func test_sfx_pack_persists_through_save_and_load():
	SoundManager.set_sfx_pack("mouth")
	SoundManager.master_volume = 0.5
	SoundManager.music_volume = 0.25
	SoundManager.sfx_volume = 0.75
	SoundManager.save_settings()

	# Corrupt in-memory values, then reload from disk.
	SoundManager.sfx_pack = "normal"
	SoundManager.master_volume = 0.0
	SoundManager.music_volume = 0.0
	SoundManager.sfx_volume = 0.0
	SoundManager.load_settings()

	assert_eq(SoundManager.sfx_pack, "mouth")
	assert_almost_eq(SoundManager.master_volume, 0.5, 0.001)
	assert_almost_eq(SoundManager.music_volume, 0.25, 0.001)
	assert_almost_eq(SoundManager.sfx_volume, 0.75, 0.001)

func test_legacy_keys_have_canonical_aliases():
	assert_eq(SoundManager._canonical_key("flap"), "pl12_flap_midair")
	assert_eq(SoundManager._canonical_key("collision"), "cb03_side_bounce_enemy")
	assert_eq(SoundManager._canonical_key("defeat"), "en13_basic_defeat")
	assert_eq(SoundManager._canonical_key("egg_collect"), "eg08_egg_collect")
	assert_eq(SoundManager._canonical_key("player_death"), "pl23_player_death")
	assert_eq(SoundManager._canonical_key("wave_complete"), "fb06_wave_complete")
	assert_eq(SoundManager._canonical_key("game_over"), "ui11_game_over")

func test_unknown_and_missing_sounds_are_safe_noops():
	# No mouth files are required for these paths; they must simply not crash.
	SoundManager.set_sfx_pack("mouth")
	SoundManager.play_sfx("pl12_flap_midair")
	SoundManager.play_sfx("this_key_does_not_exist")
	SoundManager.play_sfx("ui02_button_click")
	SoundManager.play_loop("test_loop", "pl14_flying_loop")
	SoundManager.play_loop("test_loop", "pl14_flying_loop")
	SoundManager.stop_loop("test_loop")
	SoundManager.stop_loop("test_loop")
	assert_true(true, "missing sound files are handled gracefully")

func test_mouth_id_parsing_matches_checklist_filenames():
	assert_eq(SoundManager._extract_mouth_id("mouth_pl12_flap_midair_v01.wav"), "pl12")
	assert_eq(SoundManager._extract_mouth_id("pl11_flap_takeoff.wav"), "pl11")
	assert_eq(SoundManager._extract_mouth_id("mouth_cin02_spray_hiss_loop.ogg"), "cin02")
	assert_eq(SoundManager._extract_mouth_id("mouth_env10_platform_vanish_v1.mp3"), "env10")
	assert_eq(SoundManager._extract_mouth_id("README.md"), "")
	assert_eq(SoundManager._extract_mouth_id("unrelated.wav"), "")

func test_wire_button_is_idempotent_and_safe():
	var button := Button.new()
	add_child_autofree(button)
	SoundManager.wire_button(button)
	SoundManager.wire_button(button) # second call must not duplicate connections
	assert_true(button.has_meta("_sound_wired"))

func test_options_menu_has_sfx_style_selector():
	var menu = OptionsMenuScene.instantiate()
	add_child_autofree(menu)
	await get_tree().process_frame

	var option := menu.get_node_or_null("Panel/VBoxContainer/SFXPackOption") as OptionButton
	assert_not_null(option, "Options menu must expose a SFX style OptionButton")
	assert_eq(option.item_count, 2)
	assert_eq(option.get_item_text(0), "Normal SFX")
	assert_eq(option.get_item_text(1), "Mouth SFX")
	assert_eq(option.selected, 0, "normal pack selected by default")

	option.select(1)
	option.emit_signal("item_selected", 1)
	assert_eq(SoundManager.sfx_pack, "mouth", "selecting Mouth switches the active pack")

	var status := menu.get_node_or_null("Panel/VBoxContainer/SFXPackStatus") as Label
	assert_not_null(status, "Options menu should show a pack status/fallback hint")
	assert_true(status.text.length() > 0)


func test_player_footsteps_and_braking_have_normal_streams():
	SoundManager.set_sfx_pack("normal")
	for key in ["pl03_footstep_1", "pl04_footstep_2", "pl05_footstep_3", "pl07_brake_start", "pl08_brake_loop", "eg08_egg_collect"]:
		assert_not_null(SoundManager._resolve_stream(key), "normal pack provides stream for %s" % key)
