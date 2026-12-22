class_name NelvarIslandsCacheStage
extends RefCounted
## Тайник of the islands (GDD §3.9, NelvarWorldData.Cache): «Остров-свирель». Runs after the
## world (and its lair), before the trees: it takes geyser links away, so the paths and
## groves that follow see the map as it is played.
##
## A cluster of four islands, none the start's nor the lair's, every place in it no nearer
## the start than FAR: the hub and three stone islands round it. The hub keeps one geyser
## link (NelvarWorldData.Link) to the rest of the map, the stone islands keep none; the map
## without the removed links must still be one piece (when it is not, the links are laid anew
## without the stone islands, the hub a leaf: NelvarWorldGenerator.reconnect()). On the hub
## the dead vent (its middle: a big geyser asleep) and three holes on its edge, geysers each
## facing a stone island and throwing the Wanderer (or a stone) there. On each stone island a pit with the
## plug stone and its slits (geysers too, throwing the Wanderer and the stone alike): one stone
## island throws to the hub, one throws only to that one (two throws: it cannot reach the hub
## in one), the third throws to the hub too, and one slit somewhere throws to an island out of
## the cluster (a dead end). Round the vent three earth spouts (NelvarEarthSpout): a stone
## rolled into each stops it, all three wake the vent. Then the upper island, high over the
## hub: as the map draws height (up the screen), it hangs straight north of the vent, over
## open sky, clear of every other island (no geyser throws there): the Источник in its
## middle, two Линьки, where the column sets one down (straight over the vent). None fits: no
## Тайник (no hint either).
##
## The roll and the places draw from streams of their own: a map without Тайник is as it was.

## Share of maps with Тайник (about one in ten).
const CHANCE := 0.1
## Every place of the cluster at least this far from the start.
const FAR := 1500.0
const HUB_RADIUS := 380.0
## The vent: this much firm ground round it; the holes this far in from the shore, this far
## from the vent and this far apart (in angle); the geyser of the one link kept this far (in
## angle) from every hole.
const VENT_ROOM := 150.0
const HOLE_IN := 80.0
const HOLE_SHORE := 50.0
const HOLE_VENT := 190.0
const HOLE_APART := 0.7
const LINK_APART := 0.5
## A landing this far in from the shore (firm this far round), this far from any slit, hole
## and geyser of a link or where it throws (no throw lands one in another); on the hub this
## far from the vent.
const LAND_IN := 140.0
const LAND_SHORE := 90.0
const LAND_SLIT := 120.0
const LAND_VENT := 170.0
## A slit this far in from the shore (firm this far round); two on an island this far
## apart and this far (in angle) from each other.
const SLIT_IN := 80.0
const SLIT_SHORE := 50.0
const SLIT_APART := 160.0
const SLIT_ANGLE := 0.9
## The earth spouts: this far from the vent's middle, this far in from the shore, this far
## from where a stone or the Wanderer lands on the hub and from the holes.
const SOCKET_RING := 165.0
const SOCKET_SHORE := 60.0
const SOCKET_LAND := 90.0
const SOCKET_HOLE := 120.0
## None this near (in angle) straight in front of the vent: its blade would hide the vent.
const SOCKET_FRONT := 0.6
## A pit this far in from the shore and this far from the slits and the landings.
const PIT_SHORE := 110.0
const PIT_SLIT := 160.0
const PIT_LAND := 110.0
## How long a throw is (from where it starts to where it lands).
const THROW := Vector2(280.0, 1500.0)
## Stone islands looked at round a hub: the nearest few.
const NEIGHBOURS := 5
## Lanes kept clear of trees and rocks (half widths): round a place, along a roll.
const KEEP_SPOT := 64.0
const KEEP_ROLL := 52.0
## Round the vent (its ring, the column, where the vent sets one coming back).
const VENT_KEEP := 170.0
## The upper island: its radius; how high over the vent (drawn that far up the screen: the
## lowest that fits, in steps), how far aside at most, and the open sky kept between it and
## every other island; the Источник (an oval this wide, squashed), its Линьки (as the map's
## own: NelvarPropGenerator).
const SKY_RADIUS := 440.0
const SKY_HEIGHT := Vector2(1500.0, 3400.0)
const SKY_STEP := 50.0
const SKY_ASIDE: Array[float] = [0.0, -120.0, 120.0, -240.0, 240.0, -360.0, 360.0, -480.0, 480.0]
const SKY_MARGIN := 110.0
const SPRING_RADIUS := 60.0
const SPRING_SQUASH := 0.6


