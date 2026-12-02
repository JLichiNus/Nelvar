class_name NelvarCaveCarver
extends RefCounted
## The walls' distance field of the ice cave: the floor (halls, niches, passages, less the
## pillars) carved as an exact depth near its outline, thin walls cut away, crumbs of ice
## and pockets of floor cut off from the rest removed, then the signed distance everywhere
## (NelvarCaveData.sdf). Rows and columns run on several cores.
##
## One use: NelvarCaveCarver.new().carve(config, data), after the halls, passages, niches
## and pillars are laid out.

const CELL := NelvarCaveData.CELL
const PIXEL := NelvarIceData.PIXEL
## The floor's depth is taken exactly within this band of the outline, the distance
## transform further in.
const BAND := 24.0
## Rows of samples per bucket of shapes while carving.
const ROWS := 16
const BIG := 1.0e12

var _config: NelvarCaveConfig
var _data: NelvarCaveData
## Carving: the samples' floor depth (exact near the outline), the floor mask.
var _floor := PackedFloat32Array()
var _mask := PackedByteArray()
var _size := Vector2i.ZERO
# The shapes carved, flat for the row tasks (on many threads a GDScript call, or a read of
# another object's field, costs far more than the arithmetic): per shape its kind (0 floor,
# 1 a passage's segment, 2 a pillar), its box's rows (top, bottom: float32, as Rect2 has
# them) and columns of samples, and its index in _radials (kinds 0, 2) or the _seg_ arrays (1).
var _kinds := PackedInt32Array()
var _box_rows := PackedFloat32Array()
var _box_columns := PackedInt32Array()
var _shape_index := PackedInt32Array()
## The radial shapes as NelvarRadial.flatten() has them.
var _radials: Array = []
## Segments: ends, half widths at the ends.
var _seg_a := PackedVector2Array()
var _seg_b := PackedVector2Array()
var _seg_half := PackedFloat64Array()
## Per bucket of ROWS rows: the shapes over it.
var _buckets: Array[PackedInt32Array] = []
var _origin := Vector2.ZERO
var _inner := Rect2()
var _edt := PackedFloat32Array()
var _edt_want := 0
var _thin_vertical := false
var _thin_least := 0.0
## The two distance transforms and the field being filled (read by _sdf_row's threads).
var _to_wall := PackedFloat32Array()
var _to_floor := PackedFloat32Array()
var _sdf_out := PackedFloat32Array()


## Fills data.sdf, sdf_origin and sdf_size.
func carve(config: NelvarCaveConfig, data: NelvarCaveData) -> void:
	_config = config
	_data = data
	_carve()


## The floor (halls, niches, passages, less the pillars) as an exact depth near its
## outline; thin walls cut away (a wall must stand FACE + FACE_SPARE art pixels over each
## south face), crumbs of ice and pockets of floor cut off from the rest removed; then
## the signed distance everywhere.
func _carve() -> void:
	_size = Vector2i((_data.bounds.size / CELL).floor()) + Vector2i.ONE
	_data.sdf_origin = _data.bounds.position
	_data.sdf_size = _size
	_floor.resize(_size.x * _size.y)
	_floor.fill(-BAND - 1.0)
	_mask.resize(_size.x * _size.y)
	_mask.fill(0)
	_origin = _data.sdf_origin
	_inner = _data.bounds.grow(-_config.margin * 0.5)
	_buckets.clear()
	_buckets.resize(_size.y / ROWS + 1)
	for i in _buckets.size():
		_buckets[i] = PackedInt32Array()
	var radials: Array[NelvarRadial] = []
	var shapes: Array = []
	for hall in _data.halls:
		shapes.append([0, hall.shape])
		for column in hall.columns:
			shapes.append([2, column])
	for passage in _data.passages:
		for niche in passage.niches:
			shapes.append([0, niche])
		for i in passage.points.size() - 1:
			shapes.append([1, passage.points[i], passage.points[i + 1], passage.half_widths[i], passage.half_widths[i + 1]])
	_kinds.clear()
	_box_rows.clear()
	_box_columns.clear()
	_shape_index.clear()
	_seg_a.clear()
	_seg_b.clear()
	_seg_half.clear()
	for shape: Array in shapes:
		var box := _shape_box(shape)
		var index := _kinds.size()
		_kinds.append(shape[0])
		_box_rows.append_array([box.position.y, box.end.y])
		_box_columns.append_array([clampi(int((box.position.x - _origin.x) / CELL), 0, _size.x - 1),
			clampi(int((box.end.x - _origin.x) / CELL) + 1, 0, _size.x - 1)])
		if shape[0] == 1:
			_shape_index.append(_seg_a.size())
			_seg_a.append(shape[1])
			_seg_b.append(shape[2])
			_seg_half.append_array([shape[3], shape[4]])
		else:
			_shape_index.append(radials.size())
			radials.append(shape[1])
		var first := clampi(int((box.position.y - _origin.y) / CELL) / ROWS, 0, _buckets.size() - 1)
		var last := clampi(int((box.end.y - _origin.y) / CELL) / ROWS, 0, _buckets.size() - 1)
		for b in range(first, last + 1):
			_buckets[b].append(index)
	_radials = NelvarRadial.flatten(radials)
	var group := WorkerThreadPool.add_group_task(_carve_row, _size.y, NelvarPaintQueue.threads, true, "Cave walls")
	WorkerThreadPool.wait_for_group_task_completion(group)
	# A sample of slack: the outline lies between the samples.
	var least := (NelvarCaveData.FACE + NelvarCaveData.FACE_SPARE) * PIXEL + CELL * 1.5
	for round_index in 2:
		_cut_thin(true, least)
		_cut_thin(false, 2.5 * CELL)
	_cut_thin(true, least)
	_clean_islands()
	_signed_distance()


