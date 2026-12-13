class_name NelvarSwipeMark
extends NelvarRhinoMark
## Where the Frozen Beast's paw sweeps (NelvarFrozenBeast): a sector before it on the floor,
## a dark twin line on its arc and sides, dashed while it follows the beast and solid once it
## locks. In its second phase two sectors (the left paw, then the right) show from the start,
## the second dimmer until the first has struck; each locks and flashes on its own.

var radius := 150.0

var _center := Vector2.ZERO
## Per sector: Vector4(from angle, to angle, locked 0/1, dim 0/1).
var _arcs: Array[Vector4] = []
## Struck sectors flashing out: Vector4(from, to, time left, 0).
var _flashes: Array[Vector4] = []


## The sectors round `center` (world angles).
func aim(center: Vector2, sectors: Array[Vector4], progress: float) -> void:
	_shown = true
	_center = center
	_arcs = sectors.duplicate()
	_progress = clampf(progress, 0.0, 1.0)
	set_process(true)
	queue_redraw()


## Sector `arc` (from, to) strikes: a white flash, then it goes.
func flash(arc: Vector4) -> void:
	_flashes.append(Vector4(arc.x, arc.y, STRIKE_TIME, 0.0))
	set_process(true)


func clear() -> void:
	_arcs.clear()
	super()


func arcs() -> Array[Vector4]:
	return _arcs


func _process(delta: float) -> void:
	for i in range(_flashes.size() - 1, -1, -1):
		_flashes[i].z -= delta
		if _flashes[i].z <= 0.0:
			_flashes.remove_at(i)
	if _arcs.is_empty() and _flashes.is_empty():
		_shown = false
		set_process(false)
	queue_redraw()


func _draw() -> void:
	for arc in _arcs:
		var tint := lock_color if arc.z > 0.5 else color
		tint.a *= lerpf(0.55, 1.0, _progress) * (0.45 if arc.w > 0.5 else 1.0)
		_sector(arc.x, arc.y, tint, arc.z > 0.5, FILL_ALPHA * lerpf(0.5, 1.0, _progress))
	for flashing in _flashes:
		var tint := Color(lock_color, lock_color.a * flashing.z / STRIKE_TIME)
		_sector(flashing.x, flashing.y, tint, true, FILL_ALPHA * 2.0)


func _sector(from: float, to: float, tint: Color, solid: bool, fill: float) -> void:
	var fan := PackedVector2Array([_center])
	for i in 17:
		fan.append(_center + Vector2.from_angle(lerpf(from, to, i / 16.0)) * radius)
	draw_colored_polygon(fan, Color(tint, fill))
	var cells: Array[Vector2] = []
	for a: float in [from, to]:
		_line_cells(cells, _center + Vector2.from_angle(a) * 36.0, _center + Vector2.from_angle(a) * radius, solid)
	var arc := radius * absf(to - from)
	var count := maxi(8, ceili(arc / TEXEL))
	for i in count + 1:
		if solid or fmod(arc * i / count, DASH_PERIOD) < DASH_ON:
			cells.append(_center + Vector2.from_angle(lerpf(from, to, float(i) / count)) * radius)
	_draw_cells(cells, tint)
