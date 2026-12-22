class_name NelvarIslandsCacheStage
extends RefCounted
## Тайник of the islands (GDD §3.9, NelvarWorldData.Cache): «Остров-свирель». Runs after the
## world (and its lair), before the trees: it takes wind links away, so the paths and groves that
## follow see the map as it is played.
##
## The hub: an island, not the start's nor the lair's, no nearer the start than FAR, that keeps
## one link (NelvarWorldData.Link) to the rest of the map; the map without its other links must
## still be one piece (when it is not, the links are laid anew with the hub a leaf:
## NelvarWorldGenerator.reconnect()). In its middle the plate (NelvarLiftPlate) over the dead
## vent, round it three earth spouts (NelvarEarthSpout): a stone rolled into each stops it, all
## three wake the plate. The three plug stones lie in pits on three islands of the map (not the
## start's nor the lair's), each at least MIN_CROSSINGS crossings by the links' currents from the hub
## (the fewest that fit first, up to MAX_CROSSINGS): rolled into a current's mouth a stone is carried
## across, as the Wanderer is. Each stone's way (its pit to its island's mouth, each landing to
## the next mouth, the hub's landing to every spout) runs over firm ground, past no other mouth,
## and is kept clear of trees and rocks. Then the upper island, high over the hub: as the map
## draws height (up the screen), it hangs straight north of the vent, over open sky, clear of
## every other island (no current comes there): the Источник in its middle, two Линьки, where the
## plate docks (straight over the vent). None fits: no Тайник (no hint either).
##
## The roll and the places draw from streams of their own: a map without Тайник is as it was.

## Share of maps with Тайник (about one in ten).
const CHANCE := 0.1
## The vent and its spouts at least this far from the start.
const FAR := 1500.0
const HUB_RADIUS := 380.0
## The vent: this much firm ground round it.
const VENT_ROOM := 150.0
## A plug stone's island this many crossings by the links' currents from the hub, at least and
## at most.
const MIN_CROSSINGS := 3
const MAX_CROSSINGS := 5
## The earth spouts: this far from the vent's middle, this far in from the shore, this far
## from a current's mouth or where one sets down.
const SOCKET_RING := 165.0
const SOCKET_SHORE := 60.0
const SOCKET_LINK := 120.0
## None this near (in angle) straight in front of the vent: its blade would hide the plate.
const SOCKET_FRONT := 0.6
## A pit within this share of its island's radius from its middle, this far in from the shore,
## this far from a current's mouth or where one sets down, this far from the lair's clearing.
const PIT_SPREAD := 0.45
const PIT_SHORE := 110.0
const PIT_LINK := 160.0
const PIT_LAIR := 60.0
## A stone's roll: this far in from the shore all the way, this far from every mouth but the
## one it rolls to.
const ROLL_SHORE := 40.0
const ROLL_MOUTH := 70.0
const ROLL_STEP := 24.0
## Lanes kept clear of trees and rocks (half widths): round a place, along a roll.
const KEEP_SPOT := 64.0
const KEEP_ROLL := 52.0
## Round the vent (the plate and its ring of boulders); no link's mouth or landing this near it.
const VENT_KEEP := 170.0
## The upper island: its radius; how high over the vent (drawn that far up the screen: the
## lowest that fits, in steps), how far aside at most, and the open sky kept between it and
## every other island; the Источник (an oval this wide, squashed), its Линьки (as the map's
## own: NelvarPropGenerator); the room round where the plate docks (its oval and a step off it).
const SKY_RADIUS := 440.0
const SKY_HEIGHT := Vector2(1500.0, 3400.0)
const SKY_STEP := 50.0
const SKY_ASIDE: Array[float] = [0.0, -120.0, 120.0, -240.0, 240.0, -360.0, 360.0, -480.0, 480.0]
const SKY_MARGIN := 110.0
const SPRING_RADIUS := 60.0
const SPRING_SQUASH := 0.6
const DOCK_ROOM := NelvarLiftPlate.HALF.x * NelvarLiftPlate.STEP + 40.0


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
		var before := world.links
		var cache := _hub(world, config, hub, start, lair, rng)
		if cache == null:
			world.links = before
			continue
		if not _sky(world, config, cache, rng):
			world.links = before
			continue
		cache.appearance_seed = int(rng.randi())
		world.cache = cache
		NelvarWorldGenerator.new().rebuild(world, config)
		# Its shadow straight under it, on the hub.
		cache.shadow = cache.vent + Vector2(world.islands[cache.sky].center.x - cache.vent.x, 0.0)
		return


