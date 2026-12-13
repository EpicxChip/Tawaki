class_name ScreenShare
extends Node

## Shares the desktop during a call. The picture is a JPEG frame, cut into
## small pieces. The pieces travel without a guarantee, so a lost piece means
## one lost frame, never a growing delay.
##
## The capture gives up to thirty pictures a second (Windows) or as fast as
## the desktop allows (Linux), and the app sends a picture only when a new
## one came. A screen that does not change costs nothing.

signal share_changed
## The other person's picture changed, or the share started or stopped.
signal view_changed
## The small preview of what this app sends changed.
signal preview_changed
signal error_reported(text: String)

## One piece fits one network packet.
const PIECE := 1000
const MAX_FRAME := 200 * 1024
const MAX_PARTS := 260
## How often the app looks for a new picture. The capture makes thirty a second.
const INTERVAL := 1.0 / 30.0
## The user needs time to pick a screen in the dialog of the desktop.
const PICK_TIMEOUT := 60.0
## Give up when the system shows no picture for this long.
const START_TIMEOUT := 12.0
## The Windows helper needs a few seconds to start. When it gives nothing in
## this time, Godot takes the picture itself.
const FALLBACK_TIME := 10.0
## The preview in the window changes slowly, and only while the window is in
## front. It costs no network.
const PREVIEW_EVERY := 0.5
const PREVIEW_WIDTH := 320

## The person in the call. Frames from anybody else are ignored.
var peer_id := 0
## True while the user shares, also while the desktop still waits for a pick.
var sharing := false
## True until the first picture: the picker of the desktop is open.
var starting := false
var watching := false
var view_texture: Texture2D = null
## A small picture of what this app sends, for the window.
var preview_texture: Texture2D = null

var _source: ScreenSource
var _clock := 0.0
var _wait := 0.0
## The number of the newest picture this app sent. It is separate from the
## incoming pictures, so a long share never blocks what the other app sends.
var _send_frame := 0
## The number of the newest picture from the other app.
var _frame := 0
## True after the other app got the share start and shows the panel.
var _announced := false
## The pieces of the newest frame. Empty slots are pieces still on the way.
var _parts: Array = []
var _got := 0
## The newest picture this app sent, for the preview.
var _preview_data := PackedByteArray()
var _preview_clock := 0.0


## True when this computer can share a screen.
static func supported() -> bool:
	return ScreenSource.supported()


func _ready() -> void:
	set_process(true)


func _process(delta: float) -> void:
	if not sharing or _source == null:
		return
	_clock += delta
	if _clock < INTERVAL:
		return
	_clock = 0.0
	var data := _source.grab()
	if data.is_empty():
		_wait += INTERVAL
		if not _source.alive():
			# A helper that fails while it starts is no reason to stop the
			# share: Godot can take the picture on Windows.
			if starting and _source.can_fallback() and _source.fallback():
				# Say why in the console. The share itself keeps going.
				if _source.error_text() != "":
					print("Screen helper: ", _source.error_text())
				_wait = 0.0
				return
			# The helper stopped. It knows why, or it gave no reason.
			var why := _source.error_text()
			_fail(why if why != "" else "The screen sharing stopped.")
			return
		if starting and _wait >= FALLBACK_TIME and _source.can_fallback() and _source.fallback():
			_wait = 0.0
			return
		if _wait >= (PICK_TIMEOUT if starting else START_TIMEOUT):
			_fail("No picture came from the screen. Screen sharing stopped.")
		return
	_wait = 0.0
	if not _announced:
		_announced = true
		starting = false
		if peer_id != 0 and multiplayer.multiplayer_peer != null:
			_rpc_share_start.rpc_id(peer_id, ScreenSource.MAX_WIDTH, 0)
		share_changed.emit()
	_send(data)
	_preview_data = data
	_tick_preview(delta)


## Start sharing to the person in the call. The target says what to share on
## Windows; Linux shows its own picker and ignores it.
func start(peer: int, target := "") -> void:
	if sharing or peer == 0:
		return
	if not supported():
		error_reported.emit("This app cannot share a screen on this system.")
		return
	peer_id = peer
	_source = ScreenSource.new()
	var err := _source.start(target)
	if err != "":
		_source = null
		error_reported.emit(err)
		return
	_send_frame = 0
	_parts.clear()
	_got = 0
	_preview_data = PackedByteArray()
	_preview_clock = 0.0
	preview_texture = null
	sharing = true
	starting = true
	_announced = false
	watching = false
	_clock = INTERVAL
	_wait = 0.0
	share_changed.emit()


