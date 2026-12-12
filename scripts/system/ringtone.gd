class_name Ringtone
extends Node

## A two-tone ring that repeats while a call waits for an answer.
## The sound is made here, so the app needs no sound file.

const RATE := 22050
const LOOP_SECONDS := 2.0

var _player: AudioStreamPlayer


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.stream = _make_stream()
	_player.volume_db = -8.0
	add_child(_player)


func start() -> void:
	if _player != null and not _player.playing:
		_player.play()


func stop() -> void:
	if _player != null:
		_player.stop()


func is_ringing() -> bool:
	return _player != null and _player.playing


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
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = RATE
	st.stereo = false
	st.data = data
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_begin = 0
	st.loop_end = frames
	return st
