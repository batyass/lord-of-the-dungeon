extends Control

# Runs in the page around the canvas. Inside the site the game lives in an
# iframe, which the parent takes down on this message; opened on its own it
# reloads itself instead. Either way the engine never sits on a dead canvas.
const QUIT_JS := "(function(){try{var parent=window.parent;if(parent&&parent!==window){parent.postMessage({type:'ltd:quit'},'*');setTimeout(function(){try{window.location.reload()}catch(error){}},2000);return}}catch(error){}try{window.location.reload()}catch(error){}})()"

@onready var btn_play: Control = $CenterContainer/Panel/VBoxContainer/ButtonBox/BtnPlay
@onready var btn_options: Control = $CenterContainer/Panel/VBoxContainer/ButtonBox/BtnOptions
@onready var btn_quit: Control = $CenterContainer/Panel/VBoxContainer/ButtonBox/BtnQuit

func _ready() -> void:
	if btn_play and is_instance_valid(btn_play):
		btn_play.grab_focus()

func _on_play_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/difficulty_selection.tscn")

func _on_options_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/options_menu.tscn")

func _on_credits_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/credits_menu.tscn")

func _on_quit_pressed() -> void:
	# A browser tab cannot close itself, and quitting the engine leaves a frozen
	# canvas behind, so the web build asks the page to take the game down.
	if OS.has_feature("web"):
		JavaScriptBridge.eval(QUIT_JS)
		return
	get_tree().quit()

func _on_exit_pressed() -> void:
	_on_quit_pressed()
