class_name Friends
extends RefCounted

## The people the user trusts, by the fingerprint of their public key.
## The name is filled in the first time the friend connects.

const PATH := "user://friends.cfg"

## Code (TAWAKI-...) -> the name of that person, or "" before they connect.
var codes: Dictionary = {}


func load_from_disk() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	var list = cfg.get_value("friends", "codes", {})
	if list is Dictionary:
		for code in list:
			codes[String(code)] = String(list[code])


func save_to_disk() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("friends", "codes", codes)
	cfg.save(PATH)


func has(code: String) -> bool:
	return codes.has(normalize(code))


func name_for(code: String) -> String:
	return String(codes.get(normalize(code), ""))


func all() -> Array:
	var out := []
	for code in codes:
		out.append({"code": code, "name": String(codes[code])})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a["name"]).to_lower() < String(b["name"]).to_lower()
	)
	return out


## Add a code. Returns an error text, or "" when it worked.
func add(text: String, person: String = "") -> String:
	var code := normalize(text)
	if code == "":
		return "Paste a friend code. It starts with %s." % Identity.CODE_PREFIX
	if codes.has(code):
		return "That friend is already in your list."
	codes[code] = person
	save_to_disk()
	return ""


func remove(code: String) -> void:
	codes.erase(normalize(code))
	save_to_disk()


## Keep the name that a verified friend sent, for the list.
func remember(code: String, person: String) -> void:
	var key := normalize(code)
	if key == "" or person == "":
		return
	if String(codes.get(key, "")) == person:
		return
	codes[key] = person
	save_to_disk()


## Make a code easy to compare: upper case, no spaces, one dash set.
static func normalize(text: String) -> String:
	var clean := text.strip_edges().to_upper().replace(" ", "").replace("—", "-")
	if not clean.begins_with(Identity.CODE_PREFIX):
		return ""
	var body := clean.substr(Identity.CODE_PREFIX.length()).replace("-", "")
	if body.length() != 32 or not body.is_valid_hex_number():
		return ""
	var parts := PackedStringArray()
	for i in 4:
		parts.append(body.substr(i * 8, 8))
	return Identity.CODE_PREFIX + "-".join(parts)
