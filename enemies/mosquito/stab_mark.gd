class_name NelvarMosquitoStabMark
extends Node2D
## What the Mosquito is aiming at, on the ground (NelvarMosquito):
##
## - the stab: a thin strip as wide as the stab hits, from its shadow toward the player,
##   edged with light lines and an arrow at the far end; it grows through the windup and
##   turns light and still once the aim is fixed;
## - the thorn shot: a dashed line to where the thorn will fly and a small cross there.
##
## Every line has a dark twin under it, or it is lost on the pale grass. World positions
## (top_level), z -1 under everything that stands; cells on the world grid.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const DASH_PERIOD := 12.0
const DASH_ON := 6.0
const FILL_ALPHA := 0.18

enum Mode { NONE, STAB, SHOT }

var half_width := 7.0
var color := Color(1.0, 0.9, 0.9, 0.9)
var lock_color := Color.WHITE
var dark := Color(0.08, 0.03, 0.05, 0.7)

var mode := Mode.NONE
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _grown := 0.0
var _locked := false
var _age := 0.0


func setup(mosquito: NelvarMosquito) -> void:
	half_width = mosquito.stab_width * 0.5
	color = mosquito.strip_color
	lock_color = mosquito.strip_lock_color
	dark = mosquito.strip_dark


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	z_index = -1
	set_process(false)


## The stab's strip from `from` to `to`, `grown` of the way out (0..1).
func show_stab(from: Vector2, to: Vector2, grown: float, locked: bool) -> void:
	_show(Mode.STAB, from, to, grown, locked)


## The thorn's way from `from` to `to`.
func show_shot(from: Vector2, to: Vector2, grown: float, locked: bool) -> void:
	_show(Mode.SHOT, from, to, grown, locked)


func clear() -> void:
	if mode == Mode.NONE:
		return
	mode = Mode.NONE
	set_process(false)
	queue_redraw()


func is_shown() -> bool:
	return mode != Mode.NONE


func is_locked() -> bool:
	return mode != Mode.NONE and _locked


## The strip's ends (tests).
func strip() -> Array[Vector2]:
	return [_from, _to]


func _show(to_mode: Mode, from: Vector2, to: Vector2, grown: float, locked: bool) -> void:
	if mode != to_mode:
		_age = 0.0
	mode = to_mode
	_from = from
	_to = to
	_grown = clampf(grown, 0.0, 1.0)
	_locked = locked
	set_process(true)


func _process(delta: float) -> void:
	_age += delta
	queue_redraw()


func _draw() -> void:
	if mode == Mode.NONE:
		return
	var tint := lock_color if _locked else color
	tint.a *= lerpf(0.55, 1.0, _grown)
	var axis := _to - _from
	var length := axis.length()
	var way := axis / length if length > 0.01 else Vector2.RIGHT
	var side := way.orthogonal()
	var cells: Array[Vector2] = []
	if mode == Mode.STAB:
		var reach := length * minf(1.0, 0.3 + _grown * 0.7)
		var end := _from + way * reach
		var fill := PackedVector2Array([_from + side * half_width, end + side * half_width,
			end - side * half_width, _from - side * half_width])
		draw_colored_polygon(fill, Color(tint, FILL_ALPHA * (1.7 if _locked else 1.0)))
		var d := TEXEL * 2.0
		while d <= reach:
			for k in [-1.0, 1.0]:
				cells.append(_from + way * d + side * half_width * k)
			d += TEXEL
		# The arrow where the nose will stop.
		for k in 4:
			for s in [-1.0, 1.0]:
				cells.append(end - way * k * TEXEL + side * s * k * TEXEL)
	else:
		var march := fmod(_age * 40.0, DASH_PERIOD)
		var d := TEXEL * 3.0
		while d <= length - TEXEL * 3.0:
			if _locked or fmod(d + march, DASH_PERIOD) < DASH_ON:
				cells.append(_from + way * d)
			d += TEXEL
		# The cross where it will stick in.
		for k in range(-2, 3):
			cells.append(_to + Vector2(k, k) * TEXEL)
			if k != 0:
				cells.append(_to + Vector2(k, -k) * TEXEL)
	for at in cells:
		_cell(at + Vector2(0.0, TEXEL), dark)
	for at in cells:
		_cell(at, tint)


func _cell(at: Vector2, tint: Color) -> void:
	draw_rect(Rect2((at / TEXEL).floor() * TEXEL, Vector2(TEXEL, TEXEL)), tint)
