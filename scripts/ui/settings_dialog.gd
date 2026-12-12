class_name SettingsDialog
extends Control

## Settings with tabs on the left. For now: voice and about.

signal profile_requested
## The user picked another talk key.
signal talk_key_changed

enum Tab { VOICE, ABOUT }

var _calls: CallManager
var _voice := VoiceSettings.new()
var _tab := Tab.VOICE
var _tab_buttons: Array[Button] = []
var _voice_page: Control
var _about_page: Control
var _input_device: OptionButton
var _output_device: OptionButton
var _input_slider: HSlider
var _output_slider: HSlider
var _input_value: Label
var _output_value: Label
var _meter: ProgressBar
var _monitor_button: Button
var _push_to_talk: CheckBox
var _noise_gate: CheckBox
var _talk_key: Button
## True while the window waits for the new talk key.
var _capturing := false
var _level := 0.0


var _panel: PanelContainer
## The window is one line on a desktop and a column on a narrow screen.
var _row: BoxContainer
var _rail: PanelContainer
var _tabs_box: BoxContainer
var _modes: BoxContainer
var _modes_spacer: Control
var _monitor_row: BoxContainer
var _menu: Button
## The layer that holds the settings menu of a phone. It covers the window.
var _drawer_layer: Control
## The width of the settings menu on a phone.
const DRAWER_W := 170
## True while the settings menu of a phone is open.
var _drawer_open := false
## True on a phone: the tabs hide in a menu, and long rows stack.
var _compact := false


## A narrow screen, such as a phone, keeps the window inside the screen.
func fit(width: float) -> void:
	_panel.custom_minimum_size.x = clampf(width - 24.0, 260.0, 660.0)
	_set_compact(width < 760.0)


## A phone has no room for a side rail, and long rows get cut off. The tabs
## hide behind the menu button, and the rows stack one above the other.
func _set_compact(value: bool) -> void:
	if _compact == value:
		return
	_compact = value
	_drawer_open = false
	if _drawer_layer != null:
		_drawer_layer.visible = false
	if _row != null:
		_row.vertical = value
	if _rail != null and _drawer_layer != null:
		# The menu is part of the window on a desktop and slides over it on
		# a phone, from the left edge of the screen.
		if value:
			_rail.reparent(_drawer_layer)
			_rail.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
			_rail.offset_right = float(DRAWER_W)
			_rail.position = Vector2(-float(DRAWER_W), 0.0)
			_rail.visible = false
		else:
			_rail.reparent(_row)
			_row.move_child(_rail, 0)
			_rail.set_anchors_preset(Control.PRESET_TOP_LEFT)
			_rail.position = Vector2.ZERO
			_rail.visible = true
		_rail.custom_minimum_size = Vector2(DRAWER_W, 0) if value else Vector2(150, 0)
		var sb := Style.box(Style.PANEL, 10)
		if value:
			sb.corner_radius_top_left = 0
			sb.corner_radius_bottom_left = 0
		else:
			sb.corner_radius_top_right = 0
			sb.corner_radius_bottom_right = 0
		_rail.add_theme_stylebox_override("panel", sb)
	if _tabs_box != null:
		_tabs_box.vertical = true
	if _modes != null:
		_modes.vertical = value
		_modes.add_theme_constant_override("separation", 6 if value else 18)
	if _modes_spacer != null:
		_modes_spacer.visible = not value
	if _monitor_row != null:
		_monitor_row.vertical = value
		_monitor_row.add_theme_constant_override("separation", 6 if value else 10)
	if _monitor_button != null:
		_monitor_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if value else Control.SIZE_FILL


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 32
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_dim_input)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(660, 0)
	_panel.add_theme_stylebox_override("panel", Style.box(Style.SIDEBAR, 10, 0, 0))
	center.add_child(_panel)

	var row := BoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	_row = row
	_panel.add_child(row)

	row.add_child(_build_rail())

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 20)
	pad.add_theme_constant_override("margin_right", 20)
	pad.add_theme_constant_override("margin_top", 16)
	pad.add_theme_constant_override("margin_bottom", 16)
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_child(content)
	row.add_child(pad)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 4)
	content.add_child(head)
	_menu = _menu_button()
	_menu.pressed.connect(_on_menu_pressed)
	head.add_child(_menu)
	var title := Style.label("Settings", 20, Style.TEXT_BRIGHT, true)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	head.add_child(Style.spacer(true))
	var close := Style.text_button("X")
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.tooltip_text = "Close"
	close.pressed.connect(close_dialog)
	head.add_child(close)

	_voice_page = _build_voice()
	content.add_child(_voice_page)

	_about_page = _build_about()
	content.add_child(_about_page)

	# The menu of a phone slides over the window, so it is the top layer.
	_drawer_layer = Control.new()
	_drawer_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drawer_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drawer_layer.visible = false
	add_child(_drawer_layer)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.4)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(_on_drawer_dim_input)
	_drawer_layer.add_child(shade)

	_select(Tab.VOICE)


