class_name NelvarCaveReach
extends RefCounted
## The reachability checks of the ice cave's generator: a coarse grid of the open floor
## (where the player fits) and the cells the hazards kept so far block. A new chasm,
## crevasse or melting or open lake is kept only if, with it, nearly all the open floor
## and every hall can still be walked to from the start.
##
## Made once the walls are carved and the start is chosen.

## The search grid.
const CELL := 20.0
const BODY := NelvarPlayer.BODY_RADIUS

var _data: NelvarCaveData
## Open floor, and what the hazards kept so far block.
var _reach_size := Vector2i.ZERO
var _open := PackedByteArray()
var _blocked := PackedByteArray()
var _open_total := 0


func _init(data: NelvarCaveData) -> void:
	_data = data
	_reach_base()


## Blocks the cells where `depth` (a Callable of a point) is above -4, within `box`, if
## the cave stays whole with them blocked; false (and nothing blocked) otherwise.
func block(box: Rect2, depth: Callable) -> bool:
	var blocked := _with_blocked(box, depth)
	if not _reachable(blocked):
		return false
	_blocked = blocked
	return true


## The open floor on the reachability grid (where the player fits).
func _reach_base() -> void:
	_reach_size = Vector2i((_data.bounds.size / CELL).ceil())
	_open.resize(_reach_size.x * _reach_size.y)
	_blocked.resize(_open.size())
	_blocked.fill(0)
	_open_total = 0
	for y in _reach_size.y:
		for x in _reach_size.x:
			var center := _reach_center(x, y)
			var open := _data.wall_depth(center) < -BODY
			_open[y * _reach_size.x + x] = 1 if open else 0
			if open:
				_open_total += 1


func _reach_center(x: int, y: int) -> Vector2:
	return _data.bounds.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * CELL


## Blocks the cells where `depth` (a Callable of a point) is above -4, within `box`; the
## result is a copy of the blocked cells with them added.
func _with_blocked(box: Rect2, depth: Callable) -> PackedByteArray:
	var blocked := _blocked.duplicate()
	var from := Vector2i(((box.position - _data.bounds.position) / CELL).floor()).max(Vector2i.ZERO)
	var to := Vector2i(((box.end - _data.bounds.position) / CELL).floor()).min(_reach_size - Vector2i.ONE)
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			if float(depth.call(_reach_center(x, y))) > -4.0:
				blocked[y * _reach_size.x + x] = 1
	return blocked


## True when, with `blocked`, nearly all the open floor and every hall can be walked to
## from the start.
func _reachable(blocked: PackedByteArray) -> bool:
	var start := Vector2i(((_data.spawn_position - _data.bounds.position) / CELL).floor())
	var first := start.y * _reach_size.x + start.x
	if _open[first] == 0 or blocked[first] == 1:
		return false
	var seen := PackedByteArray()
	seen.resize(_open.size())
	seen[first] = 1
	var queue := PackedInt32Array([first])
	var total := 0
	var w := _reach_size.x
	while total < queue.size():
		var index := queue[total]
		total += 1
		var x := index % w
		var y := index / w
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var nx := x + dx
				var ny := y + dy
				if nx < 0 or ny < 0 or nx >= w or ny >= _reach_size.y:
					continue
				var next := ny * w + nx
				if seen[next] == 1 or _open[next] == 0 or blocked[next] == 1:
					continue
				# A diagonal step needs both corner cells walkable: open and not blocked.
				var side := y * w + nx
				var other := ny * w + x
				if dx != 0 and dy != 0 and (_open[side] == 0 or _open[other] == 0
						or blocked[side] == 1 or blocked[other] == 1):
					continue
				seen[next] = 1
				queue.append(next)
	var free := 0
	for index in _open.size():
		if _open[index] == 1 and blocked[index] == 0:
			free += 1
	if total < free * 0.97:
		return false
	for hall in _data.halls:
		var cell := Vector2i(((hall.shape.center - _data.bounds.position) / CELL).floor())
		var found := false
		for dy in range(-6, 7):
			for dx in range(-6, 7):
				var c := cell + Vector2i(dx, dy)
				if c.x >= 0 and c.y >= 0 and c.x < w and c.y < _reach_size.y and seen[c.y * w + c.x] == 1:
					found = true
		if not found:
			return false
	return true
