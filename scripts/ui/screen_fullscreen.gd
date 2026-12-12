extends Control

## The screen of the other person fills the whole window, like a fullscreen
## stream. The Exit fullscreen button, or the Escape key, goes back to the chat.

signal closed

var _pic: TextureRect
var _caption: Label
var _exit: Button
## The window mode before the picture filled the screen.
var _was_mode := Window.MODE_WINDOWED
var _changed_mode := false
## The screen direction before the picture filled the screen.
var _was_orientation := DisplayServer.SCREEN_PORTRAIT
var _changed_orientation := false


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# The picture sits under the top bar, so the buttons stay easy to reach.
	_pic = TextureRect.new()
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pic)
	_pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pic.offset_top = 46

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 16
	top.offset_right = -16
	top.offset_top = 8

	_caption = Style.label("", 14, Color(1, 1, 1, 0.9))
	_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_caption)
	top.add_child(Style.spacer(true))

	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", Style.box(Color(1, 1, 1, 0.14), 14, 12, 6))
	top.add_child(box)
	_exit = Style.text_button("Exit fullscreen")
	_exit.add_theme_color_override("font_color", Color.WHITE)
	_exit.add_theme_color_override("font_hover_color", Color.WHITE)
	_exit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_exit.tooltip_text = "Back to the chat (Escape)"
	_exit.pressed.connect(close)
	box.add_child(_exit)


## Show the picture of that person on the whole screen.
func open(person: String, tex: Texture2D) -> void:
	_caption.text = "Screen of %s" % person if person != "" else "Shared screen"
	_pic.texture = tex
	visible = true
	if is_mobile():
		# The phone is locked to portrait for the chat. A shared screen is
		# wide, so turn it while the picture fills the screen.
		_was_orientation = DisplayServer.screen_get_orientation()
		if _was_orientation != DisplayServer.SCREEN_LANDSCAPE:
			_changed_orientation = true
			DisplayServer.screen_set_orientation(DisplayServer.SCREEN_LANDSCAPE)
	else:
		_was_mode = get_window().mode
		if _was_mode != Window.MODE_FULLSCREEN:
			_changed_mode = true
			get_window().mode = Window.MODE_FULLSCREEN
	move_to_front()


## Go back to the chat, and to the window as it was.
func close() -> void:
	if not visible:
		return
	visible = false
	_pic.texture = null
	if _changed_orientation:
		DisplayServer.screen_set_orientation(_was_orientation)
		_changed_orientation = false
	if _changed_mode:
		get_window().mode = _was_mode
		_changed_mode = false
	closed.emit()


## The other person's picture changed while the view is open.
func set_picture(tex: Texture2D) -> void:
	_pic.texture = tex


func is_mobile() -> bool:
	return OS.has_feature("android") or OS.has_feature("mobile")


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE:
		accept_event()
		close()
