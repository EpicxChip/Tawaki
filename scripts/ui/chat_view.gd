class_name ChatView
extends PanelContainer

## Header, message history and the message box for one conversation.

signal message_sent(text: String)
signal connections_requested
signal delete_requested
signal typing_changed(has_text: bool)
signal call_requested
signal file_picked(path: String)
signal save_requested(msg: Dictionary)

var _body: VBoxContainer
var _empty: Control
var _list: VBoxContainer
var _scroll: ScrollContainer
var _title: Label
var _state: Label
var _avatar: Avatar
var _input: LineEdit
var _send: Button
var _send_icon: Icon
var _last_author := ""
var _last_date := ""
var _name := ""
var _online := false
var _peer_avatar: Texture2D = null
var _peer_color := Style.ACCENT
var _self_color := Style.ACCENT
var _self_avatar: Texture2D = null
var _peer_avatars: Array[Avatar] = []
var _self_avatars: Array[Avatar] = []
var _overlay: Control
var _emote_button: Button
var _emote_menu: EmoteMenu
var _emote_catcher: Control
var _preview_row: HBoxContainer
var _typing_guard := false
var _peer_typing := false
var _transfer: Label
var _file_dialog: FileDialog
var _call_panel: CallPanel


func _init() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	clip_contents = true

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	# The call bar stays outside the chat body, so a call can be answered
	# also when no conversation is open.
	_call_panel = CallPanel.new()
	root.add_child(_call_panel)

	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 0)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_body)
	_body.add_child(_build_header())

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(_scroll)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 16)
	m.add_theme_constant_override("margin_right", 16)
	m.add_theme_constant_override("margin_top", 16)
	m.add_theme_constant_override("margin_bottom", 8)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(m)

	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 17)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_child(_list)

	_body.add_child(_build_input())

	_empty = _build_empty()
	root.add_child(_empty)
	_build_emote_overlay()

	_file_dialog = FileDialog.new()
	_file_dialog.use_native_dialog = true
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.title = "Send a picture or a file"
	_file_dialog.filters = PackedStringArray([
		"*.png, *.jpg, *.jpeg, *.webp ; Pictures",
		"* ; Any file",
	])
	_file_dialog.file_selected.connect(func(path: String) -> void: file_picked.emit(path))
	add_child(_file_dialog)


func show_empty() -> void:
	_close_emote_menu()
	set_transfer_text("")
	_body.visible = false
	_empty.visible = true
	_name = ""
	_last_author = ""
	_last_date = ""

func show_conversation(display_name: String, messages: Array, online: bool, tint: Color, avatar_tex: Texture2D = null) -> void:
	_close_emote_menu()
	set_transfer_text("")
	_body.visible = true
	_empty.visible = false
	_name = display_name
	_last_author = ""
	_last_date = ""
	_peer_typing = false
	_peer_avatar = avatar_tex
	_peer_color = tint
	_peer_avatars.clear()
	_self_avatars.clear()

	_avatar.display_name = display_name
	_avatar.tint = tint
	_avatar.texture = avatar_tex
	_title.text = display_name
	_title.add_theme_color_override("font_color", tint)
	_input.placeholder_text = "Message @%s" % display_name
	_set_online(online)

	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()

	_add_intro(display_name, tint, avatar_tex)
	var count := 0
	for msg in messages:
		_append(msg)
		count += 1
	if count == 0:
		_list.add_child(Style.label("No messages yet. Say hello!", 15, Style.MUTED))
	_scroll_to_bottom()


func update_header(display_name: String, online: bool, avatar_tex: Texture2D = null, color := Color.TRANSPARENT) -> void:
	if _name == "":
		return
	_name = display_name
	_peer_avatar = avatar_tex
	if color.a > 0.0:
		_peer_color = color
	_avatar.display_name = display_name
	_avatar.tint = _peer_color
	_avatar.texture = avatar_tex
	_title.add_theme_color_override("font_color", _peer_color)
	for av in _peer_avatars:
		if is_instance_valid(av):
			av.texture = avatar_tex
	_title.text = display_name
	_input.placeholder_text = "Message @%s" % display_name
	_set_online(online)


