class_name NelvarSlideMark
extends NelvarRhinoMark
## Where the Frozen Beast's run goes (NelvarFrozenBeast): the strip as wide as its body from it
## to the player and a little past (a dark twin line, dashed sides, an arrow), then the tail of
## its skid on along the same line in lighter, sparser dashes (how far the floor lets it slide:
## a short stub on snow and stone, a long run on ice), and at the tail's end what will stop
## it: a jagged bar across (a wall, a pillar, a rock: it crashes), short strokes down (the
## brink of a crevasse: it falls), a ring of ripples (thin ice or water: it breaks through), a
## plain bar (it just stops). It follows the player and locks (solid white) before the run.

enum End { STOP, WALL, EDGE, WATER }

var width := 108.0
var tail_color := Color(0.8, 0.94, 1.0, 0.8)

var _from := Vector2.ZERO
var _way := Vector2.RIGHT
var _strip := 300.0
var _tail := 0.0
var _end := End.STOP


## The strip from `from` along `way`, `strip` long, its tail `tail` further, ending in `end`.
func aim(from: Vector2, way: Vector2, strip: float, tail: float, end: End, progress: float, locked: bool) -> void:
	_shown = true
	_striking = 0.0
	_from = from
	_way = way.normalized()
	_strip = strip
	_tail = tail
	_end = end
	_progress = clampf(progress, 0.0, 1.0)
	_locked = locked
	queue_redraw()


func end_kind() -> End:
	return _end


func tail_length() -> float:
	return _tail


func _draw() -> void:
	if not _shown:
		return
	var tint := _tint()
	var side := _way.orthogonal() * width * 0.5
	var mid := _from + _way * _strip
	var end := mid + _way * _tail
	draw_colored_polygon(PackedVector2Array([_from - side, _from + side, mid + side, mid - side]),
		Color(tint, FILL_ALPHA * lerpf(0.5, 1.0, _progress)))
	var solid := _locked or _striking > 0.0
	var cells: Array[Vector2] = []
	_line_cells(cells, _from - side, mid - side, solid)
	_line_cells(cells, _from + side, mid + side, solid)
	var tip := mid + _way * 18.0
	_line_cells(cells, mid - side * 0.6, tip, true)
	_line_cells(cells, mid + side * 0.6, tip, true)
	_draw_cells(cells, tint)
	# The tail: lighter, sparser, the sides only.
	var tail_tint := Color(tail_color, tail_color.a * tint.a / maxf(color.a, 0.01))
	if _locked or _striking > 0.0:
		tail_tint = Color(lock_color.lerp(tail_color, 0.35), tint.a)
	var tail_cells: Array[Vector2] = []
	if _tail > 8.0:
		for k: float in [-1.0, 1.0]:
			var a := mid + side * k * 0.8
			var d := 0.0
			while d <= _tail:
				if fmod(d, DASH_PERIOD * 2.0) < DASH_ON:
					tail_cells.append(a + _way * d)
				d += TEXEL
	_end_cells(tail_cells, end, side)
	_draw_cells(tail_cells, tail_tint)


## What waits at the tail's end.
func _end_cells(cells: Array[Vector2], end: Vector2, side: Vector2) -> void:
	var across := side.normalized()
	var half := side.length()
	match _end:
		End.WALL:
			# A jagged bar: a zigzag across the way.
			var steps := int(half * 2.0 / TEXEL)
			for i in steps + 1:
				var t := -half + i * TEXEL
				var jag := (1.0 if (i / 2) % 2 == 0 else -1.0) * TEXEL
				cells.append(end + across * t + _way * jag)
		End.EDGE:
			_line_cells(cells, end - side, end + side, true)
			for i in 5:
				var at := end + across * lerpf(-half * 0.8, half * 0.8, i / 4.0)
				_line_cells(cells, at + _way * TEXEL, at + _way * TEXEL * 4.0, true)
		End.WATER:
			for i in 28:
				var a := TAU * i / 28.0
				if i % 3 == 2:
					continue
				cells.append(end + Vector2(cos(a), sin(a) * 0.7) * half * 0.6)
				if i % 2 == 0:
					cells.append(end + Vector2(cos(a), sin(a) * 0.7) * half * 0.35)
		_:
			_line_cells(cells, end - side * 0.7, end + side * 0.7, true)
