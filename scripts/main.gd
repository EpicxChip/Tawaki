extends Control

## Builds the chat layout and connects it to the network client.

var client: ChatClient
var calls: CallManager
var _lan: LanDiscovery
var _rail: NavRail
var _sidebar: ConversationList
var _chat: ChatView
var _dialog: ConnectDialog
var _confirm: ConfirmDialog
var _customize: CustomizeDialog
var _settings: SettingsDialog
var _update_panel: UpdatePanel
var _title_bar: TitleBar
var _updates: UpdateChecker
var _update_version := ""
var _tray: Tray
var _alert: Alert
var _save_dialog: FileDialog
var _pending_save: Dictionary = {}
var _pending_delete := 0
var _was_maximized := false
var _listen_error := ""

const TITLE_H := 36


func _ready() -> void:
	# Godot quits on the close request by itself. Turn that off so the app can go to the tray.
	get_tree().auto_accept_quit = false
	get_window().title = "%s %s" % [AppInfo.NAME, AppInfo.VERSION]
	get_window().borderless = true
	get_window().min_size = Vector2i(820, 520)

	client = ChatClient.new()
	client.name = "ChatClient"
	add_child(client)

	calls = CallManager.new()
	calls.name = "CallManager"
	add_child(calls)

	_lan = LanDiscovery.new()
	_lan.name = "LanDiscovery"
	_lan.set_identity(client.display_name)
	add_child(_lan)
	_lan.host_found.connect(_refresh_lan)
	_lan.host_lost.connect(_refresh_lan)

	_updates = UpdateChecker.new()
	add_child(_updates)
	# Only a build from a file can replace itself.
	_updates.auto = not OS.has_feature("editor")

	_alert = Alert.new()
	add_child(_alert)

	_tray = Tray.new()
	add_child(_tray)
	_tray.restore_requested.connect(_restore_window)
	_tray.quit_requested.connect(func() -> void: get_tree().quit())
	get_window().close_requested.connect(_on_close_requested)
	get_window().files_dropped.connect(_on_files_dropped)

	_build()
	_connect_signals()
	_sidebar.set_identity(client.display_name, client.short_status(), client.my_avatar_tex, client.my_color)
	_sidebar.show_contacts(client.contacts, 0)
	_chat.set_self_avatar(client.my_avatar_tex)
	_chat.set_self_color(client.my_color)
	_chat.show_empty()
	_start_listening()
	_update_tray_info()

	if client.first_run:
		_open_customize_dialog()
	elif client.last_ip != "":
		_try_reconnect()


func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Style.RAIL
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var root := HBoxContainer.new()
	root.add_theme_constant_override("separation", 0)
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_top = TITLE_H

	_rail = NavRail.new()
	root.add_child(_rail)

	_sidebar = ConversationList.new()
	root.add_child(_sidebar)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.clip_contents = true
	var sb := Style.box(Style.CHAT)
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	panel.add_theme_stylebox_override("panel", sb)
	root.add_child(panel)

	_chat = ChatView.new()
	panel.add_child(_chat)

	_save_dialog = FileDialog.new()
	_save_dialog.use_native_dialog = true
	_save_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_save_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_save_dialog.title = "Save file"
	_save_dialog.file_selected.connect(_on_save_path)
	add_child(_save_dialog)

	_dialog = ConnectDialog.new()
	add_child(_dialog)

	_confirm = ConfirmDialog.new()
	add_child(_confirm)

	_customize = CustomizeDialog.new()
	add_child(_customize)

	_settings = SettingsDialog.new()
	add_child(_settings)
	_settings.setup(calls)

	_update_panel = UpdatePanel.new()
	add_child(_update_panel)

	_dialog.offset_top = TITLE_H
	_confirm.offset_top = TITLE_H
	_customize.offset_top = TITLE_H
	_settings.offset_top = TITLE_H
	_update_panel.offset_top = TITLE_H

	_title_bar = TitleBar.new()
	add_child(_title_bar)
	_title_bar.anchor_right = 1.0
	_title_bar.offset_bottom = TITLE_H
	_title_bar.minimize_pressed.connect(_minimize_window)
	_title_bar.maximize_pressed.connect(_toggle_maximize)
	_title_bar.close_pressed.connect(_on_close_requested)
	_title_bar.update_pressed.connect(_on_update_pressed)

	WindowGrips.attach(self)


