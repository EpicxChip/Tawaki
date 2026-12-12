class_name ConversationList
extends PanelContainer

## Direct message list with previews, plus your own name and status.

signal contact_selected(id: int)
signal profile_pressed
## The menu button shows or hides the left nav bar.
signal rail_toggle_pressed

const WIDTH := 260

var _list: VBoxContainer
var _me_avatar: Avatar
var _me_name: Label
var _me_status: Label
var _menu: Button
var _empty_text := "No connections yet.\nUse the menu button to host or join a chat."


func _init() -> void:
	custom_minimum_size = Vector2(WIDTH, 0)
	add_theme_stylebox_override("panel", Style.box(Style.SIDEBAR))
	clip_contents = true

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 0)
	add_child(root)
	root.add_child(_build_header())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_left", 8)
	m.add_theme_constant_override("margin_right", 8)
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_bottom", 8)
	scroll.add_child(m)

	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 1)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_child(_list)

	root.add_child(_build_user_panel())


func show_contacts(contacts: Dictionary, active_id: int) -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()

	if contacts.is_empty():
		var pad := Style.vspace(6)
		_list.add_child(pad)
		var hint := Style.label(_empty_text, 13, Style.MUTED, false, true)
		_list.add_child(hint)
		return

	# New people wait in Message requests. Only a yes moves them to the
	# Direct Messages list.
	var requests: Array = []
	var ids: Array = []
	for id in contacts:
		if bool(contacts[id].get("request", false)):
			requests.append(id)
		else:
			ids.append(id)
	var by_name := func(a, b) -> bool:
		return String(contacts[a]["name"]).to_lower() < String(contacts[b]["name"]).to_lower()
	ids.sort_custom(by_name)
	requests.sort_custom(by_name)

	if not requests.is_empty():
		_list.add_child(_section("Message requests · %d" % requests.size()))
		for id in requests:
			_list.add_child(_row(contacts[id], int(id), int(id) == active_id, true))
		_list.add_child(Style.vspace(10))

	_list.add_child(_section("Direct messages"))
	if ids.is_empty():
		_list.add_child(_hint("No chats yet."))
	for id in ids:
		_list.add_child(_row(contacts[id], int(id), int(id) == active_id))


## A quiet line under a caption, for an empty group.
func _hint(text: String) -> Control:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 8)
	m.add_theme_constant_override("margin_right", 8)
	m.add_theme_constant_override("margin_top", 2)
	m.add_theme_constant_override("margin_bottom", 2)
	m.add_child(Style.label(text, 13, Style.MUTED, false, true))
	return m


## A small caption that starts a group of chats.
func _section(title: String) -> Control:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 8)
	m.add_theme_constant_override("margin_right", 8)
	m.add_theme_constant_override("margin_top", 3)
	m.add_theme_constant_override("margin_bottom", 3)
	var l := Style.label(title.to_upper(), 11, Style.FAINT, true)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_child(l)
	return m


func set_empty_text(text: String) -> void:
	_empty_text = text if text != "" else "No chats yet.\nUse the menu button to join someone on your network."


func set_identity(name: String, status: String, tex: Texture2D = null, color := Color.TRANSPARENT) -> void:
	_me_name.text = name
	_me_status.text = status
	_me_avatar.display_name = name
	if color.a > 0.0:
		_me_avatar.tint = color
		_me_name.add_theme_color_override("font_color", color)
	_me_avatar.status = "online" if status == "Online" or status == "Hosting" else "offline"
	if tex != null:
		_me_avatar.texture = tex


func _build_header() -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(0, 48)
	var sb := Style.box(Style.SIDEBAR)
	sb.border_color = Color("#1f2023")
	sb.border_width_bottom = 1
	sb.content_margin_left = 16
	sb.content_margin_right = 12
	p.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	p.add_child(h)
	_menu = Button.new()
	_menu.custom_minimum_size = Vector2(28, 28)
	_menu.focus_mode = Control.FOCUS_NONE
	_menu.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_menu.tooltip_text = "Show or hide the menu"
	_menu.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_menu.add_theme_stylebox_override("hover", Style.box(Style.SIDEBAR_HOVER, 4))
	_menu.add_theme_stylebox_override("pressed", Style.box(Style.SIDEBAR_ACTIVE, 4))
	_menu.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_menu.pressed.connect(func() -> void: rail_toggle_pressed.emit())
	var menu_icon := Icon.make(Icon.Kind.MENU, Style.MUTED, 20.0)
	menu_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(menu_icon)
	h.add_child(_menu)

	var title := Style.label("Direct Messages", 15, Style.TEXT_BRIGHT, true)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(title)
	return p


