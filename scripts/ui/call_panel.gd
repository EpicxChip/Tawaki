class_name CallPanel
extends PanelContainer

## The bar above the chat that shows a call: who is in it, who is talking,
## and the buttons for answer, decline, mute, deafen and end.

signal accept_pressed
signal decline_pressed
signal end_pressed
signal mute_toggled(value: bool)
signal deafen_toggled(value: bool)
## The talk button went down (true) or up (false).
signal talk_held(value: bool)
## The Share button: start or stop sending your screen.
signal share_pressed

enum Mode { HIDDEN, INCOMING, CALLING, ACTIVE }

const TALK_COLOR := Color("#23a55a")

var _row: HBoxContainer
var _text: VBoxContainer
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
var _talk: Button
var _share: Button
var _end: Button
var _share_enabled := false
var _sharing := false
var _compact := false
var _mode := Mode.HIDDEN
var _push_to_talk := false
var _talk_key_text := "Ctrl+Space"


func _init() -> void:
	visible = false
	custom_minimum_size = Vector2(0, 64)
	var sb := Style.box(Style.PANEL, 0, 14, 10)
	sb.border_color = Style.DIVIDER
	sb.border_width_bottom = 1
	add_theme_stylebox_override("panel", sb)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	_row = h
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
	_text = text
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

	_talk = Style.primary_button("Talk")
	_talk.visible = false
	_talk.tooltip_text = "Hold this button, or %s, to open your microphone." % _talk_key_text
	_talk.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_talk.button_down.connect(func() -> void: talk_held.emit(true))
	_talk.button_up.connect(func() -> void: talk_held.emit(false))
	h.add_child(_talk)

	_mute = _icon_button(Icon.Kind.MIC, "Mute your microphone")
	_mute.toggle_mode = true
	_mute.toggled.connect(_on_mute)
	h.add_child(_mute)

	_deafen = _icon_button(Icon.Kind.HEADSET, "Stop hearing the other person")
	_deafen.toggle_mode = true
	_deafen.toggled.connect(_on_deafen)
	h.add_child(_deafen)

	_share = Style.text_button("Share screen")
	_share.visible = false
	_share.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_share.add_theme_color_override("font_color", Style.TEXT_BRIGHT)
	_share.tooltip_text = "Show your screen to the other person"
	_share.pressed.connect(func() -> void: share_pressed.emit())
	h.add_child(_share)

	_end = _icon_button(Icon.Kind.PHONE_END, "End the call", true)
	_end.pressed.connect(func() -> void: end_pressed.emit())
	h.add_child(_end)


## A round button that holds one icon. The tooltip says what it does.
func _icon_button(kind: int, tip: String, red := false) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(34, 34)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	if red:
		b.add_theme_stylebox_override("normal", Style.box(Style.RED, 17))
		b.add_theme_stylebox_override("hover", Style.box(Color("#c92a2f"), 17))
		b.add_theme_stylebox_override("pressed", Style.box(Color("#a51f1f"), 17))
	else:
		b.add_theme_stylebox_override("normal", Style.box(Color(0, 0, 0, 0), 17))
		b.add_theme_stylebox_override("hover", Style.box(Style.SIDEBAR_HOVER, 17))
		b.add_theme_stylebox_override("pressed", Style.box(Style.SIDEBAR_ACTIVE, 17))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var ic := Icon.make(kind, Color.WHITE if red else Style.MUTED, 20.0)
	ic.name = "Icon"
	ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
	b.add_child(ic)
	return b


## Change the picture and the color of a button icon.
func _paint(button: Button, kind: int, color: Color) -> void:
	var ic := button.get_node("Icon") as Icon
	if ic == null:
		return
	ic.kind = kind
	ic.color = color


func show_incoming(person: String, tex: Texture2D, color: Color, self_name: String) -> void:
	_show(Mode.INCOMING, person, tex, color, self_name, "Incoming call", "%s is calling ..." % person)


