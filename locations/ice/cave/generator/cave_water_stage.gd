class_name NelvarCaveWaterStage
extends NelvarCaveDropStage
## The ice cave generator's warmth and water: geysers in the cold halls, the lakes (open
## water by the geysers and in the grottos, melting lakes by the geysers and under the
## sun, frozen lakes), thin ice in the frozen ones, the creatures frozen into the lakes
## and the walls, the giants in the ice, and the bodies floating on the open water.

## The creatures in the walls and the parts sticking out of the faces keep this far from the
## Frozen Beast's lair.
const LAIR_CLEAR := 300.0

## _hazard_box() of each chasm and crevasse, by the line.
var _hazard_boxes := {}


## Geysers in the cold halls: apart, away from the ways in, the chasms and the cracks.
func _geysers(rng: RandomNumberGenerator) -> void:
	for h in _data.halls.size():
		var hall := _data.halls[h]
		if hall.zone != Zone.COLD:
			continue
		var wanted := rng.randi_range(_config.geysers_per_hall.x, _config.geysers_per_hall.y)
		var placed := 0
		for attempt in 60:
			if placed >= wanted:
				break
			var point := hall.shape.point_at(rng.randf() * TAU, 0.0).lerp(hall.shape.center, 1.0 - rng.randf_range(0.0, 0.7))
			if _data.wall_depth(point) > -120.0:
				continue
			if not _clear_of_hazards(point, 120.0):
				continue
			var free := true
			for mouth in _mouths(h):
				if point.distance_to(mouth) < 240.0:
					free = false
			for other in _data.geysers:
				if other.position.distance_to(point) < _config.geyser_spacing:
					free = false
			if not free or point.distance_to(_data.spawn_position) < 400.0:
				continue
			var geyser := NelvarCaveData.Geyser.new()
			geyser.position = point
			geyser.hall = h
			geyser.radius = rng.randf_range(_config.geyser_warmth.x, _config.geyser_warmth.y)
			geyser.mouth = rng.randf_range(22.0, 30.0)
			geyser.period = rng.randf_range(_config.geyser_period.x, _config.geyser_period.y)
			geyser.offset = rng.randf() * geyser.period
			_data.geysers.append(geyser)
			placed += 1


## Where the passages leave hall `h`: the points of their centre lines on its outline.
func _mouths(h: int) -> PackedVector2Array:
	var result := PackedVector2Array()
	var shape := _data.halls[h].shape
	for exit in _data.halls[h].exits:
		var passage := _data.passages[exit]
		var total := passage.length()
		var along := 0.0
		while along <= total:
			var at := along if passage.from == h else total - along
			var point := passage.point_at(at)
			if shape.signed_distance(point) < 0.0:
				result.append(point)
				break
			along += 10.0
	return result


## Clear of the chasms and the crevasses by `gap`.
func _clear_of_hazards(point: Vector2, gap: float) -> bool:
	for chasm in _data.chasms:
		if _hazard_box(chasm).grow(gap).has_point(point) and _chasm_depth_of(chasm, point, false) > -gap:
			return false
	for crevasse in _data.crevasses:
		if not _hazard_box(crevasse).grow(gap).has_point(point):
			continue
		var near := _nearest_on(crevasse, point)
		if crevasse.raw_depth(near.x, near.y) > -gap:
			return false
	return true


## The box of a chasm's or a crevasse's centre line grown by its widest half width (and a
## little for rounding): farther out its raw depth (half width - distance) is below -gap.
## Lines are listed whole and never change after, so each box is made once.
func _hazard_box(line: NelvarIceData.Crevasse) -> Rect2:
	var box: Variant = _hazard_boxes.get(line)
	if box == null:
		var low := line.points[0]
		var high := line.points[0]
		for point in line.points:
			low = low.min(point)
			high = high.max(point)
		box = Rect2(low, high - low).grow(line.widest() + 2.0)
		_hazard_boxes[line] = box
	return box


