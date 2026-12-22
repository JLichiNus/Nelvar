class_name NelvarThicketCacheStage
extends NelvarThicketThingStage
## Тайник of the giant forest (GDD §3.9, «Цепочка дождевиков»; NelvarThicketData.Cache). Runs
## last, after the nests, with a roll and a stream of its own: a map without it is as it was.
##
## The giant: not dead, not the lair's, with no web nor nest on its bark; the inner ones first,
## then those of the ring (the floor before the far ones' south foot; most inner ones stand
## too near the start). At its south foot, under the hollow, the sleeping bud (bud_out below
## the bark, up to 80 more when the floor's edge is too near), at least cache_start_distance
## from the start and reached on foot, away from Линька, the marks and the nests (as the whole
## chain: _cache_ground()). The chain is laid from the bud out:
## chain_links places chain_step apart, each farther from the bud, any two that are not
## neighbours (and the bud and any place but the first) at least chain_gap apart, so a cloud
## (chain_reach) pops only the next. chain_loose of the places are loose: the first (a rooted
## one by the bud would set it off at once) and more, never three side by side, never the
## farthest (the fuse); the chain is made longer when they do not fit.
## A loose one lies loose_shift off its place, where it can be rolled straight back (the lane
## clear of trunks, water, webs and the other old ones, room behind it to stand); one or two
## rooted ones stand off the chain to one side, a dead end. Checked: from where they lie at
## first no rooted one's chain comes near the bud, from their places the fuse's does. On the
## giant's own south side the angles nearest straight south first; nothing fits: the next
## giant; none: no Тайник.
##
## Then the map's puffballs keep cache_puffball_gap from the bud and the old ones, the
## Mushrooms cache_mushroom_gap, and the things on the places, the lanes and the way out are
## cleared. The room is far below the floor (Cache.ROOM_BELOW).

## The bud: room round it, and where one lands coming out (from the bark).
const BUD_ROOM := 40.0
const LANDING := Vector2(160.0, 220.0)
const LANE_STEP := 16.0


func _cache(rng: RandomNumberGenerator) -> void:
	var reach := _reach()
	# The inner giants first; then those of the ring (the far side of the floor faces their
	# south foot).
	var inner: Array = []
	var ring: Array = []
	for giant in _data.giants:
		if _cache_giant_free(giant):
			(ring if giant.ring else inner).append(giant)
	_shuffle(inner, rng)
	_shuffle(ring, rng)
	for giant: NelvarThicketData.Giant in inner + ring:
		var start := rng.randf()
		for k in 5:
			# Near straight south: the chain runs out before the trunk, on screen below it.
			var angle := deg_to_rad(lerpf(65.0, 115.0, fposmod(start + k * 0.618, 1.0)))
			var cache := _try_cache(giant, angle, reach, rng)
			if cache != null:
				_take_cache(cache, giant, rng)
				return


## No web nor nest on its bark, not dead, not the lair's (Линька and the marks keep away from
## the bud and the chain: _cache_ground()).
func _cache_giant_free(giant: NelvarThicketData.Giant) -> bool:
	if giant.species == Wood.DEAD:
		return false
	if _data.beetle_lair != null and _data.beetle_lair.giant == giant.id:
		return false
	if _data.spider_giants().has(giant.id):
		return false
	for nest in _data.nests:
		if nest.bark.is_finite() and giant.edge_distance(nest.bark) < 40.0:
			return false
	return true


func _try_cache(giant: NelvarThicketData.Giant, angle: float, reach: _Reach,
		rng: RandomNumberGenerator) -> NelvarThicketData.Cache:
	var bark := shed_bark(giant, angle)
	if bark.distance_to(_data.spawn_position) < _config.cache_start_distance:
		return null
	# Farther out when the floor's edge is too near (a giant of the ring).
	var bud := Vector2.INF
	for extra: float in [0.0, 40.0, 80.0]:
		var at := bark + Vector2.DOWN * (_config.bud_out + extra)
		if _cache_ground(at, BUD_ROOM, giant, true) and reach.reaches(at):
			bud = at
			break
	if not bud.is_finite():
		return null
	for attempt in 40:
		var cache := NelvarThicketData.Cache.new()
		cache.giant = giant.id
		cache.bark = bark
		cache.bud = bud
		cache.hollow = bark + Vector2.UP * _config.hollow_height
		if _chain(cache, giant, reach, rng) and _chain_holds(cache) and _landing(cache, giant, reach):
			return cache
	return null