func setup(calls: CallManager) -> void:
	_calls = calls
	if _calls != null:
		_calls.mic_level.connect(_on_mic_level)


func open() -> void:
	_voice = VoiceSettings.load_from_disk()
	_fill(_input_device, AudioServer.get_input_device_list(), _voice.input_device)
	_fill(_output_device, AudioServer.get_output_device_list(), _voice.output_device)
	_input_slider.set_value_no_signal(_voice.input_volume * 100.0)
	_output_slider.set_value_no_signal(_voice.output_volume * 100.0)
	_push_to_talk.set_pressed_no_signal(_voice.push_to_talk)
	_noise_gate.set_pressed_no_signal(_voice.noise_gate)
	_capturing = false
	_refresh_talk_key()
	_input_value.text = "%d%%" % int(round(_voice.input_volume * 100.0))
	_output_value.text = "%d%%" % int(round(_voice.output_volume * 100.0))
	_meter.value = 0.0
	_refresh_monitor_button()
	_select(Tab.VOICE)
	visible = true
	if _calls != null:
		_calls.set_volumes(_voice.input_volume, _voice.output_volume)
		_calls.apply_devices()
		_calls.start_mic_test()


func close_dialog() -> void:
	visible = false
	if _drawer_open:
		_close_drawer()
	_capturing = false
	_level = 0.0
	_meter.value = 0.0
	if _calls != null:
		_calls.set_monitoring(false)
		_calls.stop_mic_test()


func _process(delta: float) -> void:
	if not visible:
		return
	var target := _level * 100.0
	if _meter.value > target:
		_meter.value = maxf(target, _meter.value - 120.0 * delta)
	else:
		_meter.value = target


func _build_rail() -> Control:
	var rail := PanelContainer.new()
	rail.custom_minimum_size = Vector2(150, 0)
	var sb := Style.box(Style.PANEL, 10)
	sb.corner_radius_top_right = 0
	sb.corner_radius_bottom_right = 0
	rail.add_theme_stylebox_override("panel", sb)
	_rail = rail

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 8)
	pad.add_theme_constant_override("margin_right", 8)
	pad.add_theme_constant_override("margin_top", 16)
	rail.add_child(pad)

	var tabs := BoxContainer.new()
	tabs.vertical = true
	tabs.add_theme_constant_override("separation", 2)
	pad.add_child(tabs)
	_tabs_box = tabs

	_tab_buttons.append(_tab_button("Voice", Tab.VOICE, tabs))
	_tab_buttons.append(_tab_button("About", Tab.ABOUT, tabs))
	return rail


## The three lines that show or hide the settings menu.
func _menu_button() -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(28, 28)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = "Show or hide the settings menu"
	b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("hover", Style.box(Style.SIDEBAR_HOVER, 4))
	b.add_theme_stylebox_override("pressed", Style.box(Style.SIDEBAR_ACTIVE, 4))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var ic := Icon.make(Icon.Kind.MENU, Style.MUTED, 20.0)
	ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(ic)
	return b


## A desktop hides the rail in place. A phone slides the menu in and out.
func _on_menu_pressed() -> void:
	if _compact:
		if _drawer_open:
			_close_drawer()
		else:
			_open_drawer()
		return
	if _rail != null:
		_rail.visible = not _rail.visible


