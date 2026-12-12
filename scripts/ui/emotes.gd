class_name Emotes
extends RefCounted

## Chat emotes. A message may hold :name: tokens; they draw as small pictures.

const LIST := [
	{"name": "tawaki", "path": "res://assets/emotes/tawaki.svg"},
	{"name": "happy", "path": "res://assets/emotes/happy.svg"},
	{"name": "lol", "path": "res://assets/emotes/lol.svg"},
	{"name": "love", "path": "res://assets/emotes/love.svg"},
	{"name": "sad", "path": "res://assets/emotes/sad.svg"},
	{"name": "angry", "path": "res://assets/emotes/angry.svg"},
	{"name": "scared", "path": "res://assets/emotes/scared.svg"},
	{"name": "cool", "path": "res://assets/emotes/cool.svg"},
	{"name": "sleep", "path": "res://assets/emotes/sleep.svg"},
	{"name": "pog", "path": "res://assets/emotes/pog.svg"},
]

const SIZE := 22

static var _cache := {}


static func names() -> Array:
	var out := []
	for e in LIST:
		out.append(String(e["name"]))
	return out


static func has(emote_name: String) -> bool:
	return path_of(emote_name) != ""


static func path_of(emote_name: String) -> String:
	for e in LIST:
		if String(e["name"]) == emote_name:
			return String(e["path"])
	return ""


static func texture(emote_name: String) -> Texture2D:
	if _cache.has(emote_name):
		return _cache[emote_name]
	var p := path_of(emote_name)
	if p == "":
		return null
	var t: Texture2D = load(p)
	_cache[emote_name] = t
	return t


## Names of the emotes that the text holds, in order, without repeats.
static func found(text: String) -> Array:
	var out := []
	var i := 0
	while i < text.length():
		var hit := _token_at(text, i)
		if hit.is_empty():
			i += 1
			continue
		if not out.has(hit["name"]):
			out.append(hit["name"])
		i = int(hit["end"])
	return out


## Text with :name: tokens turned into pictures, for a RichTextLabel.
static func to_bbcode(text: String) -> String:
	var out := ""
	var i := 0
	while i < text.length():
		var ch := text[i]
		if ch == "[":
			out += "[lb]"
			i += 1
			continue
		if ch == ":":
			var hit := _token_at(text, i)
			if not hit.is_empty():
				out += "[img=%dx%d]%s[/img]" % [SIZE, SIZE, path_of(String(hit["name"]))]
				i = int(hit["end"])
				continue
		out += ch
		i += 1
	return out


## Text with :name: tokens turned into plain names, for the chat list.
static func to_plain(text: String) -> String:
	var out := ""
	var i := 0
	while i < text.length():
		if text[i] == ":":
			var hit := _token_at(text, i)
			if not hit.is_empty():
				out += "%s " % String(hit["name"])
				i = int(hit["end"])
				continue
		out += text[i]
		i += 1
	return out


static func _token_at(text: String, from: int) -> Dictionary:
	if text[from] != ":":
		return {}
	var close := text.find(":", from + 1)
	if close <= from + 1:
		return {}
	var word := text.substr(from + 1, close - from - 1).to_lower()
	if not has(word):
		return {}
	return {"name": word, "end": close + 1}
