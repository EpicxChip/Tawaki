class_name VoiceSettings
extends RefCounted

## The voice choices of the settings window. They live in their own file, so
## the chat settings stay untouched.

const PATH := "user://voice.cfg"

var input_volume := 1.0
var output_volume := 1.0
## Empty means the device the system picks.
var input_device := ""
var output_device := ""


static func load_from_disk() -> VoiceSettings:
	var v := VoiceSettings.new()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return v
	v.input_volume = clampf(float(cfg.get_value("voice", "input_volume", 1.0)), 0.0, 1.5)
	v.output_volume = clampf(float(cfg.get_value("voice", "output_volume", 1.0)), 0.0, 1.5)
	v.input_device = String(cfg.get_value("voice", "input_device", ""))
	v.output_device = String(cfg.get_value("voice", "output_device", ""))
	return v


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("voice", "input_volume", input_volume)
	cfg.set_value("voice", "output_volume", output_volume)
	cfg.set_value("voice", "input_device", input_device)
	cfg.set_value("voice", "output_device", output_device)
	cfg.save(PATH)