func _build_user_panel() -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(0, 54)
	var sb := Style.box(Style.PANEL)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", sb)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	p.add_child(h)

	var prof := Button.new()
	prof.custom_minimum_size = Vector2(34, 34)
	prof.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prof.focus_mode = Control.FOCUS_NONE
	prof.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	prof.tooltip_text = "Change profile picture"
	prof.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	prof.add_theme_stylebox_override("hover", Style.box(Style.SIDEBAR_HOVER, 17))
	prof.add_theme_stylebox_override("pressed", Style.box(Style.SIDEBAR_ACTIVE, 17))
	prof.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	prof.pressed.connect(func() -> void: profile_pressed.emit())
	h.add_child(prof)

	_me_avatar = Avatar.new()
	_me_avatar.tint = Style.ACCENT
	_me_avatar.status = "online"
	_me_avatar.ring = Style.PANEL
	_me_avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prof.add_child(_me_avatar)
	_me_avatar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 1)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	_me_name = Style.label("You", 14, Style.TEXT_BRIGHT, true)
	_me_name.clip_text = true
	_me_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(_me_name)
	_me_status = Style.label("Offline", 11, Style.MUTED)
	v.add_child(_me_status)
	return p


func _row(c: Dictionary, id: int, active: bool, request := false) -> Button:
	var online: bool = c.get("online", false)
	var unread: int = int(c.get("unread", 0))
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 58)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var state := "Message request" if request else ("Online" if online else "Offline")
	b.tooltip_text = "%s — %s" % [c.get("name", ""), state]
	b.add_theme_stylebox_override("normal", Style.box(Style.SIDEBAR_ACTIVE if active else Color(0, 0, 0, 0), 4))
	b.add_theme_stylebox_override("hover", Style.box(Style.SIDEBAR_HOVER, 4))
	b.add_theme_stylebox_override("pressed", Style.box(Style.SIDEBAR_ACTIVE, 4))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(func() -> void: contact_selected.emit(id))

	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)

	var pad := Control.new()
	pad.custom_minimum_size = Vector2(8, 0)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(pad)

	var av := Avatar.new()
	av.display_name = String(c.get("name", "?"))
	var tint: Color = c.get("color", Avatar.color_for(av.display_name))
	av.tint = tint
	av.status = "online" if online else "offline"
	av.ring = Style.SIDEBAR
	var tex = c.get("avatar_tex", null)
	if tex is Texture2D:
		av.texture = tex
	av.custom_minimum_size = Vector2(34, 34)
	av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(av)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)

	var name_label := Style.label(String(c.get("name", "?")), 15, tint)
	name_label.add_theme_font_override("font", Style.bold() if (active or unread > 0) else ThemeDB.fallback_font)
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(name_label)

	var preview := Style.label(_preview(c), 13, Style.MUTED)
	preview.clip_text = true
	preview.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(preview)

	if unread > 0:
		var badge := PanelContainer.new()
		badge.add_theme_stylebox_override("panel", Style.box(Style.ACCENT, 9, 6, 1))
		badge.custom_minimum_size = Vector2(18, 18)
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge.add_child(Style.label(str(unread), 11, Color.WHITE, true))
		h.add_child(badge)

	var right := Control.new()
	right.custom_minimum_size = Vector2(8, 0)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(right)
	return b


func _preview(c: Dictionary) -> String:
	var list: Array = c.get("messages", [])
	if list.is_empty():
		return "No messages yet"
	for i in range(list.size() - 1, -1, -1):
		var msg: Dictionary = list[i]
		if msg.get("system", false):
			continue
		var prefix := "You: " if msg.get("self", false) else ""
		return prefix + Emotes.to_plain(String(msg.get("text", "")))
	return Emotes.to_plain(String(list[list.size() - 1].get("text", "")))