## Open water by the geysers and in the grottos, melting lakes by the geysers and under
## the sun, frozen lakes (most in the cold halls). Melting ice and open water never cut
## anything off.
func _lakes(rng: RandomNumberGenerator) -> void:
	var opens := rng.randi_range(_config.open_lakes.x, _config.open_lakes.y)
	var melts := rng.randi_range(_config.melt_lakes.x, _config.melt_lakes.y)
	var frozen := rng.randi_range(_config.frozen_lakes.x, _config.frozen_lakes.y)
	var placed := 0
	for attempt in 120:
		if placed >= opens:
			break
		var radius := rng.randf_range(_config.open_radius.x, _config.open_radius.y)
		var center := Vector2.INF
		if attempt % 2 == 0 and not _data.geysers.is_empty():
			var geyser := _data.geysers[rng.randi_range(0, _data.geysers.size() - 1)]
			center = geyser.position + Vector2.from_angle(rng.randf() * TAU) * (geyser.mouth + radius + rng.randf_range(50.0, 110.0))
		else:
			var grottos: Array[NelvarCaveData.Hall] = []
			for h in _data.halls.size():
				# Not Тайник's: no water where the puddle and the hides are.
				if _data.halls[h].zone == Zone.GROTTO and h != _data.cache_hall:
					grottos.append(_data.halls[h])
			if grottos.is_empty():
				continue
			var grotto := grottos[rng.randi_range(0, grottos.size() - 1)]
			radius = minf(radius, minf(grotto.shape.axes.x, grotto.shape.axes.y) * 0.55)
			center = grotto.shape.center + Vector2.from_angle(rng.randf() * TAU) * radius * 0.2
		if _try_lake(rng, Pool.OPEN, center, radius):
			placed += 1
	placed = 0
	for attempt in 120:
		if placed >= melts:
			break
		var radius := rng.randf_range(_config.melt_radius.x, _config.melt_radius.y)
		var center := Vector2.INF
		var round_shape := true
		if attempt % 2 == 0 and not _data.geysers.is_empty():
			var geyser := _data.geysers[rng.randi_range(0, _data.geysers.size() - 1)]
			center = geyser.position + Vector2.from_angle(rng.randf() * TAU) * (geyser.mouth + radius + rng.randf_range(60.0, 140.0))
		else:
			var skylight := _data.skylights[rng.randi_range(0, _data.skylights.size() - 1)]
			if skylight.hall == _data.start_hall:
				continue
			center = skylight.spot.center + Vector2.from_angle(rng.randf() * TAU) * skylight.spot.axes.y * rng.randf_range(0.0, 0.5)
		if _try_lake(rng, Pool.MELT, center, radius, round_shape):
			placed += 1
	placed = 0
	for attempt in 200:
		if placed >= frozen:
			break
		var h := rng.randi_range(0, _data.halls.size() - 1)
		var hall := _data.halls[h]
		if hall.zone == Zone.GROTTO or h == _data.start_hall or (hall.zone != Zone.COLD and rng.randf() < 0.45):
			continue
		var shrink := 1.0 - 0.5 * float(attempt) / 200.0
		var radius := lerpf(_config.frozen_radius.x, _config.frozen_radius.y, rng.randf() * shrink)
		radius = minf(radius, minf(hall.shape.axes.x, hall.shape.axes.y) * 0.62)
		var center := hall.shape.center + Vector2.from_angle(rng.randf() * TAU) \
			* (minf(hall.shape.axes.x, hall.shape.axes.y) - radius) * rng.randf_range(0.0, 0.6)
		if _try_lake(rng, Pool.FROZEN, center, radius):
			placed += 1


## `round_shape`: nearly as wide every way (melting lakes: too wide to walk across
## anywhere, narrow enough to run).
func _try_lake(rng: RandomNumberGenerator, kind: Pool, center: Vector2, radius: float, round_shape: bool = false) -> bool:
	if not center.is_finite() or radius < 70.0:
		return false
	var lake := NelvarIceData.Lake.new()
	var squash := rng.randf_range(0.88, 0.96) if round_shape else rng.randf_range(0.66, 0.85)
	lake.shape = radial(center, Vector2(radius, radius * squash), rng, 0.05 if round_shape else 0.1, 0.08 if round_shape else 0.17)
	var polygon := lake.shape.polygon(48)
	var lair := _data.beast_lair
	for point in polygon:
		if _data.wall_depth(point) > -(36.0 if kind != Pool.FROZEN else 46.0):
			return false
		# The Frozen Beast's cone stays dry.
		if lair != null and kind != Pool.FROZEN and lair.covers(point, 30.0):
			return false
		if not _clear_of_hazards(point, 70.0):
			return false
		if point.distance_to(_data.spawn_position) < 160.0:
			return false
	# Nor does it land on a lake.
	if lair != null and lake.shape.signed_distance(lair.rest) > -140.0:
		return false
	if lake.shape.signed_distance(_data.spawn_position) > -200.0:
		return false
	for other in _data.lakes:
		if center.distance_to(other.shape.center) < lake.shape.reach() + other.shape.reach() + 90.0:
			return false
	for geyser in _data.geysers:
		var gap := center.distance_to(geyser.position) - lake.shape.reach()
		if gap < geyser.mouth + 40.0:
			return false
		# Frozen lakes stay out of the warmth.
		if kind == Pool.FROZEN and gap < geyser.radius * 0.8:
			return false
	if kind != Pool.FROZEN:
		var reach := lake.shape.reach() + 30.0
		var depth := func(point: Vector2) -> float: return lake.shape.signed_distance(point)
		if not _reach.block(Rect2(center - Vector2.ONE * reach, Vector2.ONE * reach * 2.0), depth):
			return false
	_data.lakes.append(lake)
	_data.lake_polygons.append(lake.shape.polygon(72))
	_data.pools.append(kind)
	_data.rims.append(rng.randf_range(_config.open_rim.x, _config.open_rim.y) if kind == Pool.OPEN else 0.0)
	return true


