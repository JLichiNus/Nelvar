class_name NelvarCaveDropStage
extends NelvarCaveLayout
## The ice cave generator's drops: chasms through the dark and cold halls and across the
## passages, with ice arches and narrow places to run or fly over, and short crevasses in
## the halls' floor, each with a snow bridge. A drop that would cut a hall (or most of the
## floor) off is not kept (NelvarCaveReach). Also the depth queries over them the later
## stages keep clear of.

var _reach: NelvarCaveReach


## Chasms through dark or cold halls and across passages; each keeps the cave whole (an
## arch where it must), or is dropped.
func _chasms(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.chasms.x, _config.chasms.y)
	var options: Array = []
	for h in _data.halls.size():
		var hall := _data.halls[h]
		if (hall.zone == Zone.DARK or hall.zone == Zone.COLD) and h != _data.start_hall \
				and minf(hall.shape.axes.x, hall.shape.axes.y) > 250.0:
			options.append([0, h])
	for p in _data.passages.size():
		var passage := _data.passages[p]
		if passage.length() > 420.0 and not passage.icy and _data.halls[passage.to].is_main() \
				and passage.from != _data.start_hall and passage.to != _data.start_hall:
			options.append([1, p])
	for i in options.size():
		var j := rng.randi_range(i, options.size() - 1)
		var swap: Array = options[i]
		options[i] = options[j]
		options[j] = swap
	# A hall split by a chasm first (its tip on the floor is the narrow place), then any.
	var halls_first: Array = options.filter(func(option: Array) -> bool: return option[0] == 0)
	halls_first.append_array(options.filter(func(option: Array) -> bool: return option[0] != 0))
	options = halls_first
	var split := false
	for option: Array in options:
		if split and option[0] == 0 and _data.chasms.size() >= 1 and rng.randf() < 0.5:
			continue
		if _data.chasms.size() >= wanted:
			break
		var chasm := _hall_chasm(rng, option[1]) if option[0] == 0 else _passage_chasm(rng, option[1])
		if chasm == null:
			continue
		var box := _line_box(chasm)
		var depth := func(point: Vector2) -> float: return _chasm_depth_of(chasm, point, true)
		if not _reach.block(box, depth):
			continue
		_data.chasms.append(chasm)
		_leaps(chasm)
		split = split or option[0] == 0


## The narrow places of a chasm on open floor: the middle of the longest stretch narrow
## enough to run over, and of one to fly over.
func _leaps(chasm: NelvarCaveData.Chasm) -> void:
	for limits: Vector2 in [Vector2(14.0, NelvarCaveData.LEAP_RUN), Vector2(44.0, NelvarCaveData.LEAP_FLY)]:
		var best := Vector2(-1.0, 0.0)
		var run_start := -1.0
		var along := 0.0
		while along <= chasm.length() + 6.0:
			var width := chasm.half_width_at(minf(along, chasm.length())) * 2.0
			var point := chasm.point_at(minf(along, chasm.length()))
			var normal := chasm.direction_at(minf(along, chasm.length())).orthogonal()
			var fits := width >= limits.x and width <= limits.y and along <= chasm.length() \
				and _data.wall_depth(point) < -90.0 and _data.wall_depth(point + normal * (width * 0.5 + 100.0)) < -40.0 \
				and _data.wall_depth(point - normal * (width * 0.5 + 100.0)) < -40.0
			for arch in chasm.arches:
				fits = fits and arch.distance(point) > arch.half_width + 90.0
			if fits and run_start < 0.0:
				run_start = along
			elif not fits and run_start >= 0.0:
				if along - run_start > best.y - best.x:
					best = Vector2(run_start, along)
				run_start = -1.0
			along += 6.0
		if best.x >= 0.0 and best.y - best.x >= 12.0:
			var middle := (best.x + best.y) * 0.5
			var at := chasm.point_at(middle)
			chasm.leaps.append(Vector3(at.x, at.y, chasm.half_width_at(middle) * 2.0))


## A broad chasm across a hall: one end runs into the ice, the other tapers out on the
## floor (narrow enough there to run or fly over); one or two arches over it.
func _hall_chasm(rng: RandomNumberGenerator, h: int) -> NelvarCaveData.Chasm:
	var shape := _data.halls[h].shape
	var direction := Vector2.from_angle(rng.randf() * TAU)
	var center := shape.center + Vector2.from_angle(rng.randf() * TAU) * minf(shape.axes.x, shape.axes.y) * rng.randf_range(0.0, 0.15)
	var half := shape.reach() * rng.randf_range(0.95, 1.15)
	var short := minf(shape.axes.x, shape.axes.y) * rng.randf_range(0.45, 0.62)
	var chasm := _chasm_line(rng, center, direction, half, rng.randf_range(58.0, 125.0), 0.16, short)
	if not _chasm_fits(chasm):
		return null
	var total := chasm.length()
	var spots: Array[float] = [0.5, 0.36, 0.64, 0.44, 0.56, 0.3, 0.7]
	for spot in spots:
		if chasm.arches.size() >= (2 if total > 900.0 and rng.randf() < 0.6 else 1):
			break
		var along := total * spot
		var clash := false
		for arch in chasm.arches:
			if absf(chasm.lengths[0] + along - _arch_along(chasm, arch)) < 260.0:
				clash = true
		if not clash:
			_try_arch(rng, chasm, along)
	return chasm if not chasm.arches.is_empty() else null


