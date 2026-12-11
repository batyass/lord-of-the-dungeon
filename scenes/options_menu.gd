extends Control

var _fullscreen_on: bool = false

func _ready():
	var music_index = AudioServer.get_bus_index("Music")
	if music_index >= 0:
		%MusicSlider.value = db_to_linear(AudioServer.get_bus_volume_db(music_index))

	var sfx_index = AudioServer.get_bus_index("sfx")
	if sfx_index >= 0:
		%SFXSlider.value = db_to_linear(AudioServer.get_bus_volume_db(sfx_index))

	_fullscreen_on = get_window().mode == Window.MODE_FULLSCREEN
	%FullscreenSwitch.call("set_text", "ON" if _fullscreen_on else "OFF")

	%BtnReturn.grab_focus()

func _on_button_pressed():
	save_config()

	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func save_config():
	var global_vars = get_node_or_null("/root/GlobalVariables")
	if not global_vars:
		return
	var config = global_vars.config
	config.set_value("Audio", "music", %MusicSlider.value)
	config.set_value("Audio", "sfx", %SFXSlider.value)
	config.set_value("Video", "fullscreen", _fullscreen_on)
	config.save("user://options.cfg")

func _on_slider_value_changed(value: float, bus: StringName) -> void:
	var bus_index = AudioServer.get_bus_index(bus)
	if bus_index < 0:
		return
	AudioServer.set_bus_volume_db(bus_index, linear_to_db(value))


func _on_fullscreen_pressed() -> void:
	_fullscreen_on = not _fullscreen_on
	%FullscreenSwitch.call("set_text", "ON" if _fullscreen_on else "OFF")
	var global_vars = get_node_or_null("/root/GlobalVariables")
	if global_vars and global_vars.has_method("update_fullscreen"):
		global_vars.update_fullscreen(_fullscreen_on)