func add_message(msg: Dictionary) -> void:
	_append(msg)
	_scroll_to_bottom()


## The color of your own name, on your screen.
func set_self_color(color: Color) -> void:
	_self_color = color


func set_self_avatar(tex: Texture2D) -> void:
	_self_avatar = tex
	for av in _self_avatars:
		if is_instance_valid(av):
			av.texture = tex


func _append(msg: Dictionary) -> void:
	var date := String(msg.get("date", ""))
	if date != "" and date != _last_date:
		_last_date = date
		_add_date_divider(date)
	if msg.get("system", false):
		_list.add_child(_system_line(String(msg.get("text", ""))))
		_last_author = ""
		return
	var author := String(msg.get("author", "?"))
	_list.add_child(_message_row(msg, author == _last_author))
	_last_author = author


func _build_header() -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(0, 50)
	var sb := Style.box(Style.CHAT)
	sb.border_color = Style.DIVIDER
	sb.border_width_bottom = 1
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	p.add_theme_stylebox_override("panel", sb)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)

	_avatar = Avatar.new()
	_avatar.custom_minimum_size = Vector2(26, 26)
	_avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_avatar)

	_title = Style.label("", 16, Style.TEXT_BRIGHT, true)
	_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_title)

	_state = Style.label("", 13, Style.MUTED)
	_state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_state)
	h.add_child(Style.spacer(true))

	var call_button := Style.text_button("Call")
	call_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	call_button.tooltip_text = "Start a voice call"
	call_button.pressed.connect(func() -> void: call_requested.emit())
	h.add_child(call_button)

	var delete := Button.new()
	delete.custom_minimum_size = Vector2(32, 32)
	delete.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	delete.focus_mode = Control.FOCUS_NONE
	delete.tooltip_text = "Delete conversation"
	delete.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	delete.add_theme_stylebox_override("hover", Style.box(Color("#3a3c41"), 4))
	delete.add_theme_stylebox_override("pressed", Style.box(Style.SIDEBAR_ACTIVE, 4))
	delete.pressed.connect(func() -> void: delete_requested.emit())
	var trash := Icon.make(Icon.Kind.TRASH, Style.MUTED, 18.0)
	trash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	delete.add_child(trash)
	h.add_child(delete)
	return p


