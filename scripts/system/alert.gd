class_name Alert
extends Node

## A short two-note chime for a message you did not see.
## The sound is made here, so the app needs no sound file.

const RATE := 22050
const NOTES := [
	{"hz": 880.0, "start": 0.0, "len": 0.09},
	{"hz": 1318.5, "start": 0.09, "len": 0.11},
]

## How many chimes the app has asked for.
var plays := 0

var _player: AudioStreamPlayer


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.stream = _make_stream()
	_player.volume_db = -6.0
	add_child(_player)


## Play the chime. A quick second call cuts the first one short.
func play() -> void:
	if _player == null:
		return
	plays += 1
	_player.stop()
	_player.play()


func _make_stream() -> AudioStreamWAV:
	var frames := int(RATE * 0.21)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for x in frames:
		var t := float(x) / RATE
		var v := 0.0
		for note in NOTES:
			var start: float = note["start"]
			var length: float = note["len"]
			if t < start or t >= start + length:
				continue
			var k := (t - start) / length
			v += sin(TAU * float(note["hz"]) * (t - start)) * pow(1.0 - k, 2.0)
		var s := int(clampf(v * 0.45, -1.0, 1.0) * 32767.0)
		data[x * 2] = s & 0xFF
		data[x * 2 + 1] = (s >> 8) & 0xFF
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = RATE
	st.stereo = false
	st.data = data
	return st
