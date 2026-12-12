class_name ChatClient
extends Node

## Hosts or joins a chat over IP (UDP, ENet) and keeps the conversations.

signal contacts_changed
signal message_added(contact_id: int, msg: Dictionary)
signal status_changed
signal error_reported(text: String)
signal connected_ok
signal peer_joined(contact_id: int)
signal avatar_changed

const DEFAULT_PORT := 7777
const MAX_CLIENTS := 8
const HOST_ID := 1
const SETTINGS_PATH := "user://settings.cfg"
const AVATAR_PATH := "user://avatar.png"
const AVATAR_SIZE := 128

enum Mode { OFFLINE, HOSTING, CONNECTING, CONNECTED }

var display_name := ""
var mode := Mode.OFFLINE
var port := DEFAULT_PORT
var active_id := 0
var last_ip := ""
var user_id := ""
var my_avatar_tex: Texture2D = null
var my_avatar_png := PackedByteArray()
## The color of your name, on your screen and on the other person's screen.
var my_color := Color("#5865f2")
var _pending_ip := ""
var _connect_timer: Timer
var history := ChatHistory.new()

## id -> {"name": String, "online": bool, "unread": int, "messages": Array}
var contacts: Dictionary = {}


func _ready() -> void:
	_load_settings()
	if display_name == "":
		display_name = _os_name()
	if user_id == "":
		user_id = Crypto.new().generate_random_bytes(16).hex_encode()
		_save_settings()
	_load_my_avatar()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	_connect_timer = Timer.new()
	_connect_timer.one_shot = true
	_connect_timer.wait_time = 8.0
	_connect_timer.timeout.connect(_on_connect_timeout)
	add_child(_connect_timer)


## Waits for one peer on the port. The app calls this on start, so nobody
## has to press a button first.
func start_host(p_port: int) -> String:
	_close_peer()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(p_port, MAX_CLIENTS)
	if err != OK:
		return "Could not listen on UDP port %d. Is the port already in use?" % p_port
	multiplayer.multiplayer_peer = peer
	mode = Mode.HOSTING
	port = p_port
	_save_settings()
	status_changed.emit()
	return ""


func join(address: String, p_port: int) -> String:
	_close_peer()
	_reset_contacts()
	var clean := address.strip_edges()
	if clean == "":
		return "Enter the host's IP address."
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(clean, p_port)
	if err != OK:
		return "That address is not valid."
	multiplayer.multiplayer_peer = peer
	mode = Mode.CONNECTING
	port = p_port
	_pending_ip = clean
	_connect_timer.start()
	status_changed.emit()
	return ""


func disconnect_all() -> void:
	_close_peer()
	for id in contacts:
		contacts[id]["online"] = false
	contacts_changed.emit()
	status_changed.emit()


func send(text: String) -> void:
	text = text.strip_edges()
	if text == "" or active_id == 0 or not contacts.has(active_id):
		return
	var c: Dictionary = contacts[active_id]
	if not c["online"]:
		return
	var stamp := _stamp()
	var msg := {"self": true, "author": display_name, "text": text, "time": stamp, "date": _today()}
	c["messages"].append(msg)
	history.record(String(c.get("history_key", "")), msg)
	_rpc_message.rpc_id(active_id, text, stamp)
	message_added.emit(active_id, msg)
	contacts_changed.emit()


func set_active(id: int) -> void:
	active_id = id
	if contacts.has(id):
		contacts[id]["unread"] = 0
	contacts_changed.emit()


## True while this app talks to a peer, or is trying to reach one.
func is_linked() -> bool:
	return mode == Mode.CONNECTED or mode == Mode.CONNECTING


func status_text() -> String:
	match mode:
		Mode.HOSTING:
			return "Listening on UDP port %d" % port
		Mode.CONNECTING:
			return "Connecting..."
		Mode.CONNECTED:
			return "Online"
		_:
			return "Offline"


func short_status() -> String:
	match mode:
		Mode.HOSTING:
			return "Listening"
		Mode.CONNECTING:
			return "Connecting"
		Mode.CONNECTED:
			return "Online"
		_:
			return "Offline"


func local_addresses() -> Array[String]:
	var out: Array[String] = []
	for addr in IP.get_local_addresses():
		if addr.contains(":"):
			continue
		if addr.begins_with("127.") or addr.begins_with("169.254."):
			continue
		out.append(addr)
	return out


