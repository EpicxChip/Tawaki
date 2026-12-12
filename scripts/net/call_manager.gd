class_name CallManager
extends Node

## One voice call between two people. It rings, opens the microphone after
## both agree, and sends the voice in small pieces over the same link as chat.

signal state_changed
signal incoming_changed
signal talking_changed(peer_talking: bool, self_talking: bool)
signal ended(reason: String)
signal error_reported(text: String)
signal mic_level(level: float)
signal flags_changed

enum State { IDLE, CALLING, RINGING, ACTIVE }

## Voice is sent as 16-bit mono at this rate.
const RATE := 16000
const FRAME_MS := 20
const SAMPLES := RATE * FRAME_MS / 1000
const RING_TIMEOUT := 45.0
const CAPTURE_BUS := "Tawaki Voice"
## Android gives the microphone only after the user allows this permission.
const MIC_PERMISSION := "android.permission.RECORD_AUDIO"
## A voice this loud counts as speaking. Quiet words still show the ring.
const TALK_LEVEL := 0.006
## Keep the talking border this long after the last loud piece.
const TALK_HOLD := 0.35
## A piece quieter than this counts as room noise when the gate is on.
const GATE_LEVEL := 0.008
## Keep the gate open this long after the last loud piece, so words stay whole.
const GATE_HOLD := 0.25

var state := State.IDLE
var peer_id := 0
var peer_name := ""
var peer_color := Color.WHITE
var peer_avatar: Texture2D = null
var muted := false
var deafened := false
var peer_talking := false
var self_talking := false
var call_id := ""
## 1.0 is the normal volume. 0.0 is silent.
var input_volume := 1.0
var output_volume := 1.2
var mic_testing := false
## Play your own microphone back through the speakers.
var monitoring := false
## The microphone opens only while the talk button or the talk key is held.
var push_to_talk := false
## Do not send quiet pieces, so room noise stays out of the call.
var noise_gate := true
## True while the user holds the talk button or the talk key.
var ptt_held := false

var _ring: Ringtone
var _mic: AudioStreamPlayer
var _capture: AudioEffectCapture
var _spk: AudioStreamPlayer
var _play: AudioStreamGeneratorPlayback
var _mon_player: AudioStreamPlayer
var _mon: AudioStreamGeneratorPlayback
var _deafened_by_monitor := false
var _carry := PackedFloat32Array()
var _out := PackedFloat32Array()
var _incoming := PackedFloat32Array()
var _pos := 0.0
var _seq := 0
var _seconds := 0.0
var _self_hold := 0.0
var _peer_hold := 0.0
## Seconds the noise gate stays open after a loud piece.
var _gate_hold := 0.0


func _ready() -> void:
	_ring = Ringtone.new()
	add_child(_ring)
	var voice := VoiceSettings.load_from_disk()
	input_volume = voice.input_volume
	output_volume = voice.output_volume
	push_to_talk = voice.push_to_talk
	noise_gate = voice.noise_gate
	apply_devices()
	# Android asks the user before an app may hear the microphone.
	if OS.has_feature("android"):
		get_tree().on_request_permissions_result.connect(_on_permissions_result)


## The phone shows its question about the microphone. The call goes on, and
## the microphone opens again when the user says yes.
func _on_permissions_result(permission: String, granted: bool) -> void:
	if permission != MIC_PERMISSION:
		return
	if not granted:
		error_reported.emit("The phone blocks the microphone. Allow it for %s in the phone settings, then call again." % AppInfo.NAME)
		return
	if _mic != null and (state == State.ACTIVE or mic_testing):
		_mic.stop()
		_mic.play()


## Ask for the microphone permission on Android, if the user has not said yes.
func _ask_mic_permission() -> void:
	if not OS.has_feature("android"):
		return
	if OS.get_granted_permissions().has(MIC_PERMISSION):
		return
	OS.request_permission(MIC_PERMISSION)


## Start a call to the open chat. Returns an error text, or "" on success.
func start_call(id: int, person: String, color: Color, tex: Texture2D, my_name: String, my_color: Color, my_png: PackedByteArray) -> String:
	if state != State.IDLE:
		return "A call is already open."
	if id == 0:
		return "Open a chat first."
	if not multiplayer.get_peers().has(id):
		return "The other person is not online."
	peer_id = id
	peer_name = person
	peer_color = color
	peer_avatar = tex
	call_id = "%d-%d" % [Time.get_ticks_usec(), randi() % 1000]
	state = State.CALLING
	_seconds = 0.0
	_ring.start()
	_rpc_call_invite.rpc_id(id, call_id, my_name, my_color, my_png)
	state_changed.emit()
	return ""


