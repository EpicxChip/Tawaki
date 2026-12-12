class_name Identity
extends RefCounted

## The app's own key pair. A friend code is a short fingerprint of the public
## key. The private key signs the hello, so nobody can copy a code and pretend
## to be that person.

const KEY_PATH := "user://identity.key"
const CODE_PREFIX := "TAWAKI-"

var key: CryptoKey
var public_pem := ""
## The short code the user shares, such as TAWAKI-1A2B3C4D-...
var code := ""

var _crypto := Crypto.new()


## Load the saved key, or make one on the first run.
func load_or_make() -> void:
	if FileAccess.file_exists(KEY_PATH):
		var saved := CryptoKey.new()
		if saved.load(KEY_PATH) == OK:
			key = saved
			public_pem = key.save_to_string(true)
			code = fingerprint(public_pem)
			return
	key = _crypto.generate_rsa(2048)
	key.save(KEY_PATH)
	public_pem = key.save_to_string(true)
	code = fingerprint(public_pem)


## The text that the hello signs.
static func payload(uid: String, person: String) -> String:
	return "%s|%s" % [uid, person]


func sign_text(text: String) -> PackedByteArray:
	if key == null:
		return PackedByteArray()
	return _crypto.sign(HashingContext.HASH_SHA256, text.sha256_buffer(), key)


## True when `signature` is really from the owner of `public_pem`.
static func check(public_pem: String, text: String, signature: PackedByteArray) -> bool:
	if public_pem == "" or signature.is_empty():
		return false
	# A short check first, so junk from a peer is not fed to the key parser.
	if not public_pem.begins_with("-----BEGIN PUBLIC KEY-----") or public_pem.length() > 2048:
		return false
	var pub := CryptoKey.new()
	if pub.load_from_string(public_pem, true) != OK:
		return false
	return Crypto.new().verify(HashingContext.HASH_SHA256, text.sha256_buffer(), signature, pub)


## A short, easy to read code: TAWAKI-XXXXXXXX-XXXXXXXX-XXXXXXXX-XXXXXXXX.
static func fingerprint(public_pem: String) -> String:
	if public_pem == "":
		return ""
	var hex := public_pem.sha256_text().substr(0, 32).to_upper()
	var parts := PackedStringArray()
	for i in 4:
		parts.append(hex.substr(i * 8, 8))
	return CODE_PREFIX + "-".join(parts)
