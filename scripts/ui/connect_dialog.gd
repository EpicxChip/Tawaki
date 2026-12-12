class_name ConnectDialog
extends Control

## Modal window for your name, hosting a chat and joining one by IP.

signal host_requested(port: int)
signal join_requested(ip: String, port: int)
signal disconnect_requested
signal closed

var _host_port: LineEdit
var _ip: LineEdit
var _join_port: LineEdit
var _status: Label
var _local: Label
var _disconnect: Button
var _recent_menu: MenuButton
var _recent_entries: Array = []
var _lan_list: VBoxContainer
var _lan_hint: Label
var _online := false


var _panel: PanelContainer


## A narrow screen, such as a phone, keeps the window inside the screen.
func fit(width: float) -> void:
	_panel.custom_minimum_size.x = clampf(width - 24.0, 260.0, 470.0)


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 20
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
	var title := Style.label("Connections", 20, Style.TEXT_BRIGHT, true)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	head.add_child(Style.spacer(true))
	var close := Style.text_button("X")
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.tooltip_text = "Close"
	close.pressed.connect(close_dialog)
	head.add_child(close)

	v.add_child(Style.label("Your address", 15, Style.TEXT_BRIGHT, true))
	var host_row := HBoxContainer.new()
	host_row.add_theme_constant_override("separation", 8)
	v.add_child(host_row)
	_host_port = Style.field("Port", str(7777), 90)
	host_row.add_child(_host_port)
	var host_btn := Style.primary_button("Use this port")
	host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_btn.pressed.connect(_on_host)
	host_row.add_child(host_btn)

	_local = Style.label("", 12, Style.MUTED, false, true)
	v.add_child(_local)

	v.add_child(Style.hline())

	var join_head := HBoxContainer.new()
	v.add_child(join_head)
	var join_title := Style.label("Join a chat", 15, Style.TEXT_BRIGHT, true)
	join_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	join_head.add_child(join_title)
	join_head.add_child(Style.spacer(true))
	_recent_menu = MenuButton.new()
	_recent_menu.text = "Recent IPs"
	_recent_menu.flat = true
	_recent_menu.focus_mode = Control.FOCUS_NONE
	_recent_menu.tooltip_text = "Pick an IP you used before"
	_recent_menu.add_theme_font_size_override("font_size", 12)
	_recent_menu.add_theme_color_override("font_color", Style.ACCENT)
	_recent_menu.add_theme_color_override("font_hover_color", Style.TEXT_BRIGHT)
	_recent_menu.add_theme_color_override("font_disabled_color", Style.FAINT)
	_recent_menu.get_popup().id_pressed.connect(_on_recent_selected)
	join_head.add_child(_recent_menu)

	var lan_head := HBoxContainer.new()
	v.add_child(lan_head)
	var lan_title := Style.label("On your network", 11, Style.MUTED, true)
	lan_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lan_head.add_child(lan_title)
	lan_head.add_child(Style.spacer(true))
	_lan_hint = Style.label("", 11, Style.FAINT)
	_lan_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lan_head.add_child(_lan_hint)

	var lan_panel := PanelContainer.new()
	lan_panel.add_theme_stylebox_override("panel", Style.box(Style.INPUT, 6, 6, 6))
	v.add_child(lan_panel)

	_lan_list = VBoxContainer.new()
	_lan_list.add_theme_constant_override("separation", 2)
	lan_panel.add_child(_lan_list)

	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 8)
	v.add_child(join_row)
	_ip = Style.field("Host IP address")
	_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_row.add_child(_ip)
	_join_port = Style.field("Port", str(7777), 80)
	join_row.add_child(_join_port)
	var join_btn := Style.primary_button("Connect")
	join_btn.pressed.connect(_on_join)
	join_row.add_child(join_btn)

	_status = Style.label("", 12, Style.MUTED, false, true)
	v.add_child(_status)

	var bottom := HBoxContainer.new()
	v.add_child(bottom)
	bottom.add_child(Style.spacer(true))
	_disconnect = Style.text_button("Disconnect")
	_disconnect.visible = false
	_disconnect.pressed.connect(func() -> void: disconnect_requested.emit())
	bottom.add_child(_disconnect)