## Answer the ringing call.
func accept() -> void:
	if state != State.RINGING:
		return
	_rpc_call_accept.rpc_id(peer_id, call_id)
	_begin()


func decline() -> void:
	if state != State.RINGING:
		return
	_rpc_call_decline.rpc_id(peer_id, call_id, "declined")
	_finish("Call declined.")


func end_call(reason := "Call ended.") -> void:
	if state == State.IDLE:
		return
	if multiplayer.multiplayer_peer != null and multiplayer.get_peers().has(peer_id):
		_rpc_call_end.rpc_id(peer_id, call_id)
	_finish(reason)


func set_muted(value: bool) -> void:
	muted = value
	if muted:
		_self_hold = 0.0
	_update_talking()
	flags_changed.emit()


## Called by the call bar. A change from here is the user's own, so the
## microphone test must not undo it later.
func set_deafened(value: bool) -> void:
	_deafened_by_monitor = false
	_apply_deafen(value)


func _apply_deafen(value: bool) -> void:
	deafened = value
	if deafened:
		_incoming = PackedFloat32Array()
		_peer_hold = 0.0
	_update_talking()
	flags_changed.emit()


## Hold to talk: the microphone is closed until the user holds the button.
func set_push_to_talk(value: bool) -> void:
	if push_to_talk == value:
		return
	push_to_talk = value
	if not value:
		ptt_held = false
	_save_talk_flags()
	_update_talking()
	flags_changed.emit()


func set_noise_gate(value: bool) -> void:
	if noise_gate == value:
		return
	noise_gate = value
	_save_talk_flags()


## The talk button or the talk key went down or up.
func set_talking_now(value: bool) -> void:
	if ptt_held == value:
		return
	ptt_held = value
	if not value:
		_self_hold = 0.0
	_update_talking()
	flags_changed.emit()


func _save_talk_flags() -> void:
	var voice := VoiceSettings.load_from_disk()
	voice.push_to_talk = push_to_talk
	voice.noise_gate = noise_gate
	voice.save()


func set_volumes(new_input: float, new_output: float) -> void:
	input_volume = clampf(new_input, 0.0, 1.5)
	output_volume = clampf(new_output, 0.0, 1.5)
	_apply_output_volume()


## Play your own microphone through the speakers.
func set_monitoring(value: bool) -> void:
	if value == monitoring:
		return
	monitoring = value
	if monitoring:
		_start_monitor()
		# In a call, stop the other voice first, so the two voices do not mix.
		if state == State.ACTIVE and not deafened:
			_apply_deafen(true)
			_deafened_by_monitor = true
	else:
		_stop_monitor()
		# Undo only the deafen this test turned on. A deafen from the user stays.
		if _deafened_by_monitor:
			_deafened_by_monitor = false
			if state == State.ACTIVE:
				_apply_deafen(false)


func _start_monitor() -> void:
	if _mon_player == null:
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = AudioServer.get_mix_rate()
		gen.buffer_length = 0.12
		_mon_player = AudioStreamPlayer.new()
		_mon_player.stream = gen
		add_child(_mon_player)
	_mon_player.play()
	_mon = _mon_player.get_stream_playback() as AudioStreamGeneratorPlayback
	_apply_output_volume()


func _stop_monitor() -> void:
	_mon = null
	if _mon_player != null:
		_mon_player.stop()


func _feed_monitor(buf: PackedVector2Array) -> void:
	if _mon == null or buf.is_empty():
		return
	# Keep the delay small: skip a piece instead of letting it grow.
	if _mon.get_frames_available() < buf.size():
		return
	_mon.push_buffer(buf)


func _apply_output_volume() -> void:
	var db := linear_to_db(maxf(output_volume, 0.001))
	if _spk != null:
		_spk.volume_db = db
	if _mon_player != null:
		_mon_player.volume_db = db


## Use the saved devices, if the system has them.
func apply_devices() -> void:
	var voice := VoiceSettings.load_from_disk()
	if voice.input_device != AudioServer.input_device:
		if voice.input_device == "" or AudioServer.get_input_device_list().has(voice.input_device):
			AudioServer.input_device = voice.input_device
	if voice.output_device != AudioServer.output_device:
		if voice.output_device == "" or AudioServer.get_output_device_list().has(voice.output_device):
			AudioServer.output_device = voice.output_device
	# The microphone player must start again on the new device.
	if mic_testing and _mic != null:
		_mic.stop()
		_mic.play()


## Open the microphone while the settings window shows the level.
func start_mic_test() -> void:
	_ask_mic_permission()
	_ensure_bus()
	# In a call the microphone already runs. The call reads it and shows the level.
	if state != State.ACTIVE:
		if _mic == null:
			_mic = AudioStreamPlayer.new()
			_mic.stream = AudioStreamMicrophone.new()
			_mic.bus = CAPTURE_BUS
			add_child(_mic)
		if not _mic.playing:
			_mic.play()
	mic_testing = true


