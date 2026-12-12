class_name CallPanel
extends PanelContainer

## The bar above the chat that shows a call: who is in it, who is talking,
## and the buttons for answer, decline, mute, deafen and end.

signal accept_pressed
signal decline_pressed
signal end_pressed
signal mute_toggled(value: bool)
signal deafen_toggled(value: bool)

enum Mode { HIDDEN, INCOMING, CALLING, ACTIVE }

const TALK_COLOR := Color("#23a55a")

var _self_avatar: Avatar
var _peer_avatar: Avatar
var _self_ring: PanelContainer
var _peer_ring: PanelContainer
var _title: Label
var _status: Label
var _accept: Button
var _decline: Button
var _mute: Button
var _deafen: Button
var _end: Button
var _mode := Mode.HIDDEN


func _init() -> void:
	visible = false
	custom_minimum_size = Vector2(0, 64)
	var sb := Style.box(Style.PANEL, 0, 14, 10)
	sb.border_color = Style.DIVIDER
	sb.border_width_bottom = 1
	add_theme_stylebox_override("panel", sb)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	add_child(h)

	_self_avatar = Avatar.new()
	_self_ring = _avatar_box(_self_avatar)
	h.add_child(_self_ring)

	_peer_avatar = Avatar.new()
	_peer_ring = _avatar_box(_peer_avatar)
	h.add_child(_peer_ring)

	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 1)
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(text)
	_title = Style.label("", 15, Style.TEXT_BRIGHT, true)
	text.add_child(_title)
	_status = Style.label("", 12, Style.MUTED)
	text.add_child(_status)

	h.add_child(Style.spacer(true))

	_buttons(h)
	_set_talking(false, false)


func _avatar_box(av: Avatar) -> PanelContainer:
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(40, 40)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_theme_stylebox_override("panel", _ring_style(false))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 4)
	margin.add_theme_constant_override("margin_right", 4)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	box.add_child(margin)
	av.custom_minimum_size = Vector2(32, 32)
	margin.add_child(av)
	return box


func _ring_style(on: bool) -> StyleBoxFlat:
	var sb := Style.box(Color(0, 0, 0, 0), 20)
	if on:
		sb.border_color = TALK_COLOR
		sb.set_border_width_all(2)
	return sb


func _buttons(h: HBoxContainer) -> void:
	_accept = Style.primary_button("Accept")
	_accept.add_theme_stylebox_override("normal", Style.box(Color("#248046"), 5, 12, 8))
	_accept.add_theme_stylebox_override("hover", Style.box(Color("#1a6334"), 5, 12, 8))
	_accept.add_theme_stylebox_override("pressed", Style.box(Color("#145a2e"), 5, 12, 8))
	_accept.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_accept.pressed.connect(func() -> void: accept_pressed.emit())
	h.add_child(_accept)

	_decline = Style.danger_button("Decline")
	_decline.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_decline.pressed.connect(func() -> void: decline_pressed.emit())
	h.add_child(_decline)

	_mute = Style.text_button("Mute")
	_mute.toggle_mode = true
	_mute.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mute.tooltip_text = "Stop sending your voice"
	_mute.toggled.connect(_on_mute)
	h.add_child(_mute)

	_deafen = Style.text_button("Deafen")
	_deafen.toggle_mode = true
	_deafen.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_deafen.tooltip_text = "Stop hearing the other person"
	_deafen.toggled.connect(_on_deafen)
	h.add_child(_deafen)

	_end = Style.danger_button("End")
	_end.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_end.pressed.connect(func() -> void: end_pressed.emit())
	h.add_child(_end)


func show_incoming(person: String, tex: Texture2D, color: Color, self_name: String) -> void:
	_show(Mode.INCOMING, person, tex, color, self_name, "Incoming call", "%s is calling ..." % person)


func show_calling(person: String, tex: Texture2D, color: Color, self_name: String) -> void:
	_show(Mode.CALLING, person, tex, color, self_name, "Calling", "Ringing %s ..." % person)


func show_active(person: String, tex: Texture2D, color: Color, self_name: String) -> void:
	_show(Mode.ACTIVE, person, tex, color, self_name, person, "In call with %s" % self_name)


func hide_panel() -> void:
	_mode = Mode.HIDDEN
	visible = false
	_set_talking(false, false)


func set_talking(self_talking: bool, peer_talking: bool) -> void:
	_set_talking(self_talking, peer_talking)


func set_flags(muted: bool, deafened: bool) -> void:
	_mute.set_pressed_no_signal(muted)
	_deafen.set_pressed_no_signal(deafened)
	_mute.text = "Muted" if muted else "Mute"
	_deafen.text = "Deafened" if deafened else "Deafen"
	_mute.add_theme_color_override("font_color", Style.RED if muted else Style.MUTED)
	_deafen.add_theme_color_override("font_color", Style.RED if deafened else Style.MUTED)


func _show(mode: int, person: String, tex: Texture2D, color: Color, self_name: String, title: String, status: String) -> void:
	_mode = mode
	visible = true
	_title.text = title
	_status.text = status
	_peer_avatar.display_name = person
	_peer_avatar.texture = tex
	_peer_avatar.tint = color
	_self_avatar.display_name = self_name
	_peer_avatar.tint = color
	_accept.visible = mode == Mode.INCOMING
	_decline.visible = mode == Mode.INCOMING or mode == Mode.CALLING
	_decline.text = "Cancel" if mode == Mode.CALLING else "Decline"
	_mute.visible = mode == Mode.ACTIVE
	_deafen.visible = mode == Mode.ACTIVE
	_end.visible = mode == Mode.ACTIVE
	if mode != Mode.ACTIVE:
		set_flags(false, false)
	_set_talking(false, false)


func set_self(tex: Texture2D, color: Color) -> void:
	_self_avatar.texture = tex
	_self_avatar.tint = color


func _set_talking(self_talking: bool, peer_talking: bool) -> void:
	_self_ring.add_theme_stylebox_override("panel", _ring_style(self_talking))
	_peer_ring.add_theme_stylebox_override("panel", _ring_style(peer_talking))


func _on_mute(value: bool) -> void:
	_mute.text = "Muted" if value else "Mute"
	_mute.add_theme_color_override("font_color", Style.RED if value else Style.MUTED)
	mute_toggled.emit(value)


func _on_deafen(value: bool) -> void:
	_deafen.text = "Deafened" if value else "Deafen"
	_deafen.add_theme_color_override("font_color", Style.RED if value else Style.MUTED)
	deafen_toggled.emit(value)