## A chasm across a passage; an arch carries the way over it, or (where the cave has
## another way round) the gap is narrow enough to run or fly over.
func _passage_chasm(rng: RandomNumberGenerator, p: int) -> NelvarCaveData.Chasm:
	var passage := _data.passages[p]
	var total := passage.length()
	var along := total * rng.randf_range(0.36, 0.64)
	var center := passage.point_at(along)
	if _data.halls[passage.from].shape.signed_distance(center) > -120.0 \
			or _data.halls[passage.to].shape.signed_distance(center) > -120.0:
		return null
	var forward := passage.direction_at(along)
	var across := forward.orthogonal()
	var half := passage.half_width_at(along) + rng.randf_range(110.0, 170.0)
	var bridged := rng.randf() < 0.65
	var width := rng.randf_range(50.0, 100.0) if bridged else rng.randf_range(18.0, 46.0)
	var chasm := _chasm_line(rng, center, across, half, width, 0.0)
	if not _chasm_fits(chasm):
		return null
	if bridged:
		var reach := chasm.half_width_at(chasm.length() * 0.5) * 1.08 + 30.0
		var arch := NelvarCaveData.Arch.new()
		arch.a = center - forward * reach
		arch.b = center + forward * reach
		arch.half_width = minf(rng.randf_range(_config.arch_half_width.x, _config.arch_half_width.y),
			passage.half_width_at(along) - 6.0)
		if arch.half_width < _config.arch_half_width.x * 0.9 or arch.length() > 300.0:
			return null
		chasm.arches.append(arch)
	return chasm


## A chasm's centre line through `center` along `direction`, `half` back and `ahead`
## forward (`half` when negative), its half width `width` in the middle, wandering,
## tapering to a point at both ends.
func _chasm_line(rng: RandomNumberGenerator, center: Vector2, direction: Vector2, half: float, width: float,
		bend_share: float, ahead: float = -1.0) -> NelvarCaveData.Chasm:
	if ahead < 0.0:
		ahead = half
	var chasm := NelvarCaveData.Chasm.new()
	var normal := direction.orthogonal()
	var count := maxi(8, int((half + ahead) / 24.0))
	var waves := rng.randf_range(0.6, 1.6)
	var phase := rng.randf() * TAU
	var salt := rng.randi() & 0xffff
	for i in count + 1:
		var t := float(i) / count
		var offset := sin(phase + t * PI * waves) * half * bend_share \
			+ (NelvarPixelArt.value_noise(t * 9.0, 2.5, salt) - 0.5) * width * 0.35 * sin(PI * t)
		chasm.points.append(center + direction * lerpf(-half, ahead, t) + normal * offset)
	chasm.measure()
	var total := chasm.length()
	chasm.half_widths.resize(chasm.points.size())
	for i in chasm.points.size():
		var t := chasm.lengths[i] / total
		# Broken edges: slow swells and short bites out of the rim.
		var wander := NelvarPixelArt.value_noise(chasm.lengths[i] * 0.008, 0.5, salt) * 0.7 \
			+ NelvarPixelArt.value_noise(chasm.lengths[i] * 0.04, 4.5, salt) * 0.3
		var taper := smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(0.62, 1.0, t))
		chasm.half_widths[i] = maxf(4.0, width * (0.66 + 0.68 * wander) * lerpf(0.04, 1.0, taper))
	return chasm


## A chasm keeps off the other chasms and the start.
func _chasm_fits(chasm: NelvarCaveData.Chasm) -> bool:
	for i in chasm.points.size():
		var point := chasm.points[i]
		var half := chasm.half_widths[i]
		if point.distance_to(_data.spawn_position) < half + 320.0:
			return false
		for other in _data.chasms:
			if NelvarTrail.polyline_distance(other.points, point) < half + other.widest() + 120.0:
				return false
	return true


## An arch across the chasm at `along`, if both its ends land on the floor.
func _try_arch(rng: RandomNumberGenerator, chasm: NelvarCaveData.Chasm, along: float) -> bool:
	var center := chasm.point_at(along)
	var across := chasm.direction_at(along).orthogonal()
	var reach := chasm.half_width_at(along) * 1.12 + 34.0
	var arch := NelvarCaveData.Arch.new()
	arch.a = center - across * reach
	arch.b = center + across * reach
	arch.half_width = rng.randf_range(_config.arch_half_width.x, _config.arch_half_width.y)
	if arch.length() > 300.0 or _data.wall_depth(center) > -arch.half_width:
		return false
	for end in [arch.a, arch.b]:
		if _data.wall_depth(end) > -(arch.half_width + 14.0):
			return false
		if _chasm_depth_of(chasm, end + (end - center).normalized() * 10.0, false) > -8.0:
			return false
	chasm.arches.append(arch)
	return true


