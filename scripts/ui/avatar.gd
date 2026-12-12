class_name Avatar
extends Control

## Round avatar with a picture or an initial letter, and an optional status dot.

const MASK_SHADER := preload("res://assets/avatar_mask.gdshader")

static var PALETTE: Array[Color] = [
	Color("#5865f2"),
	Color("#3ba55d"),
	Color("#faa61a"),
	Color("#eb459e"),
	Color("#ed4245"),
	Color("#9b84ec"),
	Color("#1abc9c"),
	Color("#e67e22"),
]

var display_name := "":
	set(value):
		display_name = value
		queue_redraw()

var tint := Color("#5865f2"):
	set(value):
		tint = value
		queue_redraw()

var status := "":
	set(value):
		status = value
		if _dot != null:
			_dot.visible = value != ""
			_dot.color = Style.status_color(value)
		queue_redraw()

## Color behind the status ring, so it blends with the panel it sits on.
var ring := Color("#2b2d31"):
	set(value):
		ring = value
		if _dot != null:
			_dot.ring = value
		queue_redraw()

## When set, the avatar shows this picture instead of the initial letter.
var texture: Texture2D = null:
	set(value):
		texture = value
		if _image != null:
			_image.texture = value
			_image.visible = value != null
		queue_redraw()

var _image: TextureRect
var _dot: Dot


class Dot extends Control:
	var color := Color.WHITE
	var ring := Color.BLACK

	func _draw() -> void:
		var d := minf(size.x, size.y)
		var pad := maxf(2.0, d * 0.06)
		var r := maxf(3.5, d * 0.14)
		var pos := Vector2(size.x - r - pad, size.y - r - pad)
		draw_circle(pos, r + pad, ring)
		draw_circle(pos, r, color)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_image = TextureRect.new()
	_image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_SCALE
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_image.visible = false
	var mat := ShaderMaterial.new()
	mat.shader = MASK_SHADER
	_image.material = mat
	add_child(_image)

	_dot = Dot.new()
	_dot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dot.visible = false
	add_child(_dot)
	_dot.ring = ring


static func color_for(person: String) -> Color:
	var h := 0
	for i in person.length():
		h = (h * 31 + person.unicode_at(i)) % 100000
	return PALETTE[h % PALETTE.size()]


func _draw() -> void:
	if texture != null:
		return
	var d := minf(size.x, size.y)
	var c := size * 0.5
	var r := d * 0.5
	if status != "":
		draw_circle(c, r, ring)
		r -= maxf(2.0, d * 0.06)
	draw_circle(c, r, tint)
	var fs := int(maxf(9.0, r * 1.05))
	var letter := display_name.substr(0, 1).to_upper()
	draw_string(
		Style.bold(),
		Vector2(0, c.y + fs * 0.36),
		letter,
		HORIZONTAL_ALIGNMENT_CENTER,
		size.x,
		fs,
		Color.WHITE
	)
