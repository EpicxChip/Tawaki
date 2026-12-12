class_name ChatHistory
extends RefCounted

## Stores conversations by IP address in user://history.json.

const PATH := "user://history.json"
const MAX_MESSAGES := 500
const MAX_RECENTS := 8

var conversations: Dictionary = {}
var recent: Array = []


func _init() -> void:
	load_from_disk()


func load_from_disk() -> void:
	var file := FileAccess.open(PATH, FileAccess.READ)
	if file == null:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	if not (parsed is Dictionary):
		return
	var convs = parsed.get("conversations", {})
	if convs is Dictionary:
		for key in convs:
			var entry = convs[key]
			if entry is Dictionary and entry.get("messages", []) is Array:
				conversations[String(key)] = {
					"name": String(entry.get("name", "")),
					"messages": entry["messages"],
				}
	var list = parsed.get("recent", [])
	if list is Array:
		for item in list:
			if item is Dictionary and String(item.get("ip", "")) != "":
								recent.append({
					"ip": String(item.get("ip", "")),
					"name": String(item.get("name", "")),
					"port": int(item.get("port", 0)),
					"uid": String(item.get("uid", "")),
				})


func save_to_disk() -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({"conversations": conversations, "recent": recent}, "\t"))


func messages_for(ip: String) -> Array:
	if ip == "" or not conversations.has(ip):
		return []
	var messages: Array = conversations[ip].get("messages", [])
	return messages.duplicate(true)


func name_for(ip: String) -> String:
	if ip == "" or not conversations.has(ip):
		return ""
	return String(conversations[ip].get("name", ""))


func set_name(key: String, person: String) -> void:
	if key == "" or person == "":
		return
	if not conversations.has(key):
		conversations[key] = {"name": person, "messages": []}
	conversations[key]["name"] = person
	for item in recent:
		var item_uid := String(item.get("uid", ""))
		var item_ip := String(item.get("ip", ""))
		if item_uid == key or (item_uid == "" and item_ip == key):
			item["name"] = person
	save_to_disk()


func record(ip: String, msg: Dictionary) -> void:
	if ip == "":
		return
	if not conversations.has(ip):
		conversations[ip] = {"name": "", "messages": []}
	var messages: Array = conversations[ip]["messages"]
	messages.append(_storable(msg))
	if messages.size() > MAX_MESSAGES:
		messages = messages.slice(messages.size() - MAX_MESSAGES)
		conversations[ip]["messages"] = messages
	save_to_disk()


## Replace a whole conversation, for example after sending queued messages.
func set_messages(key: String, messages: Array) -> void:
	if key == "":
		return
	if not conversations.has(key):
		conversations[key] = {"name": "", "messages": []}
	var kept: Array = []
	for msg in messages:
		kept.append(_storable(msg))
	if kept.size() > MAX_MESSAGES:
		kept = kept.slice(kept.size() - MAX_MESSAGES)
	conversations[key]["messages"] = kept
	save_to_disk()


## Copy a message for the disk, without the bytes of a file.
func _storable(msg: Dictionary) -> Dictionary:
	var copy: Dictionary = msg.duplicate(true)
	copy.erase("file_data")
	return copy


func touch_recent(ip: String, person: String, p_port: int, uid: String = "") -> void:
	if ip == "":
		return
	var kept: Array = []
	for item in recent:
		if String(item.get("ip", "")) != ip:
			kept.append(item)
	kept.insert(0, {"ip": ip, "name": person, "port": p_port, "uid": uid})
	recent = kept.slice(0, MAX_RECENTS)
	save_to_disk()


func move_conversation(from_key: String, to_key: String) -> void:
	if from_key == "" or to_key == "" or from_key == to_key:
		return
	if not conversations.has(from_key) or conversations.has(to_key):
		return
	conversations[to_key] = conversations[from_key]
	conversations.erase(from_key)
	for item in recent:
		if String(item.get("ip", "")) == from_key:
			item["uid"] = to_key
	save_to_disk()


func remove_conversation(key: String, ip: String = "", uid: String = "") -> void:
	if key != "":
		conversations.erase(key)
	if ip != "" and ip != key:
		conversations.erase(ip)
	if uid != "" and uid != key:
		conversations.erase(uid)
	var kept: Array = []
	for item in recent:
		var item_ip := String(item.get("ip", ""))
		var item_uid := String(item.get("uid", ""))
		if ip != "" and item_ip == ip:
			continue
		if uid != "" and item_uid == uid:
			continue
		kept.append(item)
	recent = kept
	save_to_disk()
