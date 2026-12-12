class_name UpdatePanel
extends Control

## Shows the release notes from GitHub while the app downloads the new version.

const CARD_W := 560
const NOTES_H := 210

var _title: Label
var _sub: Label
var _notes: Label
var _status: Label
var _bar: ProgressBar
var _card: PanelContainer


## A narrow screen, such as a phone, keeps the window inside the screen.
func fit(width: float) -> void:
	_card.custom_minimum_size.x = clampf(width - 24.0, 260.0, CARD_W)


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 34
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_dim_input)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(CARD_W, 0)
	_card.add_theme_stylebox_override("panel", Style.box(Style.SIDEBAR, 10))
	center.add_child(_card)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 20)
	pad.add_theme_constant_override("margin_right", 20)
	pad.add_theme_constant_override("margin_top", 18)
	pad.add_theme_constant_override("margin_bottom", 18)
	_card.add_child(pad)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pad.add_child(v)

	_title = Style.label("Update", 20, Style.TEXT_BRIGHT, true)
	v.add_child(_title)
	_sub = Style.label("", 13, Style.MUTED, false, true)
	v.add_child(_sub)

	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(0, NOTES_H)
	frame.add_theme_stylebox_override("panel", Style.box(Style.PANEL, 6, 12, 10))
	v.add_child(frame)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(scroll)

	_notes = Style.label("", 13, Style.TEXT, false, true)
	_notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_notes)

	_status = Style.label("", 12, Style.MUTED, false, true)
	v.add_child(_status)

	_bar = ProgressBar.new()
	_bar.max_value = 100.0
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 8)
	_bar.add_theme_stylebox_override("background", Style.box(Style.INPUT, 4))
	_bar.add_theme_stylebox_override("fill", Style.box(Style.ACCENT, 4))
	v.add_child(_bar)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	v.add_child(foot)
	foot.add_child(Style.spacer(true))
	var hide := Style.primary_button("Hide")
	hide.pressed.connect(close_panel)
	foot.add_child(hide)


func open(version: String, notes: String) -> void:
	_title.text = "Update to v%s" % version
	_sub.text = "You have v%s. The app downloads the new file, then starts again." % AppInfo.VERSION
	var text := plain(notes)
	_notes.text = text if text != "" else "No notes for this version. The releases page shows the list of changes."
	_status.text = "Starting the download ..."
	_status.add_theme_color_override("font_color", Style.MUTED)
	_bar.value = 0.0
	visible = true


func close_panel() -> void:
	visible = false


func show_progress(received: int, total: int) -> void:
	if total <= 0:
		_bar.value = 0.0
		_status.text = "Downloading %s ..." % _mb(received)
	elif received >= total:
		_bar.value = 100.0
		_status.text = "Download done. The app starts again in a moment."
	else:
		_bar.value = 100.0 * float(received) / float(total)
		_status.text = "Downloading %s of %s ..." % [_mb(received), _mb(total)]


## A message instead of the progress bar, such as the browser that opens the
## APK on Android.
func show_note(text: String) -> void:
	_bar.value = 0.0
	_status.text = text
	_status.add_theme_color_override("font_color", Style.GREEN)


func show_error(text: String) -> void:
	_bar.value = 0.0
	_status.text = text
	_status.add_theme_color_override("font_color", Style.RED)


## The notes use the GitHub markdown. The window shows simple text.
static func plain(markdown: String) -> String:
	var lines: Array[String] = []
	for raw in markdown.replace("\r\n", "\n").split("\n"):
		var line := raw.strip_edges(false, true)
		if line.begins_with("### "):
			line = line.substr(4)
		elif line.begins_with("## "):
			line = line.substr(3)
		elif line.begins_with("# "):
			line = line.substr(2)
		line = line.replace("**", "").replace("`", "")
		if line.begins_with("- ") or line.begins_with("* "):
			line = "• " + line.substr(2)
		lines.append(line)
	return "\n".join(lines).strip_edges()


func _mb(bytes: int) -> String:
	return "%d MB" % maxi(bytes / 1048576, 1)


func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close_panel()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close_panel()
		get_viewport().set_input_as_handled()
