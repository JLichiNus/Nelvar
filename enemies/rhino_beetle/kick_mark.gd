class_name NelvarKickMark
extends NelvarRhinoMark
## Where the Rhino Beetle's clods fly back (NelvarRhinoBeetle): while its hind legs scrape, a
## cone shows on the floor behind it, its sides and its far arc dashed; it locks before the
## kick.

var radius := 180.0
## Radians either side of the way.
var half_angle := deg_to_rad(35.0)

var _center := Vector2.ZERO
var _way := Vector2.LEFT


func aim(center: Vector2, way: Vector2, progress: float, locked: bool) -> void:
	_shown = true
	_striking = 0.0
	_center = center
	_way = way.normalized()
	_progress = clampf(progress, 0.0, 1.0)
	_locked = locked
	queue_redraw()


func _draw() -> void:
	if not _shown:
		return
	var tint := _tint()
	var reach := radius * (1.0 if _striking > 0.0 else minf(1.0, 0.45 + _progress))
	var fan := PackedVector2Array([_center])
	for i in 15:
		fan.append(_center + _way.rotated(lerpf(-half_angle, half_angle, i / 14.0)) * reach)
	draw_colored_polygon(fan, Color(tint, FILL_ALPHA * (2.0 if _striking > 0.0 else lerpf(0.5, 1.0, _progress))))
	var solid := _locked or _striking > 0.0
	var cells: Array[Vector2] = []
	for k in [-1.0, 1.0]:
		_line_cells(cells, _center + _way.rotated(half_angle * k) * 40.0, _center + _way.rotated(half_angle * k) * reach, solid)
	var arc := reach * half_angle * 2.0
	var count := maxi(8, ceili(arc / TEXEL))
	for i in count + 1:
		if solid or fmod(arc * i / count, DASH_PERIOD) < DASH_ON:
			cells.append(_center + _way.rotated(lerpf(-half_angle, half_angle, float(i) / count)) * reach)
	_draw_cells(cells, tint)
