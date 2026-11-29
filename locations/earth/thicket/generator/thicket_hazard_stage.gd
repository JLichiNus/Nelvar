class_name NelvarThicketHazardStage
extends NelvarThicketWaterStage
## The hazards stage of the giant forest's generator: resin by the pines, puffballs on the
## damp ground; loose earth, flytraps and the garden, and the room rules they share.


func _hazards(rng: RandomNumberGenerator) -> void:
	_resin(rng)
	_puffballs(rng)


## Pools of resin round the feet of the pines inside.
func _resin(rng: RandomNumberGenerator) -> void:
	for giant in _data.inner_giants():
		if giant.species != Wood.PINE:
			continue
		var wanted := rng.randi_range(_config.resin_lobes.x, _config.resin_lobes.y)
		var placed := 0
		for attempt in 60:
			if placed >= wanted:
				break
			var radius := rng.randf_range(_config.resin_radius.x, _config.resin_radius.y)
			var angle := rng.randf() * TAU
			var point := giant.center + Vector2.from_angle(angle) * (giant.radius + radius * 0.45 + rng.randf_range(0.0, 40.0))
			if not _clear_of_trails(point, radius, 20.0) or _data.sun_at(point) > 0.4:
				continue
			if _data.valley.signed_distance(point) < radius + 40.0 or _data.pond_depth(point) > -radius:
				continue
			if point.distance_to(_data.spawn_position) < _config.start_clearance + radius:
				continue
			var pool := NelvarThicketData.Resin.new()
			pool.center = point
			pool.radius = radius
			pool.giant = giant.id
			_data.resin.append(pool)
			placed += 1


## Patches of loose earth, most by the roots, never on a trail.
func _loose(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.loose_patches.x, _config.loose_patches.y)
	for attempt in 400:
		if _data.loose.size() >= wanted:
			break
		var radius := rng.randf_range(_config.loose_radius.x, _config.loose_radius.y)
		var point := _random_floor_point(rng, 0.9)
		if attempt % 3 != 0 and not _data.roots.is_empty():
			var root := _data.roots[rng.randi_range(0, _data.roots.size() - 1)]
			var k := rng.randi_range(0, root.points.size() - 1)
			var side := root.points[k].direction_to(root.points[mini(k + 1, root.points.size() - 1)]).orthogonal()
			if side == Vector2.ZERO:
				continue
			point = root.points[k] + side * (root.widths[k] * 0.5 + radius * 0.55) * (1.0 if rng.randf() < 0.5 else -1.0)
		if not _hazard_room(point, radius * 1.2, 30.0):
			continue
		var patch := NelvarRadial.new()
		patch.center = point
		patch.axes = Vector2(radius, radius * rng.randf_range(0.78, 1.0))
		_bend(patch, rng, 0.12, 0.2)
		_data.loose.append(patch)


## True when a disc of `radius` keeps `gap` from every trail (the trails' index only sees
## about a cell round a point, so the disc's rim is asked too).
func _clear_of_trails(point: Vector2, radius: float, gap: float) -> bool:
	if _data.trail_clearance(point) < radius + gap:
		return false
	for k in 12:
		if _data.trail_clearance(point + Vector2.from_angle(TAU * k / 12.0) * radius) < gap:
			return false
	return true


## Room for a hazard of `radius`: on the floor, off the trails (`trail_gap` beyond), the
## start, the water, the trunks, the fallen giant and the other hazards.
func _hazard_room(point: Vector2, radius: float, trail_gap: float) -> bool:
	if _data.valley.signed_distance(point) < radius + 60.0:
		return false
	if not _clear_of_trails(point, radius, trail_gap):
		return false
	if point.distance_to(_data.spawn_position) < _config.start_clearance + radius:
		return false
	if _data.pond_depth(point) > -(radius + 20.0) or _data.giant_at(point, radius + 10.0) != null:
		return false
	var fallen := _data.fallen
	if fallen != null and (fallen.covers(point, radius + 30.0) or fallen.plate_blocks(point, radius + 30.0)):
		return false
	if _data.loose_depth(point) > -(radius + 30.0) or _data.resin_depth(point) > -(radius + 30.0):
		return false
	for trap in _data.flytraps:
		if point.distance_to(trap.center) < radius + trap.radius + 24.0:
			return false
	for puffball in _data.puffballs:
		if point.distance_to(puffball.center) < radius + puffball.radius + _config.passage_width:
			return false
	return true


