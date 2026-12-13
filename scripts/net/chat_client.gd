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
signal peer_typing(contact_id: int, typing: bool)
## Text for the sidebar while the app looks for the other side again.
signal auto_status(text: String)
signal transfer_progress(contact_id: int, file_name: String, percent: int)
## An old message changed: it was sent, or the other app received it.
signal conversation_updated(contact_id: int)
## The link is down, and the app tries to reach the other side again.
signal link_lost(text: String)
## The link came back after a drop.
signal link_restored
## A message went away, here or on the other side.
signal message_deleted(contact_id: int, mid: String)

const DEFAULT_PORT := 7777
const MAX_CLIENTS := 8
const HOST_ID := 1
const SETTINGS_PATH := "user://settings.cfg"
## The people the user let into Direct Messages.
const ACCEPTED_PATH := "user://accepted.cfg"
const AVATAR_PATH := "user://avatar.png"
## The last picture of every person, so a restart shows it again.
const AVATAR_DIR := "user://avatars"
const AVATAR_SIZE := 128
## A peer who stops typing is cleared after this long.
const TYPING_HOLD_MS := 5000
## Do not repeat "typing" faster than this.
const TYPING_EVERY_MS := 1500
## The largest picture or file the app sends.
const MAX_FILE := 8 * 1024 * 1024
## How much file data one network packet carries.
const CHUNK := 8192
## Pictures and files wait here for the chat window to show them.
const MEDIA_DIR := "user://media"
## Keep only this many pictures. The oldest go first.
const MAX_MEDIA := 200

## Wait between tries to reach the other app again.
const AUTO_DELAY := 8.0
## Give up after this many tries (about two minutes).
const AUTO_TRIES := 15
## How many ports to try when the first one is busy.
const PORT_TRIES := 10

enum Mode { OFFLINE, HOSTING, CONNECTING, CONNECTED }

var display_name := ""
## True when the app has no saved name yet.
var first_run := false
var mode := Mode.OFFLINE
var port := DEFAULT_PORT
var active_id := 0
var last_ip := ""
## Port of the app we join. Your own listen port is `port`.
var last_port := DEFAULT_PORT
var _join_port := DEFAULT_PORT
var user_id := ""
var my_avatar_tex: Texture2D = null
var my_avatar_png := PackedByteArray()
## The color of your name, on your screen and on the other person's screen.
var my_color := Color("#5865f2")
var _pending_ip := ""
var _connect_timer: Timer
var _told_typing := false
var _typing_sent_at := 0
var _auto_timer: Timer
var _auto_ip := ""
var _auto_left := 0
## True while the app tries the last host again after a dropped link.
var auto_active := false
## id -> time in ms after which the peer is no longer typing.
var _typing_until: Dictionary = {}
## transfer id -> parts of a file that is still arriving.
var _transfers: Dictionary = {}
var history := ChatHistory.new()
## The key pair of this app. The public key is a friend code.
var identity := Identity.new()
## The people the user trusts.
var friends := Friends.new()
## Opens the port on the router, so friends on the internet can join.
var upnp := UpnpPort.new()
## Public address from the router, such as "81.2.3.4:7777", or "".
var public_address := ""
## Why the router did not open the port, for the connect window.
var upnp_text := ""

## id -> {"name": String, "online": bool, "unread": int, "messages": Array}
var contacts: Dictionary = {}
## User id -> true for a person the user let into Direct Messages.
var accepted: Dictionary = {}


func _ready() -> void:
	upnp.finished.connect(_on_upnp_done)
	_load_settings()
	_load_accepted()
	friends.load_from_disk()
	identity.load_or_make()
	if display_name == "":
		display_name = _os_name()
	if user_id == "":
		user_id = Crypto.new().generate_random_bytes(16).hex_encode()
		_save_settings()
	_load_my_avatar()
	# The window comes first. These jobs only change the list of chats, so
	# they run after the first picture.
	call_deferred("_defer_start")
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

	_auto_timer = Timer.new()
	_auto_timer.one_shot = true
	_auto_timer.wait_time = AUTO_DELAY
	_auto_timer.timeout.connect(_on_auto_tick)
	add_child(_auto_timer)


## Work that the first picture does not need: old pictures and saved chats.
func _defer_start() -> void:
	_prune_media()
	load_saved_conversations()
	contacts_changed.emit()


