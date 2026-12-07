class_name NelvarLandingMark
extends NelvarRhinoMark
## Where the Rhino Beetle comes down from its flight (NelvarRhinoBeetle): its shadow in the
## middle, growing as it nears, and a dashed ring of the blow round it, solid once it locks.
## With no blow (a flight only to get to the player) the ring is not drawn.

const SHADE := Color(0.05, 0.04, 0.02, 0.45)

var radius := 100.0
## The blow's ring is drawn.
var ringed := true

var _center := Vector2.ZERO


func aim(center: Vector2, progress: float, locked: bool) -> void:
	_shown = true
	_striking = 0.0
	_center = center
	_progress = clampf(progress, 0.0, 1.0)
	_locked = locked
	queue_redraw()


func _draw() -> void:
	if not _shown:
		return
	var tint := _tint()
	if _striking <= 0.0:
		var shadow := Vector2(46.0, 30.0) * lerpf(0.35, 1.0, _progress)
		_ellipse(_center, shadow, SHADE)
	if not ringed:
		return
	draw_colored_polygon(_ring_points(radius), Color(tint, FILL_ALPHA * (2.0 if _striking > 0.0 else _progress)))
	var solid := _locked or _striking > 0.0
	var cells: Array[Vector2] = []
	var length := TAU * radius
	var count := ceili(length / TEXEL)
	for i in count:
		if solid or fmod(length * i / count, DASH_PERIOD) < DASH_ON:
			cells.append(_center + Vector2.from_angle(TAU * i / count) * Vector2(radius, radius))
	_draw_cells(cells, tint)


func _ring_points(r: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 32:
		points.append(_center + Vector2.from_angle(TAU * i / 32.0) * r)
	return points


func _ellipse(center: Vector2, axes: Vector2, tint: Color) -> void:
	var points := PackedVector2Array()
	for i in 20:
		points.append(center + Vector2.from_angle(TAU * i / 20.0) * axes)
	draw_colored_polygon(points, tint)