func _open_drawer() -> void:
	if _rail == null or _drawer_layer == null:
		return
	_drawer_open = true
	_drawer_layer.visible = true
	_rail.visible = true
	_rail.position = Vector2(-float(DRAWER_W), 0.0)
	var tween := create_tween()
	tween.tween_property(_rail, "position:x", 0.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _close_drawer() -> void:
	if _rail == null or not _drawer_open:
		return
	_drawer_open = false
	var tween := create_tween()
	tween.tween_property(_rail, "position:x", -float(DRAWER_W), 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_callback(_hide_drawer)


func _hide_drawer() -> void:
	if _drawer_open:
		return
	if _drawer_layer != null:
		_drawer_layer.visible = false
	if _rail != null:
		_rail.visible = false
		_rail.position = Vector2(-float(DRAWER_W), 0.0)


## A press on the dark area beside the menu closes it.
func _on_drawer_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_close_drawer()


func _tab_button(text: String, tab: int, parent: BoxContainer) -> Button:
	var b := Style.text_button(text)
	b.custom_minimum_size = Vector2(0, 36)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func() -> void: _select(tab))
	parent.add_child(b)
	return b


func _select(tab: int) -> void:
	_tab = tab
	_capturing = false
	_voice_page.visible = tab == Tab.VOICE
	_about_page.visible = tab == Tab.ABOUT
	# A phone shows the menu over the page, so a choice closes it.
	if _compact and _drawer_open:
		_close_drawer()
	_level = 0.0
	for i in _tab_buttons.size():
		var active := i == tab
		var b := _tab_buttons[i]
		if active:
			b.add_theme_stylebox_override("normal", Style.box(Style.SIDEBAR_ACTIVE, 5, 8, 4))
			b.add_theme_color_override("font_color", Style.TEXT_BRIGHT)
		else:
			b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
			b.add_theme_color_override("font_color", Style.MUTED)


func _build_voice() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)

	v.add_child(_caption("Input device"))
	_input_device = _device_picker()
	_input_device.item_selected.connect(func(_i: int) -> void: _device_changed(true))
	v.add_child(_input_device)

	var in_row := _volume_row("Input volume", 100.0, func(value: float) -> void: _volume_changed(true, value))
	_input_slider = in_row[0]
	_input_value = in_row[1]
	v.add_child(in_row[2])

	var modes := BoxContainer.new()
	modes.add_theme_constant_override("separation", 18)
	_modes = modes
	_push_to_talk = _check("Push to talk", "")
	_push_to_talk.toggled.connect(_on_push_to_talk)
	modes.add_child(_push_to_talk)
	# The talk key sits next to its check box. Click it, then press the new key.
	_talk_key = Button.new()
	_talk_key.custom_minimum_size = Vector2(120, 26)
	_talk_key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_talk_key.focus_mode = Control.FOCUS_NONE
	_talk_key.clip_text = true
	_talk_key.add_theme_stylebox_override("normal", Style.box(Style.INPUT, 5, 8, 3))
	_talk_key.add_theme_stylebox_override("hover", Style.box(Style.SIDEBAR_HOVER, 5, 8, 3))
	_talk_key.add_theme_stylebox_override("pressed", Style.box(Style.SIDEBAR_ACTIVE, 5, 8, 3))
	_talk_key.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_talk_key.add_theme_font_override("font", Style.font(true))
	_talk_key.add_theme_font_size_override("font_size", 12)
	_talk_key.add_theme_color_override("font_color", Style.TEXT_BRIGHT)
	_talk_key.pressed.connect(_start_capture)
	modes.add_child(_talk_key)
	_noise_gate = _check("Cut background noise", "Quiet sounds from your room are not sent.")
	_noise_gate.toggled.connect(_on_noise_gate)
	modes.add_child(_noise_gate)
	_modes_spacer = Style.spacer(true)
	modes.add_child(_modes_spacer)
	v.add_child(modes)

	v.add_child(Style.vspace(4))
	v.add_child(_caption("Output device"))
	_output_device = _device_picker()
	_output_device.item_selected.connect(func(_i: int) -> void: _device_changed(false))
	v.add_child(_output_device)

	var out_row := _volume_row("Output volume", 120.0, func(value: float) -> void: _volume_changed(false, value))
	_output_slider = out_row[0]
	_output_value = out_row[1]
	v.add_child(out_row[2])

	v.add_child(Style.vspace(4))
	v.add_child(Style.hline())

	v.add_child(_caption("Microphone test"))
	_meter = ProgressBar.new()
	_meter.custom_minimum_size = Vector2(0, 12)
	_meter.max_value = 100.0
	_meter.show_percentage = false
	_meter.add_theme_stylebox_override("background", Style.box(Style.INPUT, 5))
	_meter.add_theme_stylebox_override("fill", Style.box(Style.GREEN, 5))
	v.add_child(_meter)

	var hint := Style.label("Speak now. The bar moves with your voice.", 12, Style.MUTED, false, true)
	v.add_child(hint)

	var row := BoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_monitor_row = row
	_monitor_button = Style.primary_button("Test microphone")
	_monitor_button.tooltip_text = "Play your own voice back"
	_monitor_button.pressed.connect(_toggle_monitor)
	row.add_child(_monitor_button)
	var monitor_hint := Style.label("Plays your voice back. Use headphones. In a call, you stop hearing the other person until you stop the test.", 12, Style.MUTED, false, true)
	monitor_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	monitor_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(monitor_hint)
	v.add_child(row)
	return v


