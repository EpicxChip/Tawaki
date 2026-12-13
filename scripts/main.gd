extends Control

## Builds the chat layout and connects it to the network client.

var client: ChatClient
var calls: CallManager
var screen_share: ScreenShare
var _lan: LanDiscovery
var _rail: NavRail
var _sidebar: ConversationList
var _chat: ChatView
var _root: HBoxContainer
var _chat_panel: PanelContainer
## True on a narrow screen, such as a phone: the list or one chat, not both.
var _phone := false
## The left nav bar is a menu: open on a desktop, closed on a phone.
var _rail_open := true
var _rail_chosen := false
var _dialog: ConnectDialog
var _confirm: ConfirmDialog
var _update_prompt: ConfirmDialog
var _friends_dialog: FriendsDialog
var _customize: CustomizeDialog
var _settings: SettingsDialog
var _update_panel: UpdatePanel
var _title_bar: TitleBar
## The shared screen on the whole window, and its exit button.
var _fullscreen
## The window that asks which screen or window to share (Windows only).
var _picker
var _updates: UpdateChecker
var _update_version := ""
## The version the app already asked about in this run.
var _prompted_version := ""
## A version to ask about after the profile window closes.
var _pending_update_prompt := ""
## Person uid -> true after the one box for their message request.
var _request_alerted: Dictionary = {}
var _tray: Tray
var _alert: Alert
var _notifier: Notifier
var _save_dialog: FileDialog
var _pending_save: Dictionary = {}
var _pending_delete := 0
var _was_maximized := false
var _listen_error := ""
## Changes each time the top strip changes, so an old timer does not hide a new text.
var _banner_id := 0
## True after a drop, until the link comes back. A first connect is no drop.
var _link_down := false
## True while the user holds the talk key.
var _ptt_key_down := false
## The talk key and its modifiers. The settings window can change them.
var _ptt_key := KEY_SPACE
## A mouse button can be the talk input. Zero means the talk input is a key.
var _ptt_mouse := 0
var _ptt_ctrl := true
var _ptt_shift := false
var _ptt_alt := false

const ScreenFull := preload("res://scripts/ui/screen_fullscreen.gd")
const SharePicker := preload("res://scripts/ui/share_picker.gd")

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

	# The same name on both apps, so the screen RPCs find the node.
	screen_share = ScreenShare.new()
	screen_share.name = "ScreenShare"
	add_child(screen_share)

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

	_notifier = Notifier.new()
	_notifier.name = "Notifier"
	add_child(_notifier)
	_notifier.opened.connect(_on_notification_opened)

	_tray = Tray.new()
	add_child(_tray)
	_tray.restore_requested.connect(_restore_window)
	_tray.quit_requested.connect(func() -> void: get_tree().quit())
	get_window().close_requested.connect(_on_close_requested)
	get_window().files_dropped.connect(_on_files_dropped)

	_build()
	_connect_signals()
	_load_talk_key()
	_sidebar.set_identity(client.display_name, client.short_status(), client.my_avatar_tex, client.my_color)
	_sidebar.show_contacts(client.contacts, 0)
	_chat.set_self_avatar(client.my_avatar_tex)
	_chat.set_self_color(client.my_color)
	_chat.show_empty()
	_start_listening()
	_update_tray_info()
	_apply_mobile_scale()
	_apply_layout()
	get_window().size_changed.connect(_on_window_resized)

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

	_root = HBoxContainer.new()
	_root.add_theme_constant_override("separation", 0)
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.offset_top = TITLE_H

	_rail = NavRail.new()
	_root.add_child(_rail)

	_sidebar = ConversationList.new()
	_root.add_child(_sidebar)

	_chat_panel = PanelContainer.new()
	_chat_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_panel.clip_contents = true
	var sb := Style.box(Style.CHAT)
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	_chat_panel.add_theme_stylebox_override("panel", sb)
	_root.add_child(_chat_panel)

	_chat = ChatView.new()
	_chat_panel.add_child(_chat)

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

	_update_prompt = ConfirmDialog.new()
	add_child(_update_prompt)

	_friends_dialog = FriendsDialog.new()
	add_child(_friends_dialog)

	_customize = CustomizeDialog.new()
	add_child(_customize)

	_settings = SettingsDialog.new()
	add_child(_settings)
	_settings.setup(calls)

	_update_panel = UpdatePanel.new()
	add_child(_update_panel)

	_picker = SharePicker.new()
	add_child(_picker)

	_dialog.offset_top = TITLE_H
	_confirm.offset_top = TITLE_H
	_update_prompt.offset_top = TITLE_H
	_friends_dialog.offset_top = TITLE_H
	_customize.offset_top = TITLE_H
	_settings.offset_top = TITLE_H
	_update_panel.offset_top = TITLE_H
	_picker.offset_top = TITLE_H

	_title_bar = TitleBar.new()
	add_child(_title_bar)
	_title_bar.anchor_right = 1.0
	_title_bar.offset_bottom = TITLE_H
	_title_bar.minimize_pressed.connect(_minimize_window)
	_title_bar.maximize_pressed.connect(_toggle_maximize)
	_title_bar.close_pressed.connect(_on_close_requested)
	_title_bar.update_pressed.connect(_on_update_pressed)

	# Above everything, also above the title bar.
	_fullscreen = ScreenFull.new()
	add_child(_fullscreen)

	WindowGrips.attach(self)