## Patches of thin ice inside the frozen lakes, never touching the shore.
func _thin_ice(rng: RandomNumberGenerator) -> void:
	for l in _data.lakes.size():
		if _data.pools[l] == Pool.FROZEN:
			_thin_patches(rng, _data.lakes[l], rng.randi_range(_config.thin_patches.x, _config.thin_patches.y))


## Up to `wanted` patches of thin ice in a frozen lake (`toward`: on its side toward the point).
func _thin_patches(rng: RandomNumberGenerator, lake: NelvarIceData.Lake, wanted: int, toward := Vector2.INF) -> void:
	for attempt in 60:
		if lake.thin.size() >= wanted:
			break
		var radius := minf(rng.randf_range(_config.thin_radius.x, _config.thin_radius.y), lake.shape.axes.y * 0.5)
		var angle := rng.randf() * TAU
		if toward.is_finite():
			angle = (toward - lake.shape.center).angle() + rng.randf_range(-0.6, 0.6)
		var patch := radial(lake.shape.center + Vector2.from_angle(angle) * lake.shape.axes
			* sqrt(rng.randf()) * 0.62, Vector2(radius, radius * rng.randf_range(0.6, 0.85)), rng, 0.16, 0.26)
		var inside := true
		for point in patch.polygon(24):
			if lake.shape.signed_distance(point) < 26.0:
				inside = false
				break
		for other in lake.thin:
			if patch.center.distance_to(other.center) < patch.reach() + other.reach() + 40.0:
				inside = false
		if inside:
			lake.thin.append(patch)



# --- Creatures ------------------------------------------------------------------------------

## Frozen hard under the frozen lakes (some watch), drifting slowly under the melting
## ones; in the walls, seen through the ice from the passages (some watch as the player
## goes by), and a giant or two running through the ice from one passage to another.
func _creatures(rng: RandomNumberGenerator) -> void:
	for l in _data.lakes.size():
		if _data.pools[l] == Pool.OPEN:
			continue
		var lake := _data.lakes[l]
		var melting := _data.pools[l] == Pool.MELT
		var wanted := rng.randi_range(_config.frozen_per_lake.x, _config.frozen_per_lake.y)
		var placed := 0
		for attempt in 50:
			if placed >= wanted:
				break
			var radius := minf(rng.randf_range(32.0, 76.0), lake.shape.axes.y * 0.42)
			var point := lake.shape.center + Vector2.from_angle(rng.randf() * TAU) * lake.shape.axes * sqrt(rng.randf()) * 0.6
			var loop := rng.randf_range(16.0, 34.0) if melting else 0.0
			if lake.shape.signed_distance(point) < radius + loop + 20.0:
				continue
			var apart := true
			for other in _data.frozen:
				if other.lake == l and other.position.distance_to(point) < other.radius + radius + loop + other.drift.x + 30.0:
					apart = false
			if not apart:
				continue
			var creature := _creature(rng, l, point, radius)
			creature.eye = not melting and rng.randf() < _config.watching_share
			if melting:
				creature.drift = Vector3(loop, rng.randf_range(40.0, 70.0), rng.randf() * TAU)
			placed += 1
	var watching := false
	for creature in _data.frozen:
		watching = watching or creature.eye
	if not watching and not _data.frozen.is_empty():
		for creature in _data.frozen:
			if creature.drift.x <= 0.0:
				creature.eye = true
				break
	_wall_creatures(rng)


func _creature(rng: RandomNumberGenerator, anchor: int, point: Vector2, radius: float) -> NelvarIceData.Frozen:
	var creature := NelvarIceData.Frozen.new()
	creature.lake = anchor
	creature.position = point
	creature.radius = radius
	creature.variant = rng.randi_range(0, NelvarIceData.Creature.size() - 1) as NelvarIceData.Creature
	creature.appearance_seed = rng.randi()
	creature.facing_left = rng.randf() < 0.5
	_data.frozen.append(creature)
	return creature


