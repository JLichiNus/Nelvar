class_name NelvarWaveMark
extends NelvarRamMark
## The Fire Giant's strip on the floor (NelvarFireGiant): the wave's way, from the giant
## past the player, its sides dashed, an arrow at its end; once it rolls, a bright front
## runs along it (front()). As a thread (`thread`), the glowing line of magma a thrown
## boulder rolls back along: its middle burns, its sides are faint.

## A thread of magma (a boulder's way back), not the wave's strip.
var thread := false
var glow := Color(1.0, 0.55, 0.15, 0.9)

## How far the wave's front has rolled along the strip (-1: it has not).
var _front := -1.0


func aim(from: Vector2, way: Vector2, length: float, progress: float, locked: bool) -> void:
	_front = -1.0
	super(from, way, length, progress, locked)


## The wave rolls: its front `distance` along the strip.
func front(distance: float) -> void:
	_front = distance
	_shown = true
	queue_redraw()


func clear() -> void:
	_front = -1.0
	super()


func _draw() -> void:
	if not _shown:
		return
	if not thread:
		super()
		if _front >= 0.0:
			_draw_front()
		return
	var side := _way.orthogonal() * width * 0.5
	var end := _from + _way * _length
	var heat := Color(glow, glow.a * lerpf(0.3, 1.0, _progress))
	draw_colored_polygon(PackedVector2Array([_from - side, _from + side, end + side, end - side]),
		Color(glow, FILL_ALPHA * lerpf(0.6, 1.6, _progress)))
	var cells: Array[Vector2] = []
	_line_cells(cells, _from, end, true)
	var edges: Array[Vector2] = []
	_line_cells(edges, _from - side * 0.6, end - side * 0.6, false)
	_line_cells(edges, _from + side * 0.6, end + side * 0.6, false)
	_draw_cells(edges, Color(glow, glow.a * 0.45 * _progress))
	_draw_cells(cells, heat)


## The rolling wave: a solid band of cells across the strip at its front.
func _draw_front() -> void:
	var across := _way.orthogonal() * width * 0.5
	var at := _from + _way * minf(_front, _length)
	var cells: Array[Vector2] = []
	for k in 3:
		var row := at - _way * TEXEL * k
		_line_cells(cells, row - across, row + across, true)
	_draw_cells(cells, Color(glow, 1.0))
