class_name NelvarCavePaths
extends RefCounted
## The enemy spawner's way on foot through the cave (NelvarCaveData.path_distance): a
## grid of NelvarCaveData.PATH_CELL over the cave, its walkable cells (off the walls,
## out of the chasms and the open water, found once) and Dijkstra over them from the
## player's cell, searched again when the player moves to another cell.

const CELL := NelvarCaveData.PATH_CELL
## How far the search goes (world units).
const REACH := 2600.0

## The grid's corner (the cave's bounds); no reference to the cave itself, which keeps this.
var _origin := Vector2.ZERO
var _size := Vector2i.ZERO
var _walkable := PackedByteArray()
## The cell the distances are from; none yet.
var _from := Vector2i(-1073741824, 0)
var _distances := PackedFloat32Array()
## Walkable cells closed by the seals now (block()).
var _blocked := PackedInt32Array()


## Builds the walkable cells now, row by row on several cores.
func _init(data: NelvarCaveData) -> void:
	_origin = data.bounds.position
	_build_walkable(data)


## Length of the way on foot from `origin` to the point; INF where it cannot be walked to
## (or is further than about REACH).
func distance(origin: Vector2, point: Vector2) -> float:
	_search_from(_cell_of(origin))
	var cell := _cell_of(point)
	var best := INF
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c := cell + Vector2i(dx, dy)
			if c.x < 0 or c.y < 0 or c.x >= _size.x or c.y >= _size.y:
				continue
			var value := _distances[c.y * _size.x + c.x]
			if value < INF:
				var center := _origin + (Vector2(c) + Vector2(0.5, 0.5)) * CELL
				best = minf(best, value + center.distance_to(point))
	return best


## Closes the cells along `seals` (segments `thick` wide, NelvarCaveData.set_seals()) and
## opens those the last call closed; the distances are searched again.
func block(seals: Array[PackedVector2Array], thick: float) -> void:
	for index in _blocked:
		_walkable[index] = 1
	_blocked.clear()
	# Two cells across at least: no diagonal step slips past.
	var reach := thick * 0.5 + CELL * 0.75
	for seal in seals:
		var from := _cell_of(seal[0].min(seal[1]) - Vector2.ONE * reach).max(Vector2i.ZERO)
		var to := _cell_of(seal[0].max(seal[1]) + Vector2.ONE * reach).min(_size - Vector2i.ONE)
		for y in range(from.y, to.y + 1):
			for x in range(from.x, to.x + 1):
				var index := y * _size.x + x
				if _walkable[index] == 0:
					continue
				var center := _origin + (Vector2(x, y) + Vector2(0.5, 0.5)) * CELL
				if center.distance_to(Geometry2D.get_closest_point_to_segment(center, seal[0], seal[1])) <= reach:
					_walkable[index] = 0
					_blocked.append(index)
	_from = Vector2i(-1073741824, 0)


func _cell_of(point: Vector2) -> Vector2i:
	return Vector2i(((point - _origin) / CELL).floor())


## The walkable cells of the grid, row by row on several cores: off the walls by 6, out
## of the chasms and the open water.
func _build_walkable(data: NelvarCaveData) -> void:
	_size = Vector2i((data.bounds.size / CELL).ceil())
	# Written here, so the buffer is its own before the row tasks write into it.
	_walkable.resize(_size.x * _size.y)
	_walkable.fill(0)
	# Where water_depth() looks at all: the open lakes, each within its reach + 300.
	var waters := PackedVector3Array()
	for i in data.lakes.size():
		if data.pools[i] == NelvarCaveData.Pool.OPEN:
			var shape := data.lakes[i].shape
			waters.append(Vector3(shape.center.x, shape.center.y, pow(shape.reach() + 300.0, 2.0)))
	var group := WorkerThreadPool.add_group_task(_walkable_row.bind(data, waters), _size.y, NelvarPaintQueue.threads,
		true, "Cave paths")
	WorkerThreadPool.wait_for_group_task_completion(group)


## One row of the grid. wall_depth() is written out; chasm_depth() and water_depth()
## are only called where they can find something (a chasm listed in the cell, an open
## lake in reach): elsewhere they give -1000.
func _walkable_row(y: int, data: NelvarCaveData, waters: PackedVector3Array) -> void:
	var walkable := _walkable
	var width := _size.x
	var origin := _origin
	var field := data.sdf
	var field_origin := data.sdf_origin
	var field_w := data.sdf_size.x
	var field_h := data.sdf_size.y
	var chasm_grid := data.chasm_grid
	var line_cell := NelvarCaveData.LINE_CELL
	var sdf_cell := NelvarCaveData.CELL
	for x in width:
		var center := origin + (Vector2(x, y) + Vector2(0.5, 0.5)) * CELL
		var f := (center - field_origin) / sdf_cell
		var fx := floori(f.x)
		var fy := floori(f.y)
		if fx < 0 or fy < 0 or fx >= field_w - 1 or fy >= field_h - 1:
			continue
		var tx := f.x - fx
		var i := fy * field_w + fx
		var top := lerpf(field[i], field[i + 1], tx)
		var bottom := lerpf(field[i + field_w], field[i + field_w + 1], tx)
		if lerpf(top, bottom, f.y - fy) >= -6.0:
			continue
		if chasm_grid.has(Vector2i((center / line_cell).floor())) and data.chasm_depth(center) >= 0.0:
			continue
		var near_water := false
		for water in waters:
			if center.distance_squared_to(Vector2(water.x, water.y)) <= water.z:
				near_water = true
				break
		if near_water and data.water_depth(center) >= 0.0:
			continue
		walkable[y * width + x] = 1


## Dijkstra over the grid from `start` (steps of 10 and 14 tenths of a cell in buckets),
## as far as about REACH; nothing to do while the start stays the same.
func _search_from(start: Vector2i) -> void:
	if start == _from:
		return
	_from = start
	_distances.resize(_size.x * _size.y)
	_distances.fill(INF)
	if start.x < 0 or start.y < 0 or start.x >= _size.x or start.y >= _size.y:
		return
	var limit := int(REACH / CELL * 10.0)
	var buckets: Array = []
	buckets.resize(limit + 15)
	for i in buckets.size():
		buckets[i] = []
	var costs := PackedInt32Array()
	costs.resize(_size.x * _size.y)
	costs.fill(1 << 30)
	var first := start.y * _size.x + start.x
	costs[first] = 0
	buckets[0].append(first)
	var steps: Array[Vector3i] = [Vector3i(1, 0, 10), Vector3i(-1, 0, 10), Vector3i(0, 1, 10), Vector3i(0, -1, 10),
		Vector3i(1, 1, 14), Vector3i(-1, 1, 14), Vector3i(1, -1, 14), Vector3i(-1, -1, 14)]
	for cost in limit:
		var bucket: Array = buckets[cost]
		var k := 0
		while k < bucket.size():
			var index: int = bucket[k]
			k += 1
			if costs[index] != cost:
				continue
			_distances[index] = cost * CELL / 10.0
			var x := index % _size.x
			var y := index / _size.x
			for step in steps:
				var nx := x + step.x
				var ny := y + step.y
				if nx < 0 or ny < 0 or nx >= _size.x or ny >= _size.y:
					continue
				var next := ny * _size.x + nx
				if _walkable[next] == 0:
					continue
				if step.z == 14 and (_walkable[y * _size.x + nx] == 0 or _walkable[ny * _size.x + x] == 0):
					continue
				var value := cost + step.z
				if value < costs[next] and value < limit:
					costs[next] = value
					buckets[value].append(next)
