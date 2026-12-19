extends Node
## Central audio manager for Joust Remake.
##
## Features:
##  - One-shot SFX pool + UI SFX pool (UI still plays while the tree is paused)
##  - Seamless looping SFX channels (walking, flying, lava, bridge fire, ...)
##  - Two interchangeable SFX packs: "normal" and "mouth"
##  - Mouth recordings are discovered automatically in res://assets/sounds/mouth/
##    using the checklist IDs (e.g. mouth_pl12_flap_midair_v01.wav -> pl12_*)
##  - Missing mouth files fall back to the normal sound automatically, so the
##    Mouth option works even while recordings are still in progress
##  - Settings persisted in user://audio_settings.cfg (including selected pack)

signal sfx_pack_changed(pack: String)
signal volumes_changed()

const PACK_NORMAL := "normal"
const PACK_MOUTH := "mouth"
const SETTINGS_PATH := "user://audio_settings.cfg"
const MOUTH_DIR := "res://assets/sounds/mouth"
const SFX_POOL_SIZE := 16
const UI_POOL_SIZE := 8

const DEFAULT_MASTER_VOLUME := 1.0
const DEFAULT_MUSIC_VOLUME := 0.8
const DEFAULT_SFX_VOLUME := 1.0

## Optional per-sound configuration. Any key not listed here is still usable:
## it simply has no normal-pack file and resolves mouth files by its ID prefix.
## Fields: normal (Array[String]), volume_db, pitch_jitter, throttle_ms, ui, loop.
const SFX_CONFIG := {
	# --- Opening cinematic --------------------------------------------------
	"cin01_spray_shake": {"normal": [], "volume_db": -6.0},
	"cin02_spray_hiss": {
		"normal": ["res://assets/sounds/sfx/spray-can-shaking-and-spraying-66933.ogg"],
		"volume_db": -6.0
	},

	# --- UI ------------------------------------------------------------------
	"ui01_button_hover": {"throttle_ms": 40},
	"ui02_button_click": {"throttle_ms": 25},
	"ui03_back_cancel": {},
	"ui04_options_open": {},
	"ui05_options_close": {},
	"ui06_slider_tick": {"throttle_ms": 35},
	"ui07_volume_preview": {"throttle_ms": 80},
	"ui08_pause_open": {"ui": true},
	"ui09_pause_close": {"ui": true},
	"ui10_quit_menu": {},
	"ui11_game_over": {"ui": true},
	"ui12_game_over_fade": {},
	"ui13_name_keystroke": {"throttle_ms": 30},
	"ui14_submit_confirm": {},
	"ui15_play_again": {},
	"ui16_main_menu": {},
	"ui17_player_joined": {"ui": true},
	"ui18_high_score": {},

	# --- Player --------------------------------------------------------------
	"pl03_footstep_1": {
		"normal": ["res://assets/sounds/sfx/footstep_1.wav"],
		"volume_db": -6.0
	},
	"pl04_footstep_2": {
		"normal": ["res://assets/sounds/sfx/footstep_2.wav"],
		"volume_db": -6.0
	},
	"pl05_footstep_3": {
		"normal": ["res://assets/sounds/sfx/footstep_3.wav"],
		"volume_db": -6.0
	},
	"pl07_brake_start": {
		"normal": ["res://assets/sounds/sfx/brake_start.wav"],
		"volume_db": -6.0
	},
	"pl08_brake_loop": {
		"normal": ["res://assets/sounds/sfx/brake_loop.wav"],
		"volume_db": -7.0
	},
	"pl09_brake_stop": {},
	"pl11_flap_takeoff": {
		"normal": ["res://assets/sounds/sfx/flapsound.wav"],
		"pitch_jitter": 0.04
	},
	"pl12_flap_midair": {
		"normal": ["res://assets/sounds/sfx/flapsound.wav"],
		"pitch_jitter": 0.06
	},
	"pl13_flap_held": {"normal": ["res://assets/sounds/sfx/flapsound.wav"]},
	"pl14_flying_loop": {"volume_db": -6.0},
	"pl15_flying_whoosh": {},
	"pl16_landing": {"volume_db": -3.0},
	"pl17_wall_bump": {
		"normal": ["res://assets/sounds/sfx/collision_sound.wav"],
		"throttle_ms": 80
	},
	"pl18_ceiling_bonk": {
		"normal": ["res://assets/sounds/sfx/collision_sound.wav"],
		"throttle_ms": 80
	},
	"pl19_screen_wrap": {"throttle_ms": 500, "volume_db": -6.0},
	"pl20_player_collision": {
		"normal": ["res://assets/sounds/sfx/collision_sound.wav"],
		"pitch_jitter": 0.05,
		"throttle_ms": 60
	},
	"pl23_player_death": {
		"normal": ["res://assets/sounds/sfx/death_sound.wav"]
	},
	"pl24_bird_flyaway": {},
	"pl25_final_death": {},

	# --- Enemies -------------------------------------------------------------
	"en01_enemy_spawn": {"throttle_ms": 60, "volume_db": -3.0},
	"en02_basic_flap": {
		"normal": ["res://assets/sounds/sfx/enemy_flap.wav"],
		"pitch_jitter": 0.08,
		"throttle_ms": 40
	},
	"en03_hunter_flap": {
		"normal": ["res://assets/sounds/sfx/enemy_flap.wav"],
		"pitch_jitter": 0.08,
		"throttle_ms": 40
	},
	"en04_shadowlord_flap": {
		"normal": ["res://assets/sounds/sfx/enemy_flap.wav"],
		"pitch_jitter": 0.08,
		"throttle_ms": 40,
		"volume_db": -2.0
	},
	"en05_basic_fly_loop": {"volume_db": -9.0},
	"en06_hunter_fly_loop": {"volume_db": -9.0},
	"en07_shadowlord_fly_loop": {"volume_db": -8.0},
	"en08_basic_footstep": {"volume_db": -6.0},
	"en09_hunter_footstep": {"volume_db": -6.0},
	"en10_shadowlord_footstep": {"volume_db": -5.0},
	"en11_enemy_takeoff": {
		"normal": ["res://assets/sounds/sfx/enemy_flap.wav"],
		"throttle_ms": 60
	},
	"en13_basic_defeat": {
		"normal": ["res://assets/sounds/sfx/enemy_death.wav"],
		"throttle_ms": 50
	},
	"en14_hunter_defeat": {
		"normal": ["res://assets/sounds/sfx/enemy_death.wav"],
		"throttle_ms": 50
	},
	"en15_shadowlord_defeat": {
		"normal": ["res://assets/sounds/sfx/enemy_death.wav"],
		"throttle_ms": 50
	},
	"en16_enemy_to_egg": {"throttle_ms": 40},
	"en17_enemy_collision": {
		"normal": ["res://assets/sounds/sfx/collision_sound.wav"],
		"throttle_ms": 50,
		"pitch_jitter": 0.06
	},
	"en19_enemy_despawn": {"volume_db": -6.0},
	"en21_enemy_waving_call": {},
	"en22_enemy_rescued": {},
	"en25_enemy_landing": {"volume_db": -4.0, "throttle_ms": 40},
	"en27_ptero_screech": {
		"normal": ["res://assets/sounds/sfx/ptero_screech.wav"],
		"throttle_ms": 250,
		"volume_db": -4.0
	},
	"en28_ptero_lunge": {
		"normal": ["res://assets/sounds/sfx/ptero_lunge.wav"],
		"throttle_ms": 200,
		"volume_db": -5.0
	},
	"en29_ptero_defeat": {
		"normal": ["res://assets/sounds/sfx/ptero_defeat.wav"],
		"throttle_ms": 100,
		"volume_db": -3.0
	},

	# --- Eggs / rescue bird --------------------------------------------------
	"eg01_egg_spawn": {"throttle_ms": 120, "volume_db": -3.0},
	"eg02_egg_bounce_soft": {"pitch_jitter": 0.06},
	"eg03_egg_bounce_medium": {"pitch_jitter": 0.06},
	"eg04_egg_bounce_hard": {"pitch_jitter": 0.06},
	"eg05_egg_settle": {"volume_db": -4.0},
	"eg06_egg_hatch_timer": {"volume_db": -4.0},
	"eg07_egg_hatch_burst": {},
	"eg08_egg_collect": {
		"normal": ["res://assets/sounds/sfx/egg_collect.wav"],
		"throttle_ms": 40,
		"volume_db": -4.0
	},
	"eg09_air_catch_bonus": {"throttle_ms": 80},
	"eg11_rescue_bird_flyby": {"volume_db": -3.0},
	"eg12_rescue_success": {"throttle_ms": 80},

	# --- Combat --------------------------------------------------------------
	"cb01_joust_player_wins": {
		"normal": ["res://assets/sounds/sfx/collision_sound.wav"],
		"throttle_ms": 80
	},
	"cb02_joust_enemy_wins": {
		"normal": ["res://assets/sounds/sfx/collision_sound.wav"],
		"throttle_ms": 80
	},
	"cb03_side_bounce_enemy": {
		"normal": ["res://assets/sounds/sfx/collision_sound.wav"],
		"throttle_ms": 50,
		"pitch_jitter": 0.06
	},
	"cb04_side_bounce_player": {
		"normal": ["res://assets/sounds/sfx/collision_sound.wav"],
		"throttle_ms": 50,
		"pitch_jitter": 0.06
	},
	"cb05_pvp_stomp_kill": {
		"normal": ["res://assets/sounds/sfx/collision_sound.wav"],
		"throttle_ms": 80
	},

	# --- Score / waves / HUD -------------------------------------------------
	"fb01_score_tick": {"throttle_ms": 45, "volume_db": -4.0},
	"fb02_bonus_pop": {"throttle_ms": 80},
	"fb03_extra_life": {"throttle_ms": 200},
	"fb04_life_lost": {"throttle_ms": 80, "volume_db": -2.0},
	"fb05_wave_start": {},
	"fb06_wave_complete": {},
	"fb07_egg_wave_start": {},
	"fb08_next_wave_tick": {"throttle_ms": 100, "volume_db": -4.0},
	"fb09_buzzard_bait": {"ui": true, "throttle_ms": 100},
	"fb10_survival_bonus": {"ui": true, "throttle_ms": 100},

	# --- Hazards / environment ----------------------------------------------
	"hz01_lava_ambient": {"volume_db": -8.0},
	"hz02_lava_player_sizzle": {"throttle_ms": 100},
	"hz03_lava_enemy_sizzle": {"throttle_ms": 100, "volume_db": -3.0},
	"hz05_bridge_ignition": {},
	"hz06_bridge_fire_loop": {"volume_db": -2.0},
	"hz07_bridge_plank_snap": {"throttle_ms": 110, "volume_db": -3.0},
	"hz08_bridge_collapse": {},
	"hz09_bridge_restore": {},
	"env10_platform_vanish": {"throttle_ms": 60},
	"env11_platform_reappear": {"throttle_ms": 60},
}

