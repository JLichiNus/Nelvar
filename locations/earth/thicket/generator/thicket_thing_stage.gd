class_name NelvarThicketThingStage
extends NelvarThicketHazardStage
## The last stage of the giant forest's generator: everything lying or standing about
## (ambers, statues, ribs, the fallen giant's tunnel, mushrooms, twigs, flowers, acorns,
## leaves, dew, reeds...) and the placement rules they share.


## Shared rules for anything lying or standing on the floor. `trail_gap` < 0 lets it lie
## on a trail; solid things keep a passage from every other solid thing and root.
func _fits(point: Vector2, radius: float, solid: bool, trail_gap: float, spacing: float = 0.7) -> bool:
	if _data.valley.signed_distance(point) < radius + (70.0 if solid else 24.0):
		return false
	if _data.pond_depth(point) > -(radius + 10.0):
		return false
	if point.distance_to(_data.spawn_position) < (160.0 if solid else 50.0) + radius:
		return false
	if solid:
		for clearing in _data.clearings:
			if point.distance_to(clearing.center) < clearing.radius * 0.55 + radius:
				return false
	if trail_gap >= 0.0 and _data.trail_clearance(point) < radius + trail_gap:
		return false
	var passage := _config.passage_width
	if _data.giant_at(point, radius + (passage if solid else 6.0)) != null:
		return false
	var roots := _data.root_clearance(point)
	if roots < (radius + passage if solid else radius * 0.4):
		return false
	var fallen := _data.fallen
	if fallen != null and (fallen.covers(point, radius + (passage if solid else 4.0))
			or fallen.plate_blocks(point, radius + (passage if solid else 4.0))):
		return false
	if _data.loose_depth(point) > -(radius + 8.0) or _data.resin_depth(point) > -(radius + 8.0):
		return false
	for trap in _data.flytraps:
		if point.distance_to(trap.center) < radius + trap.radius + 10.0:
			return false
	for puffball in _data.puffballs:
		if point.distance_to(puffball.center) < radius + puffball.radius + (passage if solid else 8.0):
			return false
	for other: NelvarEarthData.Thing in _nearby(point, 300.0):
		var distance := point.distance_to(other.position)
		if other.solid and solid:
			if distance < radius + other.spread() + passage:
				return false
		elif other.solid or solid:
			if distance < (radius + other.spread()) * 0.9:
				return false
		elif distance < (radius + other.radius) * spacing:
			return false
	return true


## A point on the floor; `corner`: by a root or a trunk, where things gather.
func _spot(rng: RandomNumberGenerator, corner: bool) -> Vector2:
	if corner and not _data.roots.is_empty() and rng.randf() < 0.75:
		var root := _data.roots[rng.randi_range(0, _data.roots.size() - 1)]
		var k := rng.randi_range(0, root.points.size() - 1)
		var side := root.points[k].direction_to(root.points[mini(k + 1, root.points.size() - 1)]).orthogonal()
		if side == Vector2.ZERO:
			side = Vector2.RIGHT
		return root.points[k] + side * (root.widths[k] * 0.5 + rng.randf_range(30.0, 140.0)) * (1.0 if rng.randf() < 0.5 else -1.0)
	return _random_floor_point(rng, 0.95)


func _in_crowns(point: Vector2) -> bool:
	return _data.sun_at(point) < 0.3


## The giant nearest the point (inner ones only), for what lies under its crown.
func _nearest_tree(point: Vector2) -> NelvarThicketData.Giant:
	var best: NelvarThicketData.Giant
	var best_distance := INF
	for giant in _data.giants:
		var d := giant.edge_distance(point)
		if d < best_distance:
			best_distance = d
			best = giant
	return best