func _connect_signals() -> void:
	_sidebar.rail_toggle_pressed.connect(_on_rail_toggle)
	_rail.add_pressed.connect(_open_dialog)
	_rail.friends_pressed.connect(_open_friends)
	_friends_dialog.changed.connect(_on_friends_changed)
	_rail.settings_pressed.connect(_settings.open)
	_settings.profile_requested.connect(_on_settings_profile)
	_settings.talk_key_changed.connect(_on_talk_key_changed)
	_sidebar.contact_selected.connect(_open_contact)
	_chat.message_sent.connect(client.send)
	_chat.connections_requested.connect(_open_dialog)
	_chat.delete_requested.connect(_confirm_delete)
	_chat.message_delete_requested.connect(client.delete_message)
	_confirm.confirmed.connect(_do_delete)
	_update_prompt.confirmed.connect(_on_update_accept)
	_sidebar.profile_pressed.connect(_open_customize_dialog)
	_customize.saved.connect(_on_profile_saved)
	_customize.closed.connect(_on_customize_closed)
	client.avatar_changed.connect(_on_avatar_changed)
	_dialog.host_requested.connect(_on_host_requested)
	_dialog.join_requested.connect(_on_join_requested)
	_dialog.disconnect_requested.connect(_on_disconnect)
	client.contacts_changed.connect(_on_contacts_changed)
	client.message_added.connect(_on_message_added)
	client.message_deleted.connect(_on_message_deleted)
	client.message_added.connect(_on_message_alert)
	client.peer_typing.connect(_on_peer_typing)
	client.auto_status.connect(_on_auto_status)
	client.conversation_updated.connect(_on_conversation_updated)
	client.link_lost.connect(_on_link_lost)
	client.link_restored.connect(_on_link_restored)
	_chat.call_requested.connect(_start_call)
	calls.state_changed.connect(_update_call_panel)
	calls.incoming_changed.connect(_update_call_panel)
	calls.incoming_changed.connect(_on_incoming_call)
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
	panel.talk_held.connect(calls.set_talking_now)
	panel.share_pressed.connect(_on_share_pressed)
	screen_share.share_changed.connect(_refresh_share_ui)
	screen_share.view_changed.connect(_refresh_share_ui)
	screen_share.preview_changed.connect(_on_share_preview)
	screen_share.error_reported.connect(_chat.set_transfer_text)
	_chat.share_view().stop_requested.connect(_stop_share)
	_chat.share_view().fullscreen_requested.connect(_on_fullscreen_requested)
	_picker.picked.connect(_on_share_target_picked)
	_chat.request_accepted.connect(_on_accept_request)
	_chat.back_requested.connect(_on_chat_back)
	_chat.typing_changed.connect(client.send_typing)
	_chat.file_picked.connect(_on_file_picked)
	_chat.save_requested.connect(_on_save_requested)
	client.transfer_progress.connect(_on_transfer_progress)
	client.status_changed.connect(_on_status_changed)
	client.error_reported.connect(_on_error)
	client.connected_ok.connect(_on_connected)
	client.peer_joined.connect(_on_peer_joined)
	# The editor has no install of its own, so it never asks.
	if not OS.has_feature("editor"):
		_updates.update_found.connect(_on_update_found)
	_updates.install_progress.connect(_on_install_progress)
	_updates.install_failed.connect(_on_install_failed)
	_updates.install_note.connect(_on_install_note)