## The places from the bud out, which of them are loose (and where they lie), the spurs.
func _chain(cache: NelvarThicketData.Cache, giant: NelvarThicketData.Giant, reach: _Reach,
		rng: RandomNumberGenerator) -> bool:
	var wanted := rng.randi_range(_config.chain_loose.x, _config.chain_loose.y)
	var count := rng.randi_range(_config.chain_links.x, _config.chain_links.y)
	# Room for them all before the fuse, never three side by side.
	while (count - 1) - (count - 1) / 3 < wanted:
		count += 1
	var heading := PI * 0.5 + rng.randf_range(-0.9, 0.9)
	var places := PackedVector2Array()
	var at := cache.bud
	var big := _config.old_puffball_radius.y
	for i in count:
		var placed := false
		for t in 14:
			var turn := heading + rng.randf_range(-0.6, 0.6)
			var next := at + Vector2.from_angle(turn) * rng.randf_range(_config.chain_step.x, _config.chain_step.y)
			if _link_ok(next, places, cache) and _cache_ground(next, big + 10.0, giant, true) and reach.reaches(next):
				places.append(next)
				at = next
				heading = lerp_angle(heading, turn, 0.6)
				placed = true
				break
		if not placed:
			return false
	var loose := _pick_loose(count, wanted, rng)
	if loose.is_empty():
		return false
	# The rooted ones round a run of loose ones near enough for room to roll them in between.
	for i in loose:
		if loose.has(i - 1):
			continue
		var run := 1
		while loose.has(i + run):
			run += 1
		var before := cache.bud if i == 0 else places[i - 1]
		if before.distance_to(places[i + run]) > (_config.chain_reach - 30.0) * (run + 1):
			return false
	for i in count:
		var puff := NelvarThicketData.OldPuff.new()
		puff.place = places[i]
		puff.start = places[i]
		puff.radius = rng.randf_range(_config.old_puffball_radius.x, _config.old_puffball_radius.y)
		puff.loose = loose.has(i)
		puff.fuse = i == count - 1
		puff.appearance_seed = rng.randi()
		cache.puffs.append(puff)
	if not _spurs(cache, places, loose, giant, reach, rng):
		return false
	for puff in cache.puffs:
		if puff.loose and not _loose_start(puff, cache, giant, reach, rng):
			return false
	return true


## `wanted` loose places of `count`: the first always (a rooted one by the bud would set it off
## at once), never three side by side, never the fuse (the last). Empty when the shuffles miss.
func _pick_loose(count: int, wanted: int, rng: RandomNumberGenerator) -> Array[int]:
	for t in 12:
		var loose: Array[int] = [0]
		var candidates: Array = range(1, count - 1)
		_shuffle(candidates, rng)
		for c: int in candidates:
			if loose.size() == wanted:
				break
			var row := 1
			var k := c - 1
			while loose.has(k):
				row += 1
				k -= 1
			k = c + 1
			while loose.has(k):
				row += 1
				k += 1
			if row < 3:
				loose.append(c)
		if loose.size() == wanted:
			loose.sort()
			return loose
	return []


## Farther from the bud than the place before; chain_gap from every place but the last (and
## from the bud, but for the first, which is within chain_reach of it).
func _link_ok(next: Vector2, places: PackedVector2Array, cache: NelvarThicketData.Cache) -> bool:
	var from_bud := next.distance_to(cache.bud)
	if places.is_empty():
		return from_bud < _config.chain_reach - 20.0
	if from_bud < places[places.size() - 1].distance_to(cache.bud) + 40.0 or from_bud < _config.chain_gap:
		return false
	for j in places.size() - 1:
		if next.distance_to(places[j]) < _config.chain_gap:
			return false
	return true


## One or two rooted ones off a rooted place of the chain (not the first two), to one side,
## each chain_gap from everything but the one it grows from.
func _spurs(cache: NelvarThicketData.Cache, places: PackedVector2Array, loose: Array[int],
		giant: NelvarThicketData.Giant, reach: _Reach, rng: RandomNumberGenerator) -> bool:
	var roots: Array = []
	for i in range(2, places.size()):
		if not loose.has(i):
			roots.append(i)
	_shuffle(roots, rng)
	var wanted := rng.randi_range(_config.chain_spurs.x, _config.chain_spurs.y)
	for root: int in roots:
		var along := places[mini(root + 1, places.size() - 1)] - places[root - 1]
		for side: float in [1.0, -1.0] if rng.randf() < 0.5 else [-1.0, 1.0]:
			var made: Array[NelvarThicketData.OldPuff] = []
			var at := places[root]
			var heading := along.angle() + side * rng.randf_range(1.2, 1.7)
			for n in wanted:
				var next := at + Vector2.from_angle(heading + rng.randf_range(-0.3, 0.3)) \
					* rng.randf_range(_config.chain_step.x, _config.chain_step.y)
				if not _spur_ok(next, at, cache, made) or not _cache_ground(next, _config.old_puffball_radius.y + 10.0, giant, false) \
						or not reach.reaches(next):
					break
				var puff := NelvarThicketData.OldPuff.new()
				puff.place = next
				puff.start = next
				puff.radius = rng.randf_range(_config.old_puffball_radius.x, _config.old_puffball_radius.y)
				puff.spur = true
				puff.appearance_seed = rng.randi()
				made.append(puff)
				at = next
			if not made.is_empty():
				cache.puffs.append_array(made)
				return true
	return false


