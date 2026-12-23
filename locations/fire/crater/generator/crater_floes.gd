class_name NelvarCraterFloes
extends RefCounted
## The volcano's floes of magma crust: the broad ones that share out the lake
## (NelvarCraterIsles), the stones in the open lava between them and the shore, the slow
## swell they all sway on, and the walk over them: only the floes one can reach on foot
## from the shore stay. Some of the stones sink now and then.

## Stones: tries along the shore, misses before a floe stops growing others; the grid
## floes are filed by (their places).
const FLOE_SHORE_TRIES := 130
const FLOE_MISSES := 10
const FLOE_CELL := 256.0
## The gap a broad floe no step reaches swells out to (_reach_out): to a floe, and to the
## shore (between the reach + 10 a floe keeps from it and a run less the reach).
const REACH_FLOE := 22.0
const REACH_SHORE := 27.0

var _config: NelvarCraterConfig
var _data: NelvarCraterData
## Lays the broad floes out.
var _isles := NelvarCraterIsles.new()
## The broadest floe so far: how far to look for a floe's neighbours.
var _widest := 0.0


## Floes of magma crust. The broad ones share out the lake (_isles); stones, small floes,
## lie in the open lava left between them and the shore, each a step from the shore or
## from a floe (_stones). One can walk from the shore to every floe and to the vent's
## moat, no step wider than a run. All of them sway on one slow swell: its wave is far
## longer than a floe, so neighbours sway almost together and the steps between them
## hold. Wherever the swell takes it, a floe stays in the lava, clear of the shore, the
## capes, the vent's moat, the boiling patches and the other floes. Some of the stones
## (more of the small ones) sink now and then and come up again.
func lay(data: NelvarCraterData, config: NelvarCraterConfig, rng: RandomNumberGenerator) -> void:
	_data = data
	_config = config
	var drift := Vector4(rng.randf_range(_config.floe_drift.x, _config.floe_drift.y),
		rng.randf_range(_config.floe_drift.x, _config.floe_drift.y),
		TAU / rng.randf_range(_config.floe_period.x, _config.floe_period.y),
		TAU / rng.randf_range(_config.floe_period.x, _config.floe_period.y))
	var wave := TAU / _config.floe_swell
	var wave_x := Vector2.from_angle(rng.randf() * TAU) * wave
	var wave_y := Vector2.from_angle(rng.randf() * TAU) * wave
	var base := Vector2(rng.randf() * TAU, rng.randf() * TAU)
	var place := func(floe: NelvarCraterData.Isle) -> void:
		floe.drift = drift
		floe.drift_phase = base + Vector2(wave_x.dot(floe.center), wave_y.dot(floe.center))
	var reach := Vector2(drift.x, drift.y).length()
	var cells := {}
	_widest = 0.0
	_isles.lay(_data, _config, rng, place, reach)
	for floe in _data.floes:
		_file_floe(floe, cells)
	_stones(rng, place, reach, cells)
	_keep_floes_on_foot(cells, reach)
	for floe in _data.floes:
		if floe.broad:
			continue
		var share := _config.sinking_share * lerpf(1.3, 0.7, inverse_lerp(_config.floe_radius.x, _config.floe_radius.y * 1.2, floe.outer))
		if rng.randf() < share:
			floe.sink_period = rng.randf_range(_config.sink_period.x, _config.sink_period.y)
			floe.sink_phase = rng.randf() * floe.sink_period
			floe.sink_under = rng.randf_range(_config.sink_time.x, _config.sink_time.y)
	_data = null
	_config = null


## The narrowest gap between two floes wherever the swell takes them: floe_gap's measure
## at their places and shifted by the sway between them every way round (near a steep
## wall of a lobed outline the measure leaps with a small shift).
static func _clearance(a: NelvarCraterData.Isle, b: NelvarCraterData.Isle) -> float:
	var sway := NelvarCraterData.sway_between(a, b)
	var offset := b.center - a.center
	var best := NelvarCraterData.gap_at(a, b, offset)
	for s in 8:
		best = minf(best, NelvarCraterData.gap_at(a, b, offset + Vector2.from_angle(TAU * s / 8.0) * sway))
	return best