static func place(world: NelvarWorldData, config: NelvarWorldConfig, chance: float = CHANCE) -> void:
	var roll := RandomNumberGenerator.new()
	roll.seed = ("%d:cache_chance" % world.world_seed).hash()
	if roll.randf() >= chance:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:cache" % world.world_seed).hash()
	var start := world.island_at(world.spawn_position)
	var lair := world.jelly_lair.island_id if world.jelly_lair != null else -1
	var hubs: Array[NelvarWorldData.Island] = []
	for island in world.islands:
		if island.id != start and island.id != lair and island.radius >= HUB_RADIUS \
				and island.center.distance_to(world.spawn_position) - island.radius * 0.5 >= FAR:
			hubs.append(island)
	NelvarVersionMarkPlaces.shuffle(hubs, rng)
	for hub in hubs:
		var near: Array[NelvarWorldData.Island] = []
		for island in world.islands:
			if island.id != hub.id and island.id != start and island.id != lair:
				near.append(island)
		near.sort_custom(func(a: NelvarWorldData.Island, b: NelvarWorldData.Island) -> bool:
			return _gap(hub, a) < _gap(hub, b))
		near.resize(mini(near.size(), NEIGHBOURS))
		var trios: Array = []
		for a in near.size():
			for b in range(a + 1, near.size()):
				for c in range(b + 1, near.size()):
					trios.append([near[a], near[b], near[c]])
		NelvarVersionMarkPlaces.shuffle(trios, rng)
		for trio: Array in trios:
			var cache := _cluster(world, config, hub, trio, start, lair, rng)
			if cache == null:
				continue
			if not _sky(world, config, cache, rng):
				# No room over this hub (whatever the stone islands): the next hub.
				break
			cache.appearance_seed = int(rng.randi())
			world.cache = cache
			NelvarWorldGenerator.new().rebuild(world, config)
			# Its shadow straight under it, on the hub.
			cache.shadow = cache.vent + Vector2(world.islands[cache.sky].center.x - cache.vent.x, 0.0)
			return


## The cluster of `hub` and the stone islands `trio` (any order of roles), or null.
static func _cluster(world: NelvarWorldData, config: NelvarWorldConfig, hub: NelvarWorldData.Island,
		trio: Array, start: int, lair: int, rng: RandomNumberGenerator) -> NelvarWorldData.Cache:
	var vent := hub.center
	if not NelvarForestGenerator.inside_shore(vent, hub, VENT_ROOM) or not _far(world, vent):
		return null
	# The holes, each toward its stone island, apart round the hub.
	var holes := PackedVector2Array()
	var hole_landings := PackedVector2Array()
	for island: NelvarWorldData.Island in trio:
		var way := hub.center.direction_to(island.center)
		var hole := _shore_point(hub, way) - way * HOLE_IN
		var landing := _shore_point(island, -way) + way * LAND_IN
		if not NelvarForestGenerator.inside_shore(hole, hub, HOLE_SHORE) or hole.distance_to(vent) < HOLE_VENT \
				or not NelvarForestGenerator.inside_shore(landing, island, LAND_SHORE) \
				or not _throw_ok(hole, landing) or not _far(world, hole) or not _far(world, landing):
			return null
		for other in holes:
			if absf((hole - vent).angle_to(other - vent)) < HOLE_APART:
				return null
		holes.append(hole)
		hole_landings.append(landing)
	var stones: Array[int] = []
	for island: NelvarWorldData.Island in trio:
		stones.append(island.id)
	# The links as they are, without the stone islands' and all but one of the hub's; when
	# that leaves the map in pieces, all of them laid anew (last: it takes the longest).
	var kept := _links(world, hub, stones, holes, start)
	# The roles: `a` throws to the hub, `b` only to `a`, `c` to the hub; a dead end somewhere.
	for order: Array in [[0, 1, 2], [1, 0, 2], [0, 2, 1], [2, 0, 1], [1, 2, 0], [2, 1, 0]]:
		var cache := NelvarWorldData.Cache.new()
		cache.hub = hub.id
		cache.vent = vent
		for i in 3:
			cache.stones.append(stones[i])
		cache.holes = holes
		cache.hole_landings = hole_landings
		var a: NelvarWorldData.Island = trio[order[0]]
		var b: NelvarWorldData.Island = trio[order[1]]
		var c: NelvarWorldData.Island = trio[order[2]]
		if not _slit_to(world, cache, a, hub, rng) or not _slit_to(world, cache, b, a, rng) \
				or not _slit_to(world, cache, c, hub, rng) or not _dead_end(world, cache, [c, b, a], start, lair, rng) \
				or not _pits(world, cache, rng) or not _sockets(world, cache, hub, rng):
			continue
		var before := world.links
		if not kept.is_empty():
			world.links = kept
		elif not NelvarWorldGenerator.new().reconnect(world, config, stones, hub.id,
				func(link: NelvarWorldData.Link) -> bool: return _apart(hub, holes, link)):
			return null
		if not _clear_of_links(world, cache):
			world.links = before
			continue
		_lanes(cache)
		return cache
	return null