func show_calling(person: String, tex: Texture2D, color: Color, self_name: String) -> void:
	_show(Mode.CALLING, person, tex, color, self_name, "Calling", "Ringing %s ..." % person)


func show_active(person: String, tex: Texture2D, color: Color, self_name: String) -> void:
	_show(Mode.ACTIVE, person, tex, color, self_name, person, "In call with %s" % self_name)


func hide_panel() -> void:
	_mode = Mode.HIDDEN
	visible = false
	_refresh_talk_button()
	_refresh_share()
	_set_talking(false, false)


func set_talking(self_talking: bool, peer_talking: bool) -> void:
	_set_talking(self_talking, peer_talking)


## Show or hide the talk button. The settings window changes this.
func set_push_to_talk(value: bool) -> void:
	_push_to_talk = value
	_refresh_talk_button()


## The talk key as the user sees it. The settings window changes this.
func set_talk_key(text: String) -> void:
	if _talk_key_text == text:
		return
	_talk_key_text = text
	_talk.tooltip_text = "Hold this button, or %s, to open your microphone." % _talk_key_text


func _refresh_talk_button() -> void:
	_talk.visible = _push_to_talk and _mode == Mode.ACTIVE


## Show the Share button when both sides can share a screen.
func set_share(enabled: bool, sharing: bool) -> void:
	_share_enabled = enabled
	_sharing = sharing
	_refresh_share()


func _refresh_share() -> void:
	if _share == null:
		return
	_share.text = "Stop sharing" if _sharing else "Share screen"
	_share.tooltip_text = "Stop sending your screen" if _sharing else "Show your screen to the other person"
	# A phone never enables this button, so a narrow window can show it too.
	_share.visible = _share_enabled and _mode == Mode.ACTIVE


func set_flags(muted: bool, deafened: bool) -> void:
	_mute.set_pressed_no_signal(muted)
	_deafen.set_pressed_no_signal(deafened)
	_paint_flags(muted, deafened)


func _paint_flags(muted: bool, deafened: bool) -> void:
	_paint(_mute, Icon.Kind.MIC_OFF if muted else Icon.Kind.MIC, Style.RED if muted else Style.MUTED)
	_paint(_deafen, Icon.Kind.HEADSET_OFF if deafened else Icon.Kind.HEADSET, Style.RED if deafened else Style.MUTED)
	_mute.tooltip_text = "Turn your microphone back on" if muted else "Mute your microphone"
	_deafen.tooltip_text = "Hear the other person again" if deafened else "Stop hearing the other person"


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
	_refresh_talk_button()
	_refresh_share()
	if mode != Mode.ACTIVE:
		set_flags(false, false)
	_set_talking(false, false)


## A phone has less room. Hide your own picture, close the gaps, and let a long
## name get short dots, so mute, deafen and end stay on the screen.
func set_compact(value: bool) -> void:
	_compact = value
	_refresh_share()
	if _row != null:
		_row.add_theme_constant_override("separation", 6 if value else 10)
	if _self_ring != null:
		_self_ring.visible = not value
	if _text != null:
		_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL if value else Control.SIZE_FILL
	for label in [_title, _status]:
		if label == null:
			continue
		label.clip_text = value
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if value else TextServer.OVERRUN_NO_TRIMMING


func set_self(tex: Texture2D, color: Color) -> void:
	_self_avatar.texture = tex
	_self_avatar.tint = color


func _set_talking(self_talking: bool, peer_talking: bool) -> void:
	_self_ring.add_theme_stylebox_override("panel", _ring_style(self_talking))
	_peer_ring.add_theme_stylebox_override("panel", _ring_style(peer_talking))


func _on_mute(value: bool) -> void:
	_paint_flags(value, _deafen.button_pressed)
	mute_toggled.emit(value)


func _on_deafen(value: bool) -> void:
	_paint_flags(_mute.button_pressed, value)
	deafen_toggled.emit(value)