## Stones: small floes in the open lava, a step from the shore where the ring along it is
## wide, and a step from the broad floes and from each other in the pools between them;
## `stones` of them at most.
func _stones(rng: RandomNumberGenerator, place: Callable, reach: float, cells: Dictionary) -> void:
	var wanted := rng.randi_range(_config.stones.x, _config.stones.y)
	var frontier: Array[NelvarCraterData.Isle] = []
	var misses: Array[int] = []
	for floe in _data.floes:
		frontier.append(floe)
		misses.append(0)
	var sow := func(floe: NelvarCraterData.Isle) -> bool:
		place.call(floe)
		if not _floe_fits(floe, cells):
			return false
		_add_floe(floe, cells)
		frontier.append(floe)
		misses.append(0)
		return true
	var placed := 0
	# Along the shore first: a step from it however the swell moves the stone.
	for i in FLOE_SHORE_TRIES:
		if placed * 2 >= wanted:
			break
		var angle := rng.randf() * TAU
		var floe := _floe_shape(rng)
		floe.center = _data.vent + Vector2.from_angle(angle) * (_data.lake.radius_at(angle)
			- floe.radius_at(angle) - reach - rng.randf_range(10.5, 14.0))
		if sow.call(floe):
			placed += 1
	# Then each beside a floe already there.
	for attempt in wanted * 80:
		if placed >= wanted or frontier.is_empty():
			break
		var k := rng.randi() % frontier.size()
		var parent := frontier[k]
		var floe := _floe_shape(rng)
		var angle := rng.randf() * TAU
		var gap := rng.randf_range(_config.floe_gap.x, _config.floe_gap.y)
		floe.center = parent.center + Vector2.from_angle(angle) * (parent.radius_at(angle) + gap
			+ floe.radius_at(angle + PI))
		if sow.call(floe):
			placed += 1
		else:
			misses[k] += 1
			if misses[k] >= FLOE_MISSES:
				frontier.remove_at(k)
				misses.remove_at(k)


## Only the floes one can walk to from the shore stay: steps of at most a run however the
## swell moves them. A broad floe no step reaches (its fords fell where a third share or
## the open lava took them) first reaches out (_reach_out); a floe still walled off goes.
func _keep_floes_on_foot(cells: Dictionary, reach: float) -> void:
	var reached := _on_foot(cells, reach)
	for attempt in 3:
		var grew := false
		for floe in _data.floes:
			if floe.broad and not reached.has(floe) and _reach_out(floe, reached, cells, reach):
				grew = true
		if not grew:
			break
		reached = _on_foot(cells, reach)
	var kept: Array[NelvarCraterData.Isle] = []
	for floe in _data.floes:
		if reached.has(floe):
			kept.append(floe)
	_data.floes = kept


## The floes one can walk to from the shore, in steps of at most a run however the swell
## moves them.
func _on_foot(cells: Dictionary, reach: float) -> Dictionary:
	var reached := {}
	var queue: Array[NelvarCraterData.Isle] = []
	for floe in _data.floes:
		if _data.lava_depth(floe.center) > floe.outer + NelvarCraterData.RUN_GAP + 20.0:
			continue
		for point in floe.outline:
			if _data.lava_depth(floe.center + point) <= NelvarCraterData.RUN_GAP - reach:
				reached[floe] = true
				queue.append(floe)
				break
	while not queue.is_empty():
		var floe: NelvarCraterData.Isle = queue.pop_back()
		var around := floe.outer + _widest + NelvarCraterData.RUN_GAP
		var lo := ((floe.center - Vector2.ONE * around) / FLOE_CELL).floor()
		var hi := ((floe.center + Vector2.ONE * around) / FLOE_CELL).floor()
		for y in range(int(lo.y), int(hi.y) + 1):
			for x in range(int(lo.x), int(hi.x) + 1):
				for other: NelvarCraterData.Isle in cells.get(Vector2i(x, y), []):
					var offset := other.center - floe.center
					var distance := offset.length()
					if reached.has(other) or distance > floe.outer + other.outer + NelvarCraterData.RUN_GAP:
						continue
					var step := NelvarCraterData.RUN_GAP - NelvarCraterData.sway_between(floe, other)
					# The line between them first: the gap is never wider there.
					var angle := offset.angle()
					if distance - floe.radius_at(angle) - other.radius_at(angle + PI) <= step \
							or NelvarCraterData.floe_gap(floe, other, 0.0) <= step:
						reached[other] = true
						queue.append(other)
	return reached


