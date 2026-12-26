class_name NelvarCraterLair
extends Node2D
## The Fire Giant's lair on a floe or the rock (NelvarCraterData.Lair): patches of black lava
## crust round where it lies, grey at their rims, with a few seams still smouldering. Seen
## from afar, before the giant is: with the column of steam over it and its rumble, the
## player finds the lair by it. Drawn on the floor's grid of art pixels, under everything
## standing; the seams flicker slowly.

const STEP := NelvarFireData.PIXEL
const CRUST := Color(0.07, 0.05, 0.05)
const CRUST_LIGHT := Color(0.15, 0.12, 0.11)
const RIM := Color(0.36, 0.33, 0.31)
const EMBER := Color(1.0, 0.45, 0.1)
const EMBER_DIM := Color(0.55, 0.16, 0.05)
const FLICKER := 0.3

## [cell position, colour], in the order drawn; the seams' cells apart (they flicker).
var _cells: Array[Array] = []
var _seams := PackedVector2Array()
## All of it, in its own coordinates: off the screen it does not flicker.
var _bounds := Rect2()
var _rng := RandomNumberGenerator.new()
var _left := 0.0
var _beat := 0


func setup(lair: NelvarCraterData.Lair) -> void:
	# On a floe it lies over the floe's own node (NelvarCraterMain._giant()).
	z_index = -1 if lair.floe == null else 0
	_rng.seed = lair.appearance_seed
	_cells.clear()
	_seams.clear()
	_bounds = Rect2()
	var spots := lair.spots.duplicate()
	# The biggest patch under the giant itself.
	spots.push_front(Vector3(lair.rest.x, lair.rest.y + 10.0, 74.0))
	for spot: Vector3 in spots:
		var center := Vector2(spot.x, spot.y)
		var axes := Vector2(spot.z, spot.z * 0.62)
		_blob(center, axes + Vector2.ONE * STEP, RIM)
		_blob(center, axes, CRUST)
		var patch := Rect2(center, Vector2.ZERO).grow(spot.z + STEP * 8.0)
		_bounds = _bounds.merge(patch) if _bounds.has_area() else patch
		_blob(center - axes * Vector2(0.25, 0.35), axes * 0.4, CRUST_LIGHT)
		# A seam or two still glowing across it.
		for k in _rng.randi_range(1, 2):
			var at := center + Vector2(_rng.randf_range(-0.5, 0.5) * axes.x, _rng.randf_range(-0.4, 0.4) * axes.y)
			var way := Vector2.from_angle(_rng.randf() * TAU)
			for i in _rng.randi_range(3, 7):
				_seams.append(_snap(at))
				way = way.rotated(_rng.randf_range(-0.7, 0.7))
				at += way * STEP
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		_left = FLICKER
		_beat += 1
		if NelvarViewRect.of(get_viewport(), NelvarViewRect.VIEW_SPARE).intersects(global_transform * _bounds):
			queue_redraw()


## An ellipse of whole art pixels, its rim ragged.
func _blob(center: Vector2, axes: Vector2, color: Color) -> void:
	var from := _snap(center - axes)
	var to := _snap(center + axes)
	var y := from.y
	while y <= to.y:
		var x := from.x
		while x <= to.x:
			var d := ((Vector2(x, y) + Vector2.ONE * STEP * 0.5 - center) / axes).length_squared()
			if d <= 1.0 and (d < 0.7 or _rng.randf() < 0.6):
				_cells.append([Vector2(x, y), color])
			x += STEP
		y += STEP


func _snap(point: Vector2) -> Vector2:
	return (point / STEP).floor() * STEP


func _draw() -> void:
	for cell in _cells:
		draw_rect(Rect2(cell[0], Vector2(STEP, STEP)), cell[1])
	for i in _seams.size():
		var lit := (i * 7 + _beat) % 5 != 0
		draw_rect(Rect2(_seams[i], Vector2(STEP, STEP)), EMBER if lit else EMBER_DIM)
