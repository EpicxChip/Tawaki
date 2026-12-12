class_name Style
extends RefCounted

## Colors and small widget helpers for the whole interface.

static var RAIL := Color("#1e1f22")
static var SIDEBAR := Color("#2b2d31")
static var SIDEBAR_HOVER := Color("#35373c")
static var SIDEBAR_ACTIVE := Color("#404249")
static var PANEL := Color("#232428")
static var CHAT := Color("#313338")
static var INPUT := Color("#383a40")
static var DIVIDER := Color("#26272b")
static var DIVIDER_SOFT := Color("#3f4147")
static var TEXT := Color("#dbdee1")
static var TEXT_BRIGHT := Color("#f2f3f5")
static var MUTED := Color("#949ba4")
static var FAINT := Color("#80848e")
static var ICON := Color("#b5bac1")
static var ACCENT := Color("#5865f2")
static var ACCENT_HOVER := Color("#4752c4")
static var ACCENT_PRESSED := Color("#3c47b8")
static var GREEN := Color("#23a55a")
static var RED := Color("#f23f43")
static var CIRCLE := Color("#41434a")

static var _bold: FontVariation


## A slightly heavier version of the default font, used for names and headers.
static func bold() -> FontVariation:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = ThemeDB.fallback_font
		_bold.variation_embolden = 0.65
	return _bold


static func font(is_bold: bool = false) -> Font:
	return bold() if is_bold else ThemeDB.fallback_font


static func status_color(status: String) -> Color:
	match status:
		"online":
			return GREEN
		"idle":
			return Color("#f0b232")
		"dnd":
			return RED
		_:
			return FAINT


static func box(bg: Color, radius: int = 0, pad_h: int = 0, pad_v: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	return s


static func outlined(bg: Color, radius: int, border: Color, pad_h: int = 10, pad_v: int = 6) -> StyleBoxFlat:
	var s := box(bg, radius, pad_h, pad_v)
	s.border_color = border
	s.border_width_left = 1
	s.border_width_right = 1
	s.border_width_top = 1
	s.border_width_bottom = 1
	return s


static func label(text: String, size: int = 15, col = null, is_bold: bool = false, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(is_bold))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col if col is Color else TEXT)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func spacer(expand: bool = true) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if expand:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


static func vspace(height: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func hline(col = null) -> ColorRect:
	var r := ColorRect.new()
	r.color = col if col is Color else DIVIDER
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func field(placeholder: String, value: String = "", width: int = 0) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.text = value
	e.custom_minimum_size = Vector2(width, 36)
	e.add_theme_stylebox_override("normal", box(INPUT, 5, 10, 6))
	e.add_theme_stylebox_override("focus", outlined(INPUT, 5, ACCENT))
	e.add_theme_color_override("font_color", TEXT)
	e.add_theme_color_override("font_placeholder_color", FAINT)
	e.add_theme_color_override("caret_color", TEXT_BRIGHT)
	e.add_theme_font_size_override("font_size", 14)
	e.add_theme_constant_override("minimum_character_width", 1)
	return e


static func primary_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 36)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", box(ACCENT, 5, 14, 8))
	b.add_theme_stylebox_override("hover", box(ACCENT_HOVER, 5, 14, 8))
	b.add_theme_stylebox_override("pressed", box(ACCENT_PRESSED, 5, 14, 8))
	b.add_theme_stylebox_override("disabled", box(Color("#3a3d45"), 5, 14, 8))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.4))
	b.add_theme_font_override("font", bold())
	b.add_theme_font_size_override("font_size", 14)
	return b


static func danger_button(text: String) -> Button:
	var b := primary_button(text)
	b.add_theme_stylebox_override("normal", box(RED, 5, 14, 8))
	b.add_theme_stylebox_override("hover", box(Color("#c92a2f"), 5, 14, 8))
	b.add_theme_stylebox_override("pressed", box(Color("#a51f1f"), 5, 14, 8))
	return b


static func text_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 32)
	b.focus_mode = Control.FOCUS_NONE
	# Every state keeps the same padding, so the text never gets cut on hover.
	b.add_theme_stylebox_override("normal", box(Color(0, 0, 0, 0), 4, 8, 4))
	b.add_theme_stylebox_override("hover", box(SIDEBAR_HOVER, 4, 8, 4))
	b.add_theme_stylebox_override("pressed", box(SIDEBAR_ACTIVE, 4, 8, 4))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", MUTED)
	b.add_theme_color_override("font_hover_color", TEXT_BRIGHT)
	b.add_theme_font_override("font", bold())
	b.add_theme_font_size_override("font_size", 13)
	return b