## A broad floe no step reaches swells out where it comes nearest a floe one can walk to
## (to a gap of REACH_FLOE) or the shore (REACH_SHORE), in a smooth bulge over a few rays.
## It stays only if the floe still keeps clear of everything; else the outline is put back.
func _reach_out(floe: NelvarCraterData.Isle, reached: Dictionary, cells: Dictionary, reach: float) -> bool:
	var before := floe.radii.duplicate()
	var others := _floes_around(floe, cells).filter(func(other: NelvarCraterData.Isle) -> bool: return reached.has(other))
	var count := floe.radii.size()
	for bulge in 2:
		var best := INF
		var best_k := -1
		for k in count:
			var point := floe.center + floe.outline[k]
			var short := _data.lava_depth(point) - REACH_SHORE
			for other: NelvarCraterData.Isle in others:
				var local := point - other.center
				short = minf(short, local.length() - other.radius_at(local.angle()) - REACH_FLOE)
			if short < best:
				best = short
				best_k = k
		if best_k < 0 or best > 400.0:
			break
		if best <= 0.5:
			continue
		for o in range(-6, 7):
			var k := (best_k + o + count) % count
			floe.radii[k] += best * NelvarCraterIsles.hump(absf(o), 2.0)
		floe.tabulate()
	if _isle_clear(floe, cells, reach):
		_widest = maxf(_widest, floe.outer)
		return true
	floe.radii = before
	floe.tabulate()
	return false


## Whether a broad floe keeps clear of the other floes however the swell moves them, of
## the shore, the vent's moat and the boiling patches.
func _isle_clear(floe: NelvarCraterData.Isle, cells: Dictionary, reach: float) -> bool:
	for other: NelvarCraterData.Isle in _floes_around(floe, cells):
		if other != floe and _clearance(floe, other) < NelvarCraterData.MIN_GAP:
			return false
	for point in floe.outline:
		var at := floe.center + point
		if _data.lava_depth(at) < reach + 10.0:
			return false
		if at.distance_to(_data.vent) < _data.vent_radius + _config.vent_moat + reach - 1.0:
			return false
		for boil in _data.boils:
			if at.distance_to(Vector2(boil.x, boil.y)) < boil.z + reach + 9.0:
				return false
	return true


## The floes filed in the cells round `floe` that could come near it.
func _floes_around(floe: NelvarCraterData.Isle, cells: Dictionary) -> Array[NelvarCraterData.Isle]:
	var found: Array[NelvarCraterData.Isle] = []
	var around := floe.outer + _widest + 200.0
	var lo := ((floe.center - Vector2.ONE * around) / FLOE_CELL).floor()
	var hi := ((floe.center + Vector2.ONE * around) / FLOE_CELL).floor()
	for y in range(int(lo.y), int(hi.y) + 1):
		for x in range(int(lo.x), int(hi.x) + 1):
			for other: NelvarCraterData.Isle in cells.get(Vector2i(x, y), []):
				if other != floe and other.center.distance_to(floe.center) < floe.outer + other.outer + 200.0:
					found.append(other)
	return found