func _connect_signals() -> void:
	_rail.add_pressed.connect(_open_dialog)
	_rail.settings_pressed.connect(_settings.open)
	_settings.profile_requested.connect(_on_settings_profile)
	_sidebar.contact_selected.connect(_open_contact)
	_chat.message_sent.connect(client.send)
	_chat.connections_requested.connect(_open_dialog)
	_chat.delete_requested.connect(_confirm_delete)
	_confirm.confirmed.connect(_do_delete)
	_sidebar.profile_pressed.connect(_open_customize_dialog)
	_customize.saved.connect(_on_profile_saved)
	client.avatar_changed.connect(_on_avatar_changed)
	_dialog.host_requested.connect(_on_host_requested)
	_dialog.join_requested.connect(_on_join_requested)
	_dialog.disconnect_requested.connect(_on_disconnect)
	client.contacts_changed.connect(_on_contacts_changed)
	client.message_added.connect(_on_message_added)
	client.message_added.connect(_on_message_alert)
	client.peer_typing.connect(_on_peer_typing)
	client.auto_status.connect(_on_auto_status)
	client.conversation_updated.connect(_on_conversation_updated)
	_chat.call_requested.connect(_start_call)
	calls.state_changed.connect(_update_call_panel)
	calls.incoming_changed.connect(_update_call_panel)
	calls.talking_changed.connect(_on_call_talking)
	calls.flags_changed.connect(_update_call_panel)
	calls.ended.connect(_on_call_ended)
	calls.error_reported.connect(_chat.set_transfer_text)
	var panel := _chat.call_panel()
	panel.accept_pressed.connect(calls.accept)
	panel.decline_pressed.connect(calls.decline)
	panel.end_pressed.connect(func() -> void: calls.end_call())
	panel.mute_toggled.connect(calls.set_muted)
	panel.deafen_toggled.connect(calls.set_deafened)
	_chat.typing_changed.connect(client.send_typing)
	_chat.file_picked.connect(_on_file_picked)
	_chat.save_requested.connect(_on_save_requested)
	client.transfer_progress.connect(_on_transfer_progress)
	client.status_changed.connect(_on_status_changed)
	client.error_reported.connect(_on_error)
	client.connected_ok.connect(_on_connected)
	client.peer_joined.connect(_on_peer_joined)
	_updates.update_found.connect(_on_update_found)
	_updates.install_progress.connect(_on_install_progress)
	_updates.install_failed.connect(_on_install_failed)


## The app is reachable as soon as it starts. Nobody presses a host button.
func _start_listening() -> void:
	_listen_error = client.start_host(client.port)
	if _listen_error != "":
		_lan.stop_hosting()
		return
	_lan.start_hosting(client.port)


func _open_dialog() -> void:
	_dialog.open(client.last_port, client.status_text(), client.is_linked(), client.last_ip)
	_dialog.set_local_addresses(_address_text())
	_dialog.set_recents(client.history.recent)
	_dialog.set_lan_hosts(_lan.hosts())
	if _listen_error != "":
		_dialog.set_status(_listen_error, true)


func _refresh_lan(_entry = null) -> void:
	if _dialog != null and _dialog.visible:
		_dialog.set_lan_hosts(_lan.hosts())


func _try_reconnect() -> void:
	_sidebar.set_empty_text("Reconnecting to %s:%d ..." % [client.last_ip, client.port])
	_sidebar.show_contacts(client.contacts, client.active_id)
	var err := client.join(client.last_ip, client.last_port)
	if err != "":
		_sidebar.set_empty_text("")
		_sidebar.show_contacts(client.contacts, client.active_id)
		_on_error(err)