@rpc("any_peer", "call_remote", "reliable")
func _rpc_hello(peer_name: String, peer_uid: String, peer_avatar: PackedByteArray, peer_color: Color) -> void:
	var id := multiplayer.get_remote_sender_id()
	var c := _ensure_contact(id, peer_name)
	c["name"] = peer_name if peer_name.strip_edges() != "" else String(c["name"])
	c["online"] = true
	if peer_color.a > 0.0:
		c["color"] = peer_color
	if peer_uid != "":
		c["uid"] = peer_uid
	if not peer_avatar.is_empty():
		_set_contact_avatar(id, peer_avatar)
	if String(c["history_key"]) == "":
		var key := String(c.get("uid", ""))
		if key == "":
			key = String(c.get("ip", ""))
		if key != "":
			var existing: Array = c["messages"]
			c["history_key"] = key
			c["messages"] = _stored_messages(key, String(c.get("ip", "")))
			if not existing.is_empty():
				c["messages"].append_array(existing)
	var hkey := String(c["history_key"])
	history.set_name(hkey, String(c["name"]))
	if not c.get("greeted", false):
		c["greeted"] = true
		if mode == Mode.HOSTING:
			_add_system(id, "%s joined." % c["name"])
		else:
			_add_system(id, "You are connected.")
			peer_joined.emit(id)
	if mode != Mode.HOSTING:
		history.touch_recent(last_ip, String(c["name"]), port, String(c["uid"]))
	contacts_changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_message(text: String, stamp: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	var c := _ensure_contact(id)
	var msg := {"self": false, "author": String(c["name"]), "text": text, "time": stamp, "date": _today()}
	c["messages"].append(msg)
	history.record(String(c.get("history_key", "")), msg)
	if id != active_id:
		c["unread"] = int(c["unread"]) + 1
	message_added.emit(id, msg)
	contacts_changed.emit()


func _on_peer_connected(id: int) -> void:
	if mode != Mode.HOSTING:
		return
	# A new peer can land on the number of a peer that left. Drop the old
	# entry, so the new person never sees the messages of the old one.
	if contacts.has(id):
		contacts.erase(id)
		if active_id == id:
			active_id = 0
	var c := _ensure_contact(id, "Guest", _peer_ip(id))
	c["online"] = true
	_rpc_hello.rpc_id(id, display_name, user_id, my_avatar_png, my_color)
	contacts_changed.emit()


func _on_peer_disconnected(id: int) -> void:
	if not contacts.has(id):
		return
	contacts[id]["online"] = false
	_add_system(id, "%s left the chat." % contacts[id]["name"])
	contacts_changed.emit()


func _on_connected_to_server() -> void:
	_connect_timer.stop()
	mode = Mode.CONNECTED
	last_ip = _pending_ip
	_save_settings()
	var c := _ensure_contact(HOST_ID, "Host", last_ip)
	c["online"] = true
	_rpc_hello.rpc_id(HOST_ID, display_name, user_id, my_avatar_png, my_color)
	status_changed.emit()
	contacts_changed.emit()
	connected_ok.emit()


func _on_connection_failed() -> void:
	_close_peer()
	if start_host(port) != "":
		status_changed.emit()
	error_reported.emit("Could not connect. Check the IP, the port and the firewall of the other app.")
	contacts_changed.emit()


func _on_connect_timeout() -> void:
	if mode != Mode.CONNECTING:
		return
	var target := "%s:%d" % [_pending_ip, port]
	_close_peer()
	if start_host(port) != "":
		status_changed.emit()
	error_reported.emit("Could not connect to %s. The other app may be closed, or the port is blocked." % target)
	contacts_changed.emit()


func _on_server_disconnected() -> void:
	if contacts.has(HOST_ID):
		contacts[HOST_ID]["online"] = false
		_add_system(HOST_ID, "The host closed the connection.")
	_close_peer()
	if start_host(port) != "":
		status_changed.emit()
	contacts_changed.emit()


func _add_system(id: int, text: String) -> void:
	var c := _ensure_contact(id)
	var msg := {"system": true, "text": text, "time": _stamp(), "date": _today()}
	c["messages"].append(msg)
	message_added.emit(id, msg)


func _ensure_contact(id: int, fallback_name := "", ip := "") -> Dictionary:
	if not contacts.has(id):
		var person := fallback_name if fallback_name != "" else "Peer %d" % id
		contacts[id] = {
			"name": person,
			"color": Avatar.color_for(person),
			"ip": ip,
			"uid": "",
			"history_key": "",
			"online": true,
			"unread": 0,
			"greeted": false,
			"messages": [],
			"avatar": PackedByteArray(),
			"avatar_tex": null,
		}
	return contacts[id]


func set_avatar(image: Image) -> String:
	if image == null or image.get_width() == 0 or image.get_height() == 0:
		return "Could not read that image."
	var square := _square(image)
	square.resize(AVATAR_SIZE, AVATAR_SIZE, Image.INTERPOLATE_LANCZOS)
	my_avatar_tex = ImageTexture.create_from_image(square)
	my_avatar_png = square.save_png_to_buffer()
	if square.save_png(AVATAR_PATH) != OK:
		return "Could not save the picture."
	avatar_changed.emit()
	if mode != Mode.OFFLINE and multiplayer.multiplayer_peer != null:
		_rpc_avatar.rpc(my_avatar_png)
	return ""


func _square(image: Image) -> Image:
	var img := Image.new()
	img.copy_from(image)
	img.convert(Image.FORMAT_RGBA8)
	var side := mini(img.get_width(), img.get_height())
	return img.get_region(Rect2i((img.get_width() - side) / 2, (img.get_height() - side) / 2, side, side))


func _load_my_avatar() -> void:
	if not FileAccess.file_exists(AVATAR_PATH):
		return
	var img := Image.new()
	if img.load(AVATAR_PATH) != OK:
		return
	var square := _square(img)
	square.resize(AVATAR_SIZE, AVATAR_SIZE, Image.INTERPOLATE_LANCZOS)
	my_avatar_tex = ImageTexture.create_from_image(square)
	my_avatar_png = square.save_png_to_buffer()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_avatar(data: PackedByteArray) -> void:
	var id := multiplayer.get_remote_sender_id()
	_set_contact_avatar(id, data)
	contacts_changed.emit()


func _set_contact_avatar(id: int, data: PackedByteArray) -> void:
	if data.is_empty() or data.size() > 1048576:
		return
	var img := Image.new()
	if img.load_png_from_buffer(data) != OK:
		return
	var c := _ensure_contact(id)
	c["avatar"] = data
	c["avatar_tex"] = ImageTexture.create_from_image(img)


func delete_conversation(id: int) -> void:
	if not contacts.has(id):
		return
	var c: Dictionary = contacts[id]
	history.remove_conversation(String(c.get("history_key", "")), String(c.get("ip", "")), String(c.get("uid", "")))
	var was_online: bool = c.get("online", false)
	contacts.erase(id)
	if active_id == id:
		active_id = 0
	if was_online:
		if mode == Mode.HOSTING and multiplayer.multiplayer_peer != null:
			multiplayer.multiplayer_peer.disconnect_peer(id)
		elif mode == Mode.CONNECTED:
			disconnect_all()
	contacts_changed.emit()
	status_changed.emit()


func _stored_messages(key: String, ip: String) -> Array:
	var messages := history.messages_for(key)
	if messages.is_empty() and ip != "" and ip != key:
		if not history.messages_for(ip).is_empty():
			history.move_conversation(ip, key)
			messages = history.messages_for(key)
	return messages


func _reset_contacts() -> void:
	contacts.clear()
	active_id = 0
	contacts_changed.emit()


func _close_peer() -> void:
	if _connect_timer != null:
		_connect_timer.stop()
	var peer := multiplayer.multiplayer_peer
	if peer != null and not (peer is OfflineMultiplayerPeer):
		peer.close()
	multiplayer.multiplayer_peer = null
	mode = Mode.OFFLINE


func set_display_name(value: String) -> void:
	var clean := value.strip_edges()
	if clean == "" or clean == display_name:
		return
	display_name = clean
	_save_settings()
	if mode != Mode.OFFLINE and multiplayer.multiplayer_peer != null:
		_rpc_hello.rpc(display_name, user_id, my_avatar_png, my_color)


func set_color(value: Color) -> void:
	if value == my_color:
		return
	my_color = value
	_save_settings()
	if mode != Mode.OFFLINE and multiplayer.multiplayer_peer != null:
		_rpc_hello.rpc(display_name, user_id, my_avatar_png, my_color)


func _stamp() -> String:
	return Time.get_time_string_from_system().substr(0, 5)


func _today() -> String:
	return Time.get_date_string_from_system()


func _peer_ip(id: int) -> String:
	var mp := multiplayer.multiplayer_peer
	if mp is ENetMultiplayerPeer:
		var enet := mp as ENetMultiplayerPeer
		var peer = enet.get_peer(id)
		if peer != null:
			return peer.get_remote_address()
	return ""


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	display_name = String(cfg.get_value("chat", "name", ""))
	last_ip = String(cfg.get_value("chat", "last_ip", ""))
	port = int(cfg.get_value("chat", "port", DEFAULT_PORT))
	user_id = String(cfg.get_value("chat", "user_id", ""))
	var stored := String(cfg.get_value("chat", "color", ""))
	if stored != "":
		my_color = Color.from_string(stored, my_color)


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("chat", "name", display_name)
	cfg.set_value("chat", "last_ip", last_ip)
	cfg.set_value("chat", "port", port)
	cfg.set_value("chat", "user_id", user_id)
	cfg.set_value("chat", "color", "#" + my_color.to_html(false))
	cfg.save(SETTINGS_PATH)


func _os_name() -> String:
	var n := OS.get_environment("USER")
	if n == "":
		n = OS.get_environment("USERNAME")
	return "User" if n == "" else n
