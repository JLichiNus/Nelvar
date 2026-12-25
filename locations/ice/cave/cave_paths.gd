class_name NelvarCavePaths
extends RefCounted
## The enemy spawner's way on foot through the cave (NelvarCaveData.path_distance): a
## grid of NelvarCaveData.PATH_CELL over the cave, its walkable cells (off the walls,
## out of the chasms and the open water, found once) and Dijkstra over them from the
## player's cell. As the player moves on it is searched again a little every physics step
## (tend()), the last search's distances good meanwhile: all of it at once is a long frame.

const CELL := NelvarCaveData.PATH_CELL
## How far the search goes (world units).
const REACH := 2600.0
## tend(): physics steps from one search's end to the next one's start, the cells a step
## looks at, and how many cells the player may have left the last search's start behind
## before distance() searches anew on the spot (a jump across the cave).
const REST_STEPS := 15
const STEP_CELLS := 350
const STALE_CELLS := 12
const NOWHERE := Vector2i(-1073741824, 0)
const STEPS: Array[Vector3i] = [Vector3i(1, 0, 10), Vector3i(-1, 0, 10), Vector3i(0, 1, 10), Vector3i(0, -1, 10),
	Vector3i(1, 1, 14), Vector3i(-1, 1, 14), Vector3i(1, -1, 14), Vector3i(-1, -1, 14)]

## The grid's corner (the cave's bounds); no reference to the cave itself, which keeps this.
var _origin := Vector2.ZERO
var _size := Vector2i.ZERO
var _walkable := PackedByteArray()
## The cell the distances are from; none yet.
var _from := NOWHERE
var _distances := PackedFloat32Array()
## The search going on: the cell it is from (NOWHERE: none), its distances so far, the
## buckets of cells by their cost, the bucket and the place in it that come next.
var _next_from := NOWHERE
var _next := PackedFloat32Array()
var _costs := PackedInt32Array()
var _buckets: Array = []
var _bucket := 0
var _place := 0
var _rest := 0
## Walkable cells closed by the seals now (block()).
var _blocked := PackedInt32Array()


## Builds the walkable cells now, row by row on several cores.
func _init(data: NelvarCaveData) -> void:
	_origin = data.bounds.position
	_build_walkable(data)


## Length of the way on foot from `origin` to the point; INF where it cannot be walked to
## (or is further than about REACH).
func distance(origin: Vector2, point: Vector2) -> float:
	var start := _cell_of(origin)
	if _apart(start, _from) > STALE_CELLS:
		if _next_from == NOWHERE or _apart(start, _next_from) > STALE_CELLS:
			_begin(start)
		_search(1 << 30)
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


## Every physics step, the player at `origin`: the next search goes on a little, or starts.
func tend(origin: Vector2) -> void:
	if _next_from != NOWHERE:
		_search(STEP_CELLS)
		return
	_rest += 1
	if _rest < REST_STEPS or _from == NOWHERE:
		return
	var start := _cell_of(origin)
	if start != _from:
		_begin(start)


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
	_from = NOWHERE
	_next_from = NOWHERE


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


static func _apart(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## A new search from `start`: Dijkstra over the grid (steps of 10 and 14 tenths of a cell in
## buckets), as far as about REACH; _search() does it.
func _begin(start: Vector2i) -> void:
	_next_from = start
	_rest = 0
	_next = PackedFloat32Array()
	_next.resize(_size.x * _size.y)
	_next.fill(INF)
	_costs.resize(_size.x * _size.y)
	_costs.fill(1 << 30)
	_buckets.resize(int(REACH / CELL * 10.0) + 15)
	for i in _buckets.size():
		_buckets[i] = PackedInt32Array()
	_bucket = 0
	_place = 0
	if start.x < 0 or start.y < 0 or start.x >= _size.x or start.y >= _size.y:
		return
	var first := start.y * _size.x + start.x
	_costs[first] = 0
	_buckets[0].append(first)


## Goes on with the search over `cells` more cells; its distances take the old ones' place
## once it is over.
func _search(cells: int) -> void:
	var limit := int(REACH / CELL * 10.0)
	var width := _size.x
	var height := _size.y
	while _bucket < limit:
		var bucket: PackedInt32Array = _buckets[_bucket]
		if _place >= bucket.size():
			_bucket += 1
			_place = 0
			continue
		if cells <= 0:
			return
		var index := bucket[_place]
		_place += 1
		if _costs[index] != _bucket:
			continue
		cells -= 1
		_next[index] = _bucket * CELL / 10.0
		var x := index % width
		var y := index / width
		for step in STEPS:
			var nx := x + step.x
			var ny := y + step.y
			if nx < 0 or ny < 0 or nx >= width or ny >= height:
				continue
			var next := ny * width + nx
			if _walkable[next] == 0:
				continue
			if step.z == 14 and (_walkable[y * width + nx] == 0 or _walkable[ny * width + x] == 0):
				continue
			var value := _bucket + step.z
			if value < _costs[next] and value < limit:
				_costs[next] = value
				_buckets[value].append(next)
	_from = _next_from
	_distances = _next
	_next_from = NOWHERE