## Ask the router to open the port and say the public address. The connect
## window calls this, so a start without that window does no router work.
## The answer arrives with `finished`, in the background.
func ask_public_address() -> void:
	if mode != Mode.HOSTING or port <= 0:
		return
	upnp.open(port)


## Waits for one peer on the port. The app calls this on start, so nobody
## has to press a button first. If the port is busy, it tries the next ones.
func start_host(p_port: int) -> String:
	_close_peer()
	var last := ""
	for offset in PORT_TRIES:
		var try_port := p_port + offset
		if try_port > 65535:
			break
		var peer := ENetMultiplayerPeer.new()
		if peer.create_server(try_port, MAX_CLIENTS) != OK:
			last = "Could not listen on UDP port %d. Is the port already in use?" % try_port
			continue
		multiplayer.multiplayer_peer = peer
		mode = Mode.HOSTING
		port = try_port
		_save_settings()
		status_changed.emit()
		return ""
	return last


func join(address: String, p_port: int, keep_contacts := false) -> String:
	upnp.close()
	_close_peer()
	if not keep_contacts:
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
	_join_port = p_port
	_pending_ip = clean
	_connect_timer.start()
	status_changed.emit()
	return ""


func disconnect_all() -> void:
	cancel_auto_reconnect()
	_close_peer()
	for id in contacts:
		contacts[id]["online"] = false
	contacts_changed.emit()
	status_changed.emit()


## The router answered. Keep the address or the reason for the connect window.
func _on_upnp_done(result: Dictionary) -> void:
	public_address = String(result.get("address", ""))
	upnp_text = "" if bool(result.get("ok", false)) else String(result.get("text", ""))
	status_changed.emit()


## Close the router port when the app quits.
func _exit_tree() -> void:
	upnp.close()


## Stop a running reconnect loop, for example when the user acts.
func stop_auto() -> void:
	cancel_auto_reconnect()


## Send a message. A reply carries the quoted text of the other message.
func send(text: String, reply: Dictionary = {}) -> void:
	text = text.strip_edges()
	if text == "" or active_id == 0 or not contacts.has(active_id):
		return
	var c: Dictionary = contacts[active_id]
	# A reply is a yes to a message request, as in Discord.
	if bool(c.get("request", false)):
		accept_request(active_id)
	var stamp := _stamp()
	var msg := {
		"self": true,
		"author": display_name,
		"text": text,
		"time": stamp,
		"date": _today(),
		"mid": _new_mid(),
		"delivered": false,
	}
	if not reply.is_empty():
		msg["reply"] = reply.duplicate(true)
	c["messages"].append(msg)
	history.record(String(c.get("history_key", "")), msg)
	if not bool(c["online"]):
		msg["pending"] = true
		message_added.emit(active_id, msg)
		contacts_changed.emit()
		return
	_send_text(active_id, msg)
	_send_typing(false)
	message_added.emit(active_id, msg)
	contacts_changed.emit()


## Send one saved message with the newest call the other app knows.
func _send_text(id: int, msg: Dictionary) -> void:
	var c: Dictionary = contacts[id]
	if bool(c.get("v2", false)):
		if msg.has("reply"):
			_rpc_message_v3.rpc_id(id, String(msg["mid"]), String(msg["text"]), String(msg["time"]), msg["reply"])
		else:
			_rpc_message_v2.rpc_id(id, String(msg["mid"]), String(msg["text"]), String(msg["time"]))
	else:
		_rpc_message.rpc_id(id, String(msg["text"]), String(msg["time"]))


## Send the messages that waited while the other person was away.
func _flush_pending(id: int) -> void:
	if not contacts.has(id):
		return
	var c: Dictionary = contacts[id]
	if not bool(c.get("online", false)):
		return
	var sent := false
	for msg in c["messages"]:
		if not bool(msg.get("pending", false)):
			continue
		msg["pending"] = false
		msg["delivered"] = false
		msg["time"] = _stamp()
		_send_text(id, msg)
		sent = true
	if sent:
		history.set_messages(String(c.get("history_key", "")), c["messages"])
		conversation_updated.emit(id)


func _new_mid() -> String:
	return "%s-%d" % [user_id.substr(0, 6), Time.get_ticks_usec()]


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


