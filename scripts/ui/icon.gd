class_name Icon
extends Control

## Vector icons drawn in code so the project needs no icon assets.

enum Kind { BUBBLE, PLUS, GEAR, SEND, TRASH, PENGUIN }

const BEAK := Color("#f2a33c")
const EYE := Color("#1e1f22")

var kind: int = Kind.BUBBLE:
	set(value):
		kind = value
		queue_redraw()

var color: Color = Color("#949ba4"):
	set(value):
		color = value
		queue_redraw()

var line_width: float = 2.0:
	set(value):
		line_width = value
		queue_redraw()

var _k := 1.0
var _o := Vector2.ZERO
var _w := 2.0


static func make(icon_kind: int, icon_color = null, px: float = 20.0) -> Icon:
	var ic := Icon.new()
	ic.kind = icon_kind
	if icon_color is Color:
		ic.color = icon_color
	ic.custom_minimum_size = Vector2(px, px)
	ic.size = Vector2(px, px)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return ic


func _p(x: float, y: float) -> Vector2:
	return _o + Vector2(x, y) * _k


func _draw() -> void:
	var s := minf(size.x, size.y)
	_k = s / 24.0
	_o = (size - Vector2(s, s)) * 0.5
	_w = maxf(1.0, line_width * _k)
	_draw_icon()


func _draw_icon() -> void:
	match kind:
		Kind.BUBBLE:
			draw_polyline(
				PackedVector2Array(
					[
						_p(4.5, 4.5),
						_p(19.5, 4.5),
						_p(19.5, 15.0),
						_p(11.4, 15.0),
						_p(6.6, 19.8),
						_p(6.6, 15.0),
						_p(4.5, 15.0),
						_p(4.5, 4.5),
					]
				),
				color,
				_w,
				true
			)
		Kind.PLUS:
			draw_line(_p(12.0, 4.8), _p(12.0, 19.2), color, _w, true)
			draw_line(_p(4.8, 12.0), _p(19.2, 12.0), color, _w, true)
		Kind.GEAR:
			draw_arc(_p(12.0, 12.0), 7.0 * _k, 0.0, TAU, 32, color, _w, true)
			draw_arc(_p(12.0, 12.0), 2.8 * _k, 0.0, TAU, 18, color, _w, true)
			for i in 8:
				var a: float = TAU * float(i) / 8.0
				draw_line(
					_p(12.0, 12.0) + Vector2(cos(a), sin(a)) * 7.0 * _k,
					_p(12.0, 12.0) + Vector2(cos(a), sin(a)) * 9.6 * _k,
					color,
					_w,
					true
				)
		Kind.SEND:
			draw_colored_polygon(
				PackedVector2Array([_p(3.0, 11.2), _p(21.5, 3.0), _p(12.6, 21.5), _p(10.0, 13.6)]),
				color
			)
		Kind.PENGUIN:
			var outline := PackedVector2Array()
			for i in 40:
				var a: float = TAU * float(i) / 40.0
				outline.append(_p(12.0 + 6.5 * cos(a), 13.3 + 8.3 * sin(a)))
			draw_colored_polygon(outline, color)
			draw_circle(_p(9.9, 9.0), 0.95 * _k, EYE)
			draw_circle(_p(14.1, 9.0), 0.95 * _k, EYE)
			draw_colored_polygon(
				PackedVector2Array([_p(11.0, 10.6), _p(13.0, 10.6), _p(12.0, 12.3)]), BEAK
			)
			draw_rect(Rect2(_p(9.1, 20.7), Vector2(2.5, 1.4) * _k), BEAK)
			draw_rect(Rect2(_p(12.4, 20.7), Vector2(2.5, 1.4) * _k), BEAK)
		Kind.TRASH:
			draw_line(_p(4.0, 6.5), _p(20.0, 6.5), color, _w, true)
			draw_polyline(
				PackedVector2Array([_p(9.5, 6.5), _p(10.4, 3.5), _p(13.6, 3.5), _p(14.5, 6.5)]),
				color,
				_w,
				true
			)
			draw_polyline(
				PackedVector2Array([_p(6.4, 6.5), _p(7.4, 20.5), _p(16.6, 20.5), _p(17.6, 6.5)]),
				color,
				_w,
				true
			)
			draw_line(_p(10.4, 10.0), _p(10.4, 17.0), color, _w, true)
			draw_line(_p(13.6, 10.0), _p(13.6, 17.0), color, _w, true)
