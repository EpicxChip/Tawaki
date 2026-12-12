extends Control

## Lets the user choose which screen or window to share. Windows needs this
## because its capture helper can share one part of the screen only. The Linux
## desktop shows its own picker, so this window is only for Windows.

signal picked(target: String)
signal closed

var _panel: PanelContainer
var _list: VBoxContainer
var _share: Button
var _group := ButtonGroup.new()
var _selected := ""


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 34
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
	_panel.custom_minimum_size = Vector2(430, 0)
	_panel.add_theme_stylebox_override("panel", Style.box(Style.SIDEBAR, 10, 24, 20))
	center.add_child(_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_panel.add_child(v)

	var head := HBoxContainer.new()
	v.add_child(head)
	var title := Style.label("Share your screen", 20, Style.TEXT_BRIGHT, true)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	head.add_child(Style.spacer(true))
	var close := Style.text_button("X")
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.tooltip_text = "Close"
	close.pressed.connect(close_dialog)
	head.add_child(close)

	v.add_child(Style.label("Choose a screen or a window. The other person sees it until you stop.",
		12, Style.MUTED, false, true))

	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(0, 270)
	frame.add_theme_stylebox_override("panel", Style.box(Style.PANEL, 6, 6, 6))
	v.add_child(frame)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 2)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	v.add_child(foot)
	foot.add_child(Style.spacer(true))
	var cancel := Style.text_button("Cancel")
	cancel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cancel.pressed.connect(close_dialog)
	foot.add_child(cancel)
	_share = Style.primary_button("Share")
	_share.disabled = true
	_share.pressed.connect(share_now)
	foot.add_child(_share)


## A narrow screen, such as a phone, keeps the window inside the screen.
func fit(width: float) -> void:
	_panel.custom_minimum_size.x = clampf(width - 24.0, 280.0, 430.0)


## Show the list. Each entry has an id, a text, and the name of its group
## ("SCREENS" or "WINDOWS").
func open(entries: Array) -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_group = ButtonGroup.new()
	_selected = ""
	_share.disabled = true
	var section := ""
	var first: Button = null
	for entry in entries:
		var name := String(entry.get("section", ""))
		if name != section:
			section = name
			if section != "":
				_list.add_child(Style.label(section, 11, Style.MUTED, true))
		var row := _row(entry)
		_list.add_child(row)
		if first == null:
			first = row
	visible = true
	if first != null:
		first.set_pressed_no_signal(true)
		_choose(String(entries[0].get("id", "")))


func close_dialog() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


## The Share button, or Enter: give the chosen target to the app.
func share_now() -> void:
	if _selected == "":
		return
	var target := _selected
	visible = false
	picked.emit(target)


func _row(entry: Dictionary) -> Button:
	var id := String(entry.get("id", ""))
	var button := Button.new()
	button.text = String(entry.get("text", id))
	button.toggle_mode = true
	button.button_group = _group
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.custom_minimum_size = Vector2(0, 34)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_stylebox_override("normal", Style.box(Color(0, 0, 0, 0), 4, 10, 6))
	button.add_theme_stylebox_override("hover", Style.box(Style.SIDEBAR_HOVER, 4, 10, 6))
	button.add_theme_stylebox_override("pressed", Style.box(Style.ACCENT, 4, 10, 6))
	button.add_theme_stylebox_override("hover_pressed", Style.box(Style.ACCENT_HOVER, 4, 10, 6))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", Style.TEXT)
	button.add_theme_color_override("font_hover_color", Style.TEXT_BRIGHT)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	button.add_theme_font_size_override("font_size", 14)
	button.toggled.connect(func(on: bool) -> void:
		if on:
			_choose(id)
	)
	return button


func _choose(id: String) -> void:
	if id == "":
		return
	_selected = id
	_share.disabled = false


func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close_dialog()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		close_dialog()
	elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
		share_now()
