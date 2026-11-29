class_name NelvarThicketRoutes
extends RefCounted
## The ant trails' search grid: cells a trail may not cross (with room for its width) and
## the cost of the others, and A* over it from one clearing to another, pulled straight
## and rounded. Built once per map by NelvarThicketLayout._trails.

## The trails' search grid.
const ROUTE_CELL := 32.0

var _route_origin := Vector2.ZERO
var _route_size := Vector2i.ZERO
var _route_blocked := PackedByteArray()
var _route_cost := PackedFloat32Array()


## Cells a trail may not cross (`keep` from its centre line, with room for its width) and
## the cost of the others: dearer near the trunks, a little noise for the wander.
func _init(data: NelvarThicketData, keep: float, rng: RandomNumberGenerator) -> void:
	var reach := data.valley.reach()
	_route_origin = -Vector2.ONE * reach
	_route_size = Vector2i((Vector2.ONE * reach * 2.0 / ROUTE_CELL).ceil()) + Vector2i.ONE
	var count := _route_size.x * _route_size.y
	_route_blocked.resize(count)
	_route_cost.resize(count)
	var salt := rng.randi() & 0xffff
	for y in _route_size.y:
		for x in _route_size.x:
			var point := _route_origin + (Vector2(x, y) + Vector2(0.5, 0.5)) * ROUTE_CELL
			var index := y * _route_size.x + x
			var blocked := data.valley.signed_distance(point) < keep + 80.0
			var cost := 1.0 + NelvarPixelArt.value_noise(point.x / 260.0, point.y / 260.0, salt) * 0.8
			if not blocked:
				for giant in data.giants:
					var edge := giant.edge_distance(point)
					if edge < keep + 40.0:
						blocked = true
						break
					cost += 2.5 * (1.0 - smoothstep(keep, keep + 260.0, edge))
			if not blocked and data.pond_depth(point) > -(keep + 30.0):
				blocked = true
			var fallen := data.fallen
			if not blocked and fallen != null and (fallen.covers(point, keep + 30.0) or fallen.plate_blocks(point, keep + 30.0)):
				blocked = true
			_route_blocked[index] = 1 if blocked else 0
			_route_cost[index] = cost


func _route_cell(point: Vector2) -> Vector2i:
	return Vector2i(((point - _route_origin) / ROUTE_CELL).floor()).clamp(Vector2i.ZERO, _route_size - Vector2i.ONE)


func _route_center(cell: Vector2i) -> Vector2:
	return _route_origin + (Vector2(cell) + Vector2(0.5, 0.5)) * ROUTE_CELL


func _route_free(point: Vector2) -> bool:
	var cell := Vector2i(((point - _route_origin) / ROUTE_CELL).floor())
	if cell.x < 0 or cell.y < 0 or cell.x >= _route_size.x or cell.y >= _route_size.y:
		return false
	return _route_blocked[cell.y * _route_size.x + cell.x] == 0