## Flytraps: groups on the edges of sunny clearings and by the ponds, and the garden:
## one clearing planted in rows with a petrified creature in the middle.
func _flytraps(rng: RandomNumberGenerator) -> void:
	var options: Array[int] = []
	for i in range(1, _data.clearings.size()):
		options.append(i)
	if not options.is_empty():
		_data.garden = options[rng.randi_range(0, options.size() - 1)]
		_garden(rng, _data.clearings[_data.garden])
	var wanted := rng.randi_range(_config.flytrap_groups.x, _config.flytrap_groups.y)
	var groups := 0
	for attempt in 200:
		if groups >= wanted:
			break
		var center: Vector2
		if not _data.ponds.is_empty() and rng.randf() < 0.35:
			var pond := _data.ponds[rng.randi_range(0, _data.ponds.size() - 1)]
			center = pond.point_at(rng.randf() * TAU, -rng.randf_range(90.0, 160.0))
		else:
			var index := rng.randi_range(1, maxi(1, _data.clearings.size() - 1))
			if index == _data.garden or index >= _data.clearings.size():
				continue
			var clearing := _data.clearings[index]
			center = clearing.center + Vector2.from_angle(rng.randf() * TAU) * clearing.radius * rng.randf_range(0.8, 1.05)
		var count := rng.randi_range(_config.flytraps_per_group.x, _config.flytraps_per_group.y)
		var placed := 0
		for k in 40:
			if placed >= count:
				break
			var radius := rng.randf_range(_config.flytrap_radius.x, _config.flytrap_radius.y)
			var point := center + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 170.0)
			if not _trap_room(point, radius):
				continue
			_add_trap(point, radius, false, rng)
			placed += 1
		if placed > 0:
			groups += 1


func _trap_room(point: Vector2, radius: float) -> bool:
	if not _hazard_room(point, radius, 20.0):
		return false
	for clearing in _data.clearings:
		if point.distance_to(clearing.center) < clearing.radius * 0.55 + radius:
			return false
	return _data.root_clearance(point) > 8.0


func _add_trap(point: Vector2, radius: float, garden: bool, rng: RandomNumberGenerator) -> void:
	var trap := NelvarThicketData.Flytrap.new()
	trap.id = _data.flytraps.size()
	trap.center = point
	trap.radius = radius
	trap.garden = garden
	trap.appearance_seed = rng.randi()
	_data.flytraps.append(trap)


func _garden(rng: RandomNumberGenerator, clearing: NelvarEarthData.Clearing) -> void:
	# The creature in the middle, off the trails meeting there.
	var statue := clearing.center
	for attempt in 40:
		var candidate := clearing.center + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, clearing.radius * 0.4)
		if _data.trail_clearance(candidate) > 110.0:
			statue = candidate
			break
	if _data.trail_clearance(statue) > 100.0:
		_add_item(Kind.STATUE, statue, 50.0, true, false, rng, 0, rng.randf() < 0.5)
	var spacing := 165.0
	var turn := rng.randf_range(-0.2, 0.2)
	var reach := int(clearing.radius / spacing) + 1
	for row in range(-reach, reach + 1):
		for column in range(-reach, reach + 1):
			var point := clearing.center + Vector2(column * spacing, row * spacing * 0.8).rotated(turn)
			if point.distance_to(clearing.center) > clearing.radius * 0.9 or point.distance_to(statue) < 140.0:
				continue
			var radius := rng.randf_range(_config.flytrap_radius.x, _config.flytrap_radius.y) * 0.9
			if _hazard_room(point, radius, 24.0) and _data.root_clearance(point) > 8.0:
				_add_trap(point, radius, true, rng)


## Puffballs in groups on the damp ground: by the fallen giant, the ponds, the trunks.
func _puffballs(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.puffball_groups.x, _config.puffball_groups.y)
	var groups := 0
	for attempt in 500:
		if groups >= wanted:
			break
		var center := _random_floor_point(rng, 0.92)
		if _data.damp_at(center) < 0.45 or _data.sun_at(center) > 0.3:
			continue
		var count := rng.randi_range(_config.puffballs_per_group.x, _config.puffballs_per_group.y)
		var placed := 0
		for k in 30:
			if placed >= count:
				break
			var radius := rng.randf_range(_config.puffball_radius.x, _config.puffball_radius.y)
			var point := center + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 130.0)
			if not _hazard_room(point, radius, 40.0) or _data.root_clearance(point) < radius + _config.passage_width:
				continue
			var puffball := NelvarThicketData.Puffball.new()
			puffball.id = _data.puffballs.size()
			puffball.center = point
			puffball.radius = radius
			puffball.appearance_seed = rng.randi()
			_data.puffballs.append(puffball)
			placed += 1
		if placed > 0:
			groups += 1