func _build_input() -> Control:
	var outer := MarginContainer.new()
	outer.add_theme_constant_override("margin_left", 16)
	outer.add_theme_constant_override("margin_right", 16)
	outer.add_theme_constant_override("margin_bottom", 16)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	outer.add_child(column)

	_transfer = Style.label("", 12, Style.MUTED, false, true)
	_transfer.visible = false
	column.add_child(_transfer)

	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(0, 46)
	p.add_theme_stylebox_override("panel", Style.box(Style.INPUT, 8, 12, 6))
	column.add_child(p)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)

	_input = LineEdit.new()
	_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_input.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_input.placeholder_text = "Message"
	_input.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_input.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_input.add_theme_color_override("font_color", Style.TEXT)
	_input.add_theme_color_override("font_placeholder_color", Style.FAINT)
	_input.add_theme_color_override("caret_color", Style.TEXT)
	_input.add_theme_font_size_override("font_size", 16)
	_input.add_theme_constant_override("minimum_character_width", 1)
	_input.text_submitted.connect(_on_submit)
	_input.text_changed.connect(_on_input_changed)
	h.add_child(_input)

	_preview_row = HBoxContainer.new()
	_preview_row.add_theme_constant_override("separation", 4)
	_preview_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_preview_row.visible = false
	h.add_child(_preview_row)

	var attach := Button.new()
	attach.custom_minimum_size = Vector2(34, 34)
	attach.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	attach.focus_mode = Control.FOCUS_NONE
	attach.tooltip_text = "Send a picture or a file"
	attach.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	attach.add_theme_stylebox_override("hover", Style.box(Color("#43454b"), 6))
	attach.add_theme_stylebox_override("pressed", Style.box(Color("#4e5058"), 6))
	attach.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	attach.pressed.connect(func() -> void: _file_dialog.popup_centered_ratio(0.7))
	var clip := Icon.make(Icon.Kind.PLUS, Style.ICON, 18.0)
	clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	attach.add_child(clip)
	h.add_child(attach)

	_emote_button = Button.new()
	_emote_button.custom_minimum_size = Vector2(34, 34)
	_emote_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_emote_button.focus_mode = Control.FOCUS_NONE
	_emote_button.tooltip_text = "Emotes"
	_emote_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_emote_button.add_theme_stylebox_override("hover", Style.box(Color("#43454b"), 6))
	_emote_button.add_theme_stylebox_override("pressed", Style.box(Color("#4e5058"), 6))
	_emote_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_emote_button.pressed.connect(_toggle_emote_menu)
	var face := TextureRect.new()
	face.texture = Emotes.texture("tawaki")
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	_emote_button.add_child(face)
	h.add_child(_emote_button)

	_send = Button.new()
	_send.custom_minimum_size = Vector2(34, 34)
	_send.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_send.focus_mode = Control.FOCUS_NONE
	_send.tooltip_text = "Send (Enter)"
	_send.add_theme_stylebox_override("normal", Style.box(Style.ACCENT, 17))
	_send.add_theme_stylebox_override("hover", Style.box(Style.ACCENT_HOVER, 17))
	_send.add_theme_stylebox_override("pressed", Style.box(Style.ACCENT_PRESSED, 17))
	_send.add_theme_stylebox_override("disabled", Style.box(Color("#3a3d45"), 17))
	_send.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_send.pressed.connect(_submit)
	_send_icon = Icon.make(Icon.Kind.SEND, Color.WHITE, 18.0)
	_send_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_send.add_child(_send_icon)
	h.add_child(_send)
	return outer


func _build_empty() -> Control:
	var center := CenterContainer.new()
	center.visible = false
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	center.add_child(v)

	var circle := PanelContainer.new()
	circle.custom_minimum_size = Vector2(76, 76)
	circle.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	circle.add_theme_stylebox_override("panel", Style.box(Style.CIRCLE, 38))
	circle.add_child(Icon.make(Icon.Kind.BUBBLE, Style.TEXT_BRIGHT, 34.0))
	v.add_child(circle)

	var title := Style.label("No conversation selected", 22, Style.TEXT_BRIGHT, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)

	var sub := Style.label("Add a connection to start chatting.", 15, Style.MUTED)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)

	v.add_child(Style.vspace(6))
	var btn := Style.primary_button("Add a connection")
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.pressed.connect(func() -> void: connections_requested.emit())
	v.add_child(btn)
	return center


func _on_submit(_text: String) -> void:
	_submit()


func _submit() -> void:
	if not _online:
		return
	var text := _input.text.strip_edges()
	if text == "":
		return
	_input.clear()
	message_sent.emit(text)


## Show or hide "typing ..." next to the name of the other person.
func set_peer_typing(typing: bool) -> void:
	if _peer_typing == typing:
		return
	_peer_typing = typing
	_set_online(_online)


func _set_online(online: bool) -> void:
	_online = online
	if online and _peer_typing:
		_state.text = "typing ..."
		_state.add_theme_color_override("font_color", Style.ACCENT)
	else:
		_state.text = "Online" if online else "Offline"
		_state.add_theme_color_override("font_color", Style.GREEN if online else Style.FAINT)
	_input.editable = online
	_send.disabled = not online
	_send_icon.color = Color.WHITE if online else Color(1, 1, 1, 0.35)


func _add_intro(display_name: String, tint: Color, avatar_tex: Texture2D = null) -> void:
	var av := Avatar.new()
	av.display_name = display_name
	av.tint = tint
	av.texture = avatar_tex
	av.custom_minimum_size = Vector2(64, 64)
	av.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_list.add_child(av)
	_peer_avatars.append(av)
	_list.add_child(Style.vspace(2))

	var title := Style.label(display_name, 28, tint, true, true)
	_list.add_child(title)
	var sub := Style.label(
		"This is the beginning of your direct message history with %s." % display_name,
		15,
		Style.MUTED,
		false,
		true
	)
	_list.add_child(sub)
	_list.add_child(Style.vspace(6))


