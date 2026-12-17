class_name NelvarIntoleranceBar
extends Control
## The reality's intolerance (NelvarRejection, GDD §7.1) in the bottom right corner, under
## the adaptation meter: a lying bar with square corners the Void pours into from the left
## (intolerance_bar.gdshader), no number. Over it the caption «Отторжение» and, right of
## it, one square per Rejection already gone through, in the colour of the reality left
## behind. When the reality tears the bar beats, faster and faster, and its frame breaks.
## Held at a living mini-boss's cap it glows slowly and evenly instead (CAP_GLOW).
##
## As wide as the HP bar across the screen (the HUD's bottom row). Sizes are whole art
## pixels (the UI is drawn at 3x).

const SHADER := preload("res://ui/location_ui/hud/intolerance_bar.gdshader")
const ART_PIXEL := 3.0
## The bar, its frame included, in art pixels: as wide as the HP bar.
const WIDTH := 103
const HEIGHT := 9
## Art pixels round the bar for its dark edge and its glow.
const MARGIN := 3
## The frame's distance from the screen's right and bottom edges, in screen pixels.
const INSET := 24.0
## The caption's row over the bar (2x font), and its space to the bar's edge.
const CAPTION := "Отторжение"
const CAPTION_ROW := 27.0
## A reality gone through: a square this many art pixels, this far apart, after the caption.
const SQUARE := 3
const SQUARE_GAP := 2
const CAPTION_GAP := 3
const EDGE := Color(0.02, 0.03, 0.05, 0.88)
## Seconds the newest square flares on the map the Rejection brought the Wanderer to.
const GREET_TIME := 1.6
## At the cap: the bar's slow glow (its strength, beats a second).
const CAP_GLOW := 0.22
const CAP_RATE := 0.6

var rejection: NelvarRejection
var state: NelvarRejectionState

var _capsule: ColorRect
var _material: ShaderMaterial
var _time := 0.0
## 1 → 0 while the newest square flares.
var _greet := 0.0
var _colors: Array[Color] = []


## The space it takes over the screen's bottom edge, its caption included (the adaptation
## meter stands over it).
static func height_on_screen() -> float:
	return INSET + HEIGHT * ART_PIXEL + CAPTION_ROW


func bind(on_map: NelvarRejection, run_state: NelvarRejectionState) -> void:
	rejection = on_map
	state = run_state


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_capsule = ColorRect.new()
	_capsule.name = "Capsule"
	_capsule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cells := Vector2(WIDTH + MARGIN * 2, HEIGHT + MARGIN * 2)
	_capsule.size = cells * ART_PIXEL
	_capsule.position = Vector2(0.0, CAPTION_ROW - MARGIN * ART_PIXEL)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"cells", cells)
	_material.set_shader_parameter(&"margin", float(MARGIN))
	_capsule.material = _material
	add_child(_capsule)
	for id in state.passed:
		_colors.append(_reality_color(id))
	# Anchored to the bottom right corner; the frame INSET from both edges.
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_right = -INSET + MARGIN * ART_PIXEL
	offset_left = offset_right - cells.x * ART_PIXEL
	offset_bottom = -INSET + MARGIN * ART_PIXEL
	offset_top = offset_bottom - _capsule.position.y - cells.y * ART_PIXEL
	if state.fresh and not _colors.is_empty():
		state.fresh = false
		_greet = 1.0
	_update()


func _process(delta: float) -> void:
	_time += delta
	_greet = maxf(_greet - delta / GREET_TIME, 0.0)
	_update()
	if _greet > 0.0:
		queue_redraw()


func _update() -> void:
	var level := state.level / NelvarRejectionState.FULL
	_material.set_shader_parameter(&"level", level)
	_material.set_shader_parameter(&"time", _time)
	var rupture := rejection.rupture_progress() if rejection != null else 0.0
	_material.set_shader_parameter(&"rupture", rupture)
	_material.set_shader_parameter(&"beat", NelvarRifts.beat(rejection.rupture_time, rupture) if rupture > 0.0 else 0.0)
	# The capsule flashes once with the stripe, as the map comes in; at a mini-boss's cap
	# it glows slowly.
	var flash := maxf(_greet - 0.6, 0.0) * 1.2
	if rejection != null and rejection.is_capped():
		flash = maxf(flash, CAP_GLOW * (0.5 - 0.5 * cos(_time * TAU * CAP_RATE)))
	_material.set_shader_parameter(&"flash", flash)


func _draw() -> void:
	var font := get_theme_font("font", "Label")
	var x := MARGIN * ART_PIXEL
	var baseline := font.get_ascent(NelvarHudStyle.SMALL)
	NelvarHudStyle.draw_text(self, font, Vector2(x, baseline), CAPTION, NelvarHudStyle.SMALL, NelvarHudStyle.CAPTION)
	x = snappedf(x + font.get_string_size(CAPTION, HORIZONTAL_ALIGNMENT_LEFT, -1, NelvarHudStyle.SMALL).x,
		ART_PIXEL) + CAPTION_GAP * ART_PIXEL
	var side := SQUARE * ART_PIXEL
	var y := snappedf(baseline - font.get_ascent(NelvarHudStyle.SMALL) / 2.0 - side / 2.0 + ART_PIXEL, ART_PIXEL)
	for i in _colors.size():
		var square := Rect2(x, y, side, side)
		var color := _colors[i]
		if i == _colors.size() - 1 and _greet > 0.0:
			# The newest square comes in white-hot and bigger, then settles.
			var heat := _greet * _greet
			color = color.lerp(Color.WHITE, heat)
			square = square.grow(snappedf(heat * ART_PIXEL, ART_PIXEL))
		draw_rect(square.grow(ART_PIXEL), EDGE)
		draw_rect(square, color)
		x += (SQUARE + SQUARE_GAP) * ART_PIXEL


## The accent of the reality `id` (core/realities/<id>.tres), white if there is none.
static func _reality_color(id: StringName) -> Color:
	var path := "res://core/realities/%s.tres" % id
	var reality := load(path) as NelvarMenuElement if ResourceLoader.exists(path) else null
	return reality.accent if reality != null else Color.WHITE
