class_name NelvarRamMark
extends NelvarRhinoMark
## Where the Rhino Beetle's ram goes (NelvarRhinoBeetle): while it steps back, a strip as
## wide as its body runs from its horn ahead, its sides dashed, an arrow at its end. It turns
## with the beetle and locks (solid white) just before the dash; it stops short of a trunk.

var width := 100.0

var _from := Vector2.ZERO
var _way := Vector2.RIGHT
var _length := 240.0


## The strip from `from` along `way`, `length` long.
func aim(from: Vector2, way: Vector2, length: float, progress: float, locked: bool) -> void:
	_shown = true
	_striking = 0.0
	_from = from
	_way = way.normalized()
	_length = length
	_progress = clampf(progress, 0.0, 1.0)
	_locked = locked
	queue_redraw()


func _draw() -> void:
	if not _shown:
		return
	var tint := _tint()
	var side := _way.orthogonal() * width * 0.5
	var end := _from + _way * _length
	draw_colored_polygon(PackedVector2Array([_from - side, _from + side, end + side, end - side]),
		Color(tint, FILL_ALPHA * lerpf(0.5, 1.0, _progress)))
	var solid := _locked or _striking > 0.0
	var cells: Array[Vector2] = []
	_line_cells(cells, _from - side, end - side, solid)
	_line_cells(cells, _from + side, end + side, solid)
	# The arrow at the far end.
	var tip := end + _way * 18.0
	_line_cells(cells, end - side * 0.6, tip, true)
	_line_cells(cells, end + side * 0.6, tip, true)
	_draw_cells(cells, tint)