func _on_host_requested(port: int) -> void:
	client.stop_auto()
	_sidebar.set_empty_text("")
	var err := client.start_host(port)
	if err != "":
		_listen_error = err
		_dialog.set_status(err, true)
		return
	_listen_error = ""
	_lan.start_hosting(port)
	_dialog.set_status("Listening on UDP port %d. Other apps on your network can find you." % port)
	_dialog.set_online(true)
	_dialog.set_local_addresses(_address_text())
	_sidebar.set_identity(client.display_name, client.short_status(), client.my_avatar_tex, client.my_color)


func _on_join_requested(ip: String, port: int) -> void:
	client.stop_auto()
	var err := client.join(ip, port)
	if err != "":
		_dialog.set_status(err, true)
		return
	_dialog.set_status("Connecting to %s:%d ..." % [ip, port])


func _on_disconnect() -> void:
	client.disconnect_all()
	_start_listening()
	_dialog.set_online(client.mode != ChatClient.Mode.OFFLINE)
	var message := "Disconnected. Listening on UDP port %d again." % client.port
	var is_error := false
	if _listen_error != "":
		message = _listen_error
		is_error = true
	_dialog.set_status(message, is_error)
	_sidebar.set_empty_text("")
	_sidebar.set_identity(client.display_name, client.short_status(), client.my_avatar_tex, client.my_color)
	_sidebar.show_contacts(client.contacts, client.active_id)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_on_close_requested()


## Keep the app in the tray. Quit only when there is no tray icon to return from.
func _on_close_requested() -> void:
	if _tray != null and _tray.is_active():
		_minimize_window()
	else:
		get_tree().quit()


func _minimize_window() -> void:
	_was_maximized = get_window().mode == Window.MODE_MAXIMIZED
	get_window().set_mode(Window.MODE_MINIMIZED)


func _toggle_maximize() -> void:
	if get_window().mode == Window.MODE_MAXIMIZED:
		get_window().set_mode(Window.MODE_WINDOWED)
	else:
		get_window().set_mode(Window.MODE_MAXIMIZED)


func _restore_window() -> void:
	var w := get_window()
	w.set_mode(Window.MODE_MAXIMIZED if _was_maximized else Window.MODE_WINDOWED)
	w.grab_focus()


func _on_connected() -> void:
	_dialog.close_dialog()


func _on_update_found(version: String, _url: String) -> void:
	if OS.has_feature("editor"):
		return
	_update_version = version
	_title_bar.show_update(version)


func _on_update_pressed() -> void:
	if _update_version == "":
		return
	_title_bar.set_update_busy(true)
	_title_bar.set_update_text("Downloading v%s ..." % _update_version)
	_update_panel.open(_update_version, _updates.notes)
	_updates.install()


func _on_install_progress(received: int, total: int) -> void:
	_title_bar.set_update_busy(true)
	_update_panel.show_progress(received, total)
	if total <= 0:
		_title_bar.set_update_text("Downloading %d MB ..." % maxi(received / 1048576, 1))
	else:
		_title_bar.set_update_text("Downloading %d%%" % int(100.0 * received / total))


func _on_install_failed(message: String) -> void:
	_title_bar.set_update_busy(false)
	_title_bar.set_update_text(message)
	_update_panel.show_error(message)


func _open_customize_dialog() -> void:
	_customize.open(client.display_name, client.my_avatar_tex, client.my_color)


func _on_settings_profile() -> void:
	_settings.close_dialog()
	_open_customize_dialog()


func _on_profile_saved(person: String, image: Image, color: Color) -> void:
	if image != null:
		var err := client.set_avatar(image)
		if err != "":
			_customize.open(person, client.my_avatar_tex, client.my_color)
			_customize.show_error(err)
			return
	client.set_display_name(person)
	client.set_color(color)
	_chat.set_self_color(color)
	_lan.set_identity(client.display_name)
	_sidebar.set_identity(client.display_name, client.short_status(), client.my_avatar_tex, client.my_color)
	_sidebar.show_contacts(client.contacts, client.active_id)
	_chat.set_self_avatar(client.my_avatar_tex)


