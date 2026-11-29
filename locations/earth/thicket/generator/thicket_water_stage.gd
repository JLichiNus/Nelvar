class_name NelvarThicketWaterStage
extends NelvarThicketRootStage
## The water stage of the giant forest's generator: rafts drifting on a loop round each
## pond and lily pads across it, tried until the pond can be crossed.


## Each pond: rafts drifting on one loop round it, lily pads in a line across its middle;
## a raft passing the shore and the line makes a way over the water.
func _water(rng: RandomNumberGenerator) -> void:
	for p in _data.ponds.size():
		var pond := _data.ponds[p]
		var best_lilies: Array[NelvarThicketData.Lily] = []
		var best_rafts: Array[NelvarThicketData.Raft] = []
		var best_loop: NelvarThicketData.PondLoop
		for attempt in 30:
			var loop := NelvarThicketData.PondLoop.new()
			var rafts := _make_rafts(pond, p, loop, rng)
			var lilies := _make_lilies(pond, p, loop, rafts, rng)
			best_lilies = lilies
			best_rafts = rafts
			best_loop = loop
			if NelvarThicketData.crossable(pond, lilies, rafts):
				break
		_data.loops.append(best_loop)
		for raft in best_rafts:
			raft.id = _data.rafts.size()
			_data.rafts.append(raft)
		for lily in best_lilies:
			lily.id = _data.lilies.size()
			_data.lilies.append(lily)


func _make_rafts(pond: NelvarRadial, index: int, loop: NelvarThicketData.PondLoop,
		rng: RandomNumberGenerator) -> Array[NelvarThicketData.Raft]:
	var rafts: Array[NelvarThicketData.Raft] = []
	var count := rng.randi_range(_config.rafts_per_pond.x, _config.rafts_per_pond.y)
	var period := rng.randf_range(_config.raft_period.x, _config.raft_period.y)
	var base := rng.randf() * TAU
	# Smaller ponds carry smaller leaves; the first always holds a standing player.
	var longest := clampf(minf(pond.axes.x, pond.axes.y) * 0.62, NelvarThicketData.SMALL_RAFT + 10.0, _config.raft_length.y)
	for i in count:
		var raft := NelvarThicketData.Raft.new()
		raft.pond = index
		raft.length = rng.randf_range(minf(_config.raft_length.x, longest * 0.7), longest)
		if i == 0:
			raft.length = rng.randf_range(maxf(NelvarThicketData.SMALL_RAFT + 6.0, longest * 0.82), longest)
		raft.width = raft.length * rng.randf_range(0.42, 0.5)
		raft.angle = rng.randf_range(-0.35, 0.35)
		raft.period = period
		raft.phase = base + TAU * (float(i) + rng.randf_range(-0.12, 0.12)) / count
		raft.appearance_seed = rng.randi()
		raft._loop = loop
		rafts.append(raft)
	# The loop keeps every raft off the shore by a little.
	loop.center = pond.center
	loop.radii.resize(64)
	for k in 64:
		var angle := TAU * k / 64.0
		var direction := Vector2.from_angle(angle)
		var widest := 0.0
		for raft in rafts:
			widest = maxf(widest, raft.support(direction))
		loop.radii[k] = pond.radius_at(angle) - widest - 12.0
	# Shrink it where a raft would still touch the shore (the shore bends).
	for round_index in 6:
		var touching := false
		for k in 64:
			var angle := TAU * k / 64.0
			for raft in rafts:
				var at := loop.point_at(angle)
				for j in 12:
					var local := Vector2.from_angle(TAU * j / 12.0) * Vector2(raft.length, raft.width) * 0.5
					if pond.signed_distance(at + local.rotated(raft.angle)) < 6.0:
						loop.radii[k] -= 8.0
						touching = true
						break
		if not touching:
			break
	# Rafts never bump into each other (they share the loop): drop the ones that would.
	var kept: Array[NelvarThicketData.Raft] = []
	for raft in rafts:
		var clear := true
		for other in kept:
			for s in 48:
				var time := period * s / 48.0
				if raft.position_at(time).distance_to(other.position_at(time)) < (raft.length + other.length) * 0.5 + 10.0:
					clear = false
					break
			if not clear:
				break
		if clear:
			kept.append(raft)
	return kept


func _make_lilies(pond: NelvarRadial, index: int, loop: NelvarThicketData.PondLoop,
		rafts: Array[NelvarThicketData.Raft], rng: RandomNumberGenerator) -> Array[NelvarThicketData.Lily]:
	var lilies: Array[NelvarThicketData.Lily] = []
	if rafts.is_empty():
		return lilies
	# A line of pads across the middle from south to north, between the inner edges of the
	# biggest raft as it passes either side; each pad as big as the rafts going by allow.
	var big := rafts[0]
	var shift := rng.randf_range(-0.1, 0.1) * pond.axes.x
	var y := loop.radius_at(PI * 0.5) - big.support(Vector2.DOWN) - rng.randf_range(10.0, 24.0)
	var end := -(loop.radius_at(-PI * 0.5) - big.support(Vector2.UP)) + 20.0
	var guard := 0
	while y > end and guard < 14:
		guard += 1
		var want := rng.randf_range(_config.lily_radius.x, _config.lily_radius.y)
		var placed := false
		var radius := minf(want, (y - end) * 0.5 + 12.0)
		while radius >= 40.0:
			var center := pond.center + Vector2(shift, y - radius)
			if _lily_room(center, radius, pond, rafts) >= 0.0:
				var lily := NelvarThicketData.Lily.new()
				lily.pond = index
				lily.radius = radius
				lily.center = center
				lily.appearance_seed = rng.randi()
				lilies.append(lily)
				y -= radius * 2.0 + rng.randf_range(14.0, 28.0)
				placed = true
				break
			radius -= 8.0
		if not placed:
			break
	# A few more pads where there is room, off the rafts' way.
	var wanted := rng.randi_range(_config.lilies_per_pond.x, _config.lilies_per_pond.y)
	for attempt in 50:
		if lilies.size() >= wanted:
			break
		var radius := rng.randf_range(_config.lily_radius.x * 0.6, _config.lily_radius.y * 0.8)
		var angle := rng.randf() * TAU
		var point := pond.center + Vector2.from_angle(angle) * rng.randf() * loop.radius_at(angle) * 0.6
		var clear := true
		for other in lilies:
			if point.distance_to(other.center) < radius + other.radius + 24.0:
				clear = false
		if not clear or _lily_room(point, radius, pond, rafts) < 0.0:
			continue
		var lily := NelvarThicketData.Lily.new()
		lily.pond = index
		lily.radius = radius
		lily.center = point
		lily.appearance_seed = rng.randi()
		lilies.append(lily)
	return lilies


## Room left round a pad: negative where the shore or a passing raft would touch it.
func _lily_room(center: Vector2, radius: float, pond: NelvarRadial,
		rafts: Array[NelvarThicketData.Raft]) -> float:
	var room := pond.signed_distance(center) - radius - 8.0
	for raft in rafts:
		for s in 96:
			room = minf(room, -raft.depth_at(center, raft.period * s / 96.0) - radius - 12.0)
			if room < 0.0:
				return room
	return room