func _shape_box(shape: Array) -> Rect2:
	match shape[0]:
		1:
			var a: Vector2 = shape[1]
			var b: Vector2 = shape[2]
			var reach := maxf(shape[3], shape[4]) + BAND + CELL
			return Rect2(a.min(b) - Vector2.ONE * reach, (a.max(b) - a.min(b)) + Vector2.ONE * reach * 2.0)
	var radial_shape: NelvarRadial = shape[1]
	var r := radial_shape.reach() + BAND + CELL
	return Rect2(radial_shape.center - Vector2.ONE * r, Vector2.ONE * r * 2.0)


## One row of samples: the deepest floor shape over it, less the pillars and the edge;
## then its mask (1 on the floor). NelvarRadial.signed_distance is written out over the
## flat shapes, term for term (the same to the bit).
func _carve_row(y: int) -> void:
	var floor_depth := _floor
	var origin := _origin
	var py := origin.y + y * CELL
	var row := y * _size.x
	var kinds := _kinds
	var box_rows := _box_rows
	var box_columns := _box_columns
	var shape_index := _shape_index
	var seg_a := _seg_a
	var seg_b := _seg_b
	var seg_half := _seg_half
	var centers: PackedVector2Array = _radials[0]
	var all_axes: PackedVector2Array = _radials[1]
	var amplitudes: PackedFloat32Array = _radials[2]
	var phases: PackedFloat32Array = _radials[3]
	var from: PackedInt32Array = _radials[4]
	var shapes := _buckets[y / ROWS]
	# Floors and passages first (the deepest wins), then the pillars cut into them.
	for pass_index in 2:
		for shape in shapes:
			var kind := kinds[shape]
			if (kind == 2) != (pass_index == 1):
				continue
			if py < box_rows[shape * 2] or py > box_rows[shape * 2 + 1]:
				continue
			var x0 := box_columns[shape * 2]
			var x1 := box_columns[shape * 2 + 1]
			var index := shape_index[shape]
			if kind == 1:
				var a := seg_a[index]
				var b := seg_b[index]
				var ha := seg_half[index * 2]
				var hb := seg_half[index * 2 + 1]
				var span := b - a
				var length_squared := maxf(span.length_squared(), 0.0001)
				for x in range(x0, x1 + 1):
					var p := Vector2(origin.x + x * CELL, py)
					var t := clampf((p - a).dot(span) / length_squared, 0.0, 1.0)
					var d := lerpf(ha, hb, t) - p.distance_to(a + span * t)
					if d > floor_depth[row + x]:
						floor_depth[row + x] = d
				continue
			var center := centers[index]
			var ax := all_axes[index]
			var q0 := from[index]
			var q1 := from[index + 1]
			for x in range(x0, x1 + 1):
				var offset := Vector2(origin.x + x * CELL, py) - center
				var angle := 0.0
				var away := 0.0
				if offset.length_squared() >= 0.0001:
					angle = offset.angle()
					away = offset.length()
				var c := cos(angle)
				var s := sin(angle)
				var bend := 1.0
				for q in range(q0, q1):
					bend += amplitudes[q] * cos(float(q - q0 + 2) * angle + phases[q])
				var d := ax.x * ax.y / sqrt(ax.y * ax.y * c * c + ax.x * ax.x * s * s) * bend - away
				if kind == 0:
					if d > floor_depth[row + x]:
						floor_depth[row + x] = d
				elif -d < floor_depth[row + x]:
					floor_depth[row + x] = -d
	var inner := _inner
	var mask := _mask
	for x in _size.x:
		var px := origin.x + x * CELL
		var edge := minf(minf(px - inner.position.x, inner.end.x - px), minf(py - inner.position.y, inner.end.y - py))
		if edge < floor_depth[row + x]:
			floor_depth[row + x] = edge
		mask[row + x] = 1 if floor_depth[row + x] > 0.0 else 0


