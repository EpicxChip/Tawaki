class_name FriendsDialog
extends Control

## Shows the user's own friend code, adds codes of other people, and lists
## the friends. A friend is only the public key, so a stranger cannot pretend.

signal closed
## A code was added or removed, so the chats must look at the list again.
signal changed

var _panel: PanelContainer
var _code: LineEdit
var _status: Label
var _list: VBoxContainer
var _friends: Friends
var _own := ""


## A narrow screen, such as a phone, keeps the window inside the screen.
func fit(width: float) -> void:
	_panel.custom_minimum_size.x = clampf(width - 24.0, 260.0, 470.0)


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 33
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_dim_input)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(470, 0)
	_panel.add_theme_stylebox_override("panel", Style.box(Style.SIDEBAR, 10, 24, 20))
	center.add_child(_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_panel.add_child(v)

	var head := HBoxContainer.new()
	v.add_child(head)
	var title := Style.label("Friends", 20, Style.TEXT_BRIGHT, true)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	head.add_child(Style.spacer(true))
	var close := Style.text_button("X")
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.tooltip_text = "Close"
	close.pressed.connect(close_dialog)
	head.add_child(close)

	v.add_child(Style.label("YOUR FRIEND CODE", 11, Style.MUTED, true))
	var mine := HBoxContainer.new()
	mine.add_theme_constant_override("separation", 8)
	v.add_child(mine)
	_code = Style.field("", "")
	_code.editable = false
	_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code.add_theme_font_size_override("font_size", 12)
	mine.add_child(_code)
	var copy := Style.primary_button("Copy")
	copy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	copy.pressed.connect(_on_copy)
	mine.add_child(copy)
	v.add_child(Style.label("Send this code to a friend. The code is your public key, not a password.", 12, Style.MUTED, false, true))

	v.add_child(Style.hline())

	v.add_child(Style.label("ADD A FRIEND", 11, Style.MUTED, true))
	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 8)
	v.add_child(add_row)
	var field := Style.field("Paste a friend code", "")
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.text_submitted.connect(func(_text: String) -> void: _on_add(field))
	add_row.add_child(field)
	var add := Style.primary_button("Add")
	add.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add.pressed.connect(func() -> void: _on_add(field))
	add_row.add_child(add)

	_status = Style.label("", 12, Style.MUTED, false, true)
	v.add_child(_status)

	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(0, 150)
	frame.add_theme_stylebox_override("panel", Style.box(Style.PANEL, 6, 10, 8))
	v.add_child(frame)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)

	var foot := HBoxContainer.new()
	v.add_child(foot)
	foot.add_child(Style.spacer(true))
	var done := Style.primary_button("Done")
	done.pressed.connect(close_dialog)
	foot.add_child(done)


func open(own_code: String, friends: Friends) -> void:
	_own = own_code
	_friends = friends
	_code.text = own_code
	_status.text = ""
	_status.add_theme_color_override("font_color", Style.MUTED)
	_refresh()
	visible = true


func close_dialog() -> void:
	visible = false
	closed.emit()


func _refresh() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var items: Array = _friends.all() if _friends != null else []
	if items.is_empty():
		_list.add_child(Style.label("No friends yet. Paste a code above.", 13, Style.MUTED, false, true))
		return
	for item in items:
		_list.add_child(_row(item))


func _row(item: Dictionary) -> Control:
	var code := String(item["code"])
	var person := String(item["name"])
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(Style.label(person if person != "" else "No name yet", 14, Style.TEXT_BRIGHT, true))
	var short := code.replace(Identity.CODE_PREFIX, "")
	v.add_child(Style.label(short, 12, Style.FAINT))

	var remove := Style.text_button("Remove")
	remove.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	remove.pressed.connect(func() -> void:
		_friends.remove(code)
		_refresh()
		changed.emit()
	)
	h.add_child(remove)
	return h


func _on_copy() -> void:
	if _own == "":
		return
	DisplayServer.clipboard_set(_own)
	_status.text = "Code copied."
	_status.add_theme_color_override("font_color", Style.GREEN)


func _on_add(field: LineEdit) -> void:
	var err := _friends.add(field.text)
	if err != "":
		_status.text = err
		_status.add_theme_color_override("font_color", Style.RED)
		return
	field.text = ""
	_status.text = "Friend added. Their chat is no longer a request when they connect."
	_status.add_theme_color_override("font_color", Style.GREEN)
	_refresh()
	changed.emit()


func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close_dialog()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close_dialog()
		get_viewport().set_input_as_handled()