func _build_about() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)

	v.add_child(Style.label("%s %s" % [AppInfo.NAME, AppInfo.VERSION], 18, Style.TEXT_BRIGHT, true))
	v.add_child(Style.label("A small chat app for two people on the same network. No account, no server, no cost.", 13, Style.MUTED, false, true))

	v.add_child(Style.vspace(6))
	v.add_child(_caption("Your profile"))
	var edit := Style.primary_button("Edit name and picture")
	edit.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	edit.pressed.connect(func() -> void: profile_requested.emit())
	v.add_child(edit)

	v.add_child(Style.vspace(6))
	v.add_child(_caption("Project"))
	v.add_child(Style.label("github.com/" + AppInfo.REPO, 13, Style.MUTED, false, true))
	return v


func _check(text: String, tip: String) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.tooltip_text = tip
	c.focus_mode = Control.FOCUS_NONE
	c.add_theme_font_override("font", Style.font(true))
	c.add_theme_font_size_override("font_size", 13)
	c.add_theme_color_override("font_color", Style.TEXT)
	c.add_theme_color_override("font_hover_color", Style.TEXT_BRIGHT)
	c.add_theme_color_override("font_pressed_color", Style.TEXT_BRIGHT)
	return c


func _caption(text: String) -> Label:
	return Style.label(text.to_upper(), 11, Style.MUTED, true)


func _device_picker() -> OptionButton:
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(0, 34)
	# A long device name must not make the window wider than the screen.
	ob.clip_text = true
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob.add_theme_stylebox_override("normal", Style.box(Style.INPUT, 5, 10, 4))
	ob.add_theme_stylebox_override("hover", Style.box(Style.SIDEBAR_HOVER, 5, 10, 4))
	ob.add_theme_stylebox_override("pressed", Style.box(Style.SIDEBAR_ACTIVE, 5, 10, 4))
	ob.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	ob.add_theme_color_override("font_color", Style.TEXT)
	ob.add_theme_font_size_override("font_size", 14)
	return ob


## Returns [slider, value label, row].
func _volume_row(title: String, start: float, on_change: Callable) -> Array:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var head := HBoxContainer.new()
	box.add_child(head)
	head.add_child(_caption(title))
	head.add_child(Style.spacer(true))
	var value := Style.label("%d%%" % int(start), 12, Style.MUTED)
	head.add_child(value)

	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 150.0
	s.step = 1.0
	s.value = start
	s.custom_minimum_size = Vector2(0, 22)
	s.add_theme_stylebox_override("slider", Style.box(Style.INPUT, 4, 0, 5))
	s.add_theme_stylebox_override("grabber_area", Style.box(Style.ACCENT, 4, 0, 5))
	s.add_theme_stylebox_override("grabber_area_highlight", Style.box(Style.ACCENT_HOVER, 4, 0, 5))
	s.value_changed.connect(on_change)
	box.add_child(s)
	return [s, value, box]


func _fill(picker: OptionButton, devices: PackedStringArray, current: String) -> void:
	picker.clear()
	picker.add_item("System default")
	picker.set_item_metadata(0, "")
	var chosen := 0
	for i in devices.size():
		var name := String(devices[i])
		if name == "Default":
			continue
		picker.add_item(name)
		picker.set_item_metadata(picker.item_count - 1, name)
		if name == current:
			chosen = picker.item_count - 1
	picker.select(chosen)


