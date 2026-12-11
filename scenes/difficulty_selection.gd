extends Control

@onready var btn_normal: Control = %BtnNormal
@onready var btn_hard: Control = %BtnHard
@onready var btn_impossible: Control = %BtnImpossible
@onready var btn_divine: Control = %BtnDivine
@onready var btn_back: Control = %BtnBack

func _ready() -> void:
	if btn_normal and is_instance_valid(btn_normal):
		btn_normal.grab_focus()

func _on_normal_pressed() -> void:
	_set_difficulty("normal")

func _on_hard_pressed() -> void:
	_set_difficulty("hard")

func _on_impossible_pressed() -> void:
	_set_difficulty("impossible")

## Mode divin : vagues sans fin, niveau 1 puis 2 puis 3 selon les degats sur le
## portail ennemi. Pas d'ecran de choix de niveau : la partie commence au 1.
func _on_divine_pressed() -> void:
	var global_vars = get_node_or_null("/root/GlobalVariables")
	if global_vars:
		global_vars.divine_mode = true
		global_vars.current_difficulty = global_vars.difficulty.impossible
	var economy_manager = get_node_or_null("/root/EconomyManager")
	if economy_manager and economy_manager.has_method("set_difficulty"):
		economy_manager.set_difficulty(2)
	var wave_mgr = get_node_or_null("/root/WaveManager")
	if wave_mgr and wave_mgr.has_method("start_divine_mode"):
		wave_mgr.start_divine_mode()
	get_tree().change_scene_to_file("res://scenes/battle/battle_field.tscn")

func _set_difficulty(diff_name: String) -> void:
	var difficulty_int := 0
	var global_vars = get_node_or_null("/root/GlobalVariables")
	if global_vars:
		global_vars.divine_mode = false
		match diff_name:
			"normal":
				global_vars.current_difficulty = global_vars.difficulty.normal
				difficulty_int = 0
			"hard":
				global_vars.current_difficulty = global_vars.difficulty.hard
				difficulty_int = 1
			"impossible":
				global_vars.current_difficulty = global_vars.difficulty.impossible
				difficulty_int = 2
			_:
				push_error("Unknown difficulty: %s" % diff_name)
				return
	# Notifier l'économie du changement de difficulté
	var economy_manager = get_node_or_null("/root/EconomyManager")
	if economy_manager and economy_manager.has_method("set_difficulty"):
		economy_manager.set_difficulty(difficulty_int)
	get_tree().change_scene_to_file("res://scenes/level_selection.tscn")

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _on_return_pressed() -> void:
	_on_back_pressed()
