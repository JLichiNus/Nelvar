class_name NelvarIciclerThrustMark
extends Node2D
## Where the Icicler's thrust will go (NelvarIcicler): through the windup a dashed strip as
## wide as its body grows on the floor from it to where its point will stop, with a chevron
## at the end; it turns light when the aim is fixed. Every line has a dark twin under it.
## World positions (top_level), z -1 under everything that stands; pixels on the world grid.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const DASH_PERIOD := 15.0
const DASH_ON := 9.0
const FILL_ALPHA := 0.16

var half_width := 8.0
var color := Color(0.82, 0.93, 1.0, 0.9)
var lock_color := Color.WHITE
var dark := Color(0.04, 0.06, 0.12, 0.7)

var _shown := false
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _grown := 0.0
var _locked := false
var _age := 0.0


func setup(icicler: NelvarIcicler) -> void:
	half_width = icicler.thrust_width * 0.5
	color = icicler.strip_color
	lock_color = icicler.strip_lock_color
	dark = icicler.ring_dark


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	z_index = -1
	set_process(false)


## The strip from `from` to `to`, `grown` of the way out (0..1).
func show_strip(from: Vector2, to: Vector2, grown: float, locked: bool) -> void:
	if not _shown:
		_age = 0.0
	_shown = true
	_from = from
	_to = to
	_grown = clampf(grown, 0.0, 1.0)
	_locked = locked
	set_process(true)


func clear() -> void:
	if not _shown:
		return
	_shown = false
	set_process(false)
	queue_redraw()


func is_shown() -> bool:
	return _shown


## The strip's ends (tests).
func strip() -> Array[Vector2]:
	return [_from, _to]


func _process(delta: float) -> void:
	_age += delta
	queue_redraw()


func _draw() -> void:
	if not _shown:
		return
	var tint := lock_color if _locked else color
	tint.a *= lerpf(0.5, 1.0, _grown)
	var axis := _to - _from
	var length := axis.length()
	var way := axis / length if length > 0.01 else Vector2.RIGHT
	var side := way.orthogonal()
	var reach := length * minf(1.0, 0.25 + _grown * 0.75)
	var end := _from + way * reach
	var fill := PackedVector2Array([_from + side * half_width, end + side * half_width,
		end - side * half_width, _from - side * half_width])
	draw_colored_polygon(fill, Color(tint, FILL_ALPHA * (1.6 if _locked else 1.0)))
	var cells: Array[Vector2] = []
	var march := fmod(_age * 50.0, DASH_PERIOD)
	for k in [-1.0, 1.0]:
		var d := 0.0
		while d <= reach:
			if _locked or fmod(d + march, DASH_PERIOD) < DASH_ON:
				cells.append(_from + way * d + side * half_width * k)
			d += TEXEL
	# The chevron where the point will stop.
	for k in 4:
		for s in [-1.0, 1.0]:
			cells.append(end - way * k * TEXEL + side * s * k * TEXEL)
	for at in cells:
		_cell(at + Vector2(0.0, TEXEL), dark)
	for at in cells:
		_cell(at, tint)


func _cell(at: Vector2, tint: Color) -> void:
	draw_rect(Rect2((at / TEXEL).floor() * TEXEL, Vector2(TEXEL, TEXEL)), tint)
