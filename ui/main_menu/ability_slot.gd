class_name NelvarAbilitySlot
extends Button
## One ability on the Wanderer choice (NelvarWandererPanel): its icon in a square framed as
## on the HUD's ability bar (NelvarAbilityBar), its key under it. Pointed at or focused, the
## frame lights in the Wanderer's accent and the panel shows the ability's description in
## the hint frame. A Button so the menu's hover and click sounds and the keyboard find it.

const ART_PIXEL := 3.0
const SQUARE := NelvarAbilityBar.SQUARE
const KEY_FONT_SIZE := 22
const KEY_GAP := 6.0
const BACK := Color(0.05, 0.06, 0.08, 0.75)
const FRAME := Color(0.62, 0.58, 0.54)
const KEY_COLOR := Color(0.78, 0.78, 0.78)

var ability: NelvarAbilityInfo:
	set(value):
		ability = value
		queue_redraw()
## Frame of the lit slot: the chosen Wanderer's accent.
var accent := Color.WHITE:
	set(value):
		accent = value
		queue_redraw()


func _init() -> void:
	flat = true
	focus_mode = Control.FOCUS_ALL
	for style in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"]:
		add_theme_stylebox_override(style, StyleBoxEmpty.new())


func _ready() -> void:
	var font := get_theme_font("font", "Label")
	custom_minimum_size = Vector2(SQUARE, SQUARE + KEY_GAP + font.get_height(KEY_FONT_SIZE))
	for changed: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
		changed.connect(queue_redraw)


## Pointed at or focused.
func is_lit() -> bool:
	return has_focus() or is_hovered()


func _draw() -> void:
	if ability == null:
		return
	var rect := Rect2(Vector2((size.x - SQUARE) / 2.0, 0.0), Vector2(SQUARE, SQUARE))
	draw_rect(rect, BACK)
	draw_rect(rect.grow(-ART_PIXEL / 2.0), accent if is_lit() else FRAME, false, ART_PIXEL)
	if ability.icon != null:
		draw_texture_rect(ability.icon, rect.grow(-ART_PIXEL * 2.0), false)
	var font := get_theme_font("font", "Label")
	var baseline := SQUARE + KEY_GAP + font.get_ascent(KEY_FONT_SIZE)
	draw_string(font, Vector2(0.0, baseline), ability.key, HORIZONTAL_ALIGNMENT_CENTER, size.x,
		KEY_FONT_SIZE, Color.WHITE if is_lit() else KEY_COLOR)
