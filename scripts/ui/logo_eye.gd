@tool
extends Control

## The eye from the website wordmark. It sits inside the O of the first word and
## keeps the letter readable, so the title reads "L(Eye)RD of the Dungeon".

@export var title_label: Label
@export var prefix: String = "L"
@export var glyph: String = "O"
@export var eye_color: Color = Color(0.925, 0.894, 0.812, 1.0)
@export var pupil_color: Color = Color(0.043, 0.037, 0.055, 1.0)
@export_range(0.1, 1.5, 0.01) var width_ratio: float = 0.5
@export_range(0.05, 1.0, 0.01) var height_ratio: float = 0.27
@export_range(0.1, 1.0, 0.01) var pupil_ratio: float = 0.55
## Distance from the baseline to the middle of the capital letters, in em.
@export_range(0.2, 0.5, 0.01) var cap_center: float = 0.31
## The pupil drifts toward the pointer, as on the website wordmark.
@export var follow_pointer: bool = true
## The eye blinks now and then, like the one on the website.
@export var blink_enabled: bool = true
@export var blink_min_interval: float = 2.4
@export var blink_max_interval: float = 6.0

const CLOSE_TIME := 0.07
const HOLD_TIME := 0.05
const OPEN_TIME := 0.13

var _pupil_offset: Vector2 = Vector2.ZERO
var _blink: float = 0.0
var _blink_running: bool = false
var _blink_elapsed: float = 0.0
var _next_blink: float = 1.5
var _chain: int = 0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next_blink = randf_range(1.0, 3.0)
	if title_label == null and get_parent() is Label:
		title_label = get_parent()
	if is_instance_valid(title_label):
		title_label.resized.connect(_layout)
	_layout()

func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if blink_enabled:
		_update_blink(delta)
	if follow_pointer:
		var viewport := get_viewport()
		if viewport != null:
			var direction := viewport.get_mouse_position() - get_global_rect().get_center()
			var target := Vector2.ZERO
			if direction.length() > 1.0:
				target = direction.normalized() * minf(size.x, size.y) * 0.12
			_pupil_offset = _pupil_offset.lerp(target, 0.18)
	queue_redraw()

## 0 is wide open, 1 is shut. The lid closes fast and opens a little slower.
func _update_blink(delta: float) -> void:
	if not _blink_running:
		_next_blink -= delta
		if _next_blink <= 0.0:
			_blink_running = true
			_blink_elapsed = 0.0
		return
	_blink_elapsed += delta
	if _blink_elapsed < CLOSE_TIME:
		_blink = _blink_elapsed / CLOSE_TIME
	elif _blink_elapsed < CLOSE_TIME + HOLD_TIME:
		_blink = 1.0
	elif _blink_elapsed < CLOSE_TIME + HOLD_TIME + OPEN_TIME:
		_blink = 1.0 - (_blink_elapsed - CLOSE_TIME - HOLD_TIME) / OPEN_TIME
	else:
		_blink = 0.0
		_blink_running = false
		# Now and then the eye blinks twice in a row, never more.
		if _chain == 0 and randf() < 0.22:
			_chain = 1
			_next_blink = 0.18
		else:
			_chain = 0
			_next_blink = randf_range(blink_min_interval, blink_max_interval)

func _layout() -> void:
	if not is_instance_valid(title_label):
		return
	var settings := title_label.label_settings
	if settings == null or settings.font == null:
		return
	var font: Font = settings.font
	var font_size: int = settings.font_size
	var glyph_width := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var prefix_width := font.get_string_size(prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var eye_size := Vector2(glyph_width * width_ratio, font_size * height_ratio)
	var center_y := font.get_ascent(font_size) - font_size * cap_center
	size = eye_size
	position = Vector2(prefix_width + (glyph_width - eye_size.x) * 0.5, center_y - eye_size.y * 0.5)
	queue_redraw()

func _draw() -> void:
	var shut := clampf(_blink, 0.0, 1.0)
	shut = shut * shut * (3.0 - 2.0 * shut)
	var center := size * 0.5
	var radius := size * 0.5
	var squash := 1.0 - 0.92 * shut
	draw_set_transform(center, 0.0, Vector2(1.0, (size.y / size.x) * squash))
	draw_circle(Vector2.ZERO, radius.x, eye_color, true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
	var pupil_radius := minf(radius.x, radius.y) * pupil_ratio * (1.0 - shut)
	if pupil_radius > 0.4:
		draw_circle(center + Vector2(_pupil_offset.x, _pupil_offset.y * squash), pupil_radius, pupil_color)