## The app is reachable as soon as it starts. Nobody presses a host button.
func _start_listening() -> void:
	_listen_error = client.start_host(client.port)
	if _listen_error != "":
		_lan.stop_hosting()
		return
	_lan.start_hosting(client.port)


func _on_window_resized() -> void:
	_apply_mobile_scale()
	_apply_layout()


## A phone screen is dense. Work in units about 411 wide, as a phone does.
func _apply_mobile_scale() -> void:
	if not (OS.has_feature("android") or OS.has_feature("mobile")):
		return
	var px := float(get_window().size.x)
	if px <= 0.0:
		return
	get_window().content_scale_factor = clampf(px / 411.0, 1.0, 3.0)


## A narrow screen shows the list, or one chat, never both. A wide screen
## keeps the desktop layout. Call this with a width to check another size.
func _apply_layout(width := -1.0) -> void:
	var w := width
	if w < 0.0:
		# The window is in pixels; the layout is in the scaled units.
		w = float(get_window().size.x) / maxf(get_window().content_scale_factor, 0.001)
	_phone = w < 760.0
	_title_bar.visible = not _phone
	_root.offset_top = 0 if _phone else TITLE_H
	var showing := client.active_id != 0
	if not _rail_chosen:
		_rail_open = not _phone
	# On a phone a chat takes the whole screen, so the menu waits.
	_rail.visible = _rail_open and not (_phone and showing)
	if _phone:
		_sidebar.custom_minimum_size = Vector2(0, 0)
		_sidebar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_sidebar.visible = not showing
		_chat_panel.visible = showing
	else:
		_sidebar.custom_minimum_size = Vector2(ConversationList.WIDTH, 0)
		_sidebar.size_flags_horizontal = Control.SIZE_FILL
		_sidebar.visible = true
		_chat_panel.visible = true
	_chat.set_compact(_phone)
	_chat.call_panel().set_compact(_phone)
	# A window that fits the phone, also for the dialogs.
	for d in [_dialog, _confirm, _customize, _settings, _friends_dialog, _picker]:
		d.offset_top = _root.offset_top
		d.fit(w)
	_update_panel.offset_top = _root.offset_top
	_update_panel.fit(w)


## The menu button in the list header shows or hides the left nav bar.
func _on_rail_toggle() -> void:
	_rail_open = not _rail_open
	_rail_chosen = true
	_apply_layout()


## The Back button of a chat on a phone.
func _on_chat_back() -> void:
	client.set_active(0)
	_chat.show_empty()
	_sidebar.show_contacts(client.contacts, 0)
	_apply_layout()


## The Friends window shows the own code and the saved codes.
func _open_friends() -> void:
	_friends_dialog.open(client.identity.code, client.friends)


## A code was added or removed. Check the open chats again.
func _on_friends_changed() -> void:
	client.refresh_friends()


func _open_dialog() -> void:
	# The router may need a moment. The window shows the local address now.
	client.ask_public_address()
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
	_hide_link_banner()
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
	client.ask_public_address()
	_sidebar.set_identity(client.display_name, client.short_status(), client.my_avatar_tex, client.my_color)


func _on_join_requested(ip: String, port: int) -> void:
	client.stop_auto()
	_hide_link_banner()
	var err := client.join(ip, port)
	if err != "":
		_dialog.set_status(err, true)
		return
	_dialog.set_status("Connecting to %s:%d ..." % [ip, port])


func _on_disconnect() -> void:
	client.disconnect_all()
	_chat.hide_link_banner()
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


## Hold the talk key or mouse button to talk when push to talk is on.
func _input(event: InputEvent) -> void:
	# The settings window listens for a new key while it is open.
	if _settings != null and _settings.visible:
		return
	# The fullscreen view takes Escape for itself.
	if _fullscreen != null and _fullscreen.visible and event is InputEventKey and event.keycode == KEY_ESCAPE:
		return
	# So does the window that asks what to share.
	if _picker != null and _picker.visible and event is InputEventKey and event.keycode == KEY_ESCAPE:
		return
	if event is InputEventMouseButton:
		if _ptt_mouse > 0 and event.button_index == _ptt_mouse and _mods_match(event):
			_talk_press(event.pressed)
		return
	if not (event is InputEventKey) or event.echo:
		return
	if _ptt_key <= 0 or (event.keycode != _ptt_key and event.physical_keycode != _ptt_key):
		return
	if not _mods_match(event):
		return
	_talk_press(event.pressed)


func _mods_match(event: InputEvent) -> bool:
	return event.ctrl_pressed == _ptt_ctrl and event.shift_pressed == _ptt_shift and event.alt_pressed == _ptt_alt


