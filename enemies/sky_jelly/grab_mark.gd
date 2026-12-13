class_name NelvarJellyGrabMark
extends NelvarRhinoMark
## The Sky Jelly's grab (NelvarSkyJelly): a ring round the player that crawls after them
## slower than a step and locks (solid, white) before the tentacle comes down, and from it a
## short arrow the way the player will be thrown, fixed from the start: the arrow does not lie.

var radius := 56.0
var arrow := 70.0

var _at := Vector2.ZERO
var _throw := Vector2.RIGHT


## The ring at `at`, the arrow along `throw`.
func aim(at: Vector2, throw: Vector2, progress: float, locked: bool) -> void:
	_shown = true
	_striking = 0.0
	_at = at
	_throw = throw.normalized() if throw.length_squared() > 0.0001 else Vector2.RIGHT
	_progress = clampf(progress, 0.0, 1.0)
	_locked = locked
	queue_redraw()


func point() -> Vector2:
	return _at


func throw_way() -> Vector2:
	return _throw


func _draw() -> void:
	if not _shown:
		return
	var tint := _tint()
	var axes := Vector2(radius, radius * 0.7)
	var ring := PackedVector2Array()
	for i in 24:
		ring.append(_at + Vector2.from_angle(TAU * i / 24.0) * axes)
	draw_colored_polygon(ring, Color(tint, FILL_ALPHA * lerpf(0.5, 1.0, _progress)))
	var cells: Array[Vector2] = []
	var solid := _locked or _striking > 0.0
	var steps := int(TAU * radius / TEXEL)
	for i in steps:
		if solid or i % 5 < 3:
			cells.append(_at + Vector2.from_angle(TAU * i / steps) * axes)
	# The arrow: from the ring's edge out the way of the throw.
	var edge := _at + _throw * axes
	var tip := edge + _throw * arrow
	_line_cells(cells, edge, tip, true)
	var back := tip - _throw * 18.0
	_line_cells(cells, back + _throw.orthogonal() * 12.0, tip, true)
	_line_cells(cells, back - _throw.orthogonal() * 12.0, tip, true)
	_draw_cells(cells, tint)