## The 0.2.x hello. Kept so older builds keep working.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_hello(peer_name: String, peer_uid: String, peer_avatar: PackedByteArray, peer_color: Color) -> void:
	_apply_hello(multiplayer.get_remote_sender_id(), {
		"name": peer_name,
		"uid": peer_uid,
		"avatar": peer_avatar,
		"color": peer_color,
	})


## One dictionary, so a new field never breaks an old build again.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_hello_v2(info: Dictionary) -> void:
	_apply_hello(multiplayer.get_remote_sender_id(), info)


func _apply_hello(id: int, info: Dictionary) -> void:
	var c := _ensure_contact(id, String(info.get("name", "")))
	var was_saved := false
	var peer_name := String(info.get("name", ""))
	var peer_uid := String(info.get("uid", ""))
	var peer_color := Color(info.get("color", Color.TRANSPARENT))
	if int(info.get("v", 0)) >= 2:
		c["v2"] = true
	# The other build can show a screen during a call.
	c["screen"] = bool(info.get("screen", false))
	var peer_avatar := PackedByteArray(info.get("avatar", PackedByteArray()))
	c["name"] = peer_name if peer_name.strip_edges() != "" else String(c["name"])
	c["online"] = true
	if peer_color.a > 0.0:
		c["color"] = peer_color
	if peer_uid != "":
		c["uid"] = peer_uid
		# The other app keeps its id across restarts, but gets a new peer
		# number. Drop the row it left behind, so one chat does not show twice.
		if _drop_stale_uid(id, peer_uid):
			was_saved = true
	# A friend is a key that the user saved and that signed this hello.
	var pub := String(info.get("pub", ""))
	var sig: PackedByteArray = info.get("sig", PackedByteArray())
	if pub != "" and Identity.check(pub, Identity.payload(peer_uid, peer_name), sig):
		c["pub"] = pub
		c["finger"] = Identity.fingerprint(pub)
		c["friend"] = friends.has(c["finger"])
		if bool(c["friend"]):
			friends.remember(c["finger"], String(c["name"]))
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
	was_saved = _drop_saved_for(hkey, String(c.get("uid", "")), String(c.get("ip", "")), id)
	c["request"] = _is_request(c)
	history.set_name(hkey, String(c["name"]))
	if not c.get("greeted", false):
		c["greeted"] = true
		if mode == Mode.HOSTING:
			_add_system(id, "%s joined." % c["name"])
		else:
			_add_system(id, "You are connected.")
			peer_joined.emit(id)
	if mode != Mode.HOSTING:
		history.touch_recent(last_ip, String(c["name"]), last_port, String(c["uid"]))
	contacts_changed.emit()
	_flush_pending(id)
	if was_saved:
		conversation_updated.emit(id)


## Send a picture or a file to the open chat. The other app gets the bytes
## in pieces. Returns an error text, or "" when the transfer started.
func send_file(path: String) -> String:
	if active_id == 0 or not contacts.has(active_id):
		return "Open a chat first."
	var c: Dictionary = contacts[active_id]
	if not bool(c["online"]):
		return "The other person is not online."
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return "Could not read that file."
	var size := f.get_length()
	if size <= 0:
		return "That file is empty."
	if size > MAX_FILE:
		return "That file is bigger than 8 MB."
	var data := f.get_buffer(int(size))
	f = null
	var file_name := path.get_file()
	var is_image := _is_image_name(file_name)
	var tid := "%s-%d" % [user_id.substr(0, 8), Time.get_ticks_usec()]
	var stamp := _stamp()
	_rpc_file_start.rpc_id(active_id, tid, file_name, int(size), is_image, stamp)
	var sent := 0
	while sent < size:
		var part := data.slice(sent, mini(sent + CHUNK, int(size)))
		_rpc_file_chunk.rpc_id(active_id, tid, part)
		sent += part.size()
		transfer_progress.emit(active_id, file_name, int(100.0 * sent / float(size)))
	_rpc_file_end.rpc_id(active_id, tid)
	_send_typing(false)
	var msg := {
		"self": true,
		"author": display_name,
		"time": stamp,
		"date": _today(),
		"file_name": file_name,
		"file_size": int(size),
		"image": is_image,
	}
	if is_image:
		var saved := _save_media(tid, data, file_name)
		if saved != "":
			msg["image_path"] = saved
	else:
		msg["file_data"] = data
	c["messages"].append(msg)
	history.record(String(c.get("history_key", "")), _history_copy(msg))
	message_added.emit(active_id, msg)
	contacts_changed.emit()
	return ""


