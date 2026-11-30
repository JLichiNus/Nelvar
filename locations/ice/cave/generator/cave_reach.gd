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
## Open floor; where one can walk (open and not blocked by a hazard kept so far), and how
## many cells that is.
var _reach_size := Vector2i.ZERO
var _open := PackedByteArray()
var _walk := PackedByteArray()
var _free := 0
## What _with_blocked() found: the cells one could walk on that it blocks.
var _newly_blocked := 0


func _init(data: NelvarCaveData) -> void:
	_data = data
	_reach_base()


## Blocks the cells where `depth` (a Callable of a point) is above -4, within `box`, if
## the cave stays whole with them blocked; false (and nothing blocked) otherwise.
func block(box: Rect2, depth: Callable) -> bool:
	var walk := _with_blocked(box, depth)
	if not _reachable(walk, _free - _newly_blocked):
		return false
	_walk = walk
	_free -= _newly_blocked
	return true


## The open floor on the reachability grid (where the player fits): the walls' depth
## (NelvarCaveData.wall_depth) written out.
func _reach_base() -> void:
	_reach_size = Vector2i((_data.bounds.size / CELL).ceil())
	_open.resize(_reach_size.x * _reach_size.y)
	_open.fill(0)
	_free = 0
	var sdf := _data.sdf
	var sdf_origin := _data.sdf_origin
	var sdf_w := _data.sdf_size.x
	var sdf_h := _data.sdf_size.y
	var sdf_cell := NelvarCaveData.CELL
	for y in _reach_size.y:
		for x in _reach_size.x:
			var f := (_reach_center(x, y) - sdf_origin) / sdf_cell
			var fx := floori(f.x)
			var fy := floori(f.y)
			var depth := 1000.0
			if fx >= 0 and fy >= 0 and fx < sdf_w - 1 and fy < sdf_h - 1:
				var tx := f.x - fx
				var i := fy * sdf_w + fx
				depth = lerpf(lerpf(sdf[i], sdf[i + 1], tx), lerpf(sdf[i + sdf_w], sdf[i + sdf_w + 1], tx), f.y - fy)
			if depth < -BODY:
				_open[y * _reach_size.x + x] = 1
				_free += 1
	_walk = _open.duplicate()


func _reach_center(x: int, y: int) -> Vector2:
	return _data.bounds.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * CELL


## Blocks the cells where `depth` (a Callable of a point) is above -4, within `box`; the
## result is a copy of the walkable cells without them (_newly_blocked counts those that
## were walkable).
func _with_blocked(box: Rect2, depth: Callable) -> PackedByteArray:
	var walk := _walk.duplicate()
	_newly_blocked = 0
	var from := Vector2i(((box.position - _data.bounds.position) / CELL).floor()).max(Vector2i.ZERO)
	var to := Vector2i(((box.end - _data.bounds.position) / CELL).floor()).min(_reach_size - Vector2i.ONE)
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			var index := y * _reach_size.x + x
			if walk[index] == 1 and float(depth.call(_reach_center(x, y))) > -4.0:
				walk[index] = 0
				_newly_blocked += 1
	return walk


## True when, on `walk` (`free` cells), nearly all the open floor and every hall can be
## walked to from the start. A breadth-first search with the 8 neighbours written out: a
## diagonal step needs both corner cells walkable.
func _reachable(walk: PackedByteArray, free: int) -> bool:
	var start := Vector2i(((_data.spawn_position - _data.bounds.position) / CELL).floor())
	var first := start.y * _reach_size.x + start.x
	if walk[first] == 0:
		return false
	var w := _reach_size.x
	var n := walk.size()
	var seen := PackedByteArray()
	seen.resize(n)
	seen.fill(0)
	seen[first] = 1
	var queue := PackedInt32Array()
	queue.resize(n)
	queue[0] = first
	var tail := 1
	var total := 0
	while total < tail:
		var index := queue[total]
		total += 1
		var x := index % w
		var left := x > 0
		var right := x < w - 1
		var up := index >= w
		var down := index < n - w
		var walk_left := left and walk[index - 1] == 1
		var walk_right := right and walk[index + 1] == 1
		var walk_up := up and walk[index - w] == 1
		var walk_down := down and walk[index + w] == 1
		if walk_left and seen[index - 1] == 0:
			seen[index - 1] = 1
			queue[tail] = index - 1
			tail += 1
		if walk_right and seen[index + 1] == 0:
			seen[index + 1] = 1
			queue[tail] = index + 1
			tail += 1
		if walk_up and seen[index - w] == 0:
			seen[index - w] = 1
			queue[tail] = index - w
			tail += 1
		if walk_down and seen[index + w] == 0:
			seen[index + w] = 1
			queue[tail] = index + w
			tail += 1
		var k := index - w - 1
		if walk_up and walk_left and walk[k] == 1 and seen[k] == 0:
			seen[k] = 1
			queue[tail] = k
			tail += 1
		k = index - w + 1
		if walk_up and walk_right and walk[k] == 1 and seen[k] == 0:
			seen[k] = 1
			queue[tail] = k
			tail += 1
		k = index + w - 1
		if walk_down and walk_left and walk[k] == 1 and seen[k] == 0:
			seen[k] = 1
			queue[tail] = k
			tail += 1
		k = index + w + 1
		if walk_down and walk_right and walk[k] == 1 and seen[k] == 0:
			seen[k] = 1
			queue[tail] = k
			tail += 1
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