## True when no place of the cluster (a hole, a slit, a pit, a landing, the vent) comes near a
## geyser of the links or where one throws: no throw lands one in another.
static func _clear_of_links(world: NelvarWorldData, cache: NelvarWorldData.Cache) -> bool:
	var places: Array[Vector2] = [cache.vent]
	places.append_array(Array(cache.holes))
	places.append_array(Array(cache.homes))
	places.append_array(Array(cache.sockets))
	for slit in cache.slits:
		places.append_array([slit.spot, slit.landing])
	for place in places:
		if world.near_geyser(place, 0.0, LAND_SLIT):
			return false
	return not world.near_geyser(cache.vent, 0.0, VENT_KEEP)


## The links left: none of a stone island's, one of the hub's (to an island out of the
## cluster, its geyser away from the holes) such that every island but the stone ones is
## reached from the start; empty when no choice of the hub's link does.
static func _links(world: NelvarWorldData, hub: NelvarWorldData.Island, stones: Array[int],
		holes: PackedVector2Array, start: int) -> Array[NelvarWorldData.Link]:
	var choices: Array[NelvarWorldData.Link] = []
	var others: Array[NelvarWorldData.Link] = []
	for link in world.links:
		if stones.has(link.island_a) or stones.has(link.island_b):
			continue
		if link.joins(hub.id):
			if _apart(hub, holes, link):
				choices.append(link)
		else:
			others.append(link)
	for choice in choices:
		var kept := others.duplicate()
		kept.append(choice)
		if _reached(world, kept, start) == world.islands.size() - stones.size():
			return kept
	return []


## True when `link` (one of the hub's) has its geyser on it away from every hole.
static func _apart(hub: NelvarWorldData.Island, holes: PackedVector2Array, link: NelvarWorldData.Link) -> bool:
	var geyser := link.geyser_on(hub.id)
	for hole in holes:
		if absf((geyser - hub.center).angle_to(hole - hub.center)) < LINK_APART:
			return false
	return true


## How many islands the links `kept` join to `start`.
static func _reached(world: NelvarWorldData, kept: Array[NelvarWorldData.Link], start: int) -> int:
	var seen := {start: true}
	var queue: Array[int] = [start]
	while not queue.is_empty():
		var island: int = queue.pop_front()
		for link in kept:
			var next := link.other(island) if link.joins(island) else -1
			if next >= 0 and not seen.has(next):
				seen[next] = true
				queue.append(next)
	return seen.size()