func _add_date_divider(date: String) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var left := Style.hline(Style.DIVIDER_SOFT)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(left)
	var text := "Today" if date == Time.get_date_string_from_system() else date
	var l := Style.label(text, 12, Style.MUTED, true)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	var right := Style.hline(Style.DIVIDER_SOFT)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(right)
	_list.add_child(h)


func _system_line(text: String) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(8, 0)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(pad)
	var l := Style.label(text, 13, Style.FAINT, false, true)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	return h


func _message_row(msg: Dictionary, grouped: bool) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.mouse_filter = Control.MOUSE_FILTER_PASS

	var author := String(msg.get("author", "?"))
	var is_self: bool = msg.get("self", false)

	var gutter := Control.new()
	gutter.custom_minimum_size = Vector2(40, 0)
	gutter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gutter)
	if not grouped:
		var av := Avatar.new()
		av.display_name = author
		av.tint = _self_color if is_self else _peer_color
		av.texture = _self_avatar if is_self else _peer_avatar
		av.position = Vector2.ZERO
		av.size = Vector2(40, 40)
		av.custom_minimum_size = Vector2(40, 40)
		gutter.add_child(av)
		if is_self:
			_self_avatars.append(av)
		else:
			_peer_avatars.append(av)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 4)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(content)

	if not grouped:
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 8)
		var name_color: Color = _self_color if is_self else _peer_color
		var name_label := Style.label(author, 15, name_color, true)
		name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(name_label)
		var time_label := Style.label(String(msg.get("time", "")), 12, Style.FAINT)
		time_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(time_label)
		if bool(msg.get("pending", false)):
			head.add_child(Style.label("Not sent yet", 11, Style.MUTED))
		elif is_self and bool(msg.get("delivered", false)):
			head.add_child(Style.label("Delivered", 11, Style.FAINT))
		content.add_child(head)

	if msg.has("file_name"):
		content.add_child(_file_row(msg))
	else:
		content.add_child(_message_text(String(msg.get("text", ""))))
	return row


## Text under the message box, such as "Sending picture.png ... 40%".
## The bar above the chat. main.gd fills it during a call.
func call_panel() -> CallPanel:
	return _call_panel


func set_transfer_text(text: String) -> void:
	if _transfer == null:
		return
	_transfer.text = text
	_transfer.visible = text != ""


func _file_row(msg: Dictionary) -> Control:
	var file_name := String(msg.get("file_name", "File"))
	var path := String(msg.get("image_path", ""))
	var tex: Texture2D = null
	if path != "" and FileAccess.file_exists(path):
		var img := Image.new()
		if img.load(path) == OK:
			tex = ImageTexture.create_from_image(img)
	if tex != null:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", Style.box(Style.PANEL, 8, 6, 6))
		panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		panel.add_child(v)
		var pic := TextureRect.new()
		pic.texture = tex
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var wide := minf(280.0, float(tex.get_width()))
		var tall := wide * float(tex.get_height()) / maxf(1.0, float(tex.get_width()))
		pic.custom_minimum_size = Vector2(wide, maxf(40.0, tall))
		v.add_child(pic)
		var foot := HBoxContainer.new()
		foot.add_theme_constant_override("separation", 8)
		v.add_child(foot)
		foot.add_child(Style.label(file_name, 12, Style.MUTED))
		foot.add_child(Style.spacer(true))
		var save_pic := Style.text_button("Save")
		save_pic.pressed.connect(func() -> void: save_requested.emit(msg))
		foot.add_child(save_pic)
		return panel

	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", Style.box(Style.PANEL, 8, 10, 8))
	box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	box.add_child(h)
	h.add_child(Icon.make(Icon.Kind.BUBBLE, Style.MUTED, 20.0))
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 2)
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(info)
	info.add_child(Style.label(file_name, 14, Style.TEXT, true))
	var kind := "picture" if bool(msg.get("image", false)) else "file"
	info.add_child(Style.label("%s of %s" % [_size_text(int(msg.get("file_size", 0))), kind], 12, Style.FAINT))
	var has_bytes: bool = msg.has("file_data")
	var save := Style.text_button("Save" if has_bytes else "Not saved")
	save.disabled = not has_bytes
	save.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if has_bytes:
		save.pressed.connect(func() -> void: save_requested.emit(msg))
	h.add_child(save)
	return box


