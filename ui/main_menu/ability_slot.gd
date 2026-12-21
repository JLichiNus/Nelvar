class_name NelvarAbilitySlot
extends Button
## One ability on the Wanderer choice (NelvarWandererPanel): its icon in a square framed as
## on the HUD's ability bar (NelvarAbilityBar), its key under it. Pointed at or focused, the
## frame lights in the Wanderer's accent and the panel shows the ability's description in
## the hint frame. A Button so the menu's hover and click sounds and the keyboard find it.

const ART_PIXEL := NelvarUiStyle.ART_PIXEL
const SQUARE := NelvarAbilityBar.SQUARE
const KEY_FONT_SIZE := NelvarUiStyle.SMALL
const KEY_GAP := 6.0
const BACK := NelvarUiStyle.BACK
const FRAME := NelvarUiStyle.DIM
const KEY_COLOR := NelvarUiStyle.IDLE_TEXT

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
	NelvarHudStyle.draw_box(self, rect, accent if is_lit() else FRAME, BACK)
	if ability.icon != null:
		draw_texture_rect(ability.icon, rect.grow(-ART_PIXEL * 2.0), false)
	var font := get_theme_font("font", "Label")
	var baseline := SQUARE + KEY_GAP + font.get_ascent(KEY_FONT_SIZE)
	draw_string(font, Vector2(0.0, baseline), ability.key_label(), HORIZONTAL_ALIGNMENT_CENTER, size.x,
		KEY_FONT_SIZE, Color.WHITE if is_lit() else KEY_COLOR)