## A slit on `from` throwing to `to` (the hub: by the vent, on `from`'s side of it; another
## island: inside its shore toward `from`). The slit lies on `from`'s shore toward `to`, or a
## little round it (where the hole throws the Wanderer there is no room); false when none fits.
static func _slit_to(world: NelvarWorldData, cache: NelvarWorldData.Cache, from: NelvarWorldData.Island,
		to: NelvarWorldData.Island, rng: RandomNumberGenerator) -> bool:
	var way := from.center.direction_to(to.center)
	var landing := Vector2.INF
	if to.id == cache.hub:
		var reach := cache.holes[0].distance_to(cache.vent)
		for hole in cache.holes:
			reach = minf(reach, hole.distance_to(cache.vent))
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		for turn: float in [0.45, -0.45, 0.8, -0.8]:
			var at := cache.vent - way.rotated(turn * side) * clampf(reach * 0.62, LAND_VENT, reach - 60.0)
			if _hub_landing_ok(world, cache, to, at):
				landing = at
				break
	else:
		landing = _shore_point(to, -way) + way * LAND_IN
		if not NelvarForestGenerator.inside_shore(landing, to, LAND_SHORE):
			landing = Vector2.INF
	if not landing.is_finite():
		return false
	for other in cache.slits:
		if other.spot.distance_to(landing) < LAND_SLIT:
			return false
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	for turn: float in [0.0, 0.5, -0.5, 0.85, -0.85]:
		var out := way.rotated(turn * side)
		var spot := _shore_point(from, out) - out * SLIT_IN
		if _slit_ok(world, cache, from, spot, landing):
			var slit := NelvarWorldData.Cache.Slit.new()
			slit.island = from.id
			slit.target = to.id
			slit.spot = spot
			slit.landing = landing
			cache.slits.append(slit)
			return true
	return false


static func _slit_ok(world: NelvarWorldData, cache: NelvarWorldData.Cache, from: NelvarWorldData.Island,
		spot: Vector2, landing: Vector2) -> bool:
	if not NelvarForestGenerator.inside_shore(spot, from, SLIT_SHORE) or not _far(world, spot) \
			or not _throw_ok(spot, landing):
		return false
	for other in cache.slits_on(from.id):
		if other.spot.distance_to(spot) < SLIT_APART \
				or absf((other.spot - from.center).angle_to(spot - from.center)) < SLIT_ANGLE:
			return false
	# No slit is where something lands.
	for other in cache.slits:
		if other.landing.distance_to(spot) < LAND_SLIT:
			return false
	for i in cache.stones.size():
		if cache.hole_landings[i].distance_to(spot) < LAND_SLIT:
			return false
	return true


static func _hub_landing_ok(world: NelvarWorldData, cache: NelvarWorldData.Cache, hub: NelvarWorldData.Island,
		at: Vector2) -> bool:
	if not _far(world, at) or at.distance_to(cache.vent) < LAND_VENT or not NelvarForestGenerator.inside_shore(at, hub, LAND_SHORE - 10.0):
		return false
	for hole in cache.holes:
		if at.distance_to(hole) < LAND_SLIT:
			return false
	return true


## The three earth spouts round the vent, evenly round it (the first turn of the ring where
## all fit): on firm ground, none straight in front of the vent, away from the holes and from
## where anything lands on the hub.
static func _sockets(world: NelvarWorldData, cache: NelvarWorldData.Cache, hub: NelvarWorldData.Island,
		rng: RandomNumberGenerator) -> bool:
	var landings: Array[Vector2] = []
	for slit in cache.slits:
		if slit.target == cache.hub:
			landings.append(slit.landing)
	var start := rng.randf() * TAU
	for k in 24:
		var points := PackedVector2Array()
		for i in 3:
			var angle := start + TAU * k / 24.0 + TAU * i / 3.0
			var at := cache.vent + Vector2.from_angle(angle) * SOCKET_RING
			var fits := NelvarForestGenerator.inside_shore(at, hub, SOCKET_SHORE) and _far(world, at) \
				and absf(angle_difference(angle, PI * 0.5)) >= SOCKET_FRONT
			for landing in landings:
				fits = fits and at.distance_to(landing) >= SOCKET_LAND
			for hole in cache.holes:
				fits = fits and at.distance_to(hole) >= SOCKET_HOLE
			if not fits:
				break
			points.append(at)
		if points.size() == 3:
			cache.sockets = points
			return true
	return false