func _things(rng: RandomNumberGenerator) -> void:
	_ambers(rng)
	_statues(rng)
	_ribs(rng)
	_tunnel(rng)
	_mushrooms(rng)
	_place(rng, Kind.TWIG, _config.twigs, func() -> Array:
		return [_spot(rng, true), rng.randf_range(14.0, 22.0), true, false, 30.0,
			Vector2(rng.randf_range(200.0, 400.0), 0.0)])
	_place(rng, Kind.SHELL, _config.shells, func() -> Array:
		return [_spot(rng, true), rng.randf_range(45.0, 70.0), true, false, 30.0, Vector2.ZERO])
	_place(rng, Kind.ROCK, _config.rocks, func() -> Array:
		return [_spot(rng, true), rng.randf_range(40.0, 64.0), true, false, 30.0, Vector2.ZERO])
	_flowers(rng)
	_acorns(rng)
	# Flat and soft things last: they fill in between.
	_place(rng, Kind.GRASS_BLADES, _config.grass_clumps, func() -> Array:
		var point := _sunny_spot(rng) if rng.randf() < 0.3 else _spot(rng, true)
		return [point, rng.randf_range(18.0, 34.0), false, false, 4.0, Vector2(0.0, rng.randf_range(80.0, 160.0))])
	_place(rng, Kind.CLOVER, _config.clovers, func() -> Array:
		return [_sunny_spot(rng), rng.randf_range(34.0, 56.0), false, false, 4.0, Vector2.ZERO])
	_place(rng, Kind.LEAF, _config.leaves, func() -> Array:
		var point := _spot(rng, rng.randf() < 0.5)
		if not _in_crowns(point):
			return []
		var tree := _nearest_tree(point)
		var variant := 0
		if tree != null:
			variant = [0, 2, 1, 0][tree.species]
		return [point, rng.randf_range(60.0, 130.0), false, false, 4.0, Vector2.ZERO, variant])
	_place(rng, Kind.FEATHER, _config.feathers, func() -> Array:
		return [_spot(rng, false), rng.randf_range(80.0, 130.0), false, false, 10.0, Vector2.ZERO])
	_place(rng, Kind.BONES, _config.bones, func() -> Array:
		return [_spot(rng, true), rng.randf_range(40.0, 70.0), false, false, 10.0, Vector2.ZERO, rng.randi_range(0, 2)])
	_dew(rng)
	_water_things(rng)


## Places up to `count` things of `kind`; `make` returns [point, radius, solid, low,
## trail gap, size, variant] or [] to skip.
func _place(rng: RandomNumberGenerator, kind: int, count: Vector2i, make: Callable) -> int:
	var wanted := rng.randi_range(count.x, count.y)
	var placed := 0
	for attempt in wanted * 14:
		if placed >= wanted:
			break
		var spec: Array = make.call()
		if spec.is_empty():
			continue
		var point: Vector2 = spec[0]
		var radius: float = spec[1]
		var solid: bool = spec[2]
		var footprint := radius
		var size: Vector2 = spec[5]
		if kind == Kind.TWIG:
			footprint = size.x * 0.5
		if not _fits(point, footprint, solid, spec[4]):
			continue
		var variant: int = spec[6] if spec.size() > 6 else rng.randi_range(0, 2)
		_add_item(kind, point, radius, solid, spec[3], rng, variant, rng.randf() < 0.3, size)
		placed += 1
	return placed


func _sunny_spot(rng: RandomNumberGenerator) -> Vector2:
	var index := rng.randi_range(0, _data.clearings.size() - 1)
	if index == _data.garden:
		index = 0
	var clearing := _data.clearings[index]
	return clearing.center + Vector2.from_angle(rng.randf() * TAU) * clearing.radius * sqrt(rng.randf()) * 1.1


## Drops of amber by the pines and at the foot of the ring; some hold a creature that
## watches.
func _ambers(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.ambers.x, _config.ambers.y)
	var placed := 0
	var pines: Array[NelvarThicketData.Giant] = []
	for giant in _data.giants:
		if giant.species == Wood.PINE:
			pines.append(giant)
	for attempt in 300:
		if placed >= wanted:
			break
		var radius := rng.randf_range(20.0, 45.0)
		var point: Vector2
		if not pines.is_empty() and rng.randf() < 0.6:
			var pine := pines[rng.randi_range(0, pines.size() - 1)]
			point = pine.center + Vector2.from_angle(rng.randf() * TAU) * (pine.radius + rng.randf_range(80.0, 420.0))
		else:
			point = _data.valley.point_at(rng.randf() * TAU, rng.randf_range(90.0, 180.0))
		if not _fits(point, radius, true, 30.0):
			continue
		_add_item(Kind.AMBER, point, radius, true, false, rng, rng.randi_range(0, 2), rng.randf() < 0.45)
		placed += 1


## Petrified creatures half grown into the roots.
func _statues(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.statues.x, _config.statues.y)
	var placed := 0
	for attempt in 300:
		if placed >= wanted:
			break
		var radius := rng.randf_range(42.0, 54.0)
		var point := _spot(rng, true)
		if not _fits(point, radius * 1.45, true, 40.0):
			continue
		var far := true
		for thing in _data.things:
			if thing.kind == Kind.STATUE and thing.position.distance_to(point) < 700.0:
				far = false
		if far:
			_add_item(Kind.STATUE, point, radius, true, false, rng, 1, rng.randf() < 0.5)
			placed += 1