## A stone of a random size and shape: round, oval, a long slab, three-cornered or
## lobed, with a ragged edge. The bends (k = 2 stretches it, k = 3 gives it corners) keep
## the radius above half its mean, so no part of it is too thin to stand on.
func _floe_shape(rng: RandomNumberGenerator) -> NelvarCraterData.Isle:
	var floe := NelvarCraterData.Isle.new()
	var radius := lerpf(_config.floe_radius.x, _config.floe_radius.y, pow(rng.randf(), 1.2))
	var shape := NelvarRadial.new()
	shape.axes = Vector2(radius, radius)
	shape.amplitudes.resize(NelvarRadial.HARMONICS)
	shape.phases.resize(NelvarRadial.HARMONICS)
	var stretch := 0.0
	var corners := 0.0
	match rng.randi() % 5:
		1:
			stretch = rng.randf_range(0.12, 0.22)
		2:
			stretch = rng.randf_range(0.26, 0.38)
		3:
			corners = rng.randf_range(0.09, 0.15)
		4:
			stretch = rng.randf_range(0.1, 0.2)
			corners = rng.randf_range(0.06, 0.11)
	for i in NelvarRadial.HARMONICS:
		var amplitude := rng.randf_range(0.0, 0.05 / float(i))
		if i == 0:
			amplitude = stretch + rng.randf_range(0.0, 0.05)
		elif i == 1:
			amplitude = corners + rng.randf_range(0.0, 0.03)
		shape.amplitudes[i] = amplitude
		shape.phases[i] = rng.randf() * TAU
	floe.radii.resize(NelvarCraterData.STONE_SAMPLES)
	for i in NelvarCraterData.STONE_SAMPLES:
		floe.radii[i] = shape.radius_at(TAU * i / NelvarCraterData.STONE_SAMPLES)
	floe.tabulate()
	floe.appearance_seed = rng.randi()
	return floe


## Whether the stone keeps clear of everything wherever the swell takes it.
func _floe_fits(floe: NelvarCraterData.Isle, cells: Dictionary) -> bool:
	var reach := floe.drift_reach()
	if floe.center.distance_to(_data.vent) < _data.vent_radius + _config.vent_moat + floe.outer + reach:
		return false
	for boil in _data.boils:
		if floe.center.distance_to(Vector2(boil.x, boil.y)) < boil.z + floe.outer + reach + 10.0:
			return false
	var around := floe.outer + _widest + NelvarCraterData.MIN_GAP + 30.0
	var lo := ((floe.center - Vector2.ONE * around) / FLOE_CELL).floor()
	var hi := ((floe.center + Vector2.ONE * around) / FLOE_CELL).floor()
	for y in range(int(lo.y), int(hi.y) + 1):
		for x in range(int(lo.x), int(hi.x) + 1):
			for other: NelvarCraterData.Isle in cells.get(Vector2i(x, y), []):
				var offset := other.center - floe.center
				var distance := offset.length()
				var need := NelvarCraterData.MIN_GAP + NelvarCraterData.sway_between(floe, other)
				if distance > floe.outer + other.outer + need:
					continue
				# Along the line between them first: the gap is never wider there.
				var angle := offset.angle()
				if distance - floe.radius_at(angle) - other.radius_at(angle + PI) < need:
					return false
				if _clearance(floe, other) < NelvarCraterData.MIN_GAP:
					return false
	# Deep in the lake its outline need not be walked.
	if _data.lava_depth(floe.center) > floe.outer + reach + 40.0:
		return true
	for point in floe.outline:
		if _data.lava_depth(floe.center + point) < reach + 10.0:
			return false
	return true


func _add_floe(floe: NelvarCraterData.Isle, cells: Dictionary) -> void:
	_data.floes.append(floe)
	_file_floe(floe, cells)


## Files the floe by the cell of its place.
func _file_floe(floe: NelvarCraterData.Isle, cells: Dictionary) -> void:
	_widest = maxf(_widest, floe.outer)
	var key := Vector2i((floe.center / FLOE_CELL).floor())
	if not cells.has(key):
		cells[key] = []
	cells[key].append(floe)
