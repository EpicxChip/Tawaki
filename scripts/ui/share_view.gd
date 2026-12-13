class_name ShareView
extends VBoxContainer

## The screen share of a call. A red strip tells you that you share, with a
## small preview of the picture you send, and a panel shows the picture of the
## other person. You can share and watch at the same time.

signal stop_requested
## The Fullscreen button of the other person's picture.
signal fullscreen_requested

var _own: PanelContainer
var _own_label: Label
var _stop: Button
var _preview_frame: PanelContainer
var _preview: TextureRect
var _viewer: PanelContainer
var _caption: Label
var _full: Button
var _pic: TextureRect
var _compact := false


func _init() -> void:
	add_theme_constant_override("separation", 6)
	visible = false

	# Your own share: a small picture, a red strip and a way out.
	_own = PanelContainer.new()
	_own.visible = false
	_own.add_theme_stylebox_override("panel", Style.box(Style.RED, 0, 14, 6))
	var own_row := HBoxContainer.new()
	own_row.add_theme_constant_override("separation", 10)
	_own.add_child(own_row)
	_preview_frame = PanelContainer.new()
	_preview_frame.add_theme_stylebox_override("panel", Style.box(Style.CHAT, 4))
	_preview_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_preview_frame.visible = false
	_preview = TextureRect.new()
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_preview.custom_minimum_size = Vector2(96, 54)
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_frame.add_child(_preview)
	own_row.add_child(_preview_frame)
	_own_label = Style.label("You are sharing your screen.", 13, Color.WHITE, true)
	_own_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	own_row.add_child(_own_label)
	own_row.add_child(Style.spacer(true))
	_stop = Style.text_button("Stop sharing")
	_stop.add_theme_color_override("font_color", Color.WHITE)
	_stop.add_theme_color_override("font_hover_color", Color.WHITE)
	_stop.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_stop.tooltip_text = "Stop sending your screen"
	_stop.pressed.connect(func() -> void: stop_requested.emit())
	own_row.add_child(_stop)
	add_child(_own)

	# The other person's share.
	_viewer = PanelContainer.new()
	_viewer.visible = false
	_viewer.add_theme_stylebox_override("panel", Style.box(Style.PANEL))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 10)
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_top", 6)
	pad.add_theme_constant_override("margin_bottom", 6)
	pad.add_child(column)
	_viewer.add_child(pad)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	column.add_child(head)
	_caption = Style.label("", 12, Style.MUTED)
	_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_caption)
	head.add_child(Style.spacer(true))
	_full = Style.text_button("Fullscreen")
	_full.add_theme_color_override("font_color", Style.MUTED)
	_full.add_theme_color_override("font_hover_color", Style.TEXT_BRIGHT)
	_full.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_full.tooltip_text = "Show the screen on the whole window"
	_full.pressed.connect(func() -> void: fullscreen_requested.emit())
	head.add_child(_full)
	_pic = TextureRect.new()
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_pic.custom_minimum_size = Vector2(0, 240)
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_pic)
	add_child(_viewer)


## Your own share. While starting is true, the desktop still waits for the
## user to pick a screen in its dialog.
func show_own(starting := false) -> void:
	_own.visible = true
	_own_label.text = "Choose the screen to share." if starting else "You are sharing your screen."
	_stop.text = "Cancel" if starting else ("Stop" if _compact else "Stop sharing")
	_stop.tooltip_text = "Close the screen picker" if starting else "Stop sending your screen"
	_preview_frame.visible = not starting and _preview.texture != null
	_sync_visible()


## A small picture of what this app sends.
func set_preview(tex: Texture2D) -> void:
	_preview.texture = tex
	_preview_frame.visible = tex != null and _own.visible and _stop.text != "Cancel"


func hide_own() -> void:
	_own.visible = false
	_sync_visible()


## The picture of the other person. It stays next to your own strip.
func show_screen(person: String, tex: Texture2D) -> void:
	_viewer.visible = true
	_caption.text = "Screen of %s" % person
	_pic.texture = tex
	_sync_visible()


func hide_screen() -> void:
	_viewer.visible = false
	_pic.texture = null
	_sync_visible()


func hide_view() -> void:
	_own.visible = false
	_viewer.visible = false
	_pic.texture = null
	_sync_visible()


## Hide the whole panel when neither a share nor a picture shows.
func _sync_visible() -> void:
	visible = _own.visible or _viewer.visible


## A phone has less height for the picture.
func set_compact(value: bool) -> void:
	if _pic == null:
		return
	_compact = value
	_pic.custom_minimum_size = Vector2(0, 150 if value else 240)
	_preview.custom_minimum_size = Vector2(72, 40) if value else Vector2(96, 54)
	_stop.text = "Stop" if value else "Stop sharing"
