class_name NelvarIslandPieces
extends Node2D
## The Wanderer's island broken to pieces, falling with them (NelvarIslandsExpulsion): each a cell
## of the ground's cracks (island_cells.gdshader), turning, flying apart; the ones sinking faster
## shrink into the clouds, a few come up past the eye. All of them are one draw call
## (island_pieces.gdshader). In a view of a fragment per art pixel; a unit is one, and its
## points are the world's art pixels.
##
## What stood on the ground goes with its piece: place().

const SHADER := preload("res://locations/air/islands/island_pieces.gdshader")
## The size of a cell, art pixels, and the sites' picture: a site a cell, over and over.
const CELL := 42.0
const SITES := 64
## The eye over them, art pixels.
const HEIGHT := 130.0
## A quad's half: the farthest a cell reaches from its site, its side under it.
const REACH := 68.0
## How deep one is lost in the clouds, and how near over them it is dropped.
const LOST := 330.0
const NEAREST := -62.0
## The break runs out from the Wanderer, art pixels a second.
const RUN := 620.0
const PULL := 340.0


class Piece:
	var cell := Vector2i.ZERO
	var site := Vector2.ZERO
	## Seconds till it breaks off.
	var wait := 0.0
	var off := Vector2.ZERO
	var drift := Vector2.ZERO
	var below := 0.0
	var speed := 0.0
	## The speed it sinks at in the end, below 0 for one that comes up.
	var sink := 0.0
	var turn := 0.0
	var spin := 0.0

	func is_lost() -> bool:
		return below >= LOST or below <= NEAREST


var pieces: Array[Piece] = []

var _bytes := PackedByteArray()
var _by_cell := {}
var _eye := Vector2.ZERO
var _corner := Vector2.ZERO
var _material: ShaderMaterial


## The sites of all cells, a byte a number, for the shader and for site_of() alike.
static func sites(rng: RandomNumberGenerator) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(SITES * SITES * 4)
	for i in bytes.size():
		bytes[i] = rng.randi() & 0xff
	return bytes


static func site_of(bytes: PackedByteArray, cell: Vector2i) -> Vector2:
	var at := (posmod(cell.y, SITES) * SITES + posmod(cell.x, SITES)) * 4
	return (Vector2(cell) + Vector2(0.2, 0.2) + 0.6 * Vector2(bytes[at], bytes[at + 1]) / 255.0) * CELL


## The cell whose piece the point (the world's art pixels) is on, but for its ragged edge.
static func cell_at(bytes: PackedByteArray, point: Vector2) -> Vector2i:
	var here := Vector2i((point / CELL).floor())
	var best := here
	var nearest := INF
	for y in range(-1, 2):
		for x in range(-1, 2):
			var cell := here + Vector2i(x, y)
			var far := point.distance_squared_to(site_of(bytes, cell))
			if far < nearest:
				nearest = far
				best = cell
	return best


## The pieces of `island` in `area` (the world's art pixels), whole yet; the Wanderer at `eye`.
func setup(island: NelvarFallingIsland, bytes: PackedByteArray, area: Rect2, eye: Vector2) -> void:
	_bytes = bytes
	_eye = eye
	_corner = island.corner()
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"ground", island.art.surface_texture)
	_material.set_shader_parameter(&"cells", island.cells.get_texture())
	_material.set_shader_parameter(&"size", Vector2(island.cells.size))
	material = _material
	var land := area.intersection(Rect2(_corner, Vector2(island.cells.size))).grow(CELL)
	var from := Vector2i((land.position / CELL).floor())
	var to := Vector2i((land.end / CELL).ceil())
	for y in range(from.y, to.y):
		for x in range(from.x, to.x):
			var piece := Piece.new()
			piece.cell = Vector2i(x, y)
			piece.site = site_of(bytes, piece.cell)
			_throw(piece)
			pieces.append(piece)
			_by_cell[piece.cell] = piece


func _throw(piece: Piece) -> void:
	var out := piece.site - _eye
	var far := out.length()
	piece.wait = far / RUN
	piece.drift = out.normalized() * randf_range(24.0, 64.0) + Vector2.from_angle(randf() * TAU) * randf_range(4.0, 18.0)
	piece.spin = randf_range(0.4, 2.0) * (1.0 if randf() < 0.5 else -1.0)
	if far < CELL:
		# From right under them: it goes at once, or they would seem to stand on it all the way.
		piece.drift = out.normalized() * randf_range(60.0, 80.0)
		piece.sink = randf_range(220.0, 270.0)
	elif far > CELL * 2.2 and randf() < 0.28:
		# A nearer one coming up would hide them.
		piece.sink = -randf_range(35.0, 95.0)
	else:
		piece.sink = randf_range(24.0, 240.0)


## `real` seconds on.
func advance(real: float, glow: float, deep: float) -> void:
	for piece in pieces:
		if piece.wait > 0.0:
			piece.wait -= real
			continue
		piece.speed = move_toward(piece.speed, piece.sink, PULL * real)
		piece.below += piece.speed * real
		piece.off += piece.drift * real
		piece.turn += piece.spin * minf(absf(piece.speed) / 40.0, 1.0) * real
	pieces.sort_custom(func(a: Piece, b: Piece) -> bool: return a.below > b.below)
	_material.set_shader_parameter(&"glow", glow)
	_material.set_shader_parameter(&"deep", deep)
	queue_redraw()


## 0..1: how lost in the clouds the piece is.
static func fog_of(piece: Piece) -> float:
	return clampf(piece.below / LOST, 0.0, 1.0) if piece.below >= 0.0 \
		else smoothstep(NEAREST * 0.6, NEAREST, piece.below)


## Where the ground's `point` (the world's art pixels) is now: xy; how near: z; how lost: w. Off
## the pieces, where it was.
func place(point: Vector2, cell: Vector2i) -> Vector4:
	var piece: Piece = _by_cell.get(cell)
	if piece == null:
		return Vector4(point.x, point.y, 1.0, 0.0)
	var near := HEIGHT / (HEIGHT + piece.below)
	var at := _eye + (piece.site - _eye + piece.off + (point - piece.site).rotated(piece.turn)) * near
	return Vector4(at.x, at.y, near, fog_of(piece))


func _draw() -> void:
	const CORNERS: Array[Vector2] = [Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(1.0, 1.0), Vector2(-1.0, 1.0)]
	var points := PackedVector2Array()
	var grounds := PackedVector2Array()
	var colors := PackedColorArray()
	var order := PackedInt32Array()
	for piece in pieces:
		if piece.is_lost():
			continue
		var near := HEIGHT / (HEIGHT + piece.below)
		var middle := _eye + (piece.site - _eye + piece.off) * near
		var color := Color(posmod(piece.cell.x, SITES) / 255.0, posmod(piece.cell.y, SITES) / 255.0, fog_of(piece),
			fposmod(piece.turn / TAU, 1.0))
		var first := points.size()
		for way in CORNERS:
			points.append(middle + way.rotated(piece.turn) * REACH * near)
			grounds.append(piece.site - _corner + way * REACH)
			colors.append(color)
		order.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	if not order.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), order, points, colors, grounds)