## Runs of wall thinner than `least` between floor on both sides (down the columns, or
## along the rows) become floor.
## Each line on its own: lines run on several cores.
func _cut_thin(vertical: bool, least: float) -> void:
	_thin_vertical = vertical
	_thin_least = least
	var lines := _size.x if vertical else _size.y
	var group := WorkerThreadPool.add_group_task(_thin_line, lines, NelvarPaintQueue.threads, true, "Cave thin walls")
	WorkerThreadPool.wait_for_group_task_completion(group)


func _thin_line(line: int) -> void:
	var mask := _mask
	var w := _size.x
	var least := _thin_least
	var first := line if _thin_vertical else line * w
	var stride := w if _thin_vertical else 1
	var length := _size.y if _thin_vertical else w
	var run_start := -1
	for k in length:
		if mask[first + k * stride] == 0:
			if run_start < 0:
				run_start = k
			continue
		if run_start > 0 and (k - run_start) * CELL < least:
			for j in range(run_start, k):
				mask[first + j * stride] = 1
		run_start = -1


## Crumbs of ice (small wall islands) melt into the floor; floor cut off from the main
## floor freezes into the wall.
##
## Labelled by runs (rows of like samples, found with the native find()) joined with the
## runs touching them in the row above: the loops go over runs, not samples. The main
## floor is the biggest piece, the first in reading order on a tie.
func _clean_islands() -> void:
	var mask := _mask
	var w := _size.x
	var h := _size.y
	var starts := PackedInt32Array()
	var ends := PackedInt32Array()
	var kinds := PackedByteArray()
	var row_first := PackedInt32Array()
	row_first.resize(h + 1)
	for y in h:
		row_first[y] = starts.size()
		var base := y * w
		var x := 0
		while x < w:
			var kind := mask[base + x]
			var next := mask.find(1 - kind, base + x + 1)
			var end := w if next < 0 or next >= base + w else next - base
			starts.append(x)
			ends.append(end)
			kinds.append(kind)
			x = end
	var count := starts.size()
	row_first[h] = count
	var parent := PackedInt32Array()
	parent.resize(count)
	for i in count:
		parent[i] = i
	for y in range(1, h):
		var i := row_first[y - 1]
		var i_end := row_first[y]
		var j := row_first[y]
		var j_end := row_first[y + 1]
		while i < i_end and j < j_end:
			if starts[i] < ends[j] and starts[j] < ends[i] and kinds[i] == kinds[j]:
				var a := i
				while parent[a] != a:
					parent[a] = parent[parent[a]]
					a = parent[a]
				var b := j
				while parent[b] != b:
					parent[b] = parent[parent[b]]
					b = parent[b]
				# The root stays the earlier run: the piece's first in reading order.
				if a < b:
					parent[b] = a
				elif b < a:
					parent[a] = b
			if ends[i] <= ends[j]:
				i += 1
			else:
				j += 1
	var sizes := PackedInt32Array()
	sizes.resize(count)
	var borders := PackedByteArray()
	borders.resize(count)
	var roots := PackedInt32Array()
	roots.resize(count)
	for y in h:
		for r in range(row_first[y], row_first[y + 1]):
			var root := r
			while parent[root] != root:
				root = parent[root]
			roots[r] = root
			sizes[root] += ends[r] - starts[r]
			if y == 0 or y == h - 1 or starts[r] == 0 or ends[r] == w:
				borders[root] = 1
	var main_floor := -1
	for r in count:
		if roots[r] == r and kinds[r] == 1 and (main_floor < 0 or sizes[r] > sizes[main_floor]):
			main_floor = r
	for y in h:
		for r in range(row_first[y], row_first[y + 1]):
			var root := roots[r]
			var value := -1
			if kinds[r] == 0:
				if borders[root] == 0 and sizes[root] < 70:
					value = 1
			elif root != main_floor:
				value = 0
			if value >= 0:
				for x in range(y * w + starts[r], y * w + ends[r]):
					mask[x] = value
	_mask = mask


