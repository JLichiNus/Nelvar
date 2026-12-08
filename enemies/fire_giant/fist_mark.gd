class_name NelvarFistMark
extends NelvarRhinoMark
## Where the Fire Giant's fists come down (NelvarFireGiant): two circles before it, a fist's
## shadow in each growing as the fists rise, a dashed ring round it that turns with the
## giant and locks (solid white) just before the blow.

const SHADE := Color(0.05, 0.03, 0.02, 0.45)

var radius := 46.0

var _centers := PackedVector2Array()


## The circles round `centers`, `progress` of the windup.
func aim(centers: PackedVector2Array, progress: float, locked: bool) -> void:
	_shown = true
	_striking = 0.0
	_centers = centers
	_progress = clampf(progress, 0.0, 1.0)
	_locked = locked
	queue_redraw()


func centers() -> PackedVector2Array:
	return _centers


## A body of `reach` at the point is in one of the circles.
func covers(point: Vector2, reach: float) -> bool:
	for center in _centers:
		if point.distance_to(center) < radius + reach:
			return true
	return false


func _draw() -> void:
	if not _shown:
		return
	var tint := _tint()
	var solid := _locked or _striking > 0.0
	var cells: Array[Vector2] = []
	for center in _centers:
		if _striking <= 0.0:
			_ellipse(center, Vector2(26.0, 16.0) * lerpf(0.4, 1.0, _progress), SHADE)
		var ring := PackedVector2Array()
		for i in 32:
			ring.append(center + Vector2.from_angle(TAU * i / 32.0) * radius)
		draw_colored_polygon(ring, Color(tint, FILL_ALPHA * (2.0 if _striking > 0.0 else _progress)))
		var length := TAU * radius
		var count := ceili(length / TEXEL)
		for i in count:
			if solid or fmod(length * i / count, DASH_PERIOD) < DASH_ON:
				cells.append(center + Vector2.from_angle(TAU * i / count) * radius)
	_draw_cells(cells, tint)


func _ellipse(center: Vector2, axes: Vector2, tint: Color) -> void:
	var points := PackedVector2Array()
	for i in 20:
		points.append(center + Vector2.from_angle(TAU * i / 20.0) * axes)
	draw_colored_polygon(points, tint)