## A* over the grid from a to b, then pulled straight where the grid allows and rounded.
func route(a: Vector2, b: Vector2) -> PackedVector2Array:
	var start := _route_cell(a)
	var goal := _route_cell(b)
	var width := _route_size.x
	var count := _route_size.x * _route_size.y
	var cost := PackedFloat32Array()
	cost.resize(count)
	cost.fill(INF)
	var came := PackedInt32Array()
	came.resize(count)
	came.fill(-1)
	var closed := PackedByteArray()
	closed.resize(count)
	var heap_keys := PackedFloat32Array()
	var heap_nodes := PackedInt32Array()
	var start_index := start.y * width + start.x
	var goal_index := goal.y * width + goal.x
	cost[start_index] = 0.0
	_heap_push(heap_keys, heap_nodes, 0.0, start_index)
	var found := false
	var moves: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
	while heap_nodes.size() > 0:
		var current := _heap_pop(heap_keys, heap_nodes)
		if current == goal_index:
			found = true
			break
		if closed[current] == 1:
			continue
		closed[current] = 1
		var cx := current % width
		var cy := current / width
		for move in moves:
			var nx := cx + move.x
			var ny := cy + move.y
			if nx < 0 or ny < 0 or nx >= _route_size.x or ny >= _route_size.y:
				continue
			var next := ny * width + nx
			if _route_blocked[next] == 1 and next != goal_index:
				continue
			if move.x != 0 and move.y != 0 and (_route_blocked[cy * width + nx] == 1 or _route_blocked[ny * width + cx] == 1):
				continue
			var step := 1.4142 if move.x != 0 and move.y != 0 else 1.0
			var total := cost[current] + step * (_route_cost[next] + _route_cost[current]) * 0.5
			if total < cost[next]:
				cost[next] = total
				came[next] = current
				_heap_push(heap_keys, heap_nodes, total + Vector2(nx - goal.x, ny - goal.y).length(), next)
	if not found:
		return PackedVector2Array()
	var cells: Array[Vector2] = []
	var at := goal_index
	while at != -1:
		cells.append(_route_center(Vector2i(at % width, at / width)))
		at = came[at]
	cells.reverse()
	cells[0] = a
	cells[cells.size() - 1] = b
	# Pull the line straight where the grid sees through.
	var pulled: Array[Vector2] = [cells[0]]
	var anchor := 0
	while anchor < cells.size() - 1:
		var far := anchor + 1
		for j in range(cells.size() - 1, anchor + 1, -1):
			if j - anchor > 14:
				continue
			if _sight(cells[anchor], cells[j]):
				far = j
				break
		pulled.append(cells[far])
		anchor = far
	# Gentle bends in between, then rounded off.
	var points: Array[Vector2] = [pulled[0]]
	for i in pulled.size() - 1:
		var p := pulled[i]
		var q := pulled[i + 1]
		var pieces := maxi(1, int(p.distance_to(q) / 70.0))
		for k in range(1, pieces + 1):
			points.append(p.lerp(q, float(k) / pieces))
	for pass_index in 2:
		var cut: Array[Vector2] = [points[0]]
		for i in points.size() - 1:
			cut.append(points[i].lerp(points[i + 1], 0.25))
			cut.append(points[i].lerp(points[i + 1], 0.75))
		cut.append(points[points.size() - 1])
		points = cut
	for point in points:
		if not _route_free(point) and point.distance_to(a) > ROUTE_CELL and point.distance_to(b) > ROUTE_CELL:
			return PackedVector2Array(pulled)
	return PackedVector2Array(points)


func _sight(a: Vector2, b: Vector2) -> bool:
	var steps := maxi(1, int(a.distance_to(b) / 10.0))
	for k in steps + 1:
		var point := a.lerp(b, float(k) / steps)
		if not _route_free(point) and point.distance_to(a) > ROUTE_CELL and point.distance_to(b) > ROUTE_CELL:
			return false
	return true


func _heap_push(keys: PackedFloat32Array, nodes: PackedInt32Array, key: float, node: int) -> void:
	keys.append(key)
	nodes.append(node)
	var i := keys.size() - 1
	while i > 0:
		var parent := (i - 1) >> 1
		if keys[parent] <= keys[i]:
			break
		var k := keys[parent]
		keys[parent] = keys[i]
		keys[i] = k
		var n := nodes[parent]
		nodes[parent] = nodes[i]
		nodes[i] = n
		i = parent


func _heap_pop(keys: PackedFloat32Array, nodes: PackedInt32Array) -> int:
	var top := nodes[0]
	var last := keys.size() - 1
	keys[0] = keys[last]
	nodes[0] = nodes[last]
	keys.resize(last)
	nodes.resize(last)
	var i := 0
	while true:
		var left := i * 2 + 1
		var right := left + 1
		var smallest := i
		if left < last and keys[left] < keys[smallest]:
			smallest = left
		if right < last and keys[right] < keys[smallest]:
			smallest = right
		if smallest == i:
			break
		var k := keys[smallest]
		keys[smallest] = keys[i]
		keys[i] = k
		var n := nodes[smallest]
		nodes[smallest] = nodes[i]
		nodes[i] = n
		i = smallest
	return top