func _on_avatar_changed() -> void:
	_sidebar.set_identity(client.display_name, client.short_status(), client.my_avatar_tex, client.my_color)
	_chat.set_self_avatar(client.my_avatar_tex)


func _confirm_delete() -> void:
	if client.active_id == 0 or not client.contacts.has(client.active_id):
		return
	_pending_delete = client.active_id
	var c: Dictionary = client.contacts[_pending_delete]
	_confirm.open(
		"Delete conversation",
		"Delete the conversation with %s?\n\nThe saved messages and the IP address are removed from this device. The chat will close." % c["name"]
	)


func _do_delete() -> void:
	var id := _pending_delete
	_pending_delete = 0
	if id == 0:
		return
	client.delete_conversation(id)
	_chat.show_empty()


func _on_peer_joined(id: int) -> void:
	_open_contact(id)
	_dialog.close_dialog()


func _on_error(text: String) -> void:
	_sidebar.set_empty_text("")
	_sidebar.show_contacts(client.contacts, client.active_id)
	if not _dialog.visible:
		_open_dialog()
	_dialog.set_status(text, true)


func _on_status_changed() -> void:
	_sidebar.set_identity(client.display_name, client.short_status(), client.my_avatar_tex, client.my_color)
	if client.mode == ChatClient.Mode.HOSTING:
		if not _lan.is_hosting():
			_lan.start_hosting(client.port)
	else:
		_lan.stop_hosting()
	if _dialog.visible:
		_dialog.set_online(client.is_linked())


func _on_contacts_changed() -> void:
	_update_tray_info()
	if calls != null and calls.state != CallManager.State.IDLE:
		var other: Dictionary = client.contacts.get(calls.peer_id, {})
		if not bool(other.get("online", false)):
			calls.end_call("The call ended. The other person left.")
	if not client.contacts.is_empty():
		_sidebar.set_empty_text("")
	_sidebar.show_contacts(client.contacts, client.active_id)
	if client.active_id != 0 and client.contacts.has(client.active_id):
		var c: Dictionary = client.contacts[client.active_id]
		_chat.update_header(String(c["name"]), bool(c["online"]), c.get("avatar_tex"), c.get("color", Color.TRANSPARENT))
	else:
		_chat.show_empty()


func _on_message_added(id: int, msg: Dictionary) -> void:
	if id == client.active_id:
		_chat.add_message(msg)


## Chime for a message the user cannot see right now: the window is hidden,
## or the message is for a chat that is not open.
func _on_message_alert(id: int, msg: Dictionary) -> void:
	var w := get_window()
	var hidden := w.mode == Window.MODE_MINIMIZED or not w.has_focus()
	if not _should_alert(id, msg, hidden):
		return
	_alert.play()
	if hidden:
		w.request_attention()


## Only the other person's messages chime, and only when the user cannot see
## that message: the window is hidden, or another chat is open.
func _should_alert(id: int, msg: Dictionary, hidden: bool) -> bool:
	if msg.get("self", false) or msg.get("system", false):
		return false
	return hidden or id != client.active_id


## A file dropped on the window goes to the open chat.
func _on_files_dropped(files: PackedStringArray) -> void:
	if files.is_empty():
		return
	_on_file_picked(files[0])


func _on_file_picked(path: String) -> void:
	var err := client.send_file(path)
	if err != "":
		_chat.set_transfer_text(err)


func _on_transfer_progress(id: int, file_name: String, percent: int) -> void:
	if id != client.active_id:
		return
	if percent >= 100:
		_chat.set_transfer_text("")
	else:
		_chat.set_transfer_text("Sending %s ... %d%%" % [file_name, percent])


func _on_save_requested(msg: Dictionary) -> void:
	var path := String(msg.get("image_path", ""))
	if not msg.has("file_data") and (path == "" or not FileAccess.file_exists(path)):
		_chat.set_transfer_text("That file is no longer on this computer.")
		return
	_pending_save = msg
	_save_dialog.current_file = String(msg.get("file_name", "file"))
	_save_dialog.popup_centered_ratio(0.7)