## One slit throwing to an island out of the cluster (not the start's nor the lair's): from
## the first of `from` (stone islands) where one fits.
static func _dead_end(world: NelvarWorldData, cache: NelvarWorldData.Cache, from: Array, start: int,
		lair: int, rng: RandomNumberGenerator) -> bool:
	var targets: Array[NelvarWorldData.Island] = []
	for island in world.islands:
		if island.id != start and island.id != lair and island.id != cache.hub and not cache.stones.has(island.id):
			targets.append(island)
	NelvarVersionMarkPlaces.shuffle(targets, rng)
	for island: NelvarWorldData.Island in from:
		targets.sort_custom(func(p: NelvarWorldData.Island, q: NelvarWorldData.Island) -> bool:
			return _gap(island, p) < _gap(island, q))
		for target in targets.slice(0, 3):
			if _slit_to(world, cache, island, target, rng):
				return true
	return false


## The pit of each stone island: near its middle, away from its slits and landings.
static func _pits(world: NelvarWorldData, cache: NelvarWorldData.Cache, rng: RandomNumberGenerator) -> bool:
	for i in cache.stones.size():
		var island := world.islands[cache.stones[i]]
		var found := false
		for attempt in 24:
			var at := island.center + Vector2.from_angle(rng.randf() * TAU) * island.radius * rng.randf_range(0.0, 0.35)
			if not NelvarForestGenerator.inside_shore(at, island, PIT_SHORE) or not _far(world, at) \
					or at.distance_to(cache.hole_landings[i]) < PIT_LAND:
				continue
			var clear := true
			for slit in cache.slits:
				if slit.spot.distance_to(at) < PIT_SLIT or slit.landing.distance_to(at) < PIT_LAND:
					clear = false
			# The way to each slit of its island runs over its ground.
			for slit in cache.slits_on(island.id):
				if not NelvarForestGenerator.inside_shore((at + slit.spot) * 0.5, island, KEEP_ROLL):
					clear = false
			if clear:
				cache.homes.append(at)
				found = true
				break
		if not found:
			return false
	return true


## Trees, rocks and bushes keep off the vent, the earth spouts, the holes, the pits, the slits,
## the landings and the ways a stone is rolled between them (on the hub: from each landing to
## every earth spout).
static func _lanes(cache: NelvarWorldData.Cache) -> void:
	cache.keep(cache.vent, cache.vent, VENT_KEEP)
	for hole in cache.holes:
		cache.keep(hole, hole, KEEP_SPOT)
	for socket in cache.sockets:
		cache.keep(socket, socket, KEEP_SPOT)
		for slit in cache.slits:
			if slit.target == cache.hub:
				cache.keep(slit.landing, socket, KEEP_ROLL)
	for i in cache.stones.size():
		cache.keep(cache.homes[i], cache.homes[i], KEEP_SPOT)
		cache.keep(cache.hole_landings[i], cache.hole_landings[i], KEEP_SPOT)
		for slit in cache.slits_on(cache.stones[i]):
			cache.keep(cache.homes[i], slit.spot, KEEP_ROLL)
			cache.keep(cache.hole_landings[i], slit.spot, KEEP_ROLL)
	for slit in cache.slits:
		cache.keep(slit.spot, slit.spot, KEEP_SPOT)
		cache.keep(slit.landing, slit.landing, KEEP_SPOT)
		# A stone landing on a stone island is rolled on to that island's slits.
		for next in cache.slits_on(slit.target):
			cache.keep(slit.landing, next.spot, KEEP_ROLL)


## The upper island high over the hub (no geyser throws there): north of the vent, the
## lowest that keeps SKY_MARGIN of open sky from every other island; on it the Источник, the
## two Линьки, where one arrives (straight over the vent). False when it fits nowhere.
static func _sky(world: NelvarWorldData, config: NelvarWorldConfig, cache: NelvarWorldData.Cache,
		rng: RandomNumberGenerator) -> bool:
	var edge := config.world_size * 0.5 - SKY_RADIUS * 1.2 - 128.0
	var height := SKY_HEIGHT.x
	while height <= SKY_HEIGHT.y:
		for aside in SKY_ASIDE:
			var center := cache.vent + Vector2(aside, -height)
			if absf(center.x) > edge or absf(center.y) > edge:
				continue
			var island := NelvarWorldData.Island.new()
			island.id = world.islands.size()
			island.large = false
			island.center = center
			island.radius = SKY_RADIUS
			island.polygon = NelvarWorldGenerator.shore(center, SKY_RADIUS, config.shore_vertices, rng,
				Vector2(rng.randf_range(0.96, 1.0), rng.randf_range(0.9, 0.96)))
			island.bounds = NelvarWorldGenerator.polygon_bounds(island.polygon)
			if not _sky_clear(world, island) or not _sky_fits(cache, island, rng):
				continue
			world.islands.append(island)
			cache.sky = island.id
			return true
		height += SKY_STEP
	return false


