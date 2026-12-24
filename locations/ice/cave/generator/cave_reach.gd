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
## Where one can walk (open floor not blocked by a hazard kept so far), and how many cells
## that is.
var _reach_size := Vector2i.ZERO
var _walk := PackedByteArray()
var _free := 0
## What _with_blocked() found: the cells one could walk on that it blocks.
var _newly_blocked := 0
## _parts() of the walkable cells now, for reaches(); made at its first call after a block.
var _now_parts: Array = []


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
	_now_parts = []
	return true


## Whether the player can walk to `point` from the start, with the hazards blocked so far.
func reaches(point: Vector2) -> bool:
	var cell := Vector2i(((point - _data.bounds.position) / CELL).floor())
	if cell.x < 0 or cell.y < 0 or cell.x >= _reach_size.x or cell.y >= _reach_size.y:
		return false
	if _walk[cell.y * _reach_size.x + cell.x] == 0:
		return false
	if _now_parts.is_empty():
		_now_parts = _parts(_walk)
		if _now_parts.is_empty():
			return false
	var row_runs: PackedInt32Array = _now_parts[2]
	for r in range(row_runs[cell.y], row_runs[cell.y + 1]):
		if (_now_parts[0] as PackedInt32Array)[r] <= cell.x and cell.x < (_now_parts[1] as PackedInt32Array)[r]:
			return (_now_parts[3] as PackedInt32Array)[r] == _now_parts[4]
	return false


## The open floor on the reachability grid (where the player fits): the walls' depth
## (NelvarCaveData.wall_depth) written out, row by row on several cores.
func _reach_base() -> void:
	_reach_size = Vector2i((_data.bounds.size / CELL).ceil())
	# Written here, so the buffer is its own before the row tasks write into it.
	_walk.resize(_reach_size.x * _reach_size.y)
	_walk.fill(0)
	var group := WorkerThreadPool.add_group_task(_reach_row, _reach_size.y, NelvarPaintQueue.threads, true,
		"Cave reach")
	WorkerThreadPool.wait_for_group_task_completion(group)
	_free = _walk.count(1)


func _reach_row(y: int) -> void:
	var walk := _walk
	var width := _reach_size.x
	var origin := _data.bounds.position
	var sdf := _data.sdf
	var sdf_origin := _data.sdf_origin
	var sdf_w := _data.sdf_size.x
	var sdf_h := _data.sdf_size.y
	var sdf_cell := NelvarCaveData.CELL
	for x in width:
		var f := (origin + (Vector2(x, y) + Vector2(0.5, 0.5)) * CELL - sdf_origin) / sdf_cell
		var fx := floori(f.x)
		var fy := floori(f.y)
		var depth := 1000.0
		if fx >= 0 and fy >= 0 and fx < sdf_w - 1 and fy < sdf_h - 1:
			var tx := f.x - fx
			var i := fy * sdf_w + fx
			depth = lerpf(lerpf(sdf[i], sdf[i + 1], tx), lerpf(sdf[i + sdf_w], sdf[i + sdf_w + 1], tx), f.y - fy)
		if depth < -BODY:
			walk[y * width + x] = 1


## Blocks the cells where `depth` (a Callable of a point) is above -4, within `box`; the
## result is a copy of the walkable cells without them (_newly_blocked counts those that
## were walkable). The rows of the box are looked at on several cores (`depth` only reads).
func _with_blocked(box: Rect2, depth: Callable) -> PackedByteArray:
	var from := Vector2i(((box.position - _data.bounds.position) / CELL).floor()).max(Vector2i.ZERO)
	var to := Vector2i(((box.end - _data.bounds.position) / CELL).floor()).min(_reach_size - Vector2i.ONE)
	var rows: Array = []
	rows.resize(maxi(to.y - from.y + 1, 0))
	if not rows.is_empty() and from.x <= to.x:
		var base := _walk
		var width := _reach_size.x
		var origin := _data.bounds.position
		var group := WorkerThreadPool.add_group_task(func(r: int) -> void:
			var y := from.y + r
			var found := PackedInt32Array()
			for x in range(from.x, to.x + 1):
				var index := y * width + x
				if base[index] == 1 and float(depth.call(origin + (Vector2(x, y) + Vector2(0.5, 0.5)) * CELL)) > -4.0:
					found.append(index)
			rows[r] = found, rows.size(), NelvarPaintQueue.threads, true, "Cave blocks")
		WorkerThreadPool.wait_for_group_task_completion(group)
	var walk := _walk.duplicate()
	_newly_blocked = 0
	for found in rows:
		if found == null:
			continue
		for index: int in found:
			walk[index] = 0
		_newly_blocked += (found as PackedInt32Array).size()
	return walk


