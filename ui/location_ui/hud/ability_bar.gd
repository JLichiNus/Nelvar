class_name NelvarAbilityBar
extends Control
## The player's four abilities as squares in a row, boxed like every HUD widget
## (NelvarHudStyle: dark edge, white frame, glass), each with
## its key over it (NelvarInputLabels).
## An ability on cooldown darkens and shows the whole seconds left in the
## middle; one in use (flight in the air) is dark without a number.

const ART_PIXEL := NelvarUiStyle.ART_PIXEL
## Ability id (see NelvarPlayer.ability_cooldown_left) and its icon.
const ICONS := {
	&"primary": preload("res://assets/textures/ui/ability_primary.png"),
	&"wave": preload("res://assets/textures/ui/ability_wave.png"),
	&"flight": preload("res://assets/textures/ui/ability_flight.png"),
	&"compression": preload("res://assets/textures/ui/ability_compression.png"),
	&"swipe": preload("res://assets/textures/ui/ability_swipe.png"),
	&"brand": preload("res://assets/textures/ui/ability_brand.png"),
	&"dash": preload("res://assets/textures/ui/ability_dash.png"),
	&"exodus": preload("res://assets/textures/ui/ability_exodus.png"),
	&"hammer": preload("res://assets/textures/ui/ability_hammer.png"),
	&"spikes": preload("res://assets/textures/ui/ability_spikes.png"),
	&"roots": preload("res://assets/textures/ui/ability_roots.png"),
	&"palisade": preload("res://assets/textures/ui/ability_palisade.png"),
	&"slash": preload("res://assets/textures/ui/ability_slash.png"),
	&"spin": preload("res://assets/textures/ui/ability_spin.png"),
	&"slide": preload("res://assets/textures/ui/ability_slide.png"),
	&"tomb": preload("res://assets/textures/ui/ability_tomb.png"),
}
## Icons are 24x24 art pixels, stored already scaled by ICON_SCALE
## (see tools/gen_ui.py) and drawn 1:1.
const ICON_SCALE := 2.0
const ICON_SIZE := 24.0 * ICON_SCALE
## One square: frame + one-pixel gap (UI art pixels) around the icon.
const SQUARE := ICON_SIZE + ART_PIXEL * 4.0
const GAP := 12.0
const FONT_SIZE := NelvarHudStyle.BIG
## The key over a square: 2x the 11 px bitmap font, as on NelvarAbilitySlot.
const KEY_FONT_SIZE := NelvarHudStyle.SMALL
## The key row's height over the squares (the 2x font's line and the gap to the squares).
const KEY_ROW := 24.0
const KEY_COLOR := NelvarUiStyle.IDLE_TEXT

@export var player: NelvarPlayer
@export var frame_color := Color.WHITE
@export var back_color := NelvarHudStyle.BACK
@export var dim_color := Color(0.3, 0.3, 0.36)
@export var text_color := Color.WHITE

## Last drawn state per ability: -1 ready, 0 dark without a number, n seconds.
var _shown: Array[int] = []
var _abilities: Array[StringName] = []
## The key of each ability, read once (NelvarInputLabels.ability_key).
var _keys: Array[String] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if player == null:
		push_warning("Панели способностей не назначен игрок.")
		hide()
		set_process(false)
		return
	_abilities = player.abilities()
	custom_minimum_size = Vector2(SQUARE * _abilities.size() + GAP * maxi(_abilities.size() - 1, 0),
		SQUARE + KEY_ROW)
	size = custom_minimum_size
	_shown.resize(_abilities.size())
	_shown.fill(-1)
	for i in _abilities.size():
		_keys.append(NelvarInputLabels.ability_key(i))
	for ability in _abilities:
		if not ICONS.has(ability):
			push_warning("У способности %s нет иконки на панели способностей." % ability)
			hide()
			set_process(false)
			return


func _process(_delta: float) -> void:
	var changed := false
	for i in _abilities.size():
		var state := _state(_abilities[i])
		if state != _shown[i]:
			_shown[i] = state
			changed = true
	if changed:
		queue_redraw()


func _state(ability: StringName) -> int:
	if player.is_ability_active(ability):
		return 0
	var left := player.ability_cooldown_left(ability)
	return ceili(left) if left > 0.0 else -1


func _draw() -> void:
	var font := get_theme_font("font", "Label")
	for i in _abilities.size():
		var rect := Rect2(Vector2((SQUARE + GAP) * i, KEY_ROW), Vector2(SQUARE, SQUARE))
		NelvarHudStyle.draw_box(self, rect, frame_color, back_color)
		var state := _shown[i]
		var icon_rect := rect.grow(-ART_PIXEL * 2.0)
		draw_texture_rect(ICONS[_abilities[i]], icon_rect, false, Color.WHITE if state < 0 else dim_color)
		if state > 0:
			var text := str(state)
			var baseline := rect.get_center().y \
				+ (font.get_ascent(FONT_SIZE) - font.get_descent(FONT_SIZE)) / 2.0
			var origin := Vector2(rect.position.x, baseline)
			# One-pixel dark shadow, as on the HP bar.
			draw_string(font, origin + Vector2(0.0, ART_PIXEL), text, HORIZONTAL_ALIGNMENT_CENTER,
				SQUARE, FONT_SIZE, Color(0.0, 0.0, 0.0, 0.6))
			draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, SQUARE, FONT_SIZE, text_color)
		_draw_key(font, rect, _keys[i])


## The ability's key over its square, edged dark so it reads over snow and clouds.
func _draw_key(font: Font, square: Rect2, key: String) -> void:
	if key.is_empty():
		return
	var origin := Vector2(square.position.x, font.get_ascent(KEY_FONT_SIZE))
	NelvarHudStyle.draw_text(self, font, origin, key, KEY_FONT_SIZE, KEY_COLOR, HORIZONTAL_ALIGNMENT_CENTER,
		SQUARE)
