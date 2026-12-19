extends Control

signal closed

@onready var master_slider: HSlider = $Panel/VBoxContainer/MasterVolumeSlider
@onready var music_slider: HSlider = $Panel/VBoxContainer/MusicVolumeSlider
@onready var sfx_slider: HSlider = $Panel/VBoxContainer/SFXVolumeSlider
@onready var sfx_pack_option: OptionButton = $Panel/VBoxContainer/SFXPackOption
@onready var sfx_pack_status: Label = $Panel/VBoxContainer/SFXPackStatus
@onready var back_button: Button = $Panel/VBoxContainer/BackButton

func _ready():
	var sound_manager = get_node("/root/SoundManager")
	# Pick up any mouth recordings dropped in while the game/editor was open.
	sound_manager.refresh_mouth_library()

	# Set initial slider values
	master_slider.value = sound_manager.master_volume
	music_slider.value = sound_manager.music_volume
	sfx_slider.value = sound_manager.sfx_volume

	# Connect slider signals
	master_slider.connect("value_changed", _on_master_volume_changed)
	music_slider.connect("value_changed", _on_music_volume_changed)
	sfx_slider.connect("value_changed", _on_sfx_volume_changed)
	master_slider.connect("drag_ended", _on_slider_drag_ended)
	music_slider.connect("drag_ended", _on_slider_drag_ended)
	sfx_slider.connect("drag_ended", _on_slider_drag_ended)

	# SFX pack selector: Normal placeholder SFX or Mouth-recorded SFX.
	sfx_pack_option.clear()
	sfx_pack_option.add_item("Normal SFX", 0)
	sfx_pack_option.add_item("Mouth SFX", 1)
	sfx_pack_option.selected = 1 if sound_manager.sfx_pack == sound_manager.PACK_MOUTH else 0
	sfx_pack_option.connect("item_selected", _on_sfx_pack_selected)
	_refresh_pack_status(sound_manager)

	# Connect back button
	back_button.connect("pressed", _on_back_pressed)
	sound_manager.wire_button(back_button)

func _on_master_volume_changed(value):
	get_node("/root/SoundManager").set_master_volume(value)
	get_node("/root/SoundManager").play_sfx("ui06_slider_tick")

func _on_music_volume_changed(value):
	get_node("/root/SoundManager").set_music_volume(value)
	get_node("/root/SoundManager").play_sfx("ui06_slider_tick")

func _on_sfx_volume_changed(value):
	get_node("/root/SoundManager").set_sfx_volume(value)
	get_node("/root/SoundManager").play_sfx("ui06_slider_tick")

func _on_slider_drag_ended(_value_changed: bool):
	get_node("/root/SoundManager").play_sfx("ui07_volume_preview")

func _on_sfx_pack_selected(index: int):
	var sound_manager = get_node("/root/SoundManager")
	sound_manager.set_sfx_pack(sound_manager.PACK_MOUTH if index == 1 else sound_manager.PACK_NORMAL)
	_refresh_pack_status(sound_manager)
	# Immediate preview of the selected pack.
	sound_manager.play_sfx("ui02_button_click")
	sound_manager.play_sfx("ui07_volume_preview")

func _refresh_pack_status(sound_manager) -> void:
	var mouth_count: int = sound_manager.get_mouth_file_count()
	if sound_manager.sfx_pack == sound_manager.PACK_MOUTH:
		if mouth_count == 0:
			sfx_pack_status.text = "No mouth SFX files found yet - normal sounds are used as fallback."
		else:
			sfx_pack_status.text = "%d mouth SFX file(s) found." % mouth_count
	else:
		sfx_pack_status.text = "Normal sound effects active."

func _on_back_pressed():
	get_node("/root/SoundManager").play_sfx("ui03_back_cancel")
	emit_signal("closed")