## Now and then the ribs of something enormous, roots grown through them: two rows of
## bone pillars over a spine.
func _ribs(rng: RandomNumberGenerator) -> void:
	if rng.randf() < 0.35:
		return
	for attempt in 120:
		var center := _spot(rng, true)
		if not _in_crowns(center):
			continue
		var pairs := rng.randi_range(3, 5)
		var spacing := 96.0
		var half := 76.0
		var spots: Array[Vector2] = []
		for i in pairs:
			var x := (i - (pairs - 1) * 0.5) * spacing
			spots.append(center + Vector2(x, -half))
			spots.append(center + Vector2(x, half))
		var fits := true
		for spot in spots:
			if not _fits(spot, 16.0, true, 40.0):
				fits = false
				break
		if not fits:
			continue
		for i in spots.size():
			var height := rng.randf_range(160.0, 240.0) * (1.0 - absf(float(i / 2) - (pairs - 1) * 0.5) / pairs * 0.5)
			_add_item(Kind.RIB, spots[i], 16.0, true, false, rng, i % 2, false, Vector2(0.0, height))
		_add_item(Kind.BONES, center, 60.0, false, false, rng, 3, false, Vector2(pairs * spacing, 0.0))
		return


## Inside the fallen giant: glowing mushrooms along the walls, bones, and a petrified
## wanderer grown into the wood at the closed end.
func _tunnel(rng: RandomNumberGenerator) -> void:
	var fallen := _data.fallen
	if fallen == null:
		return
	var axis := fallen.axis()
	var normal := fallen.normal()
	var length := fallen.length()
	_add_item(Kind.STATUE, fallen.start + axis * (fallen.plate_depth + 44.0), 26.0, true, false, rng, 2, false)
	for i in rng.randi_range(5, 8):
		var along := rng.randf_range(fallen.plate_depth + 120.0, length - 60.0)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var point := fallen.start + axis * along + normal * side * (fallen.tunnel - 18.0)
		_add_item(Kind.GIANT_MUSHROOM, point, 8.0, false, false, rng, 2, true, Vector2(rng.randf_range(18.0, 30.0), rng.randf_range(24.0, 40.0)))
	for i in rng.randi_range(2, 3):
		var point := fallen.start + axis * rng.randf_range(fallen.plate_depth + 140.0, length - 120.0) \
			+ normal * rng.randf_range(-0.4, 0.4) * fallen.tunnel
		_add_item(Kind.BONES, point, rng.randf_range(30.0, 50.0), false, false, rng, rng.randi_range(0, 2))


## Giant mushrooms in groups on the damp ground; one can walk under their caps.
func _mushrooms(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.mushroom_groups.x, _config.mushroom_groups.y)
	var groups := 0
	for attempt in 400:
		if groups >= wanted:
			break
		var center := _spot(rng, true)
		if _data.damp_at(center) < 0.3 or not _in_crowns(center):
			continue
		var count := rng.randi_range(1, 3)
		var placed := 0
		for k in 10:
			if placed >= count:
				break
			var cap := rng.randf_range(60.0, 160.0)
			var stem := clampf(cap * rng.randf_range(0.14, 0.2), 12.0, 30.0)
			var point := center + Vector2(rng.randf_range(-160.0, 160.0), rng.randf_range(-90.0, 90.0))
			if not _fits(point, stem, true, 30.0) or not _cap_clear(point, cap):
				continue
			var height := cap * rng.randf_range(1.1, 1.7) + 40.0
			_add_item(Kind.GIANT_MUSHROOM, point, stem, true, false, rng, rng.randi_range(0, 1), false, Vector2(cap, height))
			placed += 1
		if placed > 0:
			groups += 1


func _cap_clear(point: Vector2, cap: float) -> bool:
	for other: NelvarEarthData.Thing in _nearby(point, 400.0):
		if other.kind == Kind.GIANT_MUSHROOM and other.position.distance_to(point) < (cap + other.size.x) * 0.75:
			return false
	return true