## Тайник with `hub` (its links cut down to one, its spouts, the stones' pits and ways), or
## null (the links may be changed then: the caller puts them back).
static func _hub(world: NelvarWorldData, config: NelvarWorldConfig, hub: NelvarWorldData.Island,
		start: int, lair: int, rng: RandomNumberGenerator) -> NelvarWorldData.Cache:
	var vent := hub.center
	if not NelvarForestGenerator.inside_shore(vent, hub, VENT_ROOM) or not _far(world, vent):
		return null
	# The links as they are, without all but one of the hub's; when that leaves the map in
	# pieces, all of them laid anew.
	var kept := _links(world, hub, start)
	if not kept.is_empty():
		world.links = kept
	else:
		var none: Array[int] = []
		if not NelvarWorldGenerator.new().reconnect(world, config, none, hub.id,
				func(_link: NelvarWorldData.Link) -> bool: return true):
			return null
	if world.near_link(vent, 0.0, VENT_KEEP):
		return null
	var cache := NelvarWorldData.Cache.new()
	cache.hub = hub.id
	cache.vent = vent
	if not _sockets(world, cache, hub, rng) or not _stones(world, cache, start, lair, rng):
		return null
	_lanes(world, cache)
	return cache


## The links left: all but the hub's, and one of the hub's, such that every island is reached
## from the start; empty when no choice of the hub's link does.
static func _links(world: NelvarWorldData, hub: NelvarWorldData.Island, start: int) -> Array[NelvarWorldData.Link]:
	var choices: Array[NelvarWorldData.Link] = []
	var others: Array[NelvarWorldData.Link] = []
	for link in world.links:
		if link.joins(hub.id):
			choices.append(link)
		else:
			others.append(link)
	for choice in choices:
		var kept := others.duplicate()
		kept.append(choice)
		var before := world.links
		world.links = kept
		var reached := world.crossings_from(start).size()
		world.links = before
		if reached == world.islands.size():
			return kept
	return []


## The hub's one link: where its current sets one down on the hub.
static func _hub_landing(world: NelvarWorldData, cache: NelvarWorldData.Cache) -> Vector2:
	for link in world.links:
		if link.joins(cache.hub):
			return link.landing_on(cache.hub)
	return Vector2.INF


## The three earth spouts round the vent, evenly round it (the first turn of the ring where
## all fit): on firm ground, none straight in front of the vent, away from the mouths and
## landings, each reached by a roll from where the hub's link sets a stone down.
static func _sockets(world: NelvarWorldData, cache: NelvarWorldData.Cache, hub: NelvarWorldData.Island,
		rng: RandomNumberGenerator) -> bool:
	var landing := _hub_landing(world, cache)
	if not landing.is_finite():
		return false
	var start := rng.randf() * TAU
	for k in 24:
		var points := PackedVector2Array()
		for i in 3:
			var angle := start + TAU * k / 24.0 + TAU * i / 3.0
			var at := cache.vent + Vector2.from_angle(angle) * SOCKET_RING
			if not NelvarForestGenerator.inside_shore(at, hub, SOCKET_SHORE) or not _far(world, at) \
					or absf(angle_difference(angle, PI * 0.5)) < SOCKET_FRONT \
					or world.near_link(at, 0.0, SOCKET_LINK) or not _roll_ok(world, hub, landing, at, Vector2.INF):
				break
			points.append(at)
		if points.size() == 3:
			cache.sockets = points
			return true
	return false


## The three plug stones: each on an island of its own (not the start's, the lair's nor the
## hub's) at least MIN_CROSSINGS crossings from the hub (the fewest first), its pit near the middle,
## and every roll of its way to the hub fits.
static func _stones(world: NelvarWorldData, cache: NelvarWorldData.Cache, start: int, lair: int,
		rng: RandomNumberGenerator) -> bool:
	var crossings := world.crossings_from(cache.hub)
	var candidates: Array[int] = []
	for count in range(MIN_CROSSINGS, MAX_CROSSINGS + 1):
		var ring: Array[int] = []
		for id: int in crossings:
			if crossings[id] == count and id != start and id != lair:
				ring.append(id)
		ring.sort()
		NelvarVersionMarkPlaces.shuffle(ring, rng)
		candidates.append_array(ring)
	for id in candidates:
		var route := _route(world, crossings, id)
		if not _route_ok(world, route):
			continue
		var home := _pit(world, route, rng)
		if not home.is_finite():
			continue
		cache.stones.append(id)
		cache.homes.append(home)
		cache.routes.append(route)
		if cache.stones.size() == 3:
			return true
	return false


## The way from island `from` to the hub over the links, the fewest crossings (`crossings`: from
## the hub), `from` first.
static func _route(world: NelvarWorldData, crossings: Dictionary, from: int) -> PackedInt32Array:
	var route := PackedInt32Array([from])
	var island := from
	while crossings[island] > 0:
		for link in world.links:
			if link.joins(island) and crossings.get(link.other(island), -1) == crossings[island] - 1:
				island = link.other(island)
				break
		route.append(island)
	return route


## The link between islands `a` and `b`.
static func _link(world: NelvarWorldData, a: int, b: int) -> NelvarWorldData.Link:
	for link in world.links:
		if link.joins(a) and link.other(a) == b:
			return link
	return null


## The rolls of a stone's way over `route` after its first island (from the landing on each
## island to its mouth toward the next): [island, from, to] each.
static func _rolls(world: NelvarWorldData, route: PackedInt32Array) -> Array:
	var rolls := []
	for k in range(1, route.size() - 1):
		var landing := _link(world, route[k - 1], route[k]).landing_on(route[k])
		var mouth := _link(world, route[k], route[k + 1]).mouth_on(route[k])
		rolls.append([route[k], landing, mouth])
	return rolls


