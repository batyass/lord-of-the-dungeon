@tool
extends Control

signal pressed

## Every menu entry joins this group so a single highlight can travel the whole
## screen, even when the rows live in different containers.
const ROW_GROUP := "menu_rows"

@export_category("Settings")
@export var text: String = "NEW BUTTON"
@export var font_size: int = 22
@export var hover_pointer_offset: float = 16.0
@export var default_color: Color = Color(0.851, 0.804, 0.706, 1.0)
@export var hover_color: Color = Color(0.933, 0.82, 0.596, 1.0)
## Left-aligned rows read like the vertical lists of a FromSoftware menu. The
## diamond marker and the gold band then give the row its selected look.
@export var left_aligned: bool = false
@export var indent: float = 30.0

@export_category("ButtonElements")
@export var button: Button
@export var label_background_nodes: Array[Label]
@export var label_foreground_node: Label
@export var focus_rule: ColorRect
@export var row_band: CanvasItem
@export var marker: CanvasItem
@export var show_hover_pointer: bool = false
@export var hover_pointer: Control
@export var dark: bool = false

var editor_update_previous_text: String
var _mouse_inside: bool = false
var _keyboard_focus: bool = false

func _ready() -> void:
	if not is_in_group(ROW_GROUP):
		add_to_group(ROW_GROUP)
	if dark:
		default_color = Color(0.15, 0.15, 0.18, 1.0)
		for label_node in label_background_nodes:
			if is_instance_valid(label_node):
				label_node.visible = false
	if is_instance_valid(hover_pointer):
		hover_pointer.pivot_offset = Vector2.ZERO
	if is_instance_valid(focus_rule):
		focus_rule.visible = false
	if is_instance_valid(row_band):
		row_band.visible = false
	if is_instance_valid(marker):
		marker.visible = false
	_apply_alignment()
	_center_marker()
	set_text(text)
	_refresh_look()

	if button:
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		button.mouse_entered.connect(_on_mouse_entered)
		button.mouse_exited.connect(_on_mouse_exited)
		button.pressed.connect(_on_button_pressed)

	focus_entered.connect(_on_focus_entered)
	focus_exited.connect(_on_focus_exited)
	resized.connect(_update_pointer_position)
	resized.connect(_center_marker)

func _process(_delta: float) -> void:
	if not Engine.is_editor_hint():
		return

	if text != editor_update_previous_text:
		editor_update_previous_text = text
		set_text(text)

func _apply_alignment() -> void:
	if not is_instance_valid(label_foreground_node):
		return
	if left_aligned:
		label_foreground_node.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label_foreground_node.offset_left = indent
		label_foreground_node.offset_right = -8.0
		if is_instance_valid(focus_rule):
			focus_rule.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
			focus_rule.offset_left = indent
			focus_rule.offset_top = -5.0
			focus_rule.offset_right = -12.0
			focus_rule.offset_bottom = -4.0
	else:
		label_foreground_node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label_foreground_node.offset_left = 0.0
		label_foreground_node.offset_right = 0.0

func _set_selected_look(active: bool) -> void:
	if is_instance_valid(row_band):
		row_band.visible = active
	if is_instance_valid(marker):
		marker.visible = active
	# List rows already carry the gold band and the diamond, so the underline
	# stays for the centred buttons only.
	if is_instance_valid(focus_rule) and not left_aligned:
		focus_rule.visible = active

## One row of a list is lit at a time: the pointer wins over the keyboard focus,
## so sliding the mouse never leaves two highlights on screen.
func _is_selected() -> bool:
	if _mouse_inside:
		return true
	return _keyboard_focus and not _sibling_is_hovered()

func _sibling_is_hovered() -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	for other in tree.get_nodes_in_group(ROW_GROUP):
		if other == self or not is_instance_valid(other):
			continue
		if other.get("_mouse_inside") == true:
			return true
	return false

func _refresh_look() -> void:
	var selected := _is_selected()
	if is_instance_valid(label_foreground_node) and label_foreground_node.label_settings:
		label_foreground_node.label_settings.font_color = hover_color if selected else default_color
	_set_selected_look(selected)
	if is_instance_valid(hover_pointer):
		if selected and show_hover_pointer:
			_update_pointer_position()
		hover_pointer.visible = selected and show_hover_pointer

func _refresh_siblings() -> void:
	var tree := get_tree()
	if tree == null:
		return
	for other in tree.get_nodes_in_group(ROW_GROUP):
		if other == self or not is_instance_valid(other):
			continue
		if other.has_method("_refresh_look"):
			other.call("_refresh_look")

func _on_mouse_entered() -> void:
	_mouse_inside = true
	# The pointer takes the keyboard focus with it. When it leaves the rows the
	# highlight stays on the last row it touched, instead of jumping back to the
	# entry that the scene focused at start.
	if focus_mode != Control.FOCUS_NONE:
		grab_focus()
	_refresh_look()
	_refresh_siblings()

func _on_mouse_exited() -> void:
	_mouse_inside = false
	_refresh_look()
	_refresh_siblings()

func _on_focus_entered() -> void:
	# The root control is the focus target, so the label highlights and Enter / Space
	# activate the entry without a second focus stop inside the flat click button.
	_keyboard_focus = true
	_refresh_look()
	_refresh_siblings()

func _on_focus_exited() -> void:
	_keyboard_focus = false
	_refresh_look()
	_refresh_siblings()

func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		accept_event()
		_on_button_pressed()

func set_text(new_text: String) -> void:
	text = new_text
	for label_node in label_background_nodes:
		if is_instance_valid(label_node) and label_node.label_settings:
			label_node.label_settings = label_node.label_settings.duplicate()
			label_node.text = text
			label_node.label_settings.font_size = font_size

	if is_instance_valid(label_foreground_node) and label_foreground_node.label_settings:
		label_foreground_node.label_settings = label_foreground_node.label_settings.duplicate()
		label_foreground_node.text = text
		label_foreground_node.label_settings.font_size = font_size
		label_foreground_node.label_settings.font_color = hover_color if _is_selected() else default_color

	_update_pointer_position()

## The diamond marker keeps the vertical centre of the row, whatever the row
## height (small SELECT rows, tall difficulty rows).
func _center_marker() -> void:
	if not is_instance_valid(marker) or not marker is Control:
		return
	var marker_control: Control = marker
	var current_center: float = marker_control.position.y + marker_control.size.y * 0.5
	marker_control.position.y += size.y * 0.5 - current_center

func _update_pointer_position() -> void:
	if not is_instance_valid(hover_pointer) or not is_instance_valid(label_foreground_node) or not label_foreground_node.label_settings or not label_foreground_node.label_settings.font:
		return
	if hover_pointer.pivot_offset != Vector2.ZERO:
		hover_pointer.pivot_offset = Vector2.ZERO
	var text_width = label_foreground_node.label_settings.font.get_string_size(label_foreground_node.text, HORIZONTAL_ALIGNMENT_CENTER, -1, label_foreground_node.label_settings.font_size).x
	var ptr_w = hover_pointer.size.x * hover_pointer.scale.x
	var ptr_h = hover_pointer.size.y * hover_pointer.scale.y
	var text_start_x = (size.x - text_width) * 0.5
	var offset_x = maxf(hover_pointer_offset, 4.0)
	hover_pointer.position.x = text_start_x - ptr_w - offset_x
	hover_pointer.position.y = (size.y - ptr_h) * 0.5

func _on_button_pressed() -> void:
	if is_inside_tree():
		grab_focus()
	pressed.emit()