func _on_save_path(path: String) -> void:
	if _pending_save.is_empty():
		return
	var msg := _pending_save
	_pending_save = {}
	var data: PackedByteArray = msg.get("file_data", PackedByteArray())
	if data.is_empty():
		var src_path := String(msg.get("image_path", ""))
		var src := FileAccess.open(src_path, FileAccess.READ)
		if src != null:
			data = src.get_buffer(int(src.get_length()))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_chat.set_transfer_text("Could not save that file.")
		return
	f.store_buffer(data)
	f.close()
	_chat.set_transfer_text("")


func _on_peer_typing(id: int, typing: bool) -> void:
	if id == client.active_id:
		_chat.set_peer_typing(typing)


## Show the reconnect loop in the sidebar, and in the connect window if open.
## A sent message changed, or a message that waited went out: redraw the chat.
## A voice call starts from the open chat.
func _start_call() -> void:
	if client.active_id == 0 or not client.contacts.has(client.active_id):
		return
	var c: Dictionary = client.contacts[client.active_id]
	var tint: Color = c.get("color", Avatar.color_for(String(c["name"])))
	var err := calls.start_call(
		client.active_id,
		String(c["name"]),
		tint,
		c.get("avatar_tex"),
		client.display_name,
		client.my_color,
		client.my_avatar_png
	)
	if err != "":
		_chat.set_transfer_text(err)


func _update_call_panel() -> void:
	var panel := _chat.call_panel()
	panel.set_self(client.my_avatar_tex, client.my_color)
	match calls.state:
		CallManager.State.IDLE:
			panel.hide_panel()
		CallManager.State.CALLING:
			panel.show_calling(calls.peer_name, calls.peer_avatar, calls.peer_color, client.display_name)
		CallManager.State.RINGING:
			panel.show_incoming(calls.peer_name, calls.peer_avatar, calls.peer_color, client.display_name)
		CallManager.State.ACTIVE:
			panel.show_active(calls.peer_name, calls.peer_avatar, calls.peer_color, client.display_name)
	panel.set_flags(calls.muted, calls.deafened)
	panel.set_talking(calls.self_talking, calls.peer_talking)


func _on_call_talking(peer_talking: bool, self_talking: bool) -> void:
	_chat.call_panel().set_talking(self_talking, peer_talking)


func _on_call_ended(reason: String) -> void:
	_chat.call_panel().hide_panel()
	_chat.set_transfer_text(reason)


func _on_conversation_updated(id: int) -> void:
	if id == client.active_id:
		_open_contact(id)
	_update_tray_info()


## The tray tooltip shows how many messages wait for you.
func _update_tray_info() -> void:
	if _tray == null:
		return
	var unread := 0
	for id in client.contacts:
		unread += int(client.contacts[id].get("unread", 0))
	var text := "%s %s" % [AppInfo.NAME, AppInfo.VERSION]
	if unread > 0:
		text += " · %d new" % unread
	_tray.set_info(text)


func _on_auto_status(text: String) -> void:
	_sidebar.set_empty_text(text)
	_sidebar.show_contacts(client.contacts, client.active_id)
	if _dialog != null and _dialog.visible:
		_dialog.set_status(text, false)


func _open_contact(id: int) -> void:
	if not client.contacts.has(id):
		return
	var c: Dictionary = client.contacts[id]
	client.set_active(id)
	var tint: Color = c.get("color", Avatar.color_for(String(c["name"])))
	_chat.show_conversation(String(c["name"]), c["messages"], bool(c["online"]), tint, c.get("avatar_tex"))
	_chat.set_peer_typing(bool(c.get("typing", false)))
	_sidebar.show_contacts(client.contacts, id)


func _address_text() -> String:
	var addrs := client.local_addresses()
	var text := "No local IPv4 address found."
	if not addrs.is_empty():
		text = "Your local address: " + ", ".join(addrs)
	text += "\nOn the internet, forward this port on your router and share your public IP."
	return text
