class_name CustomizeDialog
extends Control

## Your name and your profile picture, in one place.

signal saved(person: String, image: Image, color: Color)

const DEFAULTS := [
	"res://assets/avatars/cat.png",
	"res://assets/avatars/fox.png",
	"res://assets/avatars/robot.png",
	"res://assets/avatars/cactus.png",
	"res://assets/avatars/whale.png",
]

var _name: LineEdit
var _preview: Avatar
var _status: Label
var _file: FileDialog
var _pending: Image = null
var _color := Color("#5865f2")
var _selected := 0
var _swatches: Array[Button] = []


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 30
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_dim_input)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 0)
	panel.add_theme_stylebox_override("panel", Style.box(Style.SIDEBAR, 10, 24, 20))
	center.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)

	var head := HBoxContainer.new()
	v.add_child(head)
	var title := Style.label("Profile", 20, Style.TEXT_BRIGHT, true)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	head.add_child(Style.spacer(true))
	var close := Style.text_button("X")
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.tooltip_text = "Close"
	close.pressed.connect(close_dialog)
	head.add_child(close)

	v.add_child(_caption("Your name"))
	_name = Style.field("Your name")
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.text_submitted.connect(func(_text: String) -> void: _on_save())
	v.add_child(_name)

	v.add_child(_caption("Favorite color"))
	var colors := HBoxContainer.new()
	colors.add_theme_constant_override("separation", 8)
	v.add_child(colors)
	for i in Avatar.PALETTE.size():
		colors.add_child(_swatch(i))

	v.add_child(Style.hline())

	v.add_child(Style.label("Profile picture", 15, Style.TEXT_BRIGHT, true))
	var current := HBoxContainer.new()
	current.add_theme_constant_override("separation", 14)
	v.add_child(current)

	_preview = Avatar.new()
	_preview.custom_minimum_size = Vector2(88, 88)
	_preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	current.add_child(_preview)

	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	current.add_child(right)

	var upload := Style.primary_button("Upload image...")
	upload.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	upload.pressed.connect(_on_upload)
	right.add_child(upload)

	var hint := Style.label("PNG, JPG or WebP. The picture is cropped to a square.", 12, Style.MUTED, false, true)
	right.add_child(hint)

	v.add_child(_caption("Default pictures"))
	var grid := HBoxContainer.new()
	grid.add_theme_constant_override("separation", 8)
	v.add_child(grid)
	for path in DEFAULTS:
		grid.add_child(_default_button(path))

	_status = Style.label("", 12, Style.RED, false, true)
	v.add_child(_status)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	bottom.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(bottom)

	var cancel := Style.text_button("Cancel")
	cancel.pressed.connect(close_dialog)
	bottom.add_child(cancel)

	var save := Style.primary_button("Save")
	save.pressed.connect(_on_save)
	bottom.add_child(save)

	_file = FileDialog.new()
	_file.use_native_dialog = true
	_file.access = FileDialog.ACCESS_FILESYSTEM
	_file.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file.title = "Choose a profile picture"
	_file.filters = PackedStringArray([
		"*.png ; PNG image",
		"*.jpg, *.jpeg ; JPEG image",
		"*.webp ; WebP image",
	])
	_file.size = Vector2i(760, 520)
	_file.file_selected.connect(_on_file_selected)
	add_child(_file)


func open(person: String, current: Texture2D = null, color := Color.TRANSPARENT) -> void:
	_name.text = person
	_preview.texture = current
	_pending = null
	_status.text = ""
	_color = color if color.a > 0.0 else Avatar.color_for(person)
	_selected = maxi(Avatar.PALETTE.find(_color), 0)
	_color = Avatar.PALETTE[_selected]
	_preview.tint = _color
	for i in _swatches.size():
		_paint_swatch(i)
	visible = true
	_name.grab_focus()
	_name.select_all()


func close_dialog() -> void:
	_file.hide()
	_pending = null
	visible = false


func show_error(text: String) -> void:
	_status.text = text


func _caption(text: String) -> Label:
	return Style.label(text.to_upper(), 11, Style.MUTED, true)


func _swatch(index: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(30, 30)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.tooltip_text = "Name color #%s" % Avatar.PALETTE[index].to_html(false)
	b.pressed.connect(func() -> void: _pick_color(index))
	_swatches.append(b)
	_paint_swatch(index)
	return b


func _paint_swatch(index: int) -> void:
	if index < 0 or index >= _swatches.size():
		return
	var b := _swatches[index]
	var c := Avatar.PALETTE[index]
	var normal := Style.box(c, 15)
	var hover := Style.box(c.lightened(0.15), 15)
	if index == _selected:
		normal.border_color = Color.WHITE
		normal.set_border_width_all(2)
		hover.border_color = Color.WHITE
		hover.set_border_width_all(2)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _pick_color(index: int) -> void:
	var old := _selected
	_selected = index
	_color = Avatar.PALETTE[index]
	_preview.tint = _color
	_paint_swatch(old)
	_paint_swatch(index)
	_status.text = ""


func _default_button(path: String) -> Control:
	var b := Button.new()
	b.icon = load(path) as Texture2D
	b.expand_icon = true
	b.custom_minimum_size = Vector2(66, 66)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.tooltip_text = path.get_file().get_basename().capitalize()
	b.add_theme_stylebox_override("normal", Style.box(Style.INPUT, 6, 4, 4))
	b.add_theme_stylebox_override("hover", Style.box(Style.SIDEBAR_ACTIVE, 6, 4, 4))
	b.add_theme_stylebox_override("pressed", Style.box(Style.INPUT, 6, 4, 4))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(_pick_default.bind(path))
	return b


func _pick_default(path: String) -> void:
	var tex := load(path) as Texture2D
	if tex == null:
		show_error("Could not load that picture.")
		return
	_pending = tex.get_image()
	_preview.texture = tex
	_status.text = ""


func _on_upload() -> void:
	_file.popup_centered()


func _on_file_selected(path: String) -> void:
	var img := Image.new()
	if img.load(path) != OK:
		show_error("Could not open that file. Try a PNG or JPG image.")
		return
	_set_pending(img)


func _set_pending(img: Image) -> void:
	if img == null or img.get_width() == 0 or img.get_height() == 0:
		show_error("Could not read that image.")
		return
	_pending = img
	_preview.texture = ImageTexture.create_from_image(img)
	_status.text = ""


func _on_save() -> void:
	var person := _name.text.strip_edges()
	if person == "":
		show_error("Enter your name first.")
		_name.grab_focus()
		return
	var image := _pending
	_pending = null
	visible = false
	_file.hide()
	saved.emit(person, image, _color)


func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close_dialog()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and not _file.visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close_dialog()
		get_viewport().set_input_as_handled()
