class_name NelvarCaveWalls
extends RefCounted
## The cave's walls as collision: the zero line of NelvarCaveData's distance field by
## marching squares (straight between the samples, where the field crosses zero), cut
## into chunks of CHUNK so the broad phase never tests the whole cave. The bodies are on
## World and on Walls (NelvarCaveData.WALL_SIGHT_LAYER), so a sight line sees them and
## not the things.

const CHUNK := 512.0
const CELL := NelvarCaveData.CELL


## Segments of the zero line (pairs of points), keyed by chunk; the chunks in the order
## a scan row by row first meets them, each chunk's segments in that order too. The rows
## run on several cores (_row()), and are joined here in order.
static func segments(cave: NelvarCaveData) -> Dictionary:
	var rows: Array = []
	rows.resize(maxi(cave.sdf_size.y - 1, 0))
	var sdf := cave.sdf
	var w := cave.sdf_size.x
	var origin := cave.sdf_origin
	var group := WorkerThreadPool.add_group_task(func(y: int) -> void:
		rows[y] = _row(sdf, w, origin, y, 0, w - 1), rows.size(), NelvarPaintQueue.threads, true, "Cave walls")
	WorkerThreadPool.wait_for_group_task_completion(group)
	return _joined(rows)


## The same of the walls `sdf` (a distance field on the cave's grid), only the chunks that
## touch `area` (world), one row after another: for a thread beside the game.
static func segments_in(cave: NelvarCaveData, sdf: PackedFloat32Array, area: Rect2) -> Dictionary:
	var from := (area.position / CHUNK).floor() * CHUNK
	var to := ((area.end / CHUNK).floor() + Vector2.ONE) * CHUNK
	# The cells whose corners lie in those chunks.
	var low := Vector2i(((from - cave.sdf_origin) / CELL).ceil()).max(Vector2i.ZERO)
	var high := Vector2i(((to - cave.sdf_origin) / CELL).ceil()).min(cave.sdf_size - Vector2i.ONE)
	var rows: Array = []
	for y in range(low.y, high.y):
		rows.append(_row(sdf, cave.sdf_size.x, cave.sdf_origin, y, low.x, high.x))
	return _joined(rows)


## The rows' segments (_row()) by chunk.
static func _joined(rows: Array) -> Dictionary:
	# Per chunk, its pieces from the rows in order; a chunk comes in where it first shows.
	var pieces := {}
	for row: Array in rows:
		var runs: PackedInt32Array = row[0]
		var points: PackedVector2Array = row[1]
		for r in range(0, runs.size(), 3):
			var key := Vector2i(runs[r], runs[r + 1])
			var end := runs[r + 5] if r + 3 < runs.size() else points.size()
			if not pieces.has(key):
				pieces[key] = []
			pieces[key].append(points.slice(runs[r + 2], end))
	var chunks := {}
	for key: Vector2i in pieces:
		var list := PackedVector2Array()
		for piece: PackedVector2Array in pieces[key]:
			list.append_array(piece)
		chunks[key] = list
	return chunks


## One row of cells of the marching squares, from `from_x` up to `to_x`: the segments' points in order, and its runs
## of one chunk as (chunk x, chunk y, first point) triples.
static func _row(sdf: PackedFloat32Array, w: int, origin: Vector2, y: int,
		from_x: int, to_x: int) -> Array:
	var runs := PackedInt32Array()
	var points := PackedVector2Array()
	var last := Vector2i(1 << 30, 1 << 30)
	var i := y * w
	var s10 := sdf[i + from_x]
	var s11 := sdf[i + from_x + w]
	for x in range(from_x, to_x):
		var s00 := s10
		var s01 := s11
		s10 = sdf[i + x + 1]
		s11 = sdf[i + x + w + 1]
		var inside00 := s00 > 0.0
		if inside00 == (s10 > 0.0) and inside00 == (s01 > 0.0) and inside00 == (s11 > 0.0):
			continue
		var corner := origin + Vector2(x, y) * CELL
		var key := Vector2i((corner / CHUNK).floor())
		if key != last:
			last = key
			runs.append_array([key.x, key.y, points.size()])
		# Crossings on the edges: top, right, bottom, left (INF where none).
		var top := _cross(s00, s10, corner, corner + Vector2(CELL, 0.0))
		var right := _cross(s10, s11, corner + Vector2(CELL, 0.0), corner + Vector2(CELL, CELL))
		var bottom := _cross(s01, s11, corner + Vector2(0.0, CELL), corner + Vector2(CELL, CELL))
		var left := _cross(s00, s01, corner, corner + Vector2(0.0, CELL))
		var found := 0
		for point in [top, right, bottom, left]:
			if point.is_finite():
				found += 1
		if found == 2:
			for point in [top, right, bottom, left]:
				if point.is_finite():
					points.append(point)
		elif found == 4:
			# A saddle: the middle decides which corners stand apart.
			var middle := (s00 + s10 + s01 + s11) * 0.25
			if (middle > 0.0) == inside00:
				points.append_array([top, right, bottom, left])
			else:
				points.append_array([top, left, right, bottom])
	return [runs, points]


static func _cross(a: float, b: float, from: Vector2, to: Vector2) -> Vector2:
	if (a > 0.0) == (b > 0.0):
		return Vector2.INF
	return from.lerp(to, a / (a - b))


## One static body per chunk of `chunks` (segments()) under `parent`.
static func build(chunks: Dictionary, parent: Node) -> Array[StaticBody2D]:
	var bodies: Array[StaticBody2D] = []
	for key: Vector2i in chunks:
		var list: PackedVector2Array = chunks[key]
		if list.is_empty():
			continue
		var body := StaticBody2D.new()
		body.name = "Walls_%d_%d" % [key.x, key.y]
		body.collision_layer = NelvarObstacle.WORLD_LAYER | NelvarCaveData.WALL_SIGHT_LAYER
		body.collision_mask = 0
		var shape := ConcavePolygonShape2D.new()
		shape.segments = list
		var collider := CollisionShape2D.new()
		collider.shape = shape
		body.add_child(collider)
		parent.add_child(body)
		bodies.append(body)
	return bodies
