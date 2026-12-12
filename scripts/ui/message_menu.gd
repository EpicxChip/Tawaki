class_name MessageMenu
extends PanelContainer

## Small menu on a message: reply, copy the text or delete the message.

signal reply_pressed
signal copy_pressed
signal delete_pressed

var _delete: Button


func _init() -> void:
	visible = false
	custom_minimum_size = Vector2(150, 0)
	var sb := Style.outlined(Style.PANEL, 8, Style.DIVIDER_SOFT, 6, 6)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 8
	add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	add_child(v)
	_item(v, "Reply", reply_pressed)
	_item(v, "Copy text", copy_pressed)
	_delete = _item(v, "Delete", delete_pressed)
	_delete.add_theme_color_override("font_color", Style.RED)
	_delete.add_theme_color_override("font_hover_color", Style.RED)


func _item(parent: VBoxContainer, text: String, sig: Signal) -> Button:
	var b := Style.text_button(text)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 30)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func() -> void: sig.emit())
	parent.add_child(b)
	return b


## You can delete only your own messages.
func set_can_delete(value: bool) -> void:
	_delete.visible = value


func can_delete() -> bool:
	return _delete.visible