@rpc("any_peer", "call_remote", "reliable")
func _rpc_file_start(tid: String, file_name: String, size: int, is_image: bool, stamp: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not contacts.has(id):
		return
	if size <= 0 or size > MAX_FILE or _transfers.size() >= 4:
		return
	_transfers[tid] = {
		"id": id,
		"name": file_name,
		"size": size,
		"image": is_image,
		"stamp": stamp,
		"data": PackedByteArray(),
	}


@rpc("any_peer", "call_remote", "reliable")
func _rpc_file_chunk(tid: String, part: PackedByteArray) -> void:
	if not _transfers.has(tid):
		return
	var t: Dictionary = _transfers[tid]
	var data: PackedByteArray = t["data"]
	if data.size() + part.size() > int(t["size"]):
		_transfers.erase(tid)
		return
	data.append_array(part)
	t["data"] = data


@rpc("any_peer", "call_remote", "reliable")
func _rpc_file_end(tid: String) -> void:
	if not _transfers.has(tid):
		return
	var t: Dictionary = _transfers[tid]
	_transfers.erase(tid)
	var data: PackedByteArray = t["data"]
	var id := int(t["id"])
	var size := int(t["size"])
	if data.size() != size or not contacts.has(id):
		return
	var c: Dictionary = contacts[id]
	var is_image := bool(t["image"])
	var msg := {
		"self": false,
		"author": String(c["name"]),
		"time": String(t["stamp"]),
		"date": _today(),
		"file_name": String(t["name"]),
		"file_size": size,
		"image": is_image,
	}
	if is_image:
		var saved := _save_media(tid, data, String(t["name"]))
		if saved != "" and _is_picture(saved):
			msg["image_path"] = saved
		else:
			msg["image"] = false
			msg["file_data"] = data
	else:
		msg["file_data"] = data
	c["messages"].append(msg)
	history.record(String(c.get("history_key", "")), _history_copy(msg))
	if id != active_id:
		c["unread"] = int(c["unread"]) + 1
	_apply_typing(id, false)
	message_added.emit(id, msg)
	contacts_changed.emit()


func _is_image_name(file_name: String) -> bool:
	return file_name.get_extension().to_lower() in ["png", "jpg", "jpeg", "webp"]


func _is_picture(path: String) -> bool:
	var img := Image.new()
	return img.load(path) == OK


## Copy a message for history without the file bytes.
func _history_copy(msg: Dictionary) -> Dictionary:
	var copy := msg.duplicate(true)
	copy.erase("file_data")
	return copy


func _save_media(tid: String, data: PackedByteArray, file_name: String) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MEDIA_DIR))
	var ext := file_name.get_extension().to_lower()
	if ext == "":
		ext = "png"
	var path := "%s/%s.%s" % [MEDIA_DIR, tid, ext]
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_buffer(data)
	f.close()
	return path


func _prune_media() -> void:
	var dir := DirAccess.open(MEDIA_DIR)
	if dir == null:
		return
	var names: Array[String] = []
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir():
			names.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	if names.size() <= MAX_MEDIA:
		return
	names.sort_custom(func(a: String, b: String) -> bool:
		return FileAccess.get_modified_time(MEDIA_DIR + "/" + a) < FileAccess.get_modified_time(MEDIA_DIR + "/" + b)
	)
	for i in names.size() - MAX_MEDIA:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(MEDIA_DIR + "/" + names[i]))


