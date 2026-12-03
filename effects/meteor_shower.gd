extends Node2D
## Age of War style meteor barrage: instead of one big rock, a long rain of
## small meteors sweeps the whole battlefield from side to side.

const METEOR_SCENE := preload("res://effects/meteor_effect.tscn")
const METEOR_COUNT := 20
## Seconds over which the meteors are released.
const SPAWN_SPAN := 3.8
const FIELD_X := Vector2(150.0, 1130.0)
const LANE_JITTER := 14.0
## Extra time kept alive so the last meteor can land.
const SETTLE_TIME := 1.0

## Y positions of the three lanes for the current level, set before adding.
var lane_ys: Array = [430.0, 452.0, 475.0]
## Forwarded to every meteor: called on impact with (target_position, lane).
var impact_callback: Callable = Callable()

var _rng := RandomNumberGenerator.new()
## One x per meteor, each taken from its own slice of the map so the barrage
## sweeps the whole battlefield instead of clustering in the middle.
var _pending_x: Array = []


func _ready() -> void:
	_rng.randomize()
	for i in METEOR_COUNT:
		var t := (float(i) + _rng.randf_range(0.15, 0.85)) / float(METEOR_COUNT)
		_pending_x.append(lerpf(FIELD_X.x, FIELD_X.y, t))
	_pending_x.shuffle()
	var spacing := SPAWN_SPAN / float(METEOR_COUNT)
	for i in METEOR_COUNT:
		_spawn_meteor()
		await get_tree().create_timer(spacing * _rng.randf_range(0.6, 1.4)).timeout
	await get_tree().create_timer(SETTLE_TIME).timeout
	queue_free()


func _spawn_meteor() -> void:
	var meteor = METEOR_SCENE.instantiate()
	var lane := _random_lane()
	meteor.target_position = Vector2(_take_x(), _lane_y(lane))
	meteor.start_offset = Vector2(
		_rng.randf_range(120.0, 300.0),
		_rng.randf_range(-560.0, -420.0)
	)
	meteor.fall_duration = _rng.randf_range(0.5, 0.8)
	meteor.sprite_scale = _rng.randf_range(1.15, 1.6)
	meteor.impact_scale = _rng.randf_range(0.32, 0.5)
	meteor.lane_index = lane
	meteor.impact_callback = impact_callback
	meteor.effect_parent = get_parent()
	add_child(meteor)


func _take_x() -> float:
	if _pending_x.is_empty():
		return _rng.randf_range(FIELD_X.x, FIELD_X.y)
	return float(_pending_x.pop_back())


func _random_lane() -> int:
	if lane_ys.is_empty():
		return 1
	return _rng.randi_range(0, lane_ys.size() - 1)


func _lane_y(lane: int) -> float:
	if lane_ys.is_empty():
		return 452.0
	var base_y: float = float(lane_ys[clampi(lane, 0, lane_ys.size() - 1)])
	return base_y + _rng.randf_range(-LANE_JITTER, LANE_JITTER)
