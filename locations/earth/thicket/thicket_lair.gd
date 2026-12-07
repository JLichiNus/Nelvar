class_name NelvarThicketLair
extends Node2D
## The Rhino Beetle's lair on the forest floor (NelvarThicketData.Lair): at each of its dig
## spots a pit dug in by the bark and heaps of earth thrown out behind it, pebbles about. It
## is seen from afar, before the beetle is: the player finds the lair by it and by the sound
## of digging. Drawn on the floor's own grid of art pixels, under everything standing.

const STEP := NelvarEarthData.PIXEL
const PIT := Color(0.12, 0.08, 0.05)
const PIT_RIM := Color(0.24, 0.17, 0.1)
const EARTH_DARK := Color(0.27, 0.19, 0.12)
const EARTH := Color(0.38, 0.28, 0.18)
const EARTH_LIGHT := Color(0.55, 0.42, 0.28)
const PEBBLE := Color(0.5, 0.47, 0.42)
const PEBBLE_DARK := Color(0.26, 0.24, 0.21)

## [cell position, colour], in the order drawn.
var _cells: Array[Array] = []
var _rng := RandomNumberGenerator.new()


func setup(lair: NelvarThicketData.Lair) -> void:
	z_index = -1
	_rng.seed = lair.appearance_seed
	_cells.clear()
	for i in lair.spots.size():
		var spot := lair.spots[i]
		var face := lair.faces[i]
		var across := face.orthogonal()
		var heaps: Array[Vector2] = []
		for k in _rng.randi_range(4, 6):
			heaps.append(spot - face * _rng.randf_range(24.0, 80.0) + across * _rng.randf_range(-56.0, 56.0))
		for at in heaps:
			_blob(at + Vector2(0.0, STEP), Vector2(_rng.randf_range(14.0, 22.0), _rng.randf_range(8.0, 12.0)), EARTH_DARK)
		var pit := spot + face * 16.0
		_blob(pit, Vector2(32.0, 18.0), PIT_RIM)
		_blob(pit, Vector2(23.0, 12.0), PIT)
		for at in heaps:
			var size := Vector2(_rng.randf_range(10.0, 17.0), _rng.randf_range(6.0, 9.0))
			_blob(at, size, EARTH)
			_blob(at - Vector2(size.x * 0.3, size.y * 0.4), size * 0.45, EARTH_LIGHT)
		for k in _rng.randi_range(3, 6):
			var at := spot - face * _rng.randf_range(10.0, 110.0) + across * _rng.randf_range(-80.0, 80.0)
			_cells.append([_snap(at) + Vector2(0.0, STEP), PEBBLE_DARK])
			_cells.append([_snap(at), PEBBLE])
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
