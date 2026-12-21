class_name NelvarHintBox
extends PanelContainer
## The hint of the settings row under the cursor or in focus, in its own
## frame beside the settings panel (main menu: right of the risen logo; pause
## menu: above the panel). Fades in when a row with a hint is pointed at and
## out when none is, so no empty frame hangs on screen.
##
## NelvarPanelMorph places it and drives `reveal`: it is the last thing to
## appear when the settings open and the first to go when they close.

const FADE_TIME := 0.12
## Room for this many lines by default, so the frame never changes height (`lines`).
const LINES := 2
const FONT_SIZE := NelvarUiStyle.SMALL
## A hint longer than `lines` at FONT_SIZE is set smaller, down to this, so it stays in
## its frame instead of growing it over what lies around (or off the screen).
const MIN_FONT_SIZE := 16
const FONT_STEP := 2
const TEXT_COLOR := NelvarUiStyle.TEXT
## Slides in from the right by this much while revealed (whole art pixels).
const SLIDE := 12.0
const ART_PIXEL := NelvarUiStyle.ART_PIXEL

## 0..1 from the settings animation.
var reveal := 0.0:
	set(value):
		reveal = value
		_update()

## Lines the frame has room for; an owner with longer hints (the Wanderer choice) sets
## more before laying the frame out.
var lines := LINES:
	set(value):
		lines = maxi(value, 1)
		if _label != null:
			_fit_height()
			_fit_font()

var _presence := 0.0
var _tween: Tween
var _home := Vector2.ZERO
var _label: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_label = Label.new()
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.add_theme_color_override("font_color", TEXT_COLOR)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	_fit_height()
	_update()


# In the tree: the theme's font and line spacing are known now.
func _fit_height() -> void:
	var font := _label.get_theme_font("font")
	var spacing := _label.get_theme_constant("line_spacing")
	_label.custom_minimum_size.y = font.get_height(FONT_SIZE) * lines + spacing * (lines - 1)


# The largest size, from FONT_SIZE down by FONT_STEP, at which the text takes no more
# than `lines` lines at the frame's width.
func _fit_font() -> void:
	var font := _label.get_theme_font("font")
	var width := _label.custom_minimum_size.x
	var font_size := FONT_SIZE
	if width > 0.0 and not _label.text.is_empty():
		while font_size > MIN_FONT_SIZE and _line_count(font, font_size, width) > lines:
			font_size -= FONT_STEP
	_label.add_theme_font_size_override("font_size", font_size)


func _line_count(font: Font, font_size: int, width: float) -> int:
	var paragraph := TextParagraph.new()
	paragraph.add_string(_label.text, font, font_size)
	paragraph.width = width
	paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND \
		| TextServer.BREAK_ADAPTIVE
	return paragraph.get_line_count()


## Height the frame needs for LINES of text; owners lay it out with this.
func frame_height() -> float:
	return _label.custom_minimum_size.y + get_theme_stylebox("panel").get_minimum_size().y


## Puts the frame in `rect` (global coordinates).
func place(rect: Rect2) -> void:
	_home = rect.position
	# The text wraps at the frame's width: a wrapping label is as tall as its
	# width makes it, and on its own it would start out 0 wide.
	var margins := get_theme_stylebox("panel").get_minimum_size()
	var width := maxf(rect.size.x - margins.x, 0.0)
	if not is_equal_approx(width, _label.custom_minimum_size.x):
		_label.custom_minimum_size.x = width
		_fit_font()
	size = rect.size
	_update()


func show_hint(text: String) -> void:
	if not text.is_empty():
		_label.text = text
		_fit_font()
	# An empty hint fades out with the last text still in the frame.
	_fade_to(0.0 if text.is_empty() else 1.0)


## No hint, at once (the settings are opening anew).
func clear() -> void:
	if _tween != null:
		_tween.kill()
	_presence = 0.0
	_label.text = ""
	_update()


func _fade_to(target: float) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_method(_set_presence, _presence, target, FADE_TIME * absf(target - _presence))


func _set_presence(value: float) -> void:
	_presence = value
	_update()


func _update() -> void:
	modulate.a = reveal * _presence
	visible = modulate.a > 0.0
	var slide := snappedf(SLIDE * (1.0 - reveal), ART_PIXEL)
	global_position = _home + Vector2(slide, 0.0)
