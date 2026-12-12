class_name VoiceSettings
extends RefCounted

## The voice choices of the settings window. They live in their own file, so
## the chat settings stay untouched.

const PATH := "user://voice.cfg"

var input_volume := 1.0
## Calls sounded a little quiet, so the output starts a bit louder.
var output_volume := 1.2
## Empty means the device the system picks.
var input_device := ""
var output_device := ""
## The microphone opens only while the talk button or the talk key is held.
var push_to_talk := false
## Do not send quiet pieces, so room noise stays out of the call.
var noise_gate := true
## The key that opens the microphone. The settings window can change it.
## Zero means the talk input is a mouse button.
var push_to_talk_key := KEY_SPACE
## The mouse button that opens the microphone. Zero means the talk input is a key.
var push_to_talk_mouse := 0
var push_to_talk_ctrl := true
var push_to_talk_shift := false
var push_to_talk_alt := false


static func load_from_disk() -> VoiceSettings:
	var v := VoiceSettings.new()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return v
	v.input_volume = clampf(float(cfg.get_value("voice", "input_volume", 1.0)), 0.0, 1.5)
	v.output_volume = clampf(float(cfg.get_value("voice", "output_volume", 1.2)), 0.0, 1.5)
	v.input_device = String(cfg.get_value("voice", "input_device", ""))
	v.output_device = String(cfg.get_value("voice", "output_device", ""))
	v.push_to_talk = bool(cfg.get_value("voice", "push_to_talk", false))
	v.noise_gate = bool(cfg.get_value("voice", "noise_gate", true))
	var code := int(cfg.get_value("voice", "push_to_talk_key", KEY_SPACE))
	v.push_to_talk_key = code if code > 0 else 0
	v.push_to_talk_mouse = int(cfg.get_value("voice", "push_to_talk_mouse", 0))
	if v.push_to_talk_mouse > 0:
		v.push_to_talk_key = 0
	if v.push_to_talk_key <= 0 and v.push_to_talk_mouse <= 0:
		v.push_to_talk_key = KEY_SPACE
	v.push_to_talk_ctrl = bool(cfg.get_value("voice", "push_to_talk_ctrl", true))
	v.push_to_talk_shift = bool(cfg.get_value("voice", "push_to_talk_shift", false))
	v.push_to_talk_alt = bool(cfg.get_value("voice", "push_to_talk_alt", false))
	return v


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("voice", "input_volume", input_volume)
	cfg.set_value("voice", "output_volume", output_volume)
	cfg.set_value("voice", "input_device", input_device)
	cfg.set_value("voice", "output_device", output_device)
	cfg.set_value("voice", "push_to_talk", push_to_talk)
	cfg.set_value("voice", "noise_gate", noise_gate)
	cfg.set_value("voice", "push_to_talk_key", push_to_talk_key)
	cfg.set_value("voice", "push_to_talk_mouse", push_to_talk_mouse)
	cfg.set_value("voice", "push_to_talk_ctrl", push_to_talk_ctrl)
	cfg.set_value("voice", "push_to_talk_shift", push_to_talk_shift)
	cfg.set_value("voice", "push_to_talk_alt", push_to_talk_alt)
	cfg.save(PATH)


## The talk input as the user sees it, for example "Ctrl+Space" or "Mouse 4".
static func key_label(code: int, mouse: int, ctrl: bool, shift: bool, alt: bool) -> String:
	var name := mouse_label(mouse) if mouse > 0 else String(OS.get_keycode_string(code))
	if name == "":
		name = "Not set"
	var parts := PackedStringArray()
	if ctrl:
		parts.append("Ctrl")
	if shift:
		parts.append("Shift")
	if alt:
		parts.append("Alt")
	parts.append(name)
	return "+".join(parts)


## The name of a mouse button. The side buttons are Mouse 4 and Mouse 5.
static func mouse_label(button: int) -> String:
	match button:
		MOUSE_BUTTON_LEFT:
			return "Left mouse"
		MOUSE_BUTTON_RIGHT:
			return "Right mouse"
		MOUSE_BUTTON_MIDDLE:
			return "Middle mouse"
		MOUSE_BUTTON_XBUTTON1:
			return "Mouse 4"
		MOUSE_BUTTON_XBUTTON2:
			return "Mouse 5"
	return "Mouse %d" % button if button > 0 else ""
