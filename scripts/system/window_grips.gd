class_name WindowGrips
extends Control

## Thin edges that let the user resize a window without a system title bar.

const EDGE := 3
const CORNER := 12


class Grip extends Control:
	var edge := DisplayServer.WINDOW_EDGE_LEFT

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			DisplayServer.window_start_resize(edge)
			accept_event()


## Add the grips on top of the other children of the parent control.
static func attach(parent: Control) -> WindowGrips:
	var grips := WindowGrips.new()
	grips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grips.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(grips)
	grips._build()
	return grips


func _build() -> void:
	var left := _grip(DisplayServer.WINDOW_EDGE_LEFT, Control.CURSOR_HSIZE)
	left.anchor_bottom = 1.0
	left.offset_right = EDGE

	var right := _grip(DisplayServer.WINDOW_EDGE_RIGHT, Control.CURSOR_HSIZE)
	right.anchor_left = 1.0
	right.anchor_right = 1.0
	right.anchor_bottom = 1.0
	right.offset_left = -EDGE

	var bottom := _grip(DisplayServer.WINDOW_EDGE_BOTTOM, Control.CURSOR_VSIZE)
	bottom.anchor_top = 1.0
	bottom.anchor_right = 1.0
	bottom.anchor_bottom = 1.0
	bottom.offset_top = -EDGE

	var bottom_left := _grip(DisplayServer.WINDOW_EDGE_BOTTOM_LEFT, Control.CURSOR_FDIAGSIZE)
	bottom_left.anchor_top = 1.0
	bottom_left.anchor_bottom = 1.0
	bottom_left.offset_right = CORNER
	bottom_left.offset_top = -CORNER

	var bottom_right := _grip(DisplayServer.WINDOW_EDGE_BOTTOM_RIGHT, Control.CURSOR_BDIAGSIZE)
	bottom_right.anchor_left = 1.0
	bottom_right.anchor_top = 1.0
	bottom_right.anchor_right = 1.0
	bottom_right.anchor_bottom = 1.0
	bottom_right.offset_left = -CORNER
	bottom_right.offset_top = -CORNER


func _grip(edge: int, cursor: int) -> Grip:
	var g := Grip.new()
	g.edge = edge
	g.mouse_filter = Control.MOUSE_FILTER_STOP
	g.mouse_default_cursor_shape = cursor
	add_child(g)
	return g