func _arch_along(chasm: NelvarCaveData.Chasm, arch: NelvarCaveData.Arch) -> float:
	var middle := (arch.a + arch.b) * 0.5
	var best := INF
	var along := 0.0
	for i in chasm.points.size() - 1:
		var closest := Geometry2D.get_closest_point_to_segment(middle, chasm.points[i], chasm.points[i + 1])
		if closest.distance_to(middle) < best:
			best = closest.distance_to(middle)
			along = chasm.lengths[i] + chasm.points[i].distance_to(closest)
	return along


## Depth into this one chasm (with its arches unless `raw`).
func _chasm_depth_of(chasm: NelvarCaveData.Chasm, point: Vector2, with_arches: bool) -> float:
	var near := _nearest_on(chasm, point)
	var depth := chasm.raw_depth(near.x, near.y)
	if with_arches:
		for arch in chasm.arches:
			depth = minf(depth, arch.distance(point) - arch.half_width)
	return depth


## Distance to a centre line and the running length at its closest point.
func _nearest_on(line: NelvarIceData.Crevasse, point: Vector2) -> Vector2:
	var best := Vector2(INF, 0.0)
	for i in line.points.size() - 1:
		var closest := Geometry2D.get_closest_point_to_segment(point, line.points[i], line.points[i + 1])
		var distance := point.distance_to(closest)
		if distance < best.x:
			best = Vector2(distance, line.lengths[i] + line.points[i].distance_to(closest))
	return best


func _line_box(line: NelvarIceData.Crevasse) -> Rect2:
	var low := line.points[0]
	var high := line.points[0]
	for point in line.points:
		low = low.min(point)
		high = high.max(point)
	var reach := line.widest() + NelvarCaveReach.CELL * 2.0 + 40.0
	if line is NelvarCaveData.Chasm:
		for arch in (line as NelvarCaveData.Chasm).arches:
			low = low.min(arch.a.min(arch.b))
			high = high.max(arch.a.max(arch.b))
	return Rect2(low - Vector2.ONE * reach, high - low + Vector2.ONE * reach * 2.0)


## Short crevasses in the floor of the halls, a snow bridge over each.
func _crevasses(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.crevasses.x, _config.crevasses.y)
	for attempt in 140:
		if _data.crevasses.size() >= wanted:
			break
		var h := rng.randi_range(0, _data.halls.size() - 1)
		var hall := _data.halls[h]
		if not hall.is_main() or h == _data.start_hall:
			continue
		var center := hall.shape.point_at(rng.randf() * TAU, 0.0).lerp(hall.shape.center, 1.0 - rng.randf_range(0.1, 0.7))
		if _data.wall_depth(center) > -80.0:
			continue
		var direction := Vector2.from_angle(rng.randf() * TAU)
		var half := rng.randf_range(110.0, 240.0)
		var crevasse := NelvarIceData.Crevasse.new()
		var normal := direction.orthogonal()
		var phase := rng.randf() * TAU
		var count := maxi(5, int(half * 2.0 / 30.0))
		for i in count + 1:
			var t := float(i) / count
			crevasse.points.append(center + direction * lerpf(-half, half, t) + normal * sin(phase + t * 4.0) * half * 0.08)
		crevasse.measure()
		var total := crevasse.length()
		var base := rng.randf_range(_config.crevasse_half_width.x, _config.crevasse_half_width.y)
		var salt := rng.randi() & 0xffff
		crevasse.half_widths.resize(crevasse.points.size())
		for i in crevasse.points.size():
			var t := crevasse.lengths[i] / total
			var wander := NelvarPixelArt.value_noise(crevasse.lengths[i] * 0.01, 0.5, salt)
			var taper := smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(0.82, 1.0, t))
			crevasse.half_widths[i] = clampf(base * (0.7 + 0.6 * wander), _config.crevasse_half_width.x,
				_config.crevasse_half_width.y) * lerpf(0.3, 1.0, taper)
		var clear := true
		for i in crevasse.points.size():
			var point := crevasse.points[i]
			if point.distance_to(_data.spawn_position) < 300.0:
				clear = false
			for chasm in _data.chasms:
				if _chasm_depth_of(chasm, point, false) > -(crevasse.half_widths[i] + 90.0):
					clear = false
			for other in _data.crevasses:
				if NelvarTrail.polyline_distance(other.points, point) < other.widest() + 150.0:
					clear = false
		if not clear:
			continue
		var bridge := NelvarIceData.Bridge.new()
		bridge.along = total * rng.randf_range(0.4, 0.6)
		bridge.center = crevasse.point_at(bridge.along)
		bridge.direction = crevasse.direction_at(bridge.along)
		bridge.half_length = _config.bridge_half_length
		if _data.wall_depth(bridge.center) > -60.0:
			continue
		crevasse.bridges.append(bridge)
		var depth := func(point: Vector2) -> float:
			var near := _nearest_on(crevasse, point)
			return crevasse.depth_at(near.x, near.y)
		if not _reach.block(_line_box(crevasse), depth):
			continue
		_data.crevasses.append(crevasse)