## Open or close the microphone with the talk input. Only a call hears it.
func _talk_press(down: bool) -> void:
	if calls == null:
		return
	if down and not _ptt_key_down:
		_ptt_key_down = true
		if calls.state == CallManager.State.ACTIVE:
			calls.set_talking_now(true)
			get_viewport().set_input_as_handled()
	elif not down and _ptt_key_down:
		_ptt_key_down = false
		calls.set_talking_now(false)
		get_viewport().set_input_as_handled()


## Read the talk input from the settings file.
func _load_talk_key() -> void:
	var voice := VoiceSettings.load_from_disk()
	_ptt_key = voice.push_to_talk_key
	_ptt_mouse = voice.push_to_talk_mouse
	_ptt_key_down = false
	_ptt_ctrl = voice.push_to_talk_ctrl
	_ptt_shift = voice.push_to_talk_shift
	_ptt_alt = voice.push_to_talk_alt


func _on_talk_key_changed() -> void:
	_load_talk_key()
	_ptt_key_down = false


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


## The link dropped. A red strip tells the user, even when no chat is open.
func _on_link_lost(text: String) -> void:
	_link_down = true
	_banner_id += 1
	_chat.show_link_banner(text, true)


## The link is back. A green strip says so for a moment.
func _on_link_restored() -> void:
	if not _link_down:
		return
	_link_down = false
	_banner_id += 1
	var mine := _banner_id
	_chat.show_link_banner("Reconnected", false)
	await get_tree().create_timer(4.0).timeout
	if mine == _banner_id:
		_chat.hide_link_banner()


func _hide_link_banner() -> void:
	_link_down = false
	_banner_id += 1
	_chat.hide_link_banner()


## The app asks once for each new version. The title bar keeps the button
## when the user says Later.
func _on_update_found(version: String, _url: String) -> void:
	_update_version = version
	_title_bar.show_update(version)
	_ask_update(version)


## Ask about the new version, but not while the profile window is open.
## The first-run profile window has the user's attention.
func _ask_update(version: String) -> void:
	if _prompted_version == version:
		return
	if _customize.visible:
		_pending_update_prompt = version
		return
	_prompted_version = version
	var text := "You have v%s. Download the new version now?" % AppInfo.VERSION
	if OS.get_name() == "Android":
		text += "\n\nThe new APK opens in your browser. Tap it to install."
	else:
		text += "\n\nYour chats stay. The app closes and starts again."
	_update_prompt.open_prompt("Update to v%s" % version, text, "Update now", "Later", false)


## The profile window is gone. Ask about a waiting update now.
func _on_customize_closed() -> void:
	if _pending_update_prompt == "" or _customize.visible:
		return
	var version := _pending_update_prompt
	_pending_update_prompt = ""
	_ask_update(version)


## The user said yes to the update question.
func _on_update_accept() -> void:
	_update_prompt.close_dialog()
	_on_update_pressed()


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


## The app cannot install the file itself, for example on Android.
func _on_install_note(message: String) -> void:
	_title_bar.set_update_busy(false)
	_title_bar.set_update_text("Update ready")
	_update_panel.show_note(message)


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
	_chat.call_panel().set_self(client.my_avatar_tex, client.my_color)


func _on_avatar_changed() -> void:
	_sidebar.set_identity(client.display_name, client.short_status(), client.my_avatar_tex, client.my_color)
	_chat.set_self_avatar(client.my_avatar_tex)
	_chat.call_panel().set_self(client.my_avatar_tex, client.my_color)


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
	var c: Dictionary = client.contacts.get(id, {})
	_request_alerted.erase(String(c.get("uid", "")))
	client.delete_conversation(id)
	_chat.show_empty()
	_apply_layout()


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
		_dialog.set_local_addresses(_address_text())


func _on_contacts_changed() -> void:
	_update_tray_info()
	if calls != null and calls.state != CallManager.State.IDLE:
		var other: Dictionary = client.contacts.get(calls.peer_id, {})
		if not bool(other.get("online", false)):
			calls.end_call("The call ended. The connection was lost.")
		else:
			_update_call_panel()
	if not client.contacts.is_empty():
		_sidebar.set_empty_text("")
	_sidebar.show_contacts(client.contacts, client.active_id)
	if client.active_id != 0 and client.contacts.has(client.active_id):
		var c: Dictionary = client.contacts[client.active_id]
		_chat.update_header(String(c["name"]), bool(c["online"]), c.get("avatar_tex"), c.get("color", Color.TRANSPARENT))
		_chat.set_friend(bool(c.get("friend", false)))
	else:
		_chat.show_empty()


