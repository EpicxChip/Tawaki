class_name NavRail
extends PanelContainer

## Narrow column on the far left: app mark, add connection, settings.

signal add_pressed
signal friends_pressed
signal settings_pressed

const WIDTH := 72


func _init() -> void:
	custom_minimum_size = Vector2(WIDTH, 0)
	add_theme_stylebox_override("panel", Style.box(Style.RAIL))

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", 12)
	m.add_theme_constant_override("margin_bottom", 12)
	add_child(m)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	m.add_child(v)

	var logo := PanelContainer.new()
	logo.custom_minimum_size = Vector2(48, 48)
	logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	logo.tooltip_text = AppInfo.NAME
	logo.add_theme_stylebox_override("panel", Style.box(Style.ACCENT, 16))
	logo.add_child(Icon.make(Icon.Kind.PENGUIN, Color.WHITE, 30.0))
	v.add_child(logo)

	v.add_child(_divider())

	var add_icon := Icon.make(Icon.Kind.PLUS, Style.GREEN, 22.0)
	var add := Button.new()
	add.custom_minimum_size = Vector2(48, 48)
	add.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add.tooltip_text = "Add a connection"
	add.focus_mode = Control.FOCUS_NONE
	add.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add.add_theme_stylebox_override("normal", Style.box(Color("#313338"), 24))
	add.add_theme_stylebox_override("hover", Style.box(Style.GREEN, 24))
	add.add_theme_stylebox_override("pressed", Style.box(Color("#1e8a4c"), 24))
	add.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	add.mouse_entered.connect(func() -> void: add_icon.color = Color.WHITE)
	add.mouse_exited.connect(func() -> void: add_icon.color = Style.GREEN)
	add.pressed.connect(func() -> void: add_pressed.emit())
	add_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add.add_child(add_icon)
	v.add_child(add)

	var people_icon := Icon.make(Icon.Kind.PEOPLE, Style.MUTED, 24.0)
	var people := Button.new()
	people.custom_minimum_size = Vector2(48, 40)
	people.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	people.tooltip_text = "Friends and your friend code"
	people.focus_mode = Control.FOCUS_NONE
	people.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	people.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	people.add_theme_stylebox_override("hover", Style.box(Style.SIDEBAR_HOVER, 6))
	people.add_theme_stylebox_override("pressed", Style.box(Style.SIDEBAR_ACTIVE, 6))
	people.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	people.mouse_entered.connect(func() -> void: people_icon.color = Color.WHITE)
	people.mouse_exited.connect(func() -> void: people_icon.color = Style.MUTED)
	people.pressed.connect(func() -> void: friends_pressed.emit())
	people_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	people.add_child(people_icon)
	v.add_child(people)

	var grow := Control.new()
	grow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(grow)

	var gear := Button.new()
	gear.custom_minimum_size = Vector2(40, 40)
	gear.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	gear.tooltip_text = "Settings"
	gear.focus_mode = Control.FOCUS_NONE
	gear.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	gear.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	gear.add_theme_stylebox_override("hover", Style.box(Style.SIDEBAR_HOVER, 6))
	gear.add_theme_stylebox_override("pressed", Style.box(Style.SIDEBAR_ACTIVE, 6))
	gear.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	gear.pressed.connect(func() -> void: settings_pressed.emit())
	var gear_icon := Icon.make(Icon.Kind.GEAR, Style.MUTED, 20.0)
	gear_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gear.add_child(gear_icon)
	v.add_child(gear)


func _divider() -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0, 9)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line := ColorRect.new()
	line.color = Style.SIDEBAR
	line.position = Vector2(16, 4)
	line.size = Vector2(40, 2)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(line)
	return holder
