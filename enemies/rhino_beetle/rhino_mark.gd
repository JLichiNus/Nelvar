class_name NelvarRhinoMark
extends Node2D
## What the Rhino Beetle's marks on the floor share (the ram's strip, the kick's cone, the
## landing circle): dashed lines of whole texels, each cell with a dark twin under it so it
## reads in the crowns' shade and on a sunny clearing, a faint fill, light while it follows
## and white once it is locked. On the strike it flashes white and goes. World positions
## (top_level), z -1 under everything that stands. The Fire Giant's marks share it too.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const DASH_PERIOD := 15.0
const DASH_ON := 9.0
const FILL_ALPHA := 0.14
const STRIKE_TIME := 0.18

var color := Color(1.0, 0.94, 0.78, 0.9)
var lock_color := Color.WHITE
var dark := Color(0.08, 0.05, 0.02, 0.75)

var _shown := false
var _locked := false
## 0..1 of the windup (the fill and the dashes grow with it).
var _progress := 0.0
var _striking := 0.0


## Its colours from the boss's exports (mark_color, mark_lock_color, mark_dark).
func setup(boss: Object) -> void:
	color = boss.get(&"mark_color")
	lock_color = boss.get(&"mark_lock_color")
	dark = boss.get(&"mark_dark")


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	z_index = -1
	set_process(false)


## The strike: a white flash, then it goes.
func strike() -> void:
	if not _shown:
		return
	_striking = STRIKE_TIME
	set_process(true)


func clear() -> void:
	_shown = false
	_striking = 0.0
	set_process(false)
	queue_redraw()


func is_shown() -> bool:
	return _shown


func is_locked() -> bool:
	return _locked


func _process(delta: float) -> void:
	_striking -= delta
	if _striking <= 0.0:
		clear()
		return
	queue_redraw()


## The line's tint now and how strong it is.
func _tint() -> Color:
	if _striking > 0.0:
		return Color(lock_color, lock_color.a * _striking / STRIKE_TIME)
	var tint := lock_color if _locked else color
	tint.a *= lerpf(0.55, 1.0, _progress)
	return tint


## Cells along a to b, dashed (every cell when `solid`).
func _line_cells(cells: Array[Vector2], a: Vector2, b: Vector2, solid: bool) -> void:
	var length := a.distance_to(b)
	if length < 0.01:
		return
	var way := (b - a) / length
	var d := 0.0
	while d <= length:
		if solid or fmod(d, DASH_PERIOD) < DASH_ON:
			cells.append(a + way * d)
		d += TEXEL


## The cells, dark twins first.
func _draw_cells(cells: Array[Vector2], tint: Color) -> void:
	var under := Color(dark, dark.a * minf(tint.a / maxf(color.a, 0.01), 1.0))
	for at in cells:
		draw_rect(Rect2(((at / TEXEL).floor() + Vector2(0, 1)) * TEXEL, Vector2(TEXEL, TEXEL)), under)
	for at in cells:
		draw_rect(Rect2((at / TEXEL).floor() * TEXEL, Vector2(TEXEL, TEXEL)), tint)
