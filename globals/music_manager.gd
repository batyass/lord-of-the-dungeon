extends Node

## Music director. Keeps one looping menu theme (the score from the game intro)
## and crossfades between it and the three level tracks.

const MENU_TRACK_PATH := "res://assets/audio/music/menu_intro.ogg"
const MENU_VOLUME_DB := -5.0
const LEVEL_VOLUME_DB := -3.0
const SILENT_DB := -44.0

var audio_player_1: AudioStreamPlayer
var audio_player_2: AudioStreamPlayer
var menu_player: AudioStreamPlayer
var current_level_playing: int = 0
var is_menu_theme_playing: bool = false

var _menu_stream: AudioStream
var _player_tweens: Dictionary = {}

var music_tracks = {
	1: preload("res://assets/audio/music/level_1_bgm.mp3"),
	2: preload("res://assets/audio/music/level_2_bgm.mp3"),
	3: preload("res://assets/audio/music/level_3_bgm.mp3")
}

func _ready() -> void:
	audio_player_1 = _make_player()
	audio_player_2 = _make_player()
	menu_player = _make_player()

	_menu_stream = load(MENU_TRACK_PATH)
	if _menu_stream:
		if _menu_stream is AudioStreamOggVorbis:
			_menu_stream.loop = true
		elif _menu_stream is AudioStreamMP3:
			_menu_stream.loop = true
		menu_player.stream = _menu_stream

	for lvl in music_tracks:
		var stream = music_tracks[lvl]
		if stream is AudioStreamMP3:
			stream.loop = true

	Events.level_changed.connect(_on_level_changed)
	Events.game_state_changed.connect(_on_game_state_changed)

func _make_player() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = &'Music'
	add_child(player)
	return player

func _on_level_changed(lvl: int, _title: String) -> void:
	play_level(lvl)

func _on_game_state_changed(_old_s: int, new_s: int) -> void:
	# The track for the selected realm is started by battle_field.gd. Starting
	# level 1 here would briefly play the wrong theme before that takes over.
	if new_s == GameManager.GameState.VICTORY or new_s == GameManager.GameState.DEFEAT:
		stop_music(1.5)

## Starts the intro theme. Safe to call from every menu screen: it does nothing
## while the theme is already playing.
func play_menu_music() -> void:
	if is_menu_theme_playing:
		return
	if not _menu_stream:
		return
	is_menu_theme_playing = true
	current_level_playing = 0
	if audio_player_1.playing:
		_fade_to(audio_player_1, SILENT_DB, 1.0)
	if audio_player_2.playing:
		_fade_to(audio_player_2, SILENT_DB, 1.0)
	menu_player.stream = _menu_stream
	menu_player.volume_db = SILENT_DB
	menu_player.play()
	_fade_to(menu_player, MENU_VOLUME_DB, 2.4)

func play_level(lvl: int) -> void:
	var stream = music_tracks.get(lvl)
	if not stream:
		return
	is_menu_theme_playing = false
	if menu_player.playing:
		_fade_to(menu_player, SILENT_DB, 1.0)
	if current_level_playing == lvl and (audio_player_1.playing or audio_player_2.playing):
		return
	current_level_playing = lvl

	var active_p = audio_player_1 if not audio_player_1.playing else audio_player_2
	var inactive_p = audio_player_2 if active_p == audio_player_1 else audio_player_1

	active_p.stream = stream
	active_p.volume_db = SILENT_DB
	active_p.play()
	_fade_to(active_p, LEVEL_VOLUME_DB, 1.4)
	if inactive_p.playing:
		_fade_to(inactive_p, SILENT_DB, 0.9)

func stop_music(fade_time: float = 1.0) -> void:
	current_level_playing = 0
	is_menu_theme_playing = false
	if audio_player_1.playing:
		_fade_to(audio_player_1, SILENT_DB, fade_time)
	if audio_player_2.playing:
		_fade_to(audio_player_2, SILENT_DB, fade_time)
	if menu_player.playing:
		_fade_to(menu_player, SILENT_DB, fade_time)

func _fade_to(player: AudioStreamPlayer, target_db: float, duration: float) -> void:
	if not is_instance_valid(player):
		return
	var key := player.get_instance_id()
	var previous = _player_tweens.get(key)
	if previous is Tween and previous.is_valid():
		previous.kill()
	var tween := create_tween()
	_player_tweens[key] = tween
	tween.tween_property(player, "volume_db", target_db, duration).set_trans(Tween.TRANS_SINE)
	if target_db <= SILENT_DB:
		tween.tween_callback(player.stop)
