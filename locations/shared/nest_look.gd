class_name NelvarNestLook
extends Node2D
## A nest's look (NelvarNest.look) in art pixels, for the maps past the forest: a still
## picture of cells built from the appearance seed (_build()), rebuilt only as the nest is
## wounded by steps (set_wound()) and once when it breaks (set_broken()), and over it the
## live part (_draw_live(): heads, larvae, drips), redrawn every LIVE_STEP while it is whole.
## Its origin is the nest's middle on the floor; cell (x, y) covers art pixel x, y from it,
## y going down.

const STEP := NelvarPixelArt.PIXEL
## Seconds between the live part's redraws.
const LIVE_STEP := 0.12
## The wound shows in this many steps.
const WOUND_STEPS := 6.0

## Health lost (0..1) by steps of WOUND_STEPS.
var lost := 0.0
var broken := false
## Seconds since it came: the live part moves by it.
var time := 0.0

var _seed := 0
## [cell, colour].
var _cells: Array[Array] = []
var _live: Node2D
var _live_left := 0.0


func setup(appearance_seed: int) -> void:
	_seed = appearance_seed
	_rebuild()


func set_wound(share: float) -> void:
	var stepped := floorf(share * WOUND_STEPS) / WOUND_STEPS
	if stepped != lost:
		lost = stepped
		_rebuild()


func set_broken() -> void:
	broken = true
	lost = 1.0
	_rebuild()
	if _live != null:
		_live.queue_redraw()


func _ready() -> void:
	_live = Node2D.new()
	_live.draw.connect(_draw_live)
	add_child(_live)


func _process(delta: float) -> void:
	time += delta
	if broken:
		return
	_live_left -= delta
	if _live_left <= 0.0:
		_live_left = LIVE_STEP
		_live.queue_redraw()


func _rebuild() -> void:
	_cells.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	_build(rng)
	queue_redraw()


## The still picture: cell() for each art pixel, the same for the same seed, wound and break.
func _build(_rng: RandomNumberGenerator) -> void:
	pass


## The live part, while whole: live_cell() for each art pixel.
func _draw_live() -> void:
	pass


func cell(at: Vector2, color: Color) -> void:
	_cells.append([at, color])


func live_cell(at: Vector2, color: Color) -> void:
	_live.draw_rect(Rect2(at * STEP - Vector2(STEP * 0.5, 0.0), Vector2(STEP, STEP)), color)


## A filled ellipse of cells round `center` (art px), `color` inside and `edge` on its rim.
func ellipse(center: Vector2, axes: Vector2, color: Color, edge: Color) -> void:
	for y in range(-ceili(axes.y), ceili(axes.y) + 1):
		for x in range(-ceili(axes.x), ceili(axes.x) + 1):
			var d := Vector2(x / maxf(axes.x, 0.5), y / maxf(axes.y, 0.5)).length()
			if d > 1.0:
				continue
			var outer := Vector2((absf(x) + 1.0) / maxf(axes.x, 0.5), (absf(y) + 1.0) / maxf(axes.y, 0.5))
			var on_rim := Vector2(outer.x, y / maxf(axes.y, 0.5)).length() > 1.0 \
				or Vector2(x / maxf(axes.x, 0.5), outer.y).length() > 1.0
			cell(center + Vector2(x, y), edge if on_rim else color)


## A ball of cells round `center` (art px) lit like the islands' rocks and bushes: the sun
## from the upper right (NelvarPixelArt.LIGHT), `colors` dark to light dithered by the cell,
## `outline` on its shaded rim. `bias` lifts or sinks the light; rows below unit height
## `flat` are cut off; `skip` leaves out the cells it returns true for (cell offset → bool).
func lit_ellipse(center: Vector2, axes: Vector2, colors: Array, outline: Color, bias := 0.0,
		flat := 1.0, skip := Callable()) -> void:
	var light := NelvarPixelArt.LIGHT
	var a := Vector2(maxf(axes.x, 0.5), maxf(axes.y, 0.5))
	for y in range(-ceili(axes.y), ceili(axes.y) + 1):
		for x in range(-ceili(axes.x), ceili(axes.x) + 1):
			var local := Vector2(x / a.x, y / a.y)
			if local.length_squared() > 1.0 or local.y > flat:
				continue
			if skip.is_valid() and skip.call(Vector2(x, y)):
				continue
			var nz := sqrt(maxf(0.0, 1.0 - local.length_squared()))
			var level := 0.35 + 0.5 * (local.x * light.x + local.y * light.y + nz * light.z) + bias
			var at := center + Vector2(x, y)
			var on_rim := Vector2((absf(x) + 1.0) / a.x, local.y).length() > 1.0 \
				or Vector2(local.x, (absf(y) + 1.0) / a.y).length() > 1.0
			cell(at, outline if on_rim and level < 0.62 else NelvarPixelArt.ramp(colors, level, Vector2i(at.round())))


func _draw() -> void:
	for each in _cells:
		draw_rect(Rect2((each[0] as Vector2) * STEP - Vector2(STEP * 0.5, 0.0), Vector2(STEP, STEP)), each[1])
