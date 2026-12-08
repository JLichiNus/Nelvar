class_name NelvarSteamMark
extends NelvarRhinoMark
## The ring of the Fire Giant's burst of steam (NelvarFireGiant): it shows round the giant
## as its seams flash white, dashed and growing solid, and flashes once the steam bursts.

var radius := 130.0

var _center := Vector2.ZERO


func aim(center: Vector2, progress: float) -> void:
	_shown = true
	_striking = 0.0
	_center = center
	_progress = clampf(progress, 0.0, 1.0)
	_locked = _progress >= 0.999
	queue_redraw()


func _draw() -> void:
	if not _shown:
		return
	var tint := _tint()
	var ring := PackedVector2Array()
	for i in 40:
		ring.append(_center + Vector2.from_angle(TAU * i / 40.0) * radius)
	draw_colored_polygon(ring, Color(tint, FILL_ALPHA * (2.0 if _striking > 0.0 else _progress)))
	var solid := _locked or _striking > 0.0
	var cells: Array[Vector2] = []
	var length := TAU * radius
	var count := ceili(length / TEXEL)
	for i in count:
		# The dashes close up as the burst nears.
		if solid or fmod(length * i / count, DASH_PERIOD) < lerpf(DASH_ON * 0.6, DASH_PERIOD, _progress):
			cells.append(_center + Vector2.from_angle(TAU * i / count) * radius)
	_draw_cells(cells, tint)