func _on_message_added(id: int, msg: Dictionary) -> void:
	if id == client.active_id:
		_chat.add_message(msg)


func _on_message_deleted(id: int, mid: String) -> void:
	if id == client.active_id:
		_chat.remove_message(mid)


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
		var c: Dictionary = client.contacts.get(id, {})
		if bool(c.get("request", false)):
			_notify_request(id, c)
		else:
			_notifier.notify(String(msg.get("author", "New message")), _alert_text(msg), id)



## Only the other person's messages chime, and only when the user cannot see
## that message: the window is hidden, or another chat is open.
func _should_alert(id: int, msg: Dictionary, hidden: bool) -> bool:
	if msg.get("self", false) or msg.get("system", false):
		return false
	return hidden or id != client.active_id


## A new person gets one box, and the box never shows their text. This stops
## a stranger from putting bad words on the user's screen.
func _notify_request(id: int, c: Dictionary) -> void:
	var key := String(c.get("uid", ""))
	if key == "":
		key = str(id)
	if _request_alerted.has(key):
		return
	_request_alerted[key] = true
	var person := String(c.get("name", ""))
	_notifier.notify(person if person != "" else "A new person", "Wants to send you a message", id)


## What a desktop notification says under the name: the message, or the file.
func _alert_text(msg: Dictionary) -> String:
	var file_name := String(msg.get("file_name", ""))
	if file_name != "":
		return "Sent a file: " + file_name
	return String(msg.get("text", ""))


## A call comes in. The ring sounds. When the window is hidden, a desktop box
## also says so, so a call in the tray is not missed.
## Returns 1 when a box was sent, or -1 when it was not.
func _on_incoming_call() -> int:
	var w := get_window()
	if w.mode != Window.MODE_MINIMIZED and w.has_focus():
		return -1
	w.request_attention()
	return _notifier.notify("Incoming call", _incoming_call_text(), calls.peer_id)


func _incoming_call_text() -> String:
	var person := calls.peer_name if calls.peer_name != "" else "Someone"
	return "%s is calling you. Open %s to answer." % [person, AppInfo.NAME]


## A click on a desktop box. Show the window, and the chat of that box.
func _on_notification_opened(contact_id: int) -> void:
	if contact_id != 0 and client.contacts.has(contact_id):
		_open_contact(contact_id)
	_restore_window()


## The user let a new person into Direct Messages.
func _on_accept_request() -> void:
	if client.active_id == 0:
		return
	client.accept_request(client.active_id)
	_chat.set_request(false)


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
	# Take the newest name, color and picture of the other person.
	var other: Dictionary = client.contacts.get(calls.peer_id, {})
	if calls.peer_id != 0 and not other.is_empty():
		calls.peer_name = String(other.get("name", calls.peer_name))
		calls.peer_color = other.get("color", calls.peer_color)
		calls.peer_avatar = other.get("avatar_tex", null)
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
	panel.set_push_to_talk(calls.push_to_talk)
	panel.set_talk_key(VoiceSettings.key_label(_ptt_key, _ptt_mouse, _ptt_ctrl, _ptt_shift, _ptt_alt))
	panel.set_talking(calls.self_talking, calls.peer_talking)
	if calls.state == CallManager.State.ACTIVE:
		screen_share.peer_id = calls.peer_id
	panel.set_share(_can_share(), screen_share.sharing)


func _on_call_talking(peer_talking: bool, self_talking: bool) -> void:
	_chat.call_panel().set_talking(self_talking, peer_talking)


func _on_call_ended(reason: String) -> void:
	if _picker != null:
		_picker.close_dialog()
	screen_share.stop_all()
	_chat.hide_share()
	_chat.call_panel().hide_panel()
	_chat.call_panel().set_share(false, false)
	_chat.set_transfer_text(reason)


## True when the other app can show a screen during a call.
func _peer_supports_screen() -> bool:
	if calls.state != CallManager.State.ACTIVE or calls.peer_id == 0:
		return false
	var other: Dictionary = client.contacts.get(calls.peer_id, {})
	return bool(other.get("screen", false))


## True when both sides of the call can share a screen.
func _can_share() -> bool:
	return _peer_supports_screen() and ScreenShare.supported()


