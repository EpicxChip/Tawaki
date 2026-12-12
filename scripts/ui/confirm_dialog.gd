class_name ConfirmDialog
extends Control

## Small modal that asks for confirmation before a destructive action.

signal confirmed
signal cancelled

var _title: Label
var _message: Label


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 30
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_dim_input)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(400, 0)
	panel.add_theme_stylebox_override("panel", Style.box(Style.SIDEBAR, 10, 24, 20))
	center.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)

	_title = Style.label("", 18, Style.TEXT_BRIGHT, true, true)
	v.add_child(_title)

	_message = Style.label("", 14, Style.MUTED, false, true)
	v.add_child(_message)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(row)

	var cancel := Style.text_button("Cancel")
	cancel.pressed.connect(_on_cancel)
	row.add_child(cancel)

	var delete := Style.danger_button("Delete")
	delete.pressed.connect(_on_confirm)
	row.add_child(delete)


func open(title: String, message: String) -> void:
	_title.text = title
	_message.text = message
	visible = true


func close_dialog() -> void:
	visible = false


func _on_confirm() -> void:
	visible = false
	confirmed.emit()


func _on_cancel() -> void:
	visible = false
	cancelled.emit()


func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_on_cancel()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_on_cancel()
		get_viewport().set_input_as_handled()
