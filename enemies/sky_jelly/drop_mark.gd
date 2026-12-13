class_name NelvarJellyDropMark
extends NelvarRhinoMark
## Where a Sky Jelly's stinging drop falls (NelvarSkyJelly): a dashed circle on the ground that
## grows to its size and locks (solid, white) `lock` seconds before the drop lands; the drop
## itself is seen falling into it the last `fall` seconds. NelvarSkyJelly times it (place(),
## tick()) and lands it.

var radius := 34.0
var drop_color := Color(1.0, 0.7, 0.85, 0.95)
var drop_dark := Color(0.45, 0.16, 0.32, 0.9)
var fall := 0.22
var drop_height := 160.0

var _at := Vector2.ZERO
var _left := 1.0
var _lead := 1.0
var _lock := 0.3


## A drop landing at `at` in `lead` seconds, locked for the last `lock` of them.
func place(at: Vector2, lead: float, lock: float) -> void:
	_at = at
	_lead = maxf(lead, 0.01)
	_left = lead
	_lock = lock
	_shown = true
	_striking = 0.0
	_progress = 0.0
	_locked = false
	queue_redraw()


## Counts down; true on the frame the drop lands (then it flashes and goes).
func tick(delta: float) -> bool:
	if not _shown or _striking > 0.0:
		return false
	_left -= delta
	_progress = clampf(1.0 - _left / _lead, 0.0, 1.0)
	_locked = _left <= _lock
	queue_redraw()
	if _left > 0.0:
		return false
	strike()
	return true


func point() -> Vector2:
	return _at


func _draw() -> void:
	if not _shown:
		return
	var tint := _tint()
	var r := radius * lerpf(0.55, 1.0, minf(_progress * 1.4, 1.0))
	var axes := Vector2(r, r * 0.7)
	var ring := PackedVector2Array()
	for i in 20:
		ring.append(_at + Vector2.from_angle(TAU * i / 20.0) * axes)
	draw_colored_polygon(ring, Color(tint, FILL_ALPHA * lerpf(0.5, 1.0, _progress)))
	var cells: Array[Vector2] = []
	var solid := _locked or _striking > 0.0
	var steps := int(TAU * r / TEXEL)
	for i in steps:
		if solid or i % 5 < 3:
			cells.append(_at + Vector2.from_angle(TAU * i / steps) * axes)
	_draw_cells(cells, tint)
	# The drop falling in.
	if _striking <= 0.0 and _left < fall:
		var t := 1.0 - _left / fall
		var at := ((_at - Vector2(0.0, drop_height * (1.0 - t * t))) / TEXEL).floor() * TEXEL
		draw_rect(Rect2(at + Vector2(-TEXEL, -TEXEL * 3.0), Vector2(TEXEL * 3.0, TEXEL * 4.0)), drop_dark)
		draw_rect(Rect2(at + Vector2(0.0, -TEXEL * 3.0), Vector2(TEXEL, TEXEL * 3.0)), drop_color)
		draw_rect(Rect2(at + Vector2(-TEXEL, -TEXEL * 2.0), Vector2(TEXEL * 3.0, TEXEL * 2.0)), drop_color)
