class_name Icon
extends Control

## Vector icons drawn in code so the project needs no icon assets.

enum Kind { BUBBLE, PLUS, GEAR, SEND, TRASH, PENGUIN, SEARCH, PHONE, PHONE_END, MIC, MIC_OFF, HEADSET, HEADSET_OFF, PEOPLE, ARROW_LEFT, MENU }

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
		Kind.SEARCH:
			var c := _p(10.8, 10.8)
			draw_arc(c, 6.0 * _k, 0.0, TAU, 28, color, _w, true)
			draw_line(c + Vector2(4.4, 4.4) * _k, c + Vector2(9.4, 9.4) * _k, color, _w, true)
		Kind.PHONE:
			_handset(color, 0.0)
		Kind.PHONE_END:
			_handset(color, PI * 0.75)
		Kind.MIC:
			_mic(color)
		Kind.MIC_OFF:
			_mic(color)
			draw_line(_p(4.0, 4.0), _p(20.0, 20.0), color, _w * 1.3, true)
		Kind.HEADSET:
			_headset(color)
		Kind.HEADSET_OFF:
			_headset(color)
			draw_line(_p(4.0, 4.0), _p(20.0, 20.0), color, _w * 1.3, true)
		Kind.MENU:
			for y in [7.0, 12.0, 17.0]:
				draw_line(_p(5.0, y), _p(19.0, y), color, _w * 1.4, true)
		Kind.ARROW_LEFT:
			draw_polyline(
				PackedVector2Array([_p(15.0, 5.0), _p(9.0, 12.0), _p(15.0, 19.0)]),
				color,
				_w * 1.4,
				true
			)
		Kind.PEOPLE:
			# Two heads with a shoulder under each.
			draw_circle(_p(9.0, 8.6), 3.4 * _k, color)
			draw_circle(_p(16.6, 9.6), 2.7 * _k, color)
			draw_arc(_p(9.0, 18.4), 5.8 * _k, PI, TAU, 18, color, _w, true)
			draw_arc(_p(17.0, 19.2), 4.3 * _k, PI, TAU, 16, color, _w, true)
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


## A phone handset, filled. The outline follows the Material Icons "call"
## glyph (Apache 2.0). The angle turns it: 0 for a call, 135 for the end.
const HANDSET := [
	Vector2(6.02, 10.66), Vector2(7.93, 13.59), Vector2(10.40, 16.06), Vector2(13.34, 17.98),
	Vector2(15.95, 15.40), Vector2(16.32, 15.24), Vector2(16.72, 15.22), Vector2(17.55, 15.46),
	Vector2(18.86, 15.74), Vector2(20.20, 15.88), Vector2(21.18, 15.94), Vector2(21.67, 16.23),
	Vector2(21.96, 16.72), Vector2(22.00, 20.89), Vector2(21.85, 21.45), Vector2(21.45, 21.85),
	Vector2(20.89, 22.00), Vector2(11.35, 19.42), Vector2(4.58, 12.65), Vector2(2.00, 3.11),
	Vector2(2.15, 2.55), Vector2(2.55, 2.15), Vector2(3.11, 2.00), Vector2(7.29, 2.04),
	Vector2(7.78, 2.33), Vector2(8.07, 2.82), Vector2(8.13, 3.80), Vector2(8.27, 5.15),
	Vector2(8.55, 6.45), Vector2(8.79, 7.28), Vector2(8.77, 7.67), Vector2(8.60, 8.05),
	Vector2(6.02, 10.66),
]


func _handset(c: Color, angle: float) -> void:
	var pts := PackedVector2Array()
	for v in HANDSET:
		pts.append(_spin(v, angle))
	draw_colored_polygon(pts, c)


## Turn a point of the 24 by 24 icon box and put it on the screen.
func _spin(v: Vector2, angle: float) -> Vector2:
	return _p(12.0, 12.0) + (v - Vector2(12.0, 12.0)).rotated(angle) * _k


## A microphone: a round top and a cradle below.
func _mic(c: Color) -> void:
	draw_rect(Rect2(_p(9.3, 3.2), Vector2(5.4, 10.6) * _k), c, true)
	draw_arc(_p(12.0, 11.6), 5.6 * _k, 0.0, PI, 20, c, _w, true)
	draw_line(_p(12.0, 17.2), _p(12.0, 20.2), c, _w, true)
	draw_line(_p(8.8, 20.2), _p(15.2, 20.2), c, _w, true)


## Headphones: a band over the head and two ear pieces.
func _headset(c: Color) -> void:
	draw_arc(_p(12.0, 12.2), 7.0 * _k, PI, TAU, 24, c, _w, true)
	draw_rect(Rect2(_p(3.4, 11.8), Vector2(3.6, 6.4) * _k), c, true)
	draw_rect(Rect2(_p(17.0, 11.8), Vector2(3.6, 6.4) * _k), c, true)
