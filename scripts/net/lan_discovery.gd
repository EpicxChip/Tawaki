class_name LanDiscovery
extends Node

## Finds other copies of the app on the same local network.
## A hosting app sends a small "I am here" packet with UDP broadcast, and the
## other apps list it. No server and no internet are needed.

signal host_found(entry: Dictionary)
signal host_lost(key: String)

const PORT := 47777
const MAGIC := "tawaki-lan-1"
const INTERVAL := 2.0
const TTL := 7.0

var _socket: PacketPeerUDP
var _sid := ""
var _name := ""
var _port := 7777
var _hosting := false
var _timer := 0.0
var _seen := {}
var _listening := false


func _ready() -> void:
	_sid = "%d-%d" % [Time.get_ticks_usec(), randi()]
	_socket = PacketPeerUDP.new()
	_socket.set_broadcast_enabled(true)
	var err := _socket.bind(PORT)
	_listening = err == OK
	if not _listening:
		print("LAN discovery: cannot listen on UDP %d. Another app may hold it." % PORT)
		var send_err := _socket.bind(0)
		if send_err != OK:
			print("LAN discovery: cannot open a send socket.")
	set_process(true)


## The name other apps see next to your address.
func set_identity(person: String) -> void:
	_name = person.strip_edges()


func start_hosting(port: int) -> void:
	_port = port
	_hosting = true
	_timer = INTERVAL
	_beacon()


func stop_hosting() -> void:
	_hosting = false


func is_hosting() -> bool:
	return _hosting


## The hosts seen right now, sorted by name.
func hosts() -> Array:
	var out := []
	for key in _seen:
		out.append(_seen[key]["entry"])
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a["name"]).to_lower() < String(b["name"]).to_lower()
	)
	return out


func _process(delta: float) -> void:
	if _hosting:
		_timer += delta
		if _timer >= INTERVAL:
			_timer = 0.0
			_beacon()
	if _listening:
		while _socket.get_available_packet_count() > 0:
			_read()
	_expire()


func _beacon() -> void:
	if _socket == null:
		return
	var data := {"m": MAGIC, "sid": _sid, "name": _name, "port": _port}
	var packet := JSON.stringify(data).to_utf8_buffer()
	# The broadcast reaches the other devices. The loopback copy lets two
	# copies of the app on one computer find each other too.
	for dest in ["255.255.255.255", "127.0.0.1"]:
		_socket.set_dest_address(String(dest), PORT)
		_socket.put_packet(packet)


func _read() -> void:
	var packet := _socket.get_packet()
	if packet.size() == 0 or packet.size() > 512:
		return
	var parsed = JSON.parse_string(packet.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed
	if String(data.get("m", "")) != MAGIC:
		return
	if String(data.get("sid", "")) == _sid:
		return
	var port := int(data.get("port", 0))
	if port < 1 or port > 65535:
		return
	var ip := _socket.get_packet_ip()
	if ip == "":
		return
	var person := String(data.get("name", "")).strip_edges()
	if person == "":
		person = "Tawaki"
	var entry := {"key": ip, "name": person, "ip": ip, "port": port}
	var changed := true
	if _seen.has(ip):
		var old: Dictionary = _seen[ip]["entry"]
		changed = String(old["name"]) != person or int(old["port"]) != port
	_seen[ip] = {"entry": entry, "time": Time.get_ticks_msec()}
	if changed:
		host_found.emit(entry)


func _expire() -> void:
	var now := Time.get_ticks_msec()
	var gone := []
	for key in _seen:
		if now - int(_seen[key]["time"]) > int(TTL * 1000.0):
			gone.append(key)
	for key in gone:
		_seen.erase(key)
		host_lost.emit(String(key))
