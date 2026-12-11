extends CanvasLayer

@onready var title_label: Label = find_child("TitleLabel", true, false)
@onready var subtitle_label: Label = find_child("SubtitleLabel", true, false)
@onready var badge_label: Label = find_child("BadgeLabel", true, false)
@onready var stats_label: Label = find_child("StatsLabel", true, false)
@onready var play_again_button: Control = find_child("PlayAgainButton", true, false)
@onready var main_menu_button: Control = find_child("MainMenuButton", true, false)
@onready var restart_button: Control = play_again_button

func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS

	if play_again_button == null:
		play_again_button = find_child("RestartButton", true, false)
	restart_button = play_again_button

	if play_again_button and not play_again_button.pressed.is_connected(_on_play_again_pressed):
		play_again_button.pressed.connect(_on_play_again_pressed)
	if main_menu_button and not main_menu_button.pressed.is_connected(_on_main_menu_pressed):
		main_menu_button.pressed.connect(_on_main_menu_pressed)

	if Events and Events.has_signal("game_state_changed"):
		Events.game_state_changed.connect(_on_game_state_changed)

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		_on_main_menu_pressed()

func _on_game_state_changed(_old_state: int, new_state: int) -> void:
	if new_state == GameManager.GameState.VICTORY:
		_show_modal("Victory", Color(0.949, 0.804, 0.533))
	elif new_state == GameManager.GameState.DEFEAT:
		_show_modal("Defeat", Color(0.92, 0.25, 0.25))

func _show_modal(title_text: String = "", title_color: Color = Color.WHITE) -> void:
	visible = true
	if play_again_button:
		play_again_button.grab_focus()

	var is_victory: bool = GameManager.current_state != GameManager.GameState.DEFEAT
	if title_text.to_upper().contains("FALLEN") or title_text.to_upper().contains("DEFEAT"):
		is_victory = false

	if is_victory:
		_apply_victory_theme(title_text, title_color)
	else:
		_apply_defeat_theme(title_text, title_color)

	_update_stats_display()

func _apply_victory_theme(custom_title: String, custom_color: Color) -> void:
	var gold_primary: Color = Color(1.0, 0.82, 0.25, 1.0)
	var gold_amber: Color = Color(0.95, 0.72, 0.22, 1.0)
	var gold_sub: Color = Color(0.92, 0.78, 0.45, 0.95)

	if title_label:
		title_label.text = custom_title if custom_title != "" else "Victory"
		var final_col = custom_color if custom_color != Color.WHITE else gold_primary
		title_label.add_theme_color_override("font_color", final_col)
	if badge_label:
		badge_label.text = "VICTORY"
		badge_label.add_theme_color_override("font_color", gold_amber)
	if subtitle_label:
		subtitle_label.text = "THE SURFACE INVADERS HAVE BEEN CRUSHED"
		subtitle_label.add_theme_color_override("font_color", gold_sub)


func _apply_defeat_theme(custom_title: String, custom_color: Color) -> void:
	var crimson_primary: Color = Color(0.92, 0.25, 0.25, 1.0)
	var crimson_accent: Color = Color(0.85, 0.22, 0.25, 1.0)
	var crimson_sub: Color = Color(0.85, 0.45, 0.45, 0.95)

	if title_label:
		title_label.text = custom_title if custom_title != "" else "Defeat"
		var final_col = custom_color if custom_color != Color.WHITE else crimson_primary
		title_label.add_theme_color_override("font_color", final_col)
	if badge_label:
		badge_label.text = "DEFEAT"
		badge_label.add_theme_color_override("font_color", crimson_accent)
	if subtitle_label:
		subtitle_label.text = "THE DUNGEON HAS BEEN OVERRUN"
		subtitle_label.add_theme_color_override("font_color", crimson_sub)


func _update_stats_display() -> void:
	var mins: int = int(GameManager.match_duration) / 60
	var secs: int = int(GameManager.match_duration) % 60

	if stats_label:
		stats_label.text = "BATTLE SUMMARY\n\n• Match Duration: %02d:%02d\n• Minions Summoned: %d\n• Heroes Killed: %d\n• Gold Earned: %dg" % [
			mins, secs,
			GameManager.total_minions_summoned,
			GameManager.total_enemies_killed,
			GameManager.total_gold_earned
		]

func _on_play_again_pressed() -> void:
	Engine.time_scale = 1.0
	if has_node("/root/EconomyManager"):
		EconomyManager.reset_economy()
	# battle_field._ready() starts the battle itself. Calling start_battle()
	# here would emit into the scene that reload_current_scene() is tearing down.
	get_tree().reload_current_scene()

func _on_restart_pressed() -> void:
	_on_play_again_pressed()

func _on_main_menu_pressed() -> void:
	Engine.time_scale = 1.0
	if has_node("/root/EconomyManager"):
		EconomyManager.reset_economy()
	GameManager.change_state(GameManager.GameState.MENU)
	get_tree().change_scene_to_file.call_deferred("res://scenes/main_menu.tscn")