## Old SoundManager keys (kept as aliases so existing callers never break).
const LEGACY_ALIASES := {
	"flap": "pl12_flap_midair",
	"collision": "cb03_side_bounce_enemy",
	"defeat": "en13_basic_defeat",
	"egg_collect": "eg08_egg_collect",
	"player_death": "pl23_player_death",
	"wave_complete": "fb06_wave_complete",
	"game_over": "ui11_game_over",
}

## Music stays as-is (SFX pack selection only swaps sound effects).
## Missing entries simply resolve to no stream instead of raising an error.
const MUSIC_PATHS := {
	"menu": ["res://assets/sounds/music/mainmenumusic_placeholder.ogg"],
	"gameplay": [],
	"game_over": [],
}

# --- Volume settings ---------------------------------------------------------
var master_volume := DEFAULT_MASTER_VOLUME
var music_volume := DEFAULT_MUSIC_VOLUME
var sfx_volume := DEFAULT_SFX_VOLUME
var sfx_pack := PACK_NORMAL

# --- Playback state ----------------------------------------------------------
var _sfx_players: Array[AudioStreamPlayer] = []
var _ui_players: Array[AudioStreamPlayer] = []
var _sfx_index := 0
var _ui_index := 0
var _loops := {}  # loop_name -> {player, key, base_volume_db}

