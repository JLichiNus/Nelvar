class_name NelvarBurstMark
extends NelvarRhinoMark
## Where the ice flies as the Frozen Beast breaks out of its wall (NelvarFrozenBeast): a cone
## on the floor before the wall, a dark twin line on its sides and far arc, dashed, and the
## rays the shards will fly along inside it. It stands still and turns solid just before the
## burst.

var length := 320.0
var half_angle := deg_to_rad(35.0)
var rays := 7

var _apex := Vector2.ZERO
var _way := Vector2.DOWN


func aim(apex: Vector2, way: Vector2, progress: float, locked: bool) -> void:
	_shown = true
	_striking = 0.0
	_apex = apex
	_way = way.normalized()
	_progress = clampf(progress, 0.0, 1.0)
	_locked = locked
	queue_redraw()


func _draw() -> void:
	if not _shown:
		return
	var tint := _tint()
	var fan := PackedVector2Array([_apex])
	for i in 17:
		fan.append(_apex + _way.rotated(lerpf(-half_angle, half_angle, i / 16.0)) * length)
	draw_colored_polygon(fan, Color(tint, FILL_ALPHA * lerpf(0.5, 1.0, _progress)))
	var solid := _locked or _striking > 0.0
	var cells: Array[Vector2] = []
	for k: float in [-1.0, 1.0]:
		_line_cells(cells, _apex + _way.rotated(half_angle * k) * 30.0, _apex + _way.rotated(half_angle * k) * length, solid)
	var arc := length * half_angle * 2.0
	var count := maxi(8, ceili(arc / TEXEL))
	for i in count + 1:
		if solid or fmod(arc * i / count, DASH_PERIOD) < DASH_ON:
			cells.append(_apex + _way.rotated(lerpf(-half_angle, half_angle, float(i) / count)) * length)
	# The rays the shards fly along, growing out with the windup.
	var reach := length * (0.35 + 0.65 * _progress)
	for i in rays:
		var share := 0.5 if rays < 2 else float(i) / (rays - 1)
		var way := _way.rotated(half_angle * 2.0 * (share - 0.5))
		var d := 40.0
		while d <= reach:
			if solid or fmod(d, DASH_PERIOD * 1.6) < DASH_ON:
				cells.append(_apex + way * d)
			d += TEXEL
	_draw_cells(cells, tint)
