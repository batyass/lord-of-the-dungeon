extends Control

## Cinematic backdrop shared by every menu scene.
##
## The three-realm panorama breathes slowly, drifts a little with the pointer,
## and is finished with ember motes and a soft vignette. It also starts the
## intro theme, so every screen that uses it comes alive with music.

@export var play_menu_theme: bool = true
@export var drift_strength: Vector2 = Vector2(9.0, 5.0)
@export var breath_speed: float = 0.045
@export var breath_amount: float = 0.018

@onready var _art: TextureRect = $Art
@onready var _fade: ColorRect = $FadeLayer/Fade

var _time: float = 0.0
var _pointer: Vector2 = Vector2.ZERO
var _rest_scale: float = 1.08

func _ready() -> void:
	_rest_scale = _art.scale.x
	_art.pivot_offset = _art.size * 0.5
	if play_menu_theme:
		_start_menu_theme()
	_fade_in()

func _start_menu_theme() -> void:
	var music := get_node_or_null("/root/MusicManager")
	if music and music.has_method("play_menu_music"):
		music.play_menu_music()

func _fade_in() -> void:
	if not is_instance_valid(_fade):
		return
	_fade.visible = true
	_fade.color = Color(0.015, 0.013, 0.02, 1.0)
	var tween := create_tween()
	tween.tween_property(_fade, "color", Color(0.015, 0.013, 0.02, 0.0), 0.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_callback(_fade.hide)

func _process(delta: float) -> void:
	_time += delta
	var viewport_size := get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var mouse_norm := get_viewport().get_mouse_position() / viewport_size - Vector2(0.5, 0.5)
	_pointer = _pointer.lerp(mouse_norm, clampf(delta * 2.5, 0.0, 1.0))
	var breathing := _rest_scale + sin(_time * TAU * breath_speed) * breath_amount
	_art.scale = Vector2(breathing, breathing)
	_art.position = -_pointer * drift_strength