## The Share button of the call bar. It starts or stops your own share.
func _on_share_pressed() -> void:
	if calls.state != CallManager.State.ACTIVE:
		return
	if screen_share.sharing:
		screen_share.stop_sharing()
		return
	if not ScreenShare.supported():
		var why := "This computer cannot share a screen."
		if OS.get_name() != "Windows":
			why += " Install grim, spectacle, maim or scrot."
		_chat.set_transfer_text(why)
		return
	if not _peer_supports_screen():
		_chat.set_transfer_text("The other app cannot show a screen. Both people need the new version.")
		return
	if OS.get_name() == "Windows":
		# Windows shares one screen area or one window, so ask which one.
		_open_share_picker()
		return
	screen_share.start(calls.peer_id)


## Ask which screen or window to share. This app draws the list, so the
## user sees the same thing in every version of Windows.
func _open_share_picker() -> void:
	var entries: Array = []
	for i in DisplayServer.get_screen_count():
		var size := DisplayServer.screen_get_size(i)
		if size.x < 2 or size.y < 2:
			continue
		var at := DisplayServer.screen_get_position(i)
		entries.append({
			"id": "rect:%d,%d,%d,%d" % [at.x, at.y, size.x, size.y],
			"section": "SCREENS",
			"text": "Screen %d  ·  %d × %d" % [i + 1, size.x, size.y],
		})
	var own := DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE)
	for window in ScreenSource.list_windows(own):
		var title := String(window.get("title", ""))
		var name := String(window.get("process", ""))
		entries.append({
			"id": "window:%s" % window.get("handle", ""),
			"section": "WINDOWS",
			"text": "%s  ·  %s" % [title, name] if name != "" else title,
		})
	if entries.is_empty():
		_chat.set_transfer_text("No screen or window can be shared.")
		return
	_picker.open(entries)


func _on_share_target_picked(target: String) -> void:
	screen_share.start(calls.peer_id, target)


func _stop_share() -> void:
	screen_share.stop_sharing()


## The share panel, the strip, and the button follow the share state. Your
## own strip and the picture of the other person show together.
func _refresh_share_ui() -> void:
	_chat.call_panel().set_share(_can_share(), screen_share.sharing)
	if screen_share.sharing:
		_chat.show_own_share(screen_share.starting)
		_chat.share_view().set_preview(screen_share.preview_texture)
	else:
		_chat.hide_own_share()
	if screen_share.watching:
		_chat.show_screen(calls.peer_name, screen_share.view_texture)
		if _fullscreen != null and _fullscreen.visible:
			_fullscreen.set_picture(screen_share.view_texture)
	else:
		_chat.hide_screen()
		if _fullscreen != null:
			_fullscreen.close()


## The small picture of your own share.
func _on_share_preview() -> void:
	if screen_share.sharing:
		_chat.share_view().set_preview(screen_share.preview_texture)


## The Fullscreen button of the share panel.
func _on_fullscreen_requested() -> void:
	if _fullscreen == null or screen_share.view_texture == null:
		return
	_fullscreen.open(calls.peer_name, screen_share.view_texture)


func _on_conversation_updated(id: int) -> void:
	if id == client.active_id:
		_open_contact(id)
	_update_tray_info()


## The tray tooltip, the title bar badge and the window title show how many
## messages wait for you. The user sees them also when the window is hidden.
func _update_tray_info() -> void:
	var unread := 0
	for id in client.contacts:
		unread += int(client.contacts[id].get("unread", 0))
	if _title_bar != null:
		_title_bar.set_unread(unread)
	var text := "%s %s" % [AppInfo.NAME, AppInfo.VERSION]
	if unread > 0:
		text += " · %d new" % unread
	get_window().title = text
	if _tray != null:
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
	_chat.set_request(bool(c.get("request", false)))
	_chat.set_friend(bool(c.get("friend", false)))
	_chat.set_peer_typing(bool(c.get("typing", false)))
	_sidebar.show_contacts(client.contacts, id)
	_apply_layout()


func _address_text() -> String:
	var addrs := client.local_addresses()
	var text := "No local IPv4 address found."
	if not addrs.is_empty():
		text = "Your local address: " + ", ".join(addrs)
	if client.public_address != "":
		text += "\nYour public address: %s\nShare it. The router sends this port to this app." % client.public_address
	else:
		text += "\nOn the internet, forward this port on your router and share your public IP."
		if client.upnp_text != "":
			text += "\n" + client.upnp_text
	return text