static func _route_ok(world: NelvarWorldData, route: PackedInt32Array) -> bool:
	for roll: Array in _rolls(world, route):
		if not _roll_ok(world, world.islands[roll[0]], roll[1], roll[2], roll[2]):
			return false
	return true


## A pit on the first island of `route`: near its middle, away from the mouths, the landings and
## the lair, with a roll to its mouth toward the next island; INF when none fits.
static func _pit(world: NelvarWorldData, route: PackedInt32Array, rng: RandomNumberGenerator) -> Vector2:
	var island := world.islands[route[0]]
	var mouth := _link(world, route[0], route[1]).mouth_on(route[0])
	for attempt in 24:
		var at := island.center + Vector2.from_angle(rng.randf() * TAU) * island.radius * rng.randf_range(0.0, PIT_SPREAD)
		if NelvarForestGenerator.inside_shore(at, island, PIT_SHORE) \
				and not world.near_link(at, 0.0, PIT_LINK) \
				and not NelvarForestGenerator.in_lair(at, PIT_LAIR, world) \
				and _roll_ok(world, island, at, mouth, mouth):
			return at
	return Vector2.INF


## True when a stone rolled straight from `from` to `to` on `island` stays on firm ground all
## the way and passes no mouth of a current but `target`.
static func _roll_ok(world: NelvarWorldData, island: NelvarWorldData.Island, from: Vector2, to: Vector2,
		target: Vector2) -> bool:
	var steps := maxi(1, ceili(from.distance_to(to) / ROLL_STEP))
	for i in steps + 1:
		var at := from.lerp(to, float(i) / steps)
		# The last steps run into the mouth, which lies by the shore.
		if at.distance_to(to) > ROLL_SHORE * 2.0 and not NelvarForestGenerator.inside_shore(at, island, ROLL_SHORE):
			return false
	for link in world.links:
		for spot: Vector2 in [link.start, link.finish]:
			if spot != target and Geometry2D.get_closest_point_to_segment(spot, from, to).distance_to(spot) < ROLL_MOUTH:
				return false
	return true


## Trees, rocks and bushes keep off the vent, the earth spouts, the pits, the mouths and
## landings on the stones' ways, and the rolls between them (on the hub: from its link's
## landing to every earth spout).
static func _lanes(world: NelvarWorldData, cache: NelvarWorldData.Cache) -> void:
	cache.keep(cache.vent, cache.vent, VENT_KEEP)
	var landing := _hub_landing(world, cache)
	cache.keep(landing, landing, KEEP_SPOT)
	for socket in cache.sockets:
		cache.keep(socket, socket, KEEP_SPOT)
		cache.keep(landing, socket, KEEP_ROLL)
	for i in cache.stones.size():
		var route := cache.routes[i]
		var mouth := _link(world, route[0], route[1]).mouth_on(route[0])
		cache.keep(cache.homes[i], cache.homes[i], KEEP_SPOT)
		cache.keep(cache.homes[i], mouth, KEEP_ROLL)
		for roll: Array in _rolls(world, route):
			cache.keep(roll[1], roll[1], KEEP_SPOT)
			cache.keep(roll[1], roll[2], KEEP_ROLL)


## The upper island high over the hub (no current comes there): north of the vent, the
## lowest that keeps SKY_MARGIN of open sky from every other island; on it the Источник, the
## two Линьки, where the plate docks (straight over the vent). False when it fits nowhere.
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
			if not _sky_clear(world, island) or not _sky_fits(world, cache, island, rng):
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


static func _sky_fits(world: NelvarWorldData, cache: NelvarWorldData.Cache, island: NelvarWorldData.Island,
		rng: RandomNumberGenerator) -> bool:
	var at := island.center
	var spring := at + Vector2(0.0, -90.0)
	# Straight over the vent: the plate goes straight up the screen to it.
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
		if arrival.distance_to(shed.spot) < shed.radius + DOCK_ROOM:
			return false
		var size := NelvarPropGenerator.SHED_SKIN
		points.append_array([shed.spot, shed.skin + Vector2(-size.x, -size.y), shed.skin + Vector2(size.x, -size.y)])
	for point in points:
		if not NelvarForestGenerator.inside_shore(point, island, 60.0):
			return false
	if not NelvarForestGenerator.inside_shore(arrival, island, DOCK_ROOM) \
			or arrival.distance_to(spring) < SPRING_RADIUS + DOCK_ROOM:
		return false
	cache.spring = spring
	cache.spring_radius = SPRING_RADIUS
	cache.arrival = arrival
	cache.sheds = sheds
	for shed in sheds:
		shed.appearance_seed = int(rng.randi())
	cache.keep(at, at, SKY_RADIUS * 0.68)
	return true


## Out of the start's reach.
static func _far(world: NelvarWorldData, point: Vector2) -> bool:
	return point.distance_to(world.spawn_position) >= FAR
