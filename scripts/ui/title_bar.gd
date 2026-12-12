class_name TitleBar
extends PanelContainer

## Custom title bar for the window. It drags the window and holds the window buttons.

signal minimize_pressed
signal maximize_pressed
signal close_pressed
signal update_pressed

const HEIGHT := 36
const BUTTON := 26

var _version_label: Label
var _update_button: Button
var _unread: Label
var _unread_pill: PanelContainer


class Glyph extends Control:
	enum Kind { MINIMIZE, MAXIMIZE, CLOSE }
	var kind := Kind.MINIMIZE
	var color := Color.WHITE

	func _init(icon_kind: int, icon_color: Color) -> void:
		kind = icon_kind
		color = icon_color
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		match kind:
			Kind.MINIMIZE:
				draw_line(c + Vector2(-4, 0), c + Vector2(4, 0), color, 1.5, true)
			Kind.MAXIMIZE:
				draw_rect(Rect2(c + Vector2(-3.5, -3.5), Vector2(7, 7)), color, false, 1.5, true)
			Kind.CLOSE:
				draw_line(c + Vector2(-3.5, -3.5), c + Vector2(3.5, 3.5), color, 1.5, true)
				draw_line(c + Vector2(3.5, -3.5), c + Vector2(-3.5, 3.5), color, 1.5, true)


func _init() -> void:
	custom_minimum_size = Vector2(0, HEIGHT)
	add_theme_stylebox_override("panel", Style.box(Style.RAIL))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.gui_input.connect(_on_row_input)
	add_child(row)

	var lead := Control.new()
	lead.custom_minimum_size = Vector2(8, 0)
	lead.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lead)

	var mark := PanelContainer.new()
	mark.custom_minimum_size = Vector2(18, 18)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.add_theme_stylebox_override("panel", Style.box(Style.ACCENT, 4))
	mark.add_child(Icon.make(Icon.Kind.PENGUIN, Color.WHITE, 13.0))
	row.add_child(mark)

	var name_label := Style.label(AppInfo.NAME, 13, Style.TEXT_BRIGHT, true)
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name_label)

	_version_label = Style.label("v" + AppInfo.VERSION, 11, Style.FAINT)
	_version_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_version_label.tooltip_text = "You run version %s. GitHub has %s." % [AppInfo.VERSION, AppInfo.RELEASES_URL]
	_version_label.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(_version_label)

	row.add_child(Style.spacer(true))

	var updates := HBoxContainer.new()
	updates.add_theme_constant_override("separation", 8)
	row.add_child(updates)

	# Messages the user has not read, so the window shows them when it is hidden.
	_unread_pill = PanelContainer.new()
	_unread_pill.visible = false
	_unread_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_unread_pill.add_theme_stylebox_override("panel", Style.box(Style.RED, 9, 7, 2))
	updates.add_child(_unread_pill)
	_unread = Style.label("", 11, Color.WHITE, true)
	_unread_pill.add_child(_unread)

	_update_button = Button.new()
	_update_button.visible = false
	_update_button.focus_mode = Control.FOCUS_NONE
	_update_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_update_button.add_theme_stylebox_override("normal", Style.box(Style.GREEN, 5, 10, 4))
	_update_button.add_theme_stylebox_override("hover", Style.box(Color("#1e8f4e"), 5, 10, 4))
	_update_button.add_theme_stylebox_override("pressed", Style.box(Color("#187a42"), 5, 10, 4))
	_update_button.add_theme_stylebox_override("disabled", Style.box(Color("#2f5c42"), 5, 10, 4))
	_update_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_update_button.add_theme_color_override("font_color", Color.WHITE)
	_update_button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.6))
	_update_button.add_theme_font_override("font", Style.bold())
	_update_button.add_theme_font_size_override("font_size", 12)
	_update_button.pressed.connect(func() -> void: update_pressed.emit())
	updates.add_child(_update_button)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 2)
	row.add_child(buttons)

	var minimize := _window_button(Glyph.Kind.MINIMIZE, "Minimize", Color(1, 1, 1, 0.12))
	minimize.pressed.connect(func() -> void: minimize_pressed.emit())
	buttons.add_child(minimize)

	var maximize := _window_button(Glyph.Kind.MAXIMIZE, "Maximize", Color(1, 1, 1, 0.12))
	maximize.pressed.connect(func() -> void: maximize_pressed.emit())
	buttons.add_child(maximize)

	var close := _window_button(Glyph.Kind.CLOSE, "Close to tray", Style.RED, Color("#b32d31"))
	close.pressed.connect(func() -> void: close_pressed.emit())
	buttons.add_child(close)

	var tail := Control.new()
	tail.custom_minimum_size = Vector2(8, 0)
	tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(tail)


func _window_button(glyph_kind: int, tooltip: String, hover: Color, pressed: Color = Color(1, 1, 1, 0.18)) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(BUTTON, BUTTON)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.tooltip_text = tooltip
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", Style.box(Color(0, 0, 0, 0), 5))
	b.add_theme_stylebox_override("hover", Style.box(hover, 5))
	b.add_theme_stylebox_override("pressed", Style.box(pressed, 5))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var g := Glyph.new(glyph_kind, Style.MUTED)
	g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(g)
	b.mouse_entered.connect(func() -> void: g.color = Color.WHITE)
	b.mouse_exited.connect(func() -> void: g.color = Style.MUTED)
	return b


## Count the messages the user has not read, or hide the badge at 0.
func set_unread(count: int) -> void:
	_unread_pill.visible = count > 0
	_unread.text = str(count) if count > 0 else ""
	_unread_pill.tooltip_text = "%d messages to read" % count


## Show the update button with the version GitHub has.
func show_update(version: String) -> void:
	_update_button.text = "Update to v%s" % version
	_update_button.tooltip_text = "Download version %s and start the app again." % version
	_update_button.disabled = false
	_update_button.visible = true


func set_update_text(text: String) -> void:
	_update_button.text = text


func set_update_busy(busy: bool) -> void:
	_update_button.disabled = busy


## A press on the empty part of the bar moves the window.
func _on_row_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		DisplayServer.window_start_drag()
		accept_event()