@rpc("any_peer", "call_remote", "reliable")
func _rpc_message(text: String, stamp: String) -> void:
	_store_message(multiplayer.get_remote_sender_id(), "", text, stamp)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_message_v2(mid: String, text: String, stamp: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	_store_message(id, mid, text, stamp)
	_rpc_delivered.rpc_id(id, mid)


## A message that quotes an older one. Older builds get it as plain text.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_message_v3(mid: String, text: String, stamp: String, reply: Dictionary) -> void:
	var id := multiplayer.get_remote_sender_id()
	_store_message(id, mid, text, stamp, reply)
	_rpc_delivered.rpc_id(id, mid)


func _store_message(id: int, mid: String, text: String, stamp: String, reply: Dictionary = {}) -> void:
	var c := _ensure_contact(id)
	var msg := {"self": false, "author": String(c["name"]), "text": text, "time": stamp, "date": _today()}
	if mid != "":
		msg["mid"] = mid
	if not reply.is_empty():
		msg["reply"] = reply.duplicate(true)
	c["messages"].append(msg)
	history.record(String(c.get("history_key", "")), msg)
	if id != active_id:
		c["unread"] = int(c["unread"]) + 1
	_apply_typing(id, false)
	message_added.emit(id, msg)
	contacts_changed.emit()


## Delete one of your messages. The other side loses it too.
func delete_message(mid: String) -> void:
	if mid == "" or active_id == 0 or not contacts.has(active_id):
		return
	var c: Dictionary = contacts[active_id]
	var messages: Array = c["messages"]
	for i in range(messages.size() - 1, -1, -1):
		var msg: Dictionary = messages[i]
		if String(msg.get("mid", "")) != mid or not bool(msg.get("self", false)):
			continue
		messages.remove_at(i)
		history.set_messages(String(c.get("history_key", "")), messages)
		message_deleted.emit(active_id, mid)
		contacts_changed.emit()
		if bool(c.get("online", false)) and bool(c.get("v2", false)):
			_rpc_message_deleted.rpc_id(active_id, mid)
		return


@rpc("any_peer", "call_remote", "reliable")
func _rpc_message_deleted(mid: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if mid == "" or not contacts.has(id):
		return
	var c: Dictionary = contacts[id]
	var messages: Array = c["messages"]
	for i in range(messages.size() - 1, -1, -1):
		if String(messages[i].get("mid", "")) != mid:
			continue
		messages.remove_at(i)
		history.set_messages(String(c.get("history_key", "")), messages)
		message_deleted.emit(id, mid)
		contacts_changed.emit()
		return


## The other app says it got one of your messages.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_delivered(mid: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if mid == "" or not contacts.has(id):
		return
	var c: Dictionary = contacts[id]
	var messages: Array = c["messages"]
	for i in range(messages.size() - 1, -1, -1):
		var msg: Dictionary = messages[i]
		if String(msg.get("mid", "")) != mid or not bool(msg.get("self", false)):
			continue
		if bool(msg.get("delivered", false)):
			return
		msg["delivered"] = true
		history.set_messages(String(c.get("history_key", "")), messages)
		conversation_updated.emit(id)
		return


## Tell the other person that you type, or that you stopped.
func send_typing(has_text: bool) -> void:
	_send_typing(has_text)


func _send_typing(has_text: bool) -> void:
	if active_id == 0 or not contacts.has(active_id) or mode == Mode.OFFLINE:
		_told_typing = false
		return
	if multiplayer.multiplayer_peer == null or not bool(contacts[active_id].get("online", false)):
		return
	var now := Time.get_ticks_msec()
	if not has_text:
		if _told_typing:
			_told_typing = false
			_typing_sent_at = 0
			_rpc_typing.rpc_id(active_id, false)
		return
	if _told_typing and now - _typing_sent_at < TYPING_EVERY_MS:
		return
	_told_typing = true
	_typing_sent_at = now
	_rpc_typing.rpc_id(active_id, true)


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_typing(typing: bool) -> void:
	_apply_typing(multiplayer.get_remote_sender_id(), typing)


func _apply_typing(id: int, typing: bool) -> void:
	if not contacts.has(id):
		return
	var c: Dictionary = contacts[id]
	var was := bool(c.get("typing", false))
	c["typing"] = typing
	if typing:
		_typing_until[id] = Time.get_ticks_msec() + TYPING_HOLD_MS
	else:
		_typing_until.erase(id)
	if was != typing:
		peer_typing.emit(id, typing)


func _process(_delta: float) -> void:
	if _typing_until.is_empty():
		return
	var now := Time.get_ticks_msec()
	for id in _typing_until.keys():
		if now < int(_typing_until[id]):
			continue
		_typing_until.erase(id)
		if contacts.has(id) and bool(contacts[id].get("typing", false)):
			contacts[id]["typing"] = false
			peer_typing.emit(id, false)


func _on_peer_connected(id: int) -> void:
	if mode != Mode.HOSTING:
		return
	# A new peer can land on the number of a peer that left. Move the old
	# chat to a saved row, so the new person never sees the messages of the
	# old one, and the old chat stays in the list.
	if contacts.has(id):
		_park_contact(id)
	var c := _ensure_contact(id, "Guest", _peer_ip(id))
	c["online"] = true
	_send_hello(id)
	contacts_changed.emit()


## Send both hello shapes: the old one for 0.2.x builds and the new one.
## A build that does not know one of them prints an error, but the other works.
func _send_hello(id: int = 0) -> void:
	# Send to one peer at a time. A broadcast could reach every chat on a
	# host, so the app never uses one for chat data.
	if id == 0:
		for peer in multiplayer.get_peers():
			_send_hello(int(peer))
		return
	var info := {
		"v": 3,
		"name": display_name,
		"uid": user_id,
		"avatar": my_avatar_png,
		"color": my_color,
		# The public key and its signature, so the other app can check
		# that this hello really comes from the owner of the friend code.
		"pub": identity.public_pem,
		"sig": identity.sign_text(Identity.payload(user_id, display_name)),
		"screen": true,
	}
	_rpc_hello.rpc_id(id, display_name, user_id, my_avatar_png, my_color)
	_rpc_hello_v2.rpc_id(id, info)


func _on_peer_disconnected(id: int) -> void:
	if not contacts.has(id):
		return
	contacts[id]["online"] = false
	_apply_typing(id, false)
	_add_system(id, "%s left the chat." % contacts[id]["name"])
	contacts_changed.emit()


func _on_connected_to_server() -> void:
	_connect_timer.stop()
	cancel_auto_reconnect()
	mode = Mode.CONNECTED
	last_ip = _pending_ip
	last_port = _join_port
	_save_settings()
	var c := _ensure_contact(HOST_ID, "Host", last_ip)
	c["online"] = true
	_send_hello(HOST_ID)
	link_restored.emit()
	status_changed.emit()
	contacts_changed.emit()
	connected_ok.emit()


func _on_connection_failed() -> void:
	_close_peer()
	if start_host(port) != "":
		status_changed.emit()
	if auto_active:
		_auto_timer.start()
		contacts_changed.emit()
		return
	error_reported.emit("Could not connect. Check the IP, the port and the firewall of the other app.")
	contacts_changed.emit()


func _on_connect_timeout() -> void:
	if mode != Mode.CONNECTING:
		return
	var target := "%s:%d" % [_pending_ip, _join_port]
	_close_peer()
	if start_host(port) != "":
		status_changed.emit()
	if auto_active:
		_auto_timer.start()
		contacts_changed.emit()
		return
	error_reported.emit("Could not connect to %s. The other app may be closed, or the port is blocked." % target)
	contacts_changed.emit()


## After a dropped link, try the last host every few seconds.
func start_auto_reconnect() -> void:
	if last_ip == "" or auto_active:
		return
	_auto_ip = last_ip
	_auto_left = AUTO_TRIES
	auto_active = true
	auto_status.emit("Trying to reach %s again ..." % _auto_ip)
	link_lost.emit("Connection lost. Trying to reach %s again ..." % _auto_ip)
	_auto_timer.start()


func cancel_auto_reconnect() -> void:
	if not auto_active:
		return
	auto_active = false
	if _auto_timer != null:
		_auto_timer.stop()
	auto_status.emit("")


func _on_auto_tick() -> void:
	if not auto_active:
		return
	if mode == Mode.CONNECTED:
		cancel_auto_reconnect()
		return
	if _auto_left <= 0:
		var target := _auto_ip
		cancel_auto_reconnect()
		link_lost.emit("Could not reach %s again." % target)
		error_reported.emit("Could not reach %s again. The app is listening on port %d." % [target, port])
		return
	_auto_left -= 1
	var err := join(_auto_ip, last_port, true)
	if err != "":
		start_host(port)
		_auto_timer.start()


func _on_server_disconnected() -> void:
	if contacts.has(HOST_ID):
		contacts[HOST_ID]["online"] = false
		_add_system(HOST_ID, "The host closed the connection.")
	_close_peer()
	if start_host(port) != "":
		status_changed.emit()
	contacts_changed.emit()
	start_auto_reconnect()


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
			"pub": "",
			"finger": "",
			"friend": false,
			"history_key": "",
			"request": false,
			"online": true,
			"unread": 0,
			"typing": false,
			"v2": false,
			"screen": false,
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
		for peer in multiplayer.get_peers():
			_rpc_avatar.rpc_id(int(peer), my_avatar_png)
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
	# Keep the picture on the disk, so the next start shows it before the
	# other person connects.
	_save_contact_avatar(_contact_key(c), data)


## The name a person's picture is saved under: the user id if known.
func _contact_key(c: Dictionary) -> String:
	var key := String(c.get("uid", ""))
	if key == "":
		key = String(c.get("ip", ""))
	if key == "":
		key = String(c.get("history_key", ""))
	return key


func _avatar_path(key: String) -> String:
	return AVATAR_DIR + "/" + key.md5_text() + ".png"


func _save_contact_avatar(key: String, data: PackedByteArray) -> void:
	if key == "" or data.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(AVATAR_DIR))
	var file := FileAccess.open(_avatar_path(key), FileAccess.WRITE)
	if file == null:
		return
	file.store_buffer(data)


## The last known picture of a person, or null. A restart uses this.
func _load_contact_avatar(key: String) -> Texture2D:
	if key == "":
		return null
	var path := _avatar_path(key)
	if not FileAccess.file_exists(path):
		return null
	var img := Image.new()
	if img.load(path) != OK:
		return null
	return ImageTexture.create_from_image(img)


func delete_conversation(id: int) -> void:
	if not contacts.has(id):
		return
	var c: Dictionary = contacts[id]
	history.remove_conversation(String(c.get("history_key", "")), String(c.get("ip", "")), String(c.get("uid", "")))
	# The saved picture of this chat is no longer needed.
	var pic_key := _contact_key(c)
	if pic_key != "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_avatar_path(pic_key)))
	# A deleted chat is new again, so the next message is a request.
	var gone_uid := String(c.get("uid", ""))
	if gone_uid != "" and accepted.has(gone_uid):
		accepted.erase(gone_uid)
		_save_accepted()
	# Pictures of this chat are no longer needed on this computer.
	for msg in c["messages"]:
		var media := String(msg.get("image_path", ""))
		if media != "":
			DirAccess.remove_absolute(ProjectSettings.globalize_path(media))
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


## A new person who came to this app is a message request until the user
## says yes. A person you joined yourself is never a request, and a chat with
## saved messages is not new.
func _is_request(c: Dictionary) -> bool:
	if bool(c.get("friend", false)):
		return false
	if mode != Mode.HOSTING:
		return false
	var uid := String(c.get("uid", ""))
	if uid == "" or accepted.has(uid):
		return false
	return (c.get("messages", []) as Array).is_empty()


## Check the friend list against the open chats again, for example after
## the user adds or removes a friend code.
func refresh_friends() -> void:
	var changed := false
	for id in contacts:
		var c: Dictionary = contacts[id]
		var finger := String(c.get("finger", ""))
		var was := bool(c.get("friend", false))
		var now := finger != "" and friends.has(finger)
		if now != was:
			c["friend"] = now
			changed = true
	if changed:
		contacts_changed.emit()


## Move a message request into Direct Messages, and remember the yes.
func accept_request(id: int) -> void:
	if not contacts.has(id):
		return
	var c: Dictionary = contacts[id]
	if not bool(c.get("request", false)):
		return
	c["request"] = false
	var uid := String(c.get("uid", ""))
	if uid != "":
		accepted[uid] = true
		_save_accepted()
	contacts_changed.emit()


func _load_accepted() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(ACCEPTED_PATH) != OK:
		return
	var list = cfg.get_value("requests", "accepted", [])
	if list is Array:
		for uid in list:
			accepted[String(uid)] = true


func _save_accepted() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("requests", "accepted", accepted.keys())
	cfg.save(ACCEPTED_PATH)


func _stored_messages(key: String, ip: String) -> Array:
	var messages := history.messages_for(key)
	if messages.is_empty() and ip != "" and ip != key:
		if not history.messages_for(ip).is_empty():
			history.move_conversation(ip, key)
			messages = history.messages_for(key)
	return messages


## Give a chat its own saved row, so a new peer can take the old number.
## The row has a negative number, as the rows from the disk have.
func _park_contact(id: int) -> void:
	var c: Dictionary = contacts[id]
	contacts.erase(id)
	if active_id == id:
		active_id = 0
	c["online"] = false
	c["typing"] = false
	var slot := -1
	while contacts.has(slot):
		slot -= 1
	contacts[slot] = c


func _reset_contacts() -> void:
	# Saved chats stay in the list. Only the contacts of the old link go away.
	for id in contacts.keys():
		if int(id) >= 0:
			contacts.erase(id)
	if not contacts.has(active_id):
		active_id = 0


## Show the chats from the disk in the list, also with no connection.
## They have no peer, so the app gives them a negative id.
func load_saved_conversations() -> void:
	var keys: Array = []
	for item in history.recent:
		var key := String(item.get("uid", ""))
		if key == "":
			key = String(item.get("ip", ""))
		if key != "" and not keys.has(key):
			keys.append(key)
	for key in history.conversations.keys():
		if not keys.has(String(key)):
			keys.append(String(key))
	var next_id := -1
	for key in keys:
		var k := String(key)
		var messages := history.messages_for(k)
		if k == "" or messages.is_empty():
			continue
		var person := history.name_for(k)
		if person == "":
			person = "Saved chat"
		var c := {
			"name": person,
			"color": Avatar.color_for(person),
			"ip": "",
			"uid": "",
			"pub": "",
			"finger": "",
			"friend": false,
			"history_key": k,
			"request": false,
			"online": false,
			"unread": 0,
			"typing": false,
			"v2": false,
			"screen": false,
			"greeted": false,
			"messages": messages,
			"avatar": PackedByteArray(),
			"avatar_tex": null,
		}
		# Show the last picture of the person, also before they connect.
		c["avatar_tex"] = _load_contact_avatar(k)
		for item in history.recent:
			var ikey := String(item.get("uid", ""))
			if ikey == "":
				ikey = String(item.get("ip", ""))
			if ikey != k:
				continue
			c["uid"] = String(item.get("uid", ""))
			c["ip"] = String(item.get("ip", ""))
		contacts[next_id] = c
		next_id -= 1


## A person who restarted the app has the same id but a new peer number.
## Remove the old row of that person, so the list shows one chat.
## True when the open chat moved to the new row, so the screen must draw again.
func _drop_stale_uid(keep_id: int, uid: String) -> bool:
	if uid == "":
		return false
	var moved := false
	for other in contacts.keys():
		if int(other) == keep_id:
			continue
		if String(contacts[other].get("uid", "")) != uid:
			continue
		if active_id == int(other):
			active_id = keep_id
			moved = true
		contacts.erase(other)
	return moved


## Drop the saved copy of a chat when the real person comes online.
## True when the open chat was that copy, so the screen must draw again.
func _drop_saved_for(key: String, uid: String, ip: String, keep_id: int) -> bool:
	var moved := false
	for id in contacts.keys():
		if int(id) >= 0 or int(id) == keep_id:
			continue
		var c: Dictionary = contacts[id]
		var same := key != "" and String(c.get("history_key", "")) == key
		if uid != "" and String(c.get("uid", "")) == uid:
			same = true
		if ip != "" and String(c.get("ip", "")) == ip:
			same = true
		if not same:
			continue
		if active_id == int(id):
			active_id = keep_id
			moved = true
		contacts.erase(id)
	return moved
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
		_send_hello()


func set_color(value: Color) -> void:
	if value == my_color:
		return
	my_color = value
	_save_settings()
	if mode != Mode.OFFLINE and multiplayer.multiplayer_peer != null:
		_send_hello()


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
	first_run = true
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	display_name = String(cfg.get_value("chat", "name", ""))
	first_run = display_name == ""
	last_ip = String(cfg.get_value("chat", "last_ip", ""))
	port = int(cfg.get_value("chat", "port", DEFAULT_PORT))
	last_port = int(cfg.get_value("chat", "last_port", DEFAULT_PORT))
	user_id = String(cfg.get_value("chat", "user_id", ""))
	var stored := String(cfg.get_value("chat", "color", ""))
	if stored != "":
		my_color = Color.from_string(stored, my_color)


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("chat", "name", display_name)
	cfg.set_value("chat", "last_ip", last_ip)
	cfg.set_value("chat", "port", port)
	cfg.set_value("chat", "last_port", last_port)
	cfg.set_value("chat", "user_id", user_id)
	cfg.set_value("chat", "color", "#" + my_color.to_html(false))
	cfg.save(SETTINGS_PATH)


func _os_name() -> String:
	var n := OS.get_environment("USER")
	if n == "":
		n = OS.get_environment("USERNAME")
	return "User" if n == "" else n