## Giant flowers on the clearings (never in the garden): a dandelion, a bluebell, a daisy;
## their stems are low obstacles.
func _flowers(rng: RandomNumberGenerator) -> void:
	_place(rng, Kind.GIANT_FLOWER, _config.flowers, func() -> Array:
		var point := _sunny_spot(rng)
		return [point, rng.randf_range(10.0, 14.0), true, true, 20.0, Vector2(0.0, rng.randf_range(120.0, 260.0))])


## Acorns under the oaks: whole, cracked, sprouted, and caps lying apart.
func _acorns(rng: RandomNumberGenerator) -> void:
	var oaks: Array[NelvarThicketData.Giant] = []
	for giant in _data.inner_giants():
		if giant.species == Wood.OAK:
			oaks.append(giant)
	if oaks.is_empty():
		return
	_place(rng, Kind.ACORN, _config.acorns, func() -> Array:
		var oak := oaks[rng.randi_range(0, oaks.size() - 1)]
		var point := oak.center + Vector2.from_angle(rng.randf() * TAU) * (oak.radius + rng.randf_range(40.0, oak.crown - oak.radius))
		if _data.oak_over(point) == null:
			return []
		var variant := rng.randi_range(0, 3)
		var radius := rng.randf_range(28.0, 40.0)
		var cap := variant == 3
		return [point, radius * (0.7 if cap else 1.0), not cap, not cap, 26.0, Vector2.ZERO, variant])


## Dew drops on the fallen leaves and by the grass under the crowns.
func _dew(rng: RandomNumberGenerator) -> void:
	var hosts: Array[NelvarEarthData.Thing] = []
	for thing in _data.things:
		if thing.kind == Kind.LEAF or thing.kind == Kind.GRASS_BLADES or thing.kind == Kind.CLOVER:
			hosts.append(thing)
	if hosts.is_empty():
		return
	var wanted := rng.randi_range(_config.dew_drops.x, _config.dew_drops.y)
	var placed := 0
	for attempt in wanted * 10:
		if placed >= wanted:
			break
		var host := hosts[rng.randi_range(0, hosts.size() - 1)]
		var point := host.position + Vector2.from_angle(rng.randf() * TAU) * host.radius * rng.randf_range(0.2, 0.7)
		if host.kind != Kind.LEAF:
			point = host.position + Vector2(rng.randf_range(-1.0, 1.0) * host.radius * 1.3, rng.randf_range(4.0, 16.0))
		var radius := rng.randf_range(12.0, 20.0)
		if _data.valley.signed_distance(point) < 60.0 or _data.pond_depth(point) > -20.0 \
				or _data.trail_clearance(point) < radius or _data.root_clearance(point) < radius:
			continue
		var crowded := false
		for other: NelvarEarthData.Thing in _nearby(point, 120.0):
			if other.kind == Kind.DEW and other.position.distance_to(point) < 70.0:
				crowded = true
			elif other.solid and other.position.distance_to(point) < other.spread() + radius:
				crowded = true
		if crowded:
			continue
		_add_item(Kind.DEW, point, radius, false, false, rng, 0, host.kind == Kind.LEAF)
		placed += 1


## Lily pads, and reeds at the shores (the line of pads' ends left free).
func _water_things(rng: RandomNumberGenerator) -> void:
	for lily in _data.lilies:
		var item := _add_item(Kind.LILY, lily.center, lily.radius, false, false, rng, lily.id, rng.randf() < 0.3)
		item.appearance_seed = lily.appearance_seed
	for p in _data.ponds.size():
		var pond := _data.ponds[p]
		var wanted := rng.randi_range(_config.reeds_per_pond.x, _config.reeds_per_pond.y)
		var placed := 0
		for attempt in 80:
			if placed >= wanted:
				break
			var angle := rng.randf() * TAU
			if absf(angle_difference(angle, PI * 0.5)) < 0.45 or absf(angle_difference(angle, -PI * 0.5)) < 0.45:
				continue
			var point := pond.point_at(angle, rng.randf_range(10.0, 36.0))
			var crowded := false
			for other: NelvarEarthData.Thing in _nearby(point, 200.0):
				if other.position.distance_to(point) < other.radius + 50.0:
					crowded = true
			if crowded or _data.trail_clearance(point) < 60.0 or _data.root_clearance(point) < 40.0:
				continue
			_add_item(Kind.REEDS, point, rng.randf_range(26.0, 40.0), false, false, rng, rng.randi_range(0, 1), false,
				Vector2(0.0, rng.randf_range(160.0, 260.0)))
			placed += 1