## Signed distance from the mask: the distance transform everywhere, the exact depth near
## an outline the cleaning left alone.
## Row by row on several cores; "near an outline the cleaning changed" (a sample within
## two whose mask and exact depth disagree) is only looked up where the exact depth counts.
func _signed_distance() -> void:
	_to_wall = _transform(0)
	_to_floor = _transform(1)
	_sdf_out = PackedFloat32Array()
	_sdf_out.resize(_mask.size())
	var rows := WorkerThreadPool.add_group_task(_sdf_row, _size.y, NelvarPaintQueue.threads, true, "Cave distance")
	WorkerThreadPool.wait_for_group_task_completion(rows)
	_data.sdf = _sdf_out
	_sdf_out = PackedFloat32Array()
	_to_wall = PackedFloat32Array()
	_to_floor = PackedFloat32Array()


func _sdf_row(y: int) -> void:
	var mask := _mask
	var exacts := _floor
	var to_wall := _to_wall
	var to_floor := _to_floor
	var sdf := _sdf_out
	var w := _size.x
	var h := _size.y
	var y0 := maxi(y - 2, 0)
	var y1 := mini(y + 2, h - 1)
	for x in w:
		var index := y * w + x
		var value: float
		if mask[index] == 1:
			value = -(sqrt(to_wall[index]) * CELL - CELL * 0.5)
		else:
			value = sqrt(to_floor[index]) * CELL - CELL * 0.5
		var exact := exacts[index]
		if absf(exact) < BAND:
			var near := false
			var x0 := maxi(x - 2, 0)
			var x1 := mini(x + 2, w - 1)
			for ny in range(y0, y1 + 1):
				for nx in range(x0, x1 + 1):
					var k := ny * w + nx
					if (mask[k] == 1) != (exacts[k] > 0.0):
						near = true
						break
				if near:
					break
			if not near:
				value = lerpf(-exact, value, smoothstep(BAND * 0.6, BAND, absf(exact)))
		sdf[index] = value


## Squared distance (in samples) to the nearest sample whose mask is `want`
## (Felzenszwalb and Huttenlocher), rows then columns on several cores.
func _transform(want: int) -> PackedFloat32Array:
	_edt = PackedFloat32Array()
	_edt.resize(_mask.size())
	_edt_want = want
	var rows := WorkerThreadPool.add_group_task(_transform_row, _size.y, NelvarPaintQueue.threads, true, "Cave distance rows")
	WorkerThreadPool.wait_for_group_task_completion(rows)
	var columns := WorkerThreadPool.add_group_task(_transform_column, _size.x, NelvarPaintQueue.threads, true, "Cave distance columns")
	WorkerThreadPool.wait_for_group_task_completion(columns)
	return _edt


func _transform_row(y: int) -> void:
	var mask := _mask
	var edt := _edt
	var want := _edt_want
	var w := _size.x
	var row := y * w
	# The row is 0 / BIG, so its transform is the squared distance to the nearest `want`
	# sample (BIG with none): one scan from each side instead of _line_transform().
	var last := -1
	for x in w:
		if mask[row + x] == want:
			last = x
		edt[row + x] = float((x - last) * (x - last)) if last >= 0 else BIG
	last = -1
	for x in range(w - 1, -1, -1):
		if mask[row + x] == want:
			last = x
		if last >= 0:
			edt[row + x] = minf(edt[row + x], float((last - x) * (last - x)))


func _transform_column(x: int) -> void:
	var edt := _edt
	var w := _size.x
	var h := _size.y
	var f := PackedFloat32Array()
	f.resize(h)
	for y in h:
		f[y] = edt[y * w + x]
	var d := _line_transform(f, h)
	for y in h:
		edt[y * w + x] = d[y]


static func _line_transform(f: PackedFloat32Array, n: int) -> PackedFloat32Array:
	var d := PackedFloat32Array()
	d.resize(n)
	var v := PackedInt32Array()
	v.resize(n)
	var z := PackedFloat32Array()
	z.resize(n + 1)
	var k := 0
	v[0] = 0
	z[0] = -BIG
	z[1] = BIG
	for q in range(1, n):
		var fq := f[q] + q * q
		var vk := v[k]
		var s := (fq - (f[vk] + vk * vk)) / (2.0 * (q - vk))
		while s <= z[k]:
			k -= 1
			vk = v[k]
			s = (fq - (f[vk] + vk * vk)) / (2.0 * (q - vk))
		k += 1
		v[k] = q
		z[k] = s
		z[k + 1] = BIG
	k = 0
	for q in n:
		while z[k + 1] < q:
			k += 1
		var r := q - v[k]
		d[q] = minf(r * r + f[v[k]], BIG)
	return d