func _spur_ok(next: Vector2, parent: Vector2, cache: NelvarThicketData.Cache, made: Array[NelvarThicketData.OldPuff]) -> bool:
	if next.distance_to(cache.bud) < _config.chain_gap:
		return false
	for puff in cache.puffs:
		if puff.place != parent and next.distance_to(puff.place) < _config.chain_gap:
			return false
	for puff in made:
		if puff.place != parent and next.distance_to(puff.place) < _config.chain_gap:
			return false
	return true


## Where a loose one lies: loose_shift off its place, the lane back straight and clear, room
## behind it to stand and roll it.
func _loose_start(puff: NelvarThicketData.OldPuff, cache: NelvarThicketData.Cache, giant: NelvarThicketData.Giant,
		reach: _Reach, rng: RandomNumberGenerator) -> bool:
	for t in 36:
		var way := Vector2.from_angle(rng.randf() * TAU)
		var start := puff.place + way * rng.randf_range(_config.loose_shift.x, _config.loose_shift.y)
		var stand := start + way * (puff.radius + 44.0)
		if not _cache_ground(start, puff.radius + 10.0, giant, false) or not reach.reaches(start) \
				or not _cache_ground(stand, NelvarPlayer.BODY_RADIUS + 6.0, giant, false) or not reach.reaches(stand):
			continue
		if _lane_ok(start, puff.place, puff, cache, giant) and _lane_ok(stand, start, puff, cache, giant):
			puff.start = start
			return true
	return false


## A straight roll from `from` to `to` for `puff`: on dry floor, past no trunk, web, the fallen
## giant nor another old puffball (where it lies or its place).
func _lane_ok(from: Vector2, to: Vector2, puff: NelvarThicketData.OldPuff, cache: NelvarThicketData.Cache,
		giant: NelvarThicketData.Giant) -> bool:
	var body := puff.radius * 0.6
	var steps := maxi(1, ceili(from.distance_to(to) / LANE_STEP))
	for k in steps + 1:
		var point := from.lerp(to, float(k) / steps)
		if _data.valley.signed_distance(point) < body + 40.0 or _data.pond_depth(point) > -(body + 30.0):
			return false
		if _data.giant_at(point, body + 10.0) != null or _data.web_at(point, body + 10.0) != null:
			return false
		var fallen := _data.fallen
		if fallen != null and (fallen.covers(point, body + 20.0) or fallen.plate_blocks(point, body + 20.0)):
			return false
		if point.distance_to(cache.bud) < body + 70.0:
			return false
		for other in cache.puffs:
			if other == puff:
				continue
			var gap := body + other.radius + 12.0
			if point.distance_to(other.place) < gap or point.distance_to(other.start) < gap:
				return false
	return true


## Ground for a bud or an old puffball of `radius`: dry floor off the trails, the trunks (the
## giant's own only `own` near), the fallen giant, the webs, the lair, the marks, the nests and
## Линька.
func _cache_ground(point: Vector2, radius: float, giant: NelvarThicketData.Giant, own: bool) -> bool:
	if _data.valley.signed_distance(point) < radius + 50.0 or _data.pond_depth(point) > -(radius + 40.0):
		return false
	for other in _data.giants:
		var gap := 20.0 if own and other == giant else _config.passage_width
		if other.edge_distance(point) < radius + gap:
			return false
	var fallen := _data.fallen
	if fallen != null and (fallen.covers(point, radius + 30.0) or fallen.plate_blocks(point, radius + 30.0)):
		return false
	if _data.web_at(point, radius + 30.0) != null or not _clear_of_trails(point, radius, 10.0):
		return false
	if _data.beetle_lair != null and _data.beetle_lair.covers(point, radius + 60.0):
		return false
	var away := radius + 200.0
	for mark in _data.marks:
		if point.distance_to(mark.spot) < away:
			return false
	for nest in _data.nests:
		if point.distance_to(nest.spot) < away:
			return false
	var shed := _data.shed
	return shed == null or (point.distance_to(shed.spot) >= away and point.distance_to(shed.bark) >= away)