func _device_changed(is_input: bool) -> void:
	var picker := _input_device if is_input else _output_device
	var name := String(picker.get_item_metadata(picker.selected))
	if is_input:
		_voice.input_device = name
	else:
		_voice.output_device = name
	_voice.save()
	if _calls != null:
		_calls.apply_devices()


func _volume_changed(is_input: bool, value: float) -> void:
	if is_input:
		_voice.input_volume = value / 100.0
		_input_value.text = "%d%%" % int(value)
	else:
		_voice.output_volume = value / 100.0
		_output_value.text = "%d%%" % int(value)
	_voice.save()
	if _calls != null:
		_calls.set_volumes(_voice.input_volume, _voice.output_volume)


func _on_push_to_talk(value: bool) -> void:
	_voice.push_to_talk = value
	_voice.save()
	if _calls != null:
		_calls.set_push_to_talk(value)


## Show the talk key, or ask for one.
func _refresh_talk_key() -> void:
	var label := VoiceSettings.key_label(
		_voice.push_to_talk_key,
		_voice.push_to_talk_mouse,
		_voice.push_to_talk_ctrl,
		_voice.push_to_talk_shift,
		_voice.push_to_talk_alt
	)
	_talk_key.text = "Waiting..." if _capturing else label
	_talk_key.add_theme_color_override("font_color", Style.ACCENT if _capturing else Style.TEXT_BRIGHT)
	_talk_key.tooltip_text = "Press a key or a mouse button. Esc cancels." if _capturing else "Change the talk key or mouse button"
	_push_to_talk.tooltip_text = "Your microphone is open only while you hold %s or the Talk button in a call." % label


func _start_capture() -> void:
	_capturing = true
	_refresh_talk_key()


## Take the pressed key as the new talk key. Modifier keys wait for the real key.
func _capture_key(event: InputEventKey) -> void:
	if event.keycode == KEY_ESCAPE:
		_capturing = false
		_refresh_talk_key()
		return
	if event.keycode == KEY_CTRL or event.keycode == KEY_SHIFT or event.keycode == KEY_ALT or event.keycode == KEY_META:
		return
	_voice.push_to_talk_key = event.keycode
	_voice.push_to_talk_mouse = 0
	_voice.push_to_talk_ctrl = event.ctrl_pressed
	_voice.push_to_talk_shift = event.shift_pressed
	_voice.push_to_talk_alt = event.alt_pressed
	_voice.save()
	_capturing = false
	_refresh_talk_key()
	talk_key_changed.emit()


## Take a mouse button as the talk input. The left button starts the capture.
func _input(event: InputEvent) -> void:
	if not visible or not _capturing or not (event is InputEventMouseButton) or not event.pressed:
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN \
			or event.button_index == MOUSE_BUTTON_WHEEL_LEFT or event.button_index == MOUSE_BUTTON_WHEEL_RIGHT:
		return
	_voice.push_to_talk_key = 0
	_voice.push_to_talk_mouse = event.button_index
	_voice.push_to_talk_ctrl = event.ctrl_pressed
	_voice.push_to_talk_shift = event.shift_pressed
	_voice.push_to_talk_alt = event.alt_pressed
	_voice.save()
	_capturing = false
	_refresh_talk_key()
	talk_key_changed.emit()
	get_viewport().set_input_as_handled()


func _on_noise_gate(value: bool) -> void:
	_voice.noise_gate = value
	_voice.save()
	if _calls != null:
		_calls.set_noise_gate(value)


func _toggle_monitor() -> void:
	if _calls == null:
		return
	_calls.set_monitoring(not _calls.monitoring)
	_refresh_monitor_button()


func _refresh_monitor_button() -> void:
	var on := _calls != null and _calls.monitoring
	_monitor_button.text = "Stop test" if on else "Test microphone"
	_monitor_button.tooltip_text = "Stop the playback of your own voice" if on else "Play your own voice back"


func _on_mic_level(level: float) -> void:
	if not visible or _tab != Tab.VOICE:
		return
	_level = level


func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close_dialog()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if _capturing:
		_capture_key(event)
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE:
		close_dialog()
		get_viewport().set_input_as_handled()
