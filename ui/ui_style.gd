class_name NelvarUiStyle
extends RefCounted
## The menus' one look: the palette every panel shares, and the theme's pixel button
## plates lit in a reality's accent (main menu, Wanderer choice, pause menu, run summary).
##
## The UI is pixel art drawn at 3x: sizes and positions step by whole art pixels.
## Only the focused button is lit (hovering takes focus), so the mouse and the keyboard
## never light up two buttons; a lit button's text turns white, an idle one's dim.

const ART_PIXEL := 3.0
## The bitmap font (11 px) at 3x: titles and numbers; at 2x: everything else. Other
## sizes blur its pixels.
const BIG := 33
const SMALL := 22
## The bitmap font's own pixel height: a size over it is the text's pixel scale.
const FONT_HEIGHT := 11
## The theme's text: warm off-white.
const TEXT := Color(0.93, 0.9, 0.8)
## Frames, captions and other quiet text.
const DIM := Color(0.62, 0.58, 0.54)
## A button's text while it is not lit; also key captions.
const IDLE_TEXT := Color(0.78, 0.78, 0.78)
## Dark glass behind boxes and fields.
const BACK := Color(0.05, 0.06, 0.08, 0.75)
## A pressed plate is the accent this much darker.
const PRESSED_DARKEN := 0.2
## A button's text in its own Label (main menu, Wanderer slots): this far from the
## frame's left edge, one art pixel further right while lit.
const TEXT_INSET := 24.0
const TEXT_SLIDE := 3.0


## The theme's highlighted plate of `button`, tinted `accent`.
static func lit_plate(button: Control, accent: Color) -> StyleBox:
	return _tinted(button, &"hover", accent)


## The theme's pressed plate of `button`, tinted a darker `accent`.
static func pressed_plate(button: Control, accent: Color) -> StyleBox:
	return _tinted(button, &"pressed", accent.darkened(PRESSED_DARKEN))


## No focus frame (the lit plate shows focus for mouse and keyboard alike) and the
## pressed plate while held.
static func prepare_button(button: Button, pressed: StyleBox) -> void:
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)


## Lights `button` (its own text) or puts it out: the lit or idle plate, white or dim
## text. A held button's text is always `lit_text`.
static func light_button(button: Button, lit: bool, idle_plate: StyleBox, lit_plate: StyleBox,
		idle_text := IDLE_TEXT, lit_text := Color.WHITE) -> void:
	var look := lit_plate if lit else idle_plate
	button.add_theme_stylebox_override("normal", look)
	button.add_theme_stylebox_override("hover", look)
	var text := lit_text if lit else idle_text
	for state in ["font_color", "font_focus_color", "font_hover_color"]:
		button.add_theme_color_override(state, text)
	for state in ["font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, lit_text)


## Puts the text of `button` into a Label of its own, so the lit text can slide one art
## pixel without moving the frame; in `font` (a reality's own) if given, else the theme's.
static func make_button_label(button: Button, font: Font, font_size: int) -> Label:
	var label := Label.new()
	label.text = button.text
	button.text = ""
	if font != null:
		label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	# Like the theme's buttons: no shadow under the text.
	label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.offset_left = TEXT_INSET
	button.add_child(label)
	return label


## As tall as a line of the theme's font plus the frame's padding, whatever font its
## label is in: every such button is as tall as the others. The button must be in the
## tree (its theme resolved).
static func fit_button_height(button: Button, font_size: int) -> void:
	var padding := button.get_theme_stylebox("normal").get_minimum_size().y
	button.custom_minimum_size.y = ceilf(button.get_theme_font("font").get_height(font_size)) + padding


## The Label of make_button_label lit (white, slid right) or idle.
static func light_label(label: Label, lit: bool) -> void:
	label.add_theme_color_override("font_color", Color.WHITE if lit else IDLE_TEXT)
	label.offset_left = TEXT_INSET + (TEXT_SLIDE if lit else 0.0)


## Where `value` is between `from` and `to`, 0..1: one stage of a staggered animation.
static func phase(value: float, from: float, to: float) -> float:
	return clampf((value - from) / (to - from), 0.0, 1.0)


## Cubic ease-out: a fast start and a soft landing.
static func ease_out(x: float) -> float:
	return 1.0 - pow(1.0 - x, 3.0)


static func _tinted(button: Control, state: StringName, tint: Color) -> StyleBox:
	var plate: StyleBox = button.get_theme_stylebox(state).duplicate()
	if plate is StyleBoxTexture:
		(plate as StyleBoxTexture).modulate_color = tint
	return plate
