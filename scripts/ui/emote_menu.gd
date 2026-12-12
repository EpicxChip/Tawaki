class_name EmoteMenu
extends PanelContainer

## Small picture grid of the chat emotes. Click one to add it to the message.

signal picked(emote_name: String)

const COLUMNS := 5


func _init() -> void:
	visible = false
	custom_minimum_size = Vector2(286, 0)
	var sb := Style.outlined(Style.PANEL, 8, Style.DIVIDER_SOFT, 10, 10)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 8
	add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)

	var title := Style.label("Emotes", 12, Style.MUTED, true)
	v.add_child(title)

	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 4)
	v.add_child(grid)

	for emote_name in Emotes.names():
		grid.add_child(_cell(String(emote_name)))


func _cell(emote_name: String) -> Control:
	var cell := VBoxContainer.new()
	cell.add_theme_constant_override("separation", 1)

	var b := Button.new()
	b.custom_minimum_size = Vector2(48, 48)
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = ":%s:" % emote_name
	b.add_theme_stylebox_override("normal", Style.box(Color(0, 0, 0, 0), 8))
	b.add_theme_stylebox_override("hover", Style.box(Style.SIDEBAR_HOVER, 8))
	b.add_theme_stylebox_override("pressed", Style.box(Style.SIDEBAR_ACTIVE, 8))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(_pick.bind(emote_name))
	cell.add_child(b)

	var pic := TextureRect.new()
	pic.texture = Emotes.texture(emote_name)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 5)
	b.add_child(pic)

	var l := Style.label(emote_name, 10, Style.FAINT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.add_child(l)
	return cell


func _pick(emote_name: String) -> void:
	picked.emit(emote_name)