## SKY_MARGIN of open sky between `island` and every island of the world.
static func _sky_clear(world: NelvarWorldData, island: NelvarWorldData.Island) -> bool:
	var grown := Geometry2D.offset_polygon(island.polygon, SKY_MARGIN)
	if grown.is_empty():
		return false
	var reach := island.bounds.grow(SKY_MARGIN)
	for other in world.islands:
		if other.bounds.intersects(reach) and not Geometry2D.intersect_polygons(grown[0], other.polygon).is_empty():
			return false
	return true


static func _sky_fits(cache: NelvarWorldData.Cache, island: NelvarWorldData.Island,
		rng: RandomNumberGenerator) -> bool:
	var at := island.center
	var spring := at + Vector2(0.0, -90.0)
	# Straight over the vent: the column throws one straight up onto it.
	var arrival := Vector2(cache.vent.x, at.y + 150.0)
	var points: Array[Vector2] = [spring, arrival]
	var sheds: Array[NelvarWorldData.Shed] = []
	for side: float in [-1.0, 1.0]:
		var shed := NelvarWorldData.Shed.new()
		shed.island_id = island.id
		shed.radius = NelvarPropGenerator.SHED_RADIUS
		shed.spot = at + Vector2(side * 190.0, 40.0)
		shed.skin = NelvarPropGenerator.shed_skin(shed.spot, shed.radius)
		sheds.append(shed)
		if arrival.distance_to(shed.spot) < shed.radius + 60.0:
			return false
		var size := NelvarPropGenerator.SHED_SKIN
		points.append_array([shed.spot, shed.skin + Vector2(-size.x, -size.y), shed.skin + Vector2(size.x, -size.y)])
	for point in points:
		if not NelvarForestGenerator.inside_shore(point, island, 60.0):
			return false
	cache.spring = spring
	cache.spring_radius = SPRING_RADIUS
	cache.arrival = arrival
	cache.sheds = sheds
	for shed in sheds:
		shed.appearance_seed = int(rng.randi())
	# Where the vent sets one on the hub coming back: by it, clear of the holes.
	for k in 8:
		var back := cache.vent + Vector2.DOWN.rotated(TAU * k / 8.0) * 110.0
		var clear := true
		for hole in cache.holes:
			if back.distance_to(hole) < 90.0:
				clear = false
		for socket in cache.sockets:
			if back.distance_to(socket) < 80.0:
				clear = false
		if clear:
			cache.back = back
			break
	cache.keep(at, at, SKY_RADIUS * 0.68)
	return true


## Out of the start's reach.
static func _far(world: NelvarWorldData, point: Vector2) -> bool:
	return point.distance_to(world.spawn_position) >= FAR


static func _throw_ok(from: Vector2, to: Vector2) -> bool:
	var length := from.distance_to(to)
	return length >= THROW.x and length <= THROW.y


## About how much sky lies between two islands (shore to shore along their middles).
static func _gap(a: NelvarWorldData.Island, b: NelvarWorldData.Island) -> float:
	var way := a.center.direction_to(b.center)
	return _shore_point(a, way).distance_to(_shore_point(b, -way))


## Where the shore of `island` is, going out from its middle along `way`.
static func _shore_point(island: NelvarWorldData.Island, way: Vector2) -> Vector2:
	var finish := island.center + way * island.radius * 2.0
	var nearest := finish
	var polygon := island.polygon
	for i in polygon.size():
		var hit: Variant = Geometry2D.segment_intersects_segment(island.center, finish,
			polygon[i], polygon[(i + 1) % polygon.size()])
		if hit is Vector2 and island.center.distance_squared_to(hit) < island.center.distance_squared_to(nearest):
			nearest = hit
	return nearest