var _music_player: AudioStreamPlayer
var _current_music := ""
var _music_tween: Tween

# --- Library / cache ---------------------------------------------------------
var _stream_cache := {}  # path -> AudioStream or null
var _mouth_files := {}  # id (e.g. "pl11") -> Array[String] of paths
var _mouth_file_total := 0
var _last_variant := {}  # key -> last played path
var _last_played_ms := {}  # key -> int

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_players()
	load_settings()
	refresh_mouth_library()
	apply_volume_settings()

func _build_players() -> void:
	for i in SFX_POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.name = "SfxPlayer%d" % i
		p.bus = _bus_name("SFX")
		# World SFX pause with the SceneTree (e.g. while the pause menu is open).
		p.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(p)
		_sfx_players.append(p)

	for i in UI_POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.name = "UiSfxPlayer%d" % i
		p.bus = _bus_name("SFX")
		# UI stays audible while the tree is paused.
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_ui_players.append(p)

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.bus = _bus_name("Music")
	_music_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_music_player)

func _bus_name(preferred: String) -> String:
	if AudioServer.get_bus_index(preferred) != -1:
		return preferred
	return "Master"

# =============================================================================
# Public API
# =============================================================================

## Play a one-shot sound. `key` is a checklist ID prefix + slug, e.g.
## "pl12_flap_midair" or "ui02_button_click". Legacy keys such as "flap" or
## "game_over" are still accepted.
func play_sfx(key: String, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	var resolved := _canonical_key(key)
	if resolved == "":
		return

	var def := _def(resolved)
	var throttle := int(def.get("throttle_ms", 0))
	if throttle > 0:
		var now := Time.get_ticks_msec()
		var last := int(_last_played_ms.get(resolved, -1000000))
		if now - last < throttle:
			return
		_last_played_ms[resolved] = now

	var stream := _resolve_stream(resolved)
	if stream == null:
		return

	var use_ui: bool = bool(def.get("ui", resolved.begins_with("ui")))
	var player := _next_player(use_ui)
	if player == null:
		return
	player.stream = stream
	var jitter := float(def.get("pitch_jitter", 0.0))
	var final_pitch := pitch
	if jitter > 0.0:
		final_pitch *= 1.0 + randf_range(-jitter, jitter)
	player.pitch_scale = clampf(final_pitch, 0.25, 4.0)

	var base_db := float(def.get("volume_db", 0.0)) + volume_db
	player.set_meta("_base_volume_db", base_db)
	player.set_meta("_sfx_key", resolved)
	player.volume_db = _sfx_db() + base_db
	player.play()

## Start (or update) a named looping channel. Calling this every frame with
## the same key is cheap and keeps pitch/volume updated.
func play_loop(loop_name: String, key: String, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	var resolved := _canonical_key(key)
	if resolved == "":
		return

	var def := _def(resolved)
	var base_db := float(def.get("volume_db", 0.0)) + volume_db

	if _loops.has(loop_name):
		var existing: Dictionary = _loops[loop_name]
		if existing.get("key", "") == resolved:
			var existing_player: AudioStreamPlayer = existing.get("player")
			if is_instance_valid(existing_player):
				existing_player.pitch_scale = clampf(pitch, 0.25, 4.0)
				existing["base_volume_db"] = base_db
				existing_player.volume_db = _sfx_db() + base_db
				if not existing_player.playing:
					existing_player.play()
				return
		stop_loop(loop_name)

	var stream := _resolve_stream(resolved)
	if stream == null:
		return

	var loop_stream := _make_loop_stream(stream)
	if loop_stream == null:
		return

	var player := AudioStreamPlayer.new()
	player.name = "Loop_%s" % loop_name
	player.bus = _bus_name("SFX")
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	player.stream = loop_stream
	player.pitch_scale = clampf(pitch, 0.25, 4.0)
	player.volume_db = _sfx_db() + base_db
	add_child(player)
	player.play()
	_loops[loop_name] = {"player": player, "key": resolved, "base_volume_db": base_db}

func stop_loop(loop_name: String) -> void:
	if not _loops.has(loop_name):
		return
	var entry: Dictionary = _loops[loop_name]
	var player = entry.get("player")
	if is_instance_valid(player):
		player.stop()
		player.queue_free()
	_loops.erase(loop_name)

func stop_all_loops() -> void:
	for loop_name in _loops.keys():
		stop_loop(loop_name)

## Stop any currently playing one-shot(s) for a given key (used by the
## opening cinematic when it is skipped).
func stop_sfx(key: String) -> void:
	var resolved := _canonical_key(key)
	if resolved == "":
		return
	for p in _sfx_players + _ui_players:
		if is_instance_valid(p) and p.has_meta("_sfx_key") and p.get_meta("_sfx_key") == resolved:
			p.stop()
	for loop_name in _loops.keys():
		if _loops[loop_name].get("key", "") == resolved:
			stop_loop(loop_name)

func stop_all_sfx() -> void:
	for p in _sfx_players + _ui_players:
		if is_instance_valid(p):
			p.stop()
	stop_all_loops()

## Wire a button to the standard hover/click UI sounds. Safe to call twice.
func wire_button(button: BaseButton) -> void:
	if button == null or not is_instance_valid(button):
		return
	if button.has_meta("_sound_wired"):
		return
	button.set_meta("_sound_wired", true)
	button.mouse_entered.connect(func(): play_sfx("ui01_button_hover"))
	button.focus_entered.connect(func(): play_sfx("ui01_button_hover"))
	button.pressed.connect(func(): play_sfx("ui02_button_click"))

# --- Music -------------------------------------------------------------------

func play_music(music_name: String) -> void:
	if music_name == _current_music and _music_player.playing:
		return

	var stream := _resolve_music_stream(music_name)
	if stream == null:
		# No track wired yet (e.g. gameplay/game over): fail quietly.
		if _music_player.playing:
			stop_music()
		_current_music = music_name
		return

	_kill_music_tween()
	if _music_player.playing:
		_music_tween = create_tween()
		_music_tween.tween_property(_music_player, "volume_db", -80.0, 0.5)
		_music_tween.tween_callback(_swap_music.bind(stream, music_name))
	else:
		_swap_music(stream, music_name)

func stop_music() -> void:
	_kill_music_tween()
	_current_music = ""
	if _music_player.playing:
		_music_tween = create_tween()
		_music_tween.tween_property(_music_player, "volume_db", -80.0, 0.5)
		_music_tween.tween_callback(_stop_music_now)

func _swap_music(stream: AudioStream, music_name: String) -> void:
	_music_player.stream = stream
	_music_player.volume_db = _music_db()
	_music_player.play()
	_current_music = music_name

func _stop_music_now() -> void:
	_music_player.stop()

func _kill_music_tween() -> void:
	if _music_tween and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = null

func _resolve_music_stream(music_name: String) -> AudioStream:
	if not MUSIC_PATHS.has(music_name):
		return null
	for path in MUSIC_PATHS[music_name]:
		var stream := _load_stream(path)
		if stream != null:
			return _make_loop_stream(stream)
	return null

# --- Volume / settings -------------------------------------------------------

func set_master_volume(volume: float) -> void:
	master_volume = clampf(volume, 0.0, 1.0)
	apply_volume_settings()
	save_settings()

func set_music_volume(volume: float) -> void:
	music_volume = clampf(volume, 0.0, 1.0)
	apply_volume_settings()
	save_settings()

func set_sfx_volume(volume: float) -> void:
	sfx_volume = clampf(volume, 0.0, 1.0)
	apply_volume_settings()
	save_settings()

func apply_volume_settings() -> void:
	if _music_player.playing:
		_music_player.volume_db = _music_db()
	for p in _sfx_players + _ui_players:
		if is_instance_valid(p) and p.playing:
			p.volume_db = _sfx_db() + float(p.get_meta("_base_volume_db", 0.0))
	for loop_name in _loops.keys():
		var entry: Dictionary = _loops[loop_name]
		var p = entry.get("player")
		if is_instance_valid(p):
			p.volume_db = _sfx_db() + float(entry.get("base_volume_db", 0.0))
	volumes_changed.emit()

func set_sfx_pack(pack: String) -> void:
	var normalized := pack.to_lower()
	if normalized != PACK_NORMAL and normalized != PACK_MOUTH:
		normalized = PACK_NORMAL
	if normalized == sfx_pack:
		return
	sfx_pack = normalized
	# Do not leave gameplay loops playing from the old pack.
	stop_all_loops()
	for p in _sfx_players:
		if is_instance_valid(p):
			p.stop()
	refresh_mouth_library()
	save_settings()
	sfx_pack_changed.emit(sfx_pack)

func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("audio", "master_volume", master_volume)
	config.set_value("audio", "music_volume", music_volume)
	config.set_value("audio", "sfx_volume", sfx_volume)
	config.set_value("audio", "sfx_pack", sfx_pack)
	config.save(SETTINGS_PATH)

func load_settings() -> void:
	master_volume = DEFAULT_MASTER_VOLUME
	music_volume = DEFAULT_MUSIC_VOLUME
	sfx_volume = DEFAULT_SFX_VOLUME
	sfx_pack = PACK_NORMAL

	var config := ConfigFile.new()
	var err := config.load(SETTINGS_PATH)
	if err == OK:
		master_volume = clampf(float(config.get_value("audio", "master_volume", DEFAULT_MASTER_VOLUME)), 0.0, 1.0)
		music_volume = clampf(float(config.get_value("audio", "music_volume", DEFAULT_MUSIC_VOLUME)), 0.0, 1.0)
		sfx_volume = clampf(float(config.get_value("audio", "sfx_volume", DEFAULT_SFX_VOLUME)), 0.0, 1.0)
		var loaded_pack := str(config.get_value("audio", "sfx_pack", PACK_NORMAL)).to_lower()
		sfx_pack = loaded_pack if loaded_pack == PACK_MOUTH else PACK_NORMAL

func _sfx_db() -> float:
	return linear_to_db(maxf(sfx_volume * master_volume, 0.0001))

func _music_db() -> float:
	return linear_to_db(maxf(music_volume * master_volume, 0.0001))

# --- Mouth library -----------------------------------------------------------

## Re-scan mouth files and clear caches (call after dropping new recordings).
func refresh_mouth_library() -> void:
	_scan_mouth_library()
	_stream_cache.clear()
	_last_variant.clear()

func get_mouth_file_count() -> int:
	return _mouth_file_total

func get_mouth_file_count_for(key: String) -> int:
	var resolved := _canonical_key(key)
	if resolved == "":
		return 0
	return _mouth_files.get(_mouth_id(resolved), []).size()

func _scan_mouth_library() -> void:
	_mouth_files.clear()
	_mouth_file_total = 0
	_scan_mouth_dir(MOUTH_DIR)
	for id in _mouth_files.keys():
		_mouth_files[id].sort()
		if _mouth_files[id].size() == 0:
			_mouth_files.erase(id)

func _scan_mouth_dir(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var file := dir.get_next()
	while file != "":
		if not file.begins_with("."):
			var full_path := dir_path.path_join(file)
			if dir.current_is_dir():
				_scan_mouth_dir(full_path)
			else:
				var lower := file.to_lower()
				if lower.ends_with(".wav") or lower.ends_with(".ogg") or lower.ends_with(".mp3"):
					var id := _extract_mouth_id(file)
					if id != "":
						if not _mouth_files.has(id):
							_mouth_files[id] = []
						_mouth_files[id].append(full_path)
						_mouth_file_total += 1
		file = dir.get_next()
	dir.list_dir_end()

func _extract_mouth_id(file_name: String) -> String:
	var base := file_name.get_file().get_basename().to_lower()
	if base.begins_with("mouth_"):
		base = base.substr(6)
	elif base.begins_with("mouth-"):
		base = base.substr(6)
	if base == "":
		return ""
	var parts := base.split("_", false)
	if parts.size() == 0:
		return ""
	# Checklist IDs are <prefix><number>, e.g. pl11, ui02, env10.
	var token := parts[0]
	var has_letter := false
	var has_digit := false
	for i in token.length():
		var c := token.unicode_at(i)
		if (c >= 97 and c <= 122):
			has_letter = true
		elif (c >= 48 and c <= 57):
			has_digit = true
		else:
			return ""
	if not has_letter or not has_digit:
		return ""
	return token

# --- Resolution / loading ----------------------------------------------------

func _canonical_key(key: String) -> String:
	if key == "":
		return ""
	if SFX_CONFIG.has(key):
		return key
	if LEGACY_ALIASES.has(key):
		return LEGACY_ALIASES[key]
	# Allow any checklist-style key even if it has no explicit config yet.
	return key

func _def(key: String) -> Dictionary:
	return SFX_CONFIG.get(key, {})

func _mouth_id(key: String) -> String:
	var parts := key.split("_", false)
	return parts[0] if parts.size() > 0 else key

func _resolve_stream(key: String) -> AudioStream:
	var def := _def(key)

	# Mouth pack first; if no mouth recording exists for this sound, fall
	# back to the normal-pack file so the option works out of the box.
	if sfx_pack == PACK_MOUTH:
		var mouth_id := _mouth_id(key)
		var variants: Array = _mouth_files.get(mouth_id, [])
		if variants.size() > 0:
			var chosen := _pick_variant(key + ":mouth", variants)
			var mouth_stream := _load_stream(chosen)
			if mouth_stream != null:
				return mouth_stream

	var normal_variants: Array = def.get("normal", [])
	var valid_normal: Array = []
	for path in normal_variants:
		if _load_stream(path) != null:
			valid_normal.append(path)
	if valid_normal.size() > 0:
		var chosen_normal := _pick_variant(key + ":normal", valid_normal)
		return _load_stream(chosen_normal)
	return null

func _pick_variant(cache_key: String, options: Array) -> String:
	if options.size() == 1:
		return options[0]
	var previous := str(_last_variant.get(cache_key, ""))
	var candidates: Array = []
	for opt in options:
		if opt != previous:
			candidates.append(opt)
	if candidates.size() == 0:
		candidates = options
	var chosen: String = candidates[randi() % candidates.size()]
	_last_variant[cache_key] = chosen
	return chosen

func _load_stream(path: String) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path]
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		var resource = load(path)
		if resource is AudioStream:
			stream = resource
	_stream_cache[path] = stream
	return stream

func _make_loop_stream(stream: AudioStream) -> AudioStream:
	if stream == null:
		return null
	var copy = stream.duplicate()
	if copy is AudioStreamWAV:
		var wav := copy as AudioStreamWAV
		if wav.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(maxf(1.0, wav.get_length() * wav.mix_rate))
	elif copy is AudioStreamOggVorbis:
		(copy as AudioStreamOggVorbis).loop = true
	elif copy is AudioStreamMP3:
		(copy as AudioStreamMP3).loop = true
	return copy as AudioStream

func _next_player(use_ui: bool) -> AudioStreamPlayer:
	if use_ui:
		if _ui_players.is_empty():
			return null
		for p in _ui_players:
			if not p.playing:
				return p
		_ui_index = (_ui_index + 1) % _ui_players.size()
		return _ui_players[_ui_index]

	if _sfx_players.is_empty():
		return null
	for p in _sfx_players:
		if not p.playing:
			return p
	# All busy: round-robin steal the oldest slot.
	_sfx_index = (_sfx_index + 1) % _sfx_players.size()
	return _sfx_players[_sfx_index]
