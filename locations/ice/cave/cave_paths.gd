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
## looks at (more of them once the walls have changed: _stale), and how many cells the player may have left the last search's start behind
## before distance() searches anew on the spot (a jump across the cave).
const REST_STEPS := 8
const STEP_CELLS := 200
const HASTY_CELLS := 350
const STALE_CELLS := 12
const NOWHERE := Vector2i(-1073741824, 0)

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
## The walls or the seals have changed since the search the distances are from: tend() searches
## anew at once, the old distances good meanwhile.
var _stale := false


## Builds the walkable cells now, row by row on several cores.
func _init(data: NelvarCaveData) -> void:
	_origin = data.bounds.position
	_size = _size_of(data)
	_walkable = walkable_cells(data, data.sdf, true)


## Length of the way on foot from `origin` to the point; INF where it cannot be walked to
## (or is further than about REACH). `exact`: never by the walls and seals of a moment ago
## (the search is finished on the spot, a long frame).
func distance(origin: Vector2, point: Vector2, exact := false) -> float:
	var start := _cell_of(origin)
	if exact and _stale or _apart(start, _from) > STALE_CELLS:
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
		_search(HASTY_CELLS if _stale else STEP_CELLS)
		return
	if _stale:
		_begin(_cell_of(origin))
		return
	_rest += 1
	if _rest < REST_STEPS or _from == NOWHERE:
		return
	var start := _cell_of(origin)
	if start != _from:
		_begin(start)


## Closes the cells along `seals` (segments `thick` wide, NelvarCaveData.set_seals()) and
## opens those the last call closed; the distances are searched again (_stale).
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
	_outdate()


## The walls have changed: the walkable cells are now `cells` (walkable_cells()), no seals on
## them; the distances are searched again (_stale).
func rewall(cells: PackedByteArray) -> void:
	_walkable = cells
	_blocked.clear()
	_outdate()


func _outdate() -> void:
	_next_from = NOWHERE
	_stale = _from != NOWHERE


func _cell_of(point: Vector2) -> Vector2i:
	return Vector2i(((point - _origin) / CELL).floor())


static func _size_of(data: NelvarCaveData) -> Vector2i:
	return Vector2i((data.bounds.size / CELL).ceil())


## The walkable cells of the grid with the walls `field` (a distance field on the cave's
## grid): off the walls by 6, out of the chasms and the open water; never the grid's rim
## (_search() looks at a cell's neighbours without asking). Row by row, on several
## cores or, for a thread beside the game, one after another.
static func walkable_cells(data: NelvarCaveData, field: PackedFloat32Array, several_cores: bool) -> PackedByteArray:
	var size := _size_of(data)
	# Written here, so the buffer is its own before the row tasks write into it.
	var cells := PackedByteArray()
	cells.resize(size.x * size.y)
	cells.fill(0)
	# Where water_depth() looks at all: the open lakes, each within its reach + 300.
	var waters := PackedVector3Array()
	for i in data.lakes.size():
		if data.pools[i] == NelvarCaveData.Pool.OPEN:
			var shape := data.lakes[i].shape
			waters.append(Vector3(shape.center.x, shape.center.y, pow(shape.reach() + 300.0, 2.0)))
	if several_cores:
		var group := WorkerThreadPool.add_group_task(_walkable_row.bind(cells, size.x, data, field, waters), size.y,
			NelvarPaintQueue.threads, true, "Cave paths")
		WorkerThreadPool.wait_for_group_task_completion(group)
	else:
		for y in size.y:
			_walkable_row(y, cells, size.x, data, field, waters)
	return cells


## One row of the grid. wall_depth() is written out; chasm_depth() and water_depth()
## are only called where they can find something (a chasm listed in the cell, an open
## lake in reach): elsewhere they give -1000.
static func _walkable_row(y: int, walkable: PackedByteArray, width: int, data: NelvarCaveData,
		field: PackedFloat32Array, waters: PackedVector3Array) -> void:
	var origin := data.bounds.position
	var field_origin := data.sdf_origin
	var field_w := data.sdf_size.x
	var field_h := data.sdf_size.y
	var chasm_grid := data.chasm_grid
	var line_cell := NelvarCaveData.LINE_CELL
	var sdf_cell := NelvarCaveData.CELL
	if y == 0 or y == walkable.size() / width - 1:
		return
	for x in range(1, width - 1):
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
	# On the rim or off the grid: nowhere can be walked to.
	if start.x < 1 or start.y < 1 or start.x >= _size.x - 1 or start.y >= _size.y - 1:
		return
	var first := start.y * _size.x + start.x
	_costs[first] = 0
	_buckets[0].append(first)


## Goes on with the search over `cells` more cells; its distances take the old ones' place
## once it is over. The eight neighbours are written out: this is the most a map's script does
## in a physics step. The grid's rim is never walkable, so none of them is off the grid.
func _search(cells: int) -> void:
	var limit := int(REACH / CELL * 10.0)
	var width := _size.x
	while _bucket < limit:
		# Its cells are all in: a step always leads to a later bucket.
		var bucket: PackedInt32Array = _buckets[_bucket]
		var count := bucket.size()
		var straight := _bucket + 10
		var slanting := _bucket + 14
		var straights: PackedInt32Array = _buckets[straight]
		var slantings: PackedInt32Array = _buckets[slanting]
		var value := _bucket * CELL / 10.0
		while _place < count:
			if cells <= 0:
				return
			var index := bucket[_place]
			_place += 1
			if _costs[index] != _bucket:
				continue
			cells -= 1
			_next[index] = value
			var east := _walkable[index + 1]
			var west := _walkable[index - 1]
			var next := index + 1
			if east and straight < _costs[next]:
				_costs[next] = straight
				straights.append(next)
			next = index - 1
			if west and straight < _costs[next]:
				_costs[next] = straight
				straights.append(next)
			# Slanting only between two open cells: never past a corner.
			next = index + width
			if _walkable[next]:
				if straight < _costs[next]:
					_costs[next] = straight
					straights.append(next)
				if east and slanting < _costs[next + 1] and _walkable[next + 1]:
					_costs[next + 1] = slanting
					slantings.append(next + 1)
				if west and slanting < _costs[next - 1] and _walkable[next - 1]:
					_costs[next - 1] = slanting
					slantings.append(next - 1)
			next = index - width
			if _walkable[next]:
				if straight < _costs[next]:
					_costs[next] = straight
					straights.append(next)
				if east and slanting < _costs[next + 1] and _walkable[next + 1]:
					_costs[next + 1] = slanting
					slantings.append(next + 1)
				if west and slanting < _costs[next - 1] and _walkable[next - 1]:
					_costs[next - 1] = slanting
					slantings.append(next - 1)
		_bucket += 1
		_place = 0
	_from = _next_from
	_stale = false
	_distances = _next
	_next_from = NOWHERE