## True when, on `walk` (`free` cells), nearly all the open floor and every hall can be
## walked to from the start. A diagonal step needs both corner cells walkable, so one can
## walk to the cells joined side by side: the runs of walkable cells in each row, joined
## where they overlap the runs of the row above (union-find), are found by native find()
## instead of a search cell by cell.
func _reachable(walk: PackedByteArray, free: int) -> bool:
	var parts := _parts(walk)
	if parts.is_empty():
		return false
	var run_from: PackedInt32Array = parts[0]
	var run_to: PackedInt32Array = parts[1]
	var row_runs: PackedInt32Array = parts[2]
	var parent: PackedInt32Array = parts[3]
	var home: int = parts[4]
	var w := _reach_size.x
	var h := _reach_size.y
	var total := 0
	for r in parent.size():
		if parent[r] == home:
			total += run_to[r] - run_from[r]
	if total < free * 0.97:
		return false
	for hall in _data.halls:
		var cell := Vector2i(((hall.shape.center - _data.bounds.position) / CELL).floor())
		var low := maxi(cell.x - 6, 0)
		var high := mini(cell.x + 6, w - 1)
		var found := false
		for y in range(maxi(cell.y - 6, 0), mini(cell.y + 6, h - 1) + 1):
			for r in range(row_runs[y], row_runs[y + 1]):
				if parent[r] == home and run_from[r] <= high and run_to[r] > low:
					found = true
		if not found:
			return false
	return true


## The runs of walkable cells of `walk`, row by row, joined into parts: [run_from, run_to,
## row_runs, parent (each run's part), the start's part]; empty when the start's cell is not
## walkable.
func _parts(walk: PackedByteArray) -> Array:
	var start := Vector2i(((_data.spawn_position - _data.bounds.position) / CELL).floor())
	if walk[start.y * _reach_size.x + start.x] == 0:
		return []
	var w := _reach_size.x
	var h := _reach_size.y
	# Runs [from, to) of each row; a row's runs are row_runs[y] up to row_runs[y + 1].
	var run_from := PackedInt32Array()
	var run_to := PackedInt32Array()
	var row_runs := PackedInt32Array()
	row_runs.resize(h + 1)
	for y in h:
		row_runs[y] = run_from.size()
		var row := y * w
		var end := row + w
		var at := walk.find(1, row)
		while at != -1 and at < end:
			var stop := walk.find(0, at)
			if stop == -1 or stop > end:
				stop = end
			run_from.append(at - row)
			run_to.append(stop - row)
			if stop == end:
				break
			at = walk.find(1, stop)
	row_runs[h] = run_from.size()
	var parent := PackedInt32Array()
	parent.resize(run_from.size())
	for i in parent.size():
		parent[i] = i
	for y in range(1, h):
		var a := row_runs[y - 1]
		var a_end := row_runs[y]
		var b := a_end
		var b_end := row_runs[y + 1]
		while a < a_end and b < b_end:
			if run_from[a] < run_to[b] and run_from[b] < run_to[a]:
				var ra := a
				while parent[ra] != ra:
					ra = parent[ra]
				var rb := b
				while parent[rb] != rb:
					rb = parent[rb]
				if ra != rb:
					parent[maxi(ra, rb)] = mini(ra, rb)
				parent[a] = mini(ra, rb)
				parent[b] = mini(ra, rb)
			if run_to[a] < run_to[b]:
				a += 1
			else:
				b += 1
	# Roots in order: a run's parent comes before it, so one pass resolves them all.
	for i in parent.size():
		parent[i] = parent[parent[i]]
	var home := -1
	for r in range(row_runs[start.y], row_runs[start.y + 1]):
		if run_from[r] <= start.x and start.x < run_to[r]:
			home = parent[r]
	return [run_from, run_to, row_runs, parent, home]