func _size_text(size: int) -> String:
	if size >= 1048576:
		return "%.1f MB" % (size / 1048576.0)
	if size >= 1024:
		return "%d KB" % int(size / 1024)
	return "%d bytes" % size


func _build_emote_overlay() -> void:
	# ChatView is a PanelContainer, so its own children fill it. The plain
	# Control layer lets the menu keep its own size and place.
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)

	_emote_catcher = Control.new()
	_emote_catcher.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_emote_catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	_emote_catcher.visible = false
	_emote_catcher.gui_input.connect(_on_catcher_input)
	_overlay.add_child(_emote_catcher)

	_emote_menu = EmoteMenu.new()
	_emote_menu.picked.connect(_on_emote_picked)
	_overlay.add_child(_emote_menu)


func _toggle_emote_menu() -> void:
	if _emote_menu.visible:
		_close_emote_menu()
		return
	var local := _emote_button.get_global_rect().position - get_global_rect().position
	var menu_size := _emote_menu.get_combined_minimum_size()
	var pos := Vector2(local.x + _emote_button.size.x - menu_size.x, local.y - menu_size.y - 8)
	_emote_menu.position = Vector2(maxf(8.0, pos.x), maxf(8.0, pos.y))
	_emote_menu.size = menu_size
	_emote_menu.visible = true
	_emote_catcher.visible = true


func _close_emote_menu() -> void:
	_emote_menu.visible = false
	_emote_catcher.visible = false


func _on_catcher_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_close_emote_menu()


func _on_emote_picked(emote_name: String) -> void:
	_close_emote_menu()
	var base := _input.text
	if base != "" and not base.ends_with(" "):
		base += " "
	_input.text = base + ":%s:" % emote_name
	_input.caret_column = _input.text.length()
	_input.grab_focus()
	_update_preview()


func _on_input_changed(_text: String = "") -> void:
	_complete_emote()
	_update_preview()
	typing_changed.emit(_input.text.strip_edges() != "")


## Turns a typed :name into a closed :name: token as soon as it matches.
func _complete_emote() -> void:
	if _typing_guard:
		return
	var text := _input.text
	var caret := _input.caret_column
	if caret <= 0 or caret > text.length():
		return
	var head := text.substr(0, caret)
	var colon := head.rfind(":")
	if colon < 0:
		return
	var word := head.substr(colon + 1).to_lower()
	if word == "" or not Emotes.has(word):
		return
	var closed := ":%s:" % word
	_typing_guard = true
	_input.text = head.substr(0, colon) + closed + text.substr(caret)
	_input.caret_column = colon + closed.length()
	_typing_guard = false


func _update_preview() -> void:
	for c in _preview_row.get_children():
		_preview_row.remove_child(c)
		c.queue_free()
	var found := Emotes.found(_input.text)
	_preview_row.visible = not found.is_empty()
	for emote_name in found:
		var pic := TextureRect.new()
		pic.texture = Emotes.texture(String(emote_name))
		pic.custom_minimum_size = Vector2(20, 20)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_preview_row.add_child(pic)


func _message_text(raw: String) -> RichTextLabel:
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.selection_enabled = false
	rt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rt.add_theme_font_override("normal_font", Style.font())
	rt.add_theme_font_size_override("normal_font_size", 16)
	rt.add_theme_color_override("default_color", Style.TEXT)
	rt.add_theme_constant_override("line_separation", 4)
	rt.text = Emotes.to_bbcode(raw)
	return rt


func _unhandled_key_input(event: InputEvent) -> void:
	if not _emote_menu.visible:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_close_emote_menu()
		get_viewport().set_input_as_handled()


func _scroll_to_bottom() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)
