class_name Ringtone
extends Node

## Sounds for a call: a two-tone ring while the call waits for an answer, and
## a short signal when the call connects or ends. The sound is made here, so
## the app needs no sound file.

const RATE := 22050
const LOOP_SECONDS := 2.0

var _player: AudioStreamPlayer
var _open: AudioStreamPlayer
var _close: AudioStreamPlayer


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.stream = _make_stream()
	_player.volume_db = -8.0
	add_child(_player)
	# Two rising tones when the call connects, two falling tones when it ends.
	_open = _one_shot([[0.0, 0.11, 520.0], [0.13, 0.16, 780.0]], 0.32)
	_close = _one_shot([[0.0, 0.12, 620.0], [0.14, 0.20, 420.0]], 0.38)


func start() -> void:
	if _player != null and not _player.playing:
		_player.play()


func stop() -> void:
	if _player != null:
		_player.stop()


func is_ringing() -> bool:
	return _player != null and _player.playing


## The call is open. A short two-tone signal.
func connected_sound() -> void:
	if _open != null:
		_open.play()


## The call is over. A short two-tone signal.
func ended_sound() -> void:
	if _close != null:
		_close.play()


func _one_shot(notes: Array, seconds: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _make_notes(notes, seconds)
	p.volume_db = -10.0
	add_child(p)
	return p


## The notes are [start, length, frequency] in seconds and hertz.
func _make_notes(notes: Array, seconds: float) -> AudioStreamWAV:
	var frames := int(RATE * seconds)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for x in frames:
		var t := float(x) / RATE
		var v := 0.0
		for n in notes:
			var start: float = n[0]
			var length: float = n[1]
			if t < start or t >= start + length:
				continue
			var k := (t - start) / length
			var env := minf(1.0, minf(k / 0.12, (1.0 - k) / 0.18))
			v += sin(TAU * float(n[2]) * t) * 0.24 * env
		var s := int(clampf(v, -1.0, 1.0) * 32767.0)
		data[x * 2] = s & 0xFF
		data[x * 2 + 1] = (s >> 8) & 0xFF
	return _stream(data, frames, false)


func _make_stream() -> AudioStreamWAV:
	var frames := int(RATE * LOOP_SECONDS)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for x in frames:
		var t := float(x) / RATE
		var v := 0.0
		# Two short tones with a gap, then quiet for the rest of the loop.
		for start in [0.0, 0.6]:
			if t < float(start) or t >= float(start) + 0.4:
				continue
			var k := (t - float(start)) / 0.4
			var env := minf(1.0, minf(k / 0.06, (1.0 - k) / 0.06))
			v += (sin(TAU * 440.0 * t) + sin(TAU * 480.0 * t)) * 0.22 * env
		var s := int(clampf(v, -1.0, 1.0) * 32767.0)
		data[x * 2] = s & 0xFF
		data[x * 2 + 1] = (s >> 8) & 0xFF
	return _stream(data, frames, true)


func _stream(data: PackedByteArray, frames: int, looping: bool) -> AudioStreamWAV:
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = RATE
	st.stereo = false
	st.data = data
	if looping:
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_begin = 0
		st.loop_end = frames
	return st