func _wall_creatures(rng: RandomNumberGenerator) -> void:
	var anchor_base := _data.lakes.size()
	var wanted := rng.randi_range(_config.wall_creatures.x, _config.wall_creatures.y)
	var placed: Array[NelvarIceData.Frozen] = []
	for attempt in wanted * 30:
		if placed.size() >= wanted:
			break
		var radius := rng.randf_range(34.0, 78.0)
		var point := _beside_floor(rng, rng.randf_range(maxf(40.0, radius * 0.55), 210.0))
		if not point.is_finite():
			continue
		var depth := _data.wall_depth(point)
		if depth < maxf(36.0, radius * 0.5) or depth > 230.0 or _near_lair(point, radius):
			continue
		var apart := true
		for other in placed:
			if other.position.distance_to(point) < other.radius + radius + 50.0:
				apart = false
		if not apart:
			continue
		var creature := _creature(rng, anchor_base + _data.wall_anchors.size(), point, radius)
		_data.wall_anchors.append(point)
		creature.eye = rng.randf() < _config.wall_watching_share
		creature.reach = maxf(0.0, depth - radius) + 30.0
		placed.append(creature)
	# Giants: long serpents through the ice between two passages, seen in parts.
	var giants := rng.randi_range(_config.giants.x, _config.giants.y)
	var made := 0
	for attempt in 300:
		if made >= giants:
			break
		var radius := rng.randf_range(100.0, 160.0)
		var point := _beside_floor(rng, rng.randf_range(50.0, 130.0))
		if not point.is_finite():
			continue
		var depth := _data.wall_depth(point)
		if depth < 45.0 or depth > 150.0 or _near_lair(point, radius):
			continue
		var through := false
		for k in 8:
			var direction := Vector2.from_angle(TAU * k / 8.0)
			if _data.wall_depth(point + direction * radius * 0.95) < -10.0 \
					and _data.wall_depth(point - direction * radius * 0.95) < -10.0:
				through = true
				break
		if not through:
			continue
		var apart := true
		for other in placed:
			if other.position.distance_to(point) < other.radius + radius + 30.0:
				apart = false
		if not apart:
			continue
		var giant := _creature(rng, anchor_base + _data.wall_anchors.size(), point, radius)
		_data.wall_anchors.append(point)
		giant.variant = NelvarIceData.Creature.SERPENT
		giant.eye = true
		giant.reach = 40.0
		placed.append(giant)
		made += 1


## Too near the Frozen Beast's shape in the ice: it must not be lost among the dead.
func _near_lair(point: Vector2, radius: float) -> bool:
	var lair := _data.beast_lair
	return lair != null and point.distance_to(lair.wall) < LAIR_CLEAR + radius * 0.5


## A point `depth` into the ice beside a passage or a hall (INF if it missed).
func _beside_floor(rng: RandomNumberGenerator, depth: float) -> Vector2:
	if rng.randf() < 0.65 and not _data.passages.is_empty():
		var passage := _data.passages[rng.randi_range(0, _data.passages.size() - 1)]
		var along := passage.length() * rng.randf_range(0.1, 0.9)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var normal := passage.direction_at(along).orthogonal() * side
		return passage.point_at(along) + normal * (passage.half_width_at(along) + depth)
	var hall := _data.halls[rng.randi_range(0, _data.halls.size() - 1)]
	return hall.shape.point_at(rng.randf() * TAU, -depth)


## Bodies floating on the open water, drifting round small loops.
func _floaters(rng: RandomNumberGenerator) -> void:
	for l in _data.lakes.size():
		if _data.pools[l] != Pool.OPEN:
			continue
		var shape := _data.lakes[l].shape
		var water := minf(shape.axes.x, shape.axes.y) - _data.rims[l]
		var wanted := rng.randi_range(_config.floaters.x, _config.floaters.y)
		var made := 0
		for attempt in 40:
			if made >= wanted:
				break
			var radius := minf(rng.randf_range(26.0, 44.0), water * 0.5)
			var loop := rng.randf_range(8.0, 26.0)
			var point := shape.center + Vector2.from_angle(rng.randf() * TAU) * water * sqrt(rng.randf()) * 0.6
			if shape.signed_distance(point) < _data.rims[l] + radius + loop + 8.0:
				continue
			var apart := true
			for other in _data.floaters:
				if other.position.distance_to(point) < other.radius + radius + other.drift.x + loop + 10.0:
					apart = false
			if not apart:
				continue
			var floater := NelvarCaveData.Floater.new()
			floater.lake = l
			# On the art pixels: its sprite turns round its origin.
			floater.position = (point / PIXEL).round() * PIXEL
			floater.radius = radius
			floater.variant = rng.randi_range(0, NelvarIceData.Creature.size() - 1) as NelvarIceData.Creature
			floater.appearance_seed = rng.randi()
			floater.facing_left = rng.randf() < 0.5
			floater.sunk = rng.randf() < 0.5
			floater.drift = Vector3(loop, rng.randf_range(50.0, 110.0), rng.randf() * TAU)
			_data.floaters.append(floater)
			made += 1