func stop_sharing(tell_peer := true) -> void:
	if not sharing:
		return
	sharing = false
	starting = false
	if tell_peer and _announced and peer_id != 0 and multiplayer.multiplayer_peer != null:
		_rpc_share_stop.rpc_id(peer_id)
	_announced = false
	if _source != null:
		_source.stop()
		_source = null
	_preview_data = PackedByteArray()
	_preview_clock = 0.0
	preview_texture = null
	share_changed.emit()


## End of the call: stop sending, stop watching, and forget the person.
func stop_all() -> void:
	stop_sharing()
	clear_view()
	peer_id = 0


func clear_view() -> void:
	var had := watching or view_texture != null
	watching = false
	view_texture = null
	_parts.clear()
	_got = 0
	_frame = 0
	if had:
		view_changed.emit()


func _fail(text: String) -> void:
	stop_sharing(_announced)
	error_reported.emit(text)


# --- Sending ---------------------------------------------------------------


## Make the small picture of what this app sends, now and then, and only
## while the window is in front.
func _tick_preview(delta: float) -> void:
	if _preview_data.is_empty():
		return
	_preview_clock -= delta
	if _preview_clock > 0.0:
		return
	_preview_clock = PREVIEW_EVERY
	var window := get_window()
	if window != null and not window.has_focus():
		return
	_make_preview()


## Decode the newest picture into a small texture for the window.
func _make_preview() -> void:
	var img := Image.new()
	if img.load_jpg_from_buffer(_preview_data) != OK:
		return
	var w := img.get_width()
	if w > PREVIEW_WIDTH:
		var h := int(round(float(img.get_height()) * float(PREVIEW_WIDTH) / float(w)))
		img.resize(PREVIEW_WIDTH, maxi(1, h), Image.INTERPOLATE_BILINEAR)
	preview_texture = ImageTexture.create_from_image(img)
	preview_changed.emit()


func _send(data: PackedByteArray) -> void:
	if peer_id == 0 or multiplayer.multiplayer_peer == null:
		return
	if not multiplayer.get_peers().has(peer_id):
		return
	if data.is_empty() or data.size() > MAX_FRAME:
		return
	_send_frame += 1
	var count := maxi(1, ceili(float(data.size()) / PIECE))
	if count > MAX_PARTS:
		return
	for i in count:
		var piece := data.slice(i * PIECE, mini((i + 1) * PIECE, data.size()))
		_rpc_share_frame.rpc_id(peer_id, _send_frame, i, count, piece)


# --- Calls from the other app ---------------------------------------------


@rpc("any_peer", "call_remote", "reliable")
func _rpc_share_start(_width: int, _height: int) -> void:
	if peer_id == 0 or multiplayer.get_remote_sender_id() != peer_id:
		return
	_begin_view()


## The other app began to share. Take its pictures from the first one, also
## when an older share left its numbers behind.
func _begin_view() -> void:
	_frame = 0
	_parts.clear()
	_got = 0
	watching = true
	view_changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_share_stop() -> void:
	if peer_id == 0 or multiplayer.get_remote_sender_id() != peer_id:
		return
	clear_view()
	share_changed.emit()


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_share_frame(frame: int, index: int, count: int, data: PackedByteArray) -> void:
	_take_frame(frame, index, count, data, multiplayer.get_remote_sender_id())


## Add one piece of one frame. A frame is shown only when every piece is here,
## and an older frame never replaces a newer one.
func _take_frame(frame: int, index: int, count: int, data: PackedByteArray, from: int) -> void:
	if peer_id == 0 or from != peer_id:
		return
	if count <= 0 or count > MAX_PARTS or index < 0 or index >= count:
		return
	if data.is_empty() or data.size() > PIECE * 2:
		return
	if frame <= 0 or frame < _frame:
		return
	if frame > _frame:
		_frame = frame
		_parts.clear()
		_parts.resize(count)
		_got = 0
	if _parts.size() != count or _parts[index] != null:
		return
	_parts[index] = data
	_got += 1
	if _got < count:
		return
	var all := PackedByteArray()
	for p in _parts:
		if p == null:
			return
		all.append_array(p)
	_parts.clear()
	_got = 0
	if all.size() > MAX_FRAME:
		return
	var img := Image.new()
	if img.load_jpg_from_buffer(all) != OK:
		return
	view_texture = ImageTexture.create_from_image(img)
	watching = true
	view_changed.emit()