func stop_mic_test() -> void:
	mic_testing = false
	mic_level.emit(0.0)
	if state != State.ACTIVE and _mic != null:
		_mic.stop()


func _begin() -> void:
	state = State.ACTIVE
	_seconds = 0.0
	_ring.stop()
	_ask_mic_permission()
	_start_audio()
	_ring.connected_sound()
	state_changed.emit()


func _finish(reason: String) -> void:
	var was_active := state == State.ACTIVE
	state = State.IDLE
	call_id = ""
	peer_id = 0
	peer_name = ""
	peer_avatar = null
	muted = false
	deafened = false
	peer_talking = false
	self_talking = false
	_self_hold = 0.0
	_peer_hold = 0.0
	_deafened_by_monitor = false
	ptt_held = false
	_gate_hold = 0.0
	_ring.stop()
	_stop_audio()
	if was_active:
		_ring.ended_sound()
	state_changed.emit()
	ended.emit(reason)


# --- Calls from the other app ---------------------------------------------


@rpc("any_peer", "call_remote", "reliable")
func _rpc_call_invite(id: String, person: String, color: Color, avatar: PackedByteArray) -> void:
	var from := multiplayer.get_remote_sender_id()
	if state != State.IDLE:
		_rpc_call_decline.rpc_id(from, id, "busy")
		return
	call_id = id
	peer_id = from
	peer_name = person
	peer_color = color
	peer_avatar = _texture(avatar)
	state = State.RINGING
	_seconds = 0.0
	_ring.start()
	incoming_changed.emit()
	state_changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_call_accept(id: String) -> void:
	if state != State.CALLING or id != call_id:
		return
	_begin()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_call_decline(id: String, reason: String) -> void:
	if id != call_id or state == State.IDLE:
		return
	_finish("Call declined." if reason == "declined" else "The other person is busy.")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_call_end(_id: String) -> void:
	if state == State.IDLE:
		return
	_finish("Call ended.")


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_voice(_seq: int, data: PackedByteArray) -> void:
	var id := multiplayer.get_remote_sender_id()
	if state != State.ACTIVE or id != peer_id or deafened or data.size() < 2:
		return
	var count := data.size() / 2
	var total := 0.0
	for i in count:
		var lo := int(data[i * 2])
		var hi := int(data[i * 2 + 1])
		var v := float(lo | (hi << 8))
		if v >= 32768.0:
			v -= 65536.0
		v /= 32768.0
		_incoming.append(v)
		total += v * v
	# Do not let the queue grow into a delay.
	if _incoming.size() > RATE:
		_incoming = _incoming.slice(_incoming.size() - RATE)
	var rms := sqrt(total / maxf(1.0, float(count)))
	if rms > TALK_LEVEL:
		_peer_hold = TALK_HOLD


func _texture(data: PackedByteArray) -> Texture2D:
	if data.is_empty():
		return null
	var img := Image.new()
	if img.load_png_from_buffer(data) != OK:
		return null
	return ImageTexture.create_from_image(img)


# --- Sound ----------------------------------------------------------------


func _start_audio() -> void:
	_ensure_bus()
	if _mic == null:
		_mic = AudioStreamPlayer.new()
		_mic.stream = AudioStreamMicrophone.new()
		_mic.bus = CAPTURE_BUS
		add_child(_mic)
	_mic.play()
	if _spk == null:
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = RATE
		gen.buffer_length = 0.3
		_spk = AudioStreamPlayer.new()
		_spk.stream = gen
		add_child(_spk)
	_spk.play()
	_apply_output_volume()
	_play = _spk.get_stream_playback() as AudioStreamGeneratorPlayback
	_carry = PackedFloat32Array()
	_out = PackedFloat32Array()
	_incoming = PackedFloat32Array()
	_pos = 0.0
	_gate_hold = 0.0


func _stop_audio() -> void:
	if _mic != null:
		_mic.stop()
	# The settings window may still show the microphone level.
	if mic_testing and _mic != null:
		_mic.play()
	if _spk != null:
		_spk.stop()
	_play = null
	_carry = PackedFloat32Array()
	_out = PackedFloat32Array()
	_incoming = PackedFloat32Array()


## The microphone goes to a muted bus, so you do not hear yourself.
func _ensure_bus() -> void:
	var index := AudioServer.get_bus_index(CAPTURE_BUS)
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, CAPTURE_BUS)
		AudioServer.set_bus_mute(index, true)
	if _capture == null:
		_capture = AudioEffectCapture.new()
		_capture.buffer_length = 0.2
		AudioServer.add_bus_effect(index, _capture)