func open(port: int, status: String, online: bool, ip: String = "") -> void:
	_host_port.text = str(port)
	_join_port.text = str(port)
	if ip != "":
		_ip.text = ip
	set_status(status)
	set_online(online)
	visible = true


func close_dialog() -> void:
	visible = false
	closed.emit()


func set_status(text: String, is_error: bool = false) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", Style.RED if is_error else Style.MUTED)


func set_local_addresses(text: String) -> void:
	_local.text = text


## The apps that host a chat on this network, as rows you can click.
func set_lan_hosts(entries: Array) -> void:
	for c in _lan_list.get_children():
		_lan_list.remove_child(c)
		c.queue_free()
	if entries.is_empty():
		_lan_hint.text = "Searching..."
		var empty := Style.label("No hosting app found yet. Start hosting on the other device.", 12, Style.FAINT, false, true)
		_lan_list.add_child(empty)
		return
	_lan_hint.text = "%d found" % entries.size()
	for e in entries:
		_lan_list.add_child(_lan_row(e))


func _lan_row(entry: Dictionary) -> Control:
	var ip := String(entry.get("ip", ""))
	var port := int(entry.get("port", 0))
	var person := String(entry.get("name", ""))
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 32)
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = "Join %s at %s" % [person, ip]
	b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("hover", Style.box(Style.SIDEBAR_HOVER, 4))
	b.add_theme_stylebox_override("pressed", Style.box(Style.SIDEBAR_ACTIVE, 4))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(_on_lan_pick.bind(ip, port))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	b.add_child(row)

	var person_label := Style.label(person, 14, Style.TEXT_BRIGHT, true)
	person_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	person_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	person_label.clip_text = true
	person_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(person_label)
	var ip_label := Style.label(ip, 11, Style.FAINT)
	ip_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ip_label)
	var go := Style.label("Join", 12, Style.ACCENT, true)
	go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(go)
	return b


func _on_lan_pick(ip: String, port: int) -> void:
	_ip.text = ip
	_join_port.text = str(port)
	set_status("Connecting to %s:%d ..." % [ip, port])
	join_requested.emit(ip, port)


func set_recents(entries: Array) -> void:
	_recent_entries = entries
	var popup := _recent_menu.get_popup()
	popup.clear()
	_recent_menu.disabled = entries.is_empty()
	for i in entries.size():
		var entry: Dictionary = entries[i]
		var label := String(entry.get("ip", ""))
		var person := String(entry.get("name", ""))
		if person != "":
			label += "   —   " + person
		popup.add_item(label, i)


func _on_recent_selected(index: int) -> void:
	if index < 0 or index >= _recent_entries.size():
		return
	var entry: Dictionary = _recent_entries[index]
	_ip.text = String(entry.get("ip", ""))
	var p := int(entry.get("port", 0))
	if p > 0:
		_join_port.text = str(p)
	set_status("Ready to connect to %s." % _ip.text)


func set_online(online: bool) -> void:
	_online = online
	_disconnect.visible = online


func status_text() -> String:
	return _status.text


func _caption(text: String) -> Label:
	return Style.label(text.to_upper(), 11, Style.MUTED, true)


func _on_host() -> void:
	var p := _parse_port(_host_port)
	if p == 0:
		return
	set_status("Starting...")
	host_requested.emit(p)


func _on_join() -> void:
	var ip := _ip.text.strip_edges()
	if ip == "":
		set_status("Enter the host's IP address.", true)
		_ip.grab_focus()
		return
	var p := _parse_port(_join_port)
	if p == 0:
		return
	set_status("Connecting...")
	join_requested.emit(ip, p)


func _parse_port(field: LineEdit) -> int:
	var raw := field.text.strip_edges()
	if not raw.is_valid_int():
		set_status("The port must be a number.", true)
		field.grab_focus()
		return 0
	var p := int(raw)
	if p < 1 or p > 65535:
		set_status("The port must be between 1 and 65535.", true)
		field.grab_focus()
		return 0
	return p


func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close_dialog()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close_dialog()
		get_viewport().set_input_as_handled()
