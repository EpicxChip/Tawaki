class_name UpnpPort
extends RefCounted

## Asks the router to send UDP traffic for one port to this computer. A friend
## on the internet can then join without changing the router settings.
## The router must have UPnP turned on. A carrier NAT still blocks this.
## The work runs in a thread, because the router may answer slowly.

signal finished(result: Dictionary)

var _thread: Thread
var _port := 0
var _upnp: UPNP
var _busy := false
var _closed := false
var _mapped := false
var _external_ip := ""


## Ask the router to open the port. The answer arrives with `finished`.
func open(port: int) -> void:
	if _upnp != null or _busy:
		if _port == port:
			return
		close()
	_closed = false
	_busy = true
	_port = port
	_thread = Thread.new()
	_thread.start(_work)


## True while the router is asked.
func is_busy() -> bool:
	return _busy


## The public address of this app, such as "81.2.3.4:7777", or "".
func address() -> String:
	if _external_ip == "":
		return ""
	return "%s:%d" % [_external_ip, _port]


## Remove the mapping. Call this when the app stops hosting or quits.
func close() -> void:
	_closed = true
	_stop_thread()
	if _upnp != null and _mapped:
		_upnp.delete_port_mapping(_port, "UDP")
	_upnp = null
	_mapped = false
	_external_ip = ""
	_busy = false


func _stop_thread() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null


func _work() -> void:
	var upnp := UPNP.new()
	var result := {"ok": false, "text": "", "address": ""}
	# The router answers in a moment on a local network. The wait is per
	# network interface, so a short one keeps the connect window quick.
	if upnp.discover(1000) != UPNP.UPNP_RESULT_SUCCESS:
		result["text"] = "The router did not answer the UPnP request."
	elif upnp.get_gateway() == null or not upnp.get_gateway().is_valid_gateway():
		result["text"] = "The router has UPnP turned off."
	else:
		var err: int = upnp.add_port_mapping(_port, _port, AppInfo.NAME, "UDP", 0)
		if err != UPNP.UPNP_RESULT_SUCCESS:
			result["text"] = "The router did not open UDP port %d." % _port
		else:
			var ip := upnp.query_external_address()
			if ip == "":
				result["text"] = "The router did not say your public address."
			else:
				result["ok"] = true
				result["address"] = "%s:%d" % [ip, _port]
	call_deferred("_done", upnp, result)


func _done(upnp: UPNP, result: Dictionary) -> void:
	_busy = false
	_stop_thread()
	if _closed:
		# The app stopped hosting while the router worked.
		if bool(result.get("ok", false)):
			upnp.delete_port_mapping(_port, "UDP")
		return
	_upnp = null
	_mapped = false
	_external_ip = ""
	if bool(result.get("ok", false)):
		_upnp = upnp
		_mapped = true
		_external_ip = String(result.get("address", "")).get_slice(":", 0)
	finished.emit(result)