## From where they lie at first no rooted one's chain comes near the bud (a little farther
## than the game's reach); from their places the fuse's comes well within it.
func _chain_holds(cache: NelvarThicketData.Cache) -> bool:
	if NelvarThicketData.chain_reaches(cache.points(false), cache.rooted(), cache.bud, _config.chain_reach + 12.0):
		return false
	var fuse := PackedInt32Array([cache.fuse()])
	return NelvarThicketData.chain_reaches(cache.points(true), fuse, cache.bud, _config.chain_reach - 8.0)


## Where one lands coming out: south of the trunk, off the cap and every old puffball.
func _landing(cache: NelvarThicketData.Cache, giant: NelvarThicketData.Giant, reach: _Reach) -> bool:
	for out: float in [LANDING.x, (LANDING.x + LANDING.y) * 0.5, LANDING.y]:
		for turn: float in [0.0, 0.35, -0.35, 0.7, -0.7]:
			var at := cache.bark + Vector2.DOWN.rotated(turn) * out
			if at.distance_to(cache.bud) < 120.0 or not reach.reaches(at):
				continue
			if not _cache_ground(at, NelvarPlayer.BODY_RADIUS + 10.0, giant, false):
				continue
			var clear := true
			for puff in cache.puffs:
				if at.distance_to(puff.place) < puff.radius + 50.0 or at.distance_to(puff.start) < puff.radius + 50.0:
					clear = false
					break
			if clear:
				cache.landing = at
				return true
	return false


## Тайник laid: the room below the floor, the giant's hollow, the puffballs, the Mushrooms and
## the things kept off.
func _take_cache(cache: NelvarThicketData.Cache, giant: NelvarThicketData.Giant, rng: RandomNumberGenerator) -> void:
	cache.room = Vector2(0.0, _data.bounds.end.y + NelvarThicketData.Cache.ROOM_BELOW + NelvarThicketData.Cache.ROOM_AXES.y)
	cache.spring = cache.room + NelvarThicketData.Cache.SPRING
	for side: float in [-1.0, 1.0]:
		var shed := NelvarThicketData.Shed.new()
		shed.giant = -1
		var x := side * NelvarThicketData.Cache.SKIN_X
		var wall := -NelvarThicketData.Cache.ROOM_AXES.y * sqrt(1.0 - pow(x / NelvarThicketData.Cache.ROOM_AXES.x, 2.0))
		# One higher up the wall than the other.
		shed.bark = cache.room + Vector2(x, wall + 6.0 - (NelvarThicketData.Cache.SKIN_RISE if side > 0.0 else 0.0))
		shed.spot = cache.room + Vector2(x, wall + NelvarThicketData.Cache.SHED_OUT)
		shed.radius = _config.shed_radius
		shed.appearance_seed = rng.randi()
		cache.sheds.append(shed)
	cache.appearance_seed = rng.randi()
	giant.hollow = cache.hollow - giant.center
	_data.cache = cache
	var kept: Array[NelvarThicketData.Puffball] = []
	for puffball in _data.puffballs:
		if not _data.cache_at(puffball.center, _config.cache_puffball_gap - 70.0):
			puffball.id = kept.size()
			kept.append(puffball)
	_data.puffballs = kept
	var awake: Array[NelvarThicketData.Mushroom] = []
	for mushroom in _data.mushrooms:
		if not _data.cache_at(mushroom.center, _config.cache_mushroom_gap - 70.0):
			awake.append(mushroom)
	_data.mushrooms = awake
	_data.index_hazards()
	_clear_cache(cache)


## The things on the old puffballs' places, where they lie, their lanes and where one stands
## to roll them; round the bud, and on the way out from the bark to the landing.
func _clear_cache(cache: NelvarThicketData.Cache) -> void:
	var lanes: Array[Array] = [[cache.bark, cache.landing, 70.0], [cache.bud, cache.bud, 90.0]]
	for puff in cache.puffs:
		lanes.append([puff.place, puff.place, puff.radius + 16.0])
		if puff.loose:
			var way := puff.place.direction_to(puff.start)
			lanes.append([puff.place, puff.start + way * (puff.radius + 44.0), puff.radius + 16.0])
	var kept: Array[NelvarEarthData.Thing] = []
	for thing in _data.things:
		var gap := (_config.passage_width if thing.solid else 8.0) + thing.spread()
		var clear := true
		for lane in lanes:
			var near := Geometry2D.get_closest_point_to_segment(thing.position, lane[0], lane[1])
			if thing.position.distance_to(near) < float(lane[2]) + gap:
				clear = false
				break
		if clear:
			kept.append(thing)
	_data.things = kept