func _process(delta: float) -> void:
	_update_meter()
	if state == State.CALLING or state == State.RINGING:
		_seconds += delta
		if _seconds >= RING_TIMEOUT:
			if state == State.CALLING and multiplayer.get_peers().has(peer_id):
				_rpc_call_end.rpc_id(peer_id, call_id)
			_finish("No answer.")
		return
	if state != State.ACTIVE:
		return
	_seconds += delta
	_capture_voice()
	_play_voice()
	_self_hold = maxf(0.0, _self_hold - delta)
	_peer_hold = maxf(0.0, _peer_hold - delta)
	_update_talking()


func _capture_voice() -> void:
	if _capture == null:
		return
	var frames := _capture.get_frames_available()
	if frames <= 0:
		return
	var buf := _capture.get_buffer(frames)
	if buf.is_empty():
		return
	var mono := PackedFloat32Array()
	mono.resize(buf.size())
	var total := 0.0
	for i in buf.size():
		var v := (buf[i].x + buf[i].y) * 0.5
		mono[i] = v
		total += v * v
	var rms := sqrt(total / maxf(1.0, float(buf.size())))
	if mic_testing:
		mic_level.emit(clampf(sqrt(maxf(0.0, rms - 0.002)) * 4.0, 0.0, 1.0))
	if monitoring:
		_feed_monitor(buf)
	var open := not muted and not deafened and (not push_to_talk or ptt_held)
	if rms > TALK_LEVEL and open:
		_self_hold = TALK_HOLD
	_carry.append_array(mono)
	var step := float(AudioServer.get_mix_rate()) / RATE
	while _pos + 1.0 < float(_carry.size()):
		var i := int(_pos)
		_out.append(lerpf(_carry[i], _carry[i + 1], _pos - float(i)))
		_pos += step
	if _pos >= 1.0:
		var drop := int(_pos)
		_carry = _carry.slice(drop)
		_pos -= float(drop)
	if not open or peer_id == 0:
		_out = PackedFloat32Array()
		return
	var offset := 0
	while _out.size() - offset >= SAMPLES:
		var quiet := _gate_shuts(offset)
		if multiplayer.get_peers().has(peer_id):
			var frame := PackedByteArray()
			frame.resize(SAMPLES * 2)
			for j in SAMPLES:
				var s := 0
				if not quiet:
					s = int(clampf(_out[offset + j] * 1.6 * input_volume, -1.0, 1.0) * 32767.0)
				frame[j * 2] = s & 0xFF
				frame[j * 2 + 1] = (s >> 8) & 0xFF
			_seq += 1
			_rpc_voice.rpc_id(peer_id, _seq, frame)
		_gate_hold = maxf(0.0, _gate_hold - FRAME_MS / 1000.0)
		offset += SAMPLES
	if offset > 0:
		_out = _out.slice(offset)


## True when a piece is only room noise, so the app sends silence instead.
func _gate_shuts(offset: int) -> bool:
	if not noise_gate:
		return false
	var total := 0.0
	for j in SAMPLES:
		var v := _out[offset + j]
		total += v * v
	if sqrt(total / float(SAMPLES)) >= GATE_LEVEL:
		_gate_hold = GATE_HOLD
		return false
	return _gate_hold <= 0.0


func _play_voice() -> void:
	if _play == null or deafened or _incoming.size() < SAMPLES:
		return
	if _play.get_frames_available() < SAMPLES:
		return
	var chunk := PackedVector2Array()
	chunk.resize(SAMPLES)
	for i in SAMPLES:
		chunk[i] = Vector2(_incoming[i], _incoming[i])
	_play.push_buffer(chunk)
	_incoming = _incoming.slice(SAMPLES)


## Read the microphone for the level bar of the settings window.
func _update_meter() -> void:
	if not mic_testing or state == State.ACTIVE or _capture == null:
		return
	var frames := _capture.get_frames_available()
	if frames <= 0:
		return
	var buf := _capture.get_buffer(frames)
	if buf.is_empty():
		return
	var total := 0.0
	for i in buf.size():
		var v := (buf[i].x + buf[i].y) * 0.5 * input_volume
		total += v * v
	var rms := sqrt(total / maxf(1.0, float(buf.size())))
	mic_level.emit(clampf(sqrt(maxf(0.0, rms - 0.002)) * 4.0, 0.0, 1.0))
	if monitoring:
		_feed_monitor(buf)


func _update_talking() -> void:
	var st := _self_hold > 0.0 and not muted and not deafened
	var pt := _peer_hold > 0.0 and not deafened
	if st == self_talking and pt == peer_talking:
		return
	self_talking = st
	peer_talking = pt
	talking_changed.emit(peer_talking, self_talking)
