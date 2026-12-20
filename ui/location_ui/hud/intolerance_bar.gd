class_name NelvarIntoleranceBar
extends Control
## The reality's intolerance (NelvarRejection, GDD §7.1) in the top right corner: an
## upright capsule the Void rises in (intolerance_bar.gdshader), no number. Under it one
## stripe per Rejection already gone through, in the colour of the reality left behind.
## When the reality tears the capsule beats, faster and faster, and its frame breaks.
## Held at a living mini-boss's cap it glows slowly and evenly instead (CAP_GLOW).
##
## It sits under the frames-per-second counter and the coordinates when they are on
## (DisplayOverlay) and moves up to the corner when they are off. Sizes are whole art pixels (the UI is drawn at 3x).

const SHADER := preload("res://ui/location_ui/hud/intolerance_bar.gdshader")
const ART_PIXEL := 3.0
## The capsule, its frame included, in art pixels.
const WIDTH := 9
const HEIGHT := 56
## Art pixels round the capsule for its dark edge and its glow.
const MARGIN := 3
## A stripe and the space above each, in art pixels.
const STRIPE := 2
const STRIPE_GAP := 2
## The frame's distance from the screen's top and right edges, in screen pixels; from the
## top with one line of the corner on (the counter or the coordinates), under it, and one
## more line lower for each further line.
const INSET := 24.0
const INSET_UNDER_COUNTER := 48.0
const EDGE := Color(0.02, 0.03, 0.05, 0.88)
## Seconds the newest stripe flares on the map the Rejection brought the Wanderer to.
const GREET_TIME := 1.6
## At the cap: the capsule's slow glow (its strength, beats a second).
const CAP_GLOW := 0.22
const CAP_RATE := 0.6

var rejection: NelvarRejection
var state: NelvarRejectionState

var _capsule: ColorRect
var _material: ShaderMaterial
var _time := 0.0
## 1 → 0 while the newest stripe flares.
var _greet := 0.0
var _colors: Array[Color] = []
var _height := 0.0


func bind(on_map: NelvarRejection, run_state: NelvarRejectionState) -> void:
	rejection = on_map
	state = run_state


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_capsule = ColorRect.new()
	_capsule.name = "Capsule"
	_capsule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_capsule.size = Vector2(WIDTH + MARGIN * 2, HEIGHT + MARGIN * 2) * ART_PIXEL
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"cells", Vector2(WIDTH + MARGIN * 2, HEIGHT + MARGIN * 2))
	_material.set_shader_parameter(&"margin", float(MARGIN))
	_capsule.material = _material
	add_child(_capsule)
	for id in state.passed:
		_colors.append(_reality_color(id))
	# Anchored to the top right corner; the frame INSET from both edges.
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 0.0
	var stripes := _colors.size() * (STRIPE + STRIPE_GAP)
	var full := Vector2(WIDTH + MARGIN * 2, HEIGHT + MARGIN * 2 + stripes) * ART_PIXEL
	_height = full.y
	offset_right = -INSET + MARGIN * ART_PIXEL
	offset_left = offset_right - full.x
	GameSettings.display_changed.connect(_place)
	_place()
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


func _place() -> void:
	var inset := INSET
	# By path: the overlay is an autoload without a class.
	var overlay := get_node_or_null(^"/root/DisplayOverlay")
	var lines: int = overlay.call(&"corner_lines") if overlay != null else int(GameSettings.show_fps)
	if lines > 0:
		inset = INSET_UNDER_COUNTER
		if overlay != null:
			inset += (lines - 1) * float(overlay.call(&"line_height"))
	offset_top = inset - MARGIN * ART_PIXEL
	offset_bottom = offset_top + _height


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
	var x := MARGIN * ART_PIXEL
	var y := (HEIGHT + MARGIN) * ART_PIXEL
	var width := WIDTH * ART_PIXEL
	for i in _colors.size():
		y += STRIPE_GAP * ART_PIXEL
		var stripe := Rect2(x, y, width, STRIPE * ART_PIXEL)
		var color := _colors[i]
		if i == _colors.size() - 1 and _greet > 0.0:
			# The newest stripe comes in white-hot and wider, then settles.
			var heat := _greet * _greet
			color = color.lerp(Color.WHITE, heat)
			stripe = stripe.grow_individual(heat * ART_PIXEL * 2.0, 0.0, heat * ART_PIXEL * 2.0, 0.0)
			stripe.position.x = snappedf(stripe.position.x, ART_PIXEL)
			stripe.size.x = snappedf(stripe.size.x, ART_PIXEL)
		draw_rect(stripe.grow(ART_PIXEL), EDGE)
		draw_rect(stripe, color)
		y += STRIPE * ART_PIXEL


## The accent of the reality `id` (core/realities/<id>.tres), white if there is none.
static func _reality_color(id: StringName) -> Color:
	var path := "res://core/realities/%s.tres" % id
	var reality := load(path) as NelvarMenuElement if ResourceLoader.exists(path) else null
	return reality.accent if reality != null else Color.WHITE
