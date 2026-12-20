class_name NelvarCraterCacheStage
extends NelvarCraterThingStage
## The volcano's generator, Тайник (GDD §3.9; NelvarCraterData.Cache): on about one map in
## ten an islet of rock in the very middle of the lake, on the vent, and by it a disc of rock
## with the sleeping geyser that throws one onto the islet once woken.
##
## The roll comes before the floes (_cache_roll): the floes then keep out of a calm wide
## enough for both. The rock is laid after them (_cache): round the islet, as far out as it
## takes to come a step from a broad floe (the way onto it on foot) and no nearer than that
## to any floe however they sway. Its two webs of veins (the geyser's, with the vents that
## matter, and another) are drawn at random until they do not cross and no vein runs by a
## vent not its own. Nothing fits: no Тайник (the middle stays open lava round the vent).

## Directions round the islet tried for the rock; the step it is moved out by, then halved
## near the ford this many times.
const ROCK_DIRECTIONS := 72
const ROCK_STEP := 6.0
const ROCK_REFINE := 5
## The gap to the nearest floe at rest, past the swell's reach: no nearer (the floes never
## touch it), no further at the ford (a step however they sway).
const FORD_MIN := 10.0
const FORD_MAX := 15.0
## Layouts of the veins tried; a vein keeps this far from a vent not its own, the other web
## from the geyser; a vent this far from the rock's edge, from another vent and the geyser;
## one web passes this near a vent of the other (they must be read, not seen at a glance).
const VEIN_TRIES := 400
const VEIN_CLEAR := 26.0
const VEIN_GEYSER := 44.0
const VENT_EDGE := 50.0
const VENT_APART := 78.0
const VENT_GEYSER := 84.0
const TANGLE := 80.0
## A plug lies this far from a vent, from another plug, from the geyser and the rock's edge.
const PLUG_VENT := 56.0
const PLUG_APART := 50.0
const PLUG_GEYSER := 76.0
const PLUG_EDGE := 52.0
## The islet's layout from its middle (y down, as on screen): the living tree's foot, the
## fruit under it, the husks (their circles shed_out below; mirrored left and right), the
## geyser back to the rock and where a throw onto the islet comes down.
const ISLET_TREE := Vector2(0.0, -100.0)
const ISLET_FRUIT := Vector2(0.0, -42.0)
const ISLET_HUSK := Vector2(112.0, -15.0)
const ISLET_BACK := Vector2(0.0, 112.0)
const ISLET_LANDING := Vector2(0.0, 35.0)
## The dome reaches this far past the islet's rock; the geysers' mouths; the sleeping one
## stands this far in from the rock's edge toward the islet.
const DOME_OVER := 24.0
const GEYSER_RADIUS := 20.0
const GEYSER_IN := 58.0

var _cache_wanted := false


## On about one map in ten (cache_chance; the console may force it: NelvarCache.forced) the
## middle of the lake is kept open wide enough for the islet and the rock. Before the boils
## and the floes, which keep out of it.
func _cache_roll(rng: RandomNumberGenerator) -> void:
	_cache_wanted = rng.randf() < _config.cache_chance or NelvarCache.forced
	if _cache_wanted:
		_data.calm = maxf(_data.calm, _config.islet_radius + _config.cache_gap.x
			+ 2.0 * _config.cache_rock_radius + 12.0)


## Тайник: the rock where a ford to a broad floe forms, its geyser and veins, the islet's
## things. Runs last: nothing else is laid in the lake's middle.
func _cache(rng: RandomNumberGenerator) -> void:
	if not _cache_wanted or _data.floes.is_empty():
		return
	var reach := _data.floes[0].drift_reach()
	var center := _data.vent
	var islet := _config.islet_radius
	var radius := _config.cache_rock_radius
	var near_min := islet + _config.cache_gap.x + radius
	var near_max := islet + _config.cache_gap.y + radius
	var start := rng.randf() * TAU
	for k in ROCK_DIRECTIONS:
		var out := Vector2.from_angle(start + TAU * k / ROCK_DIRECTIONS)
		var around := center + out * (near_min + near_max) * 0.5
		var span := (near_max - near_min) * 0.5 + radius + reach + 40.0
		var floes: Array[NelvarCraterData.Isle] = []
		for floe in _data.floes:
			if floe.center.distance_to(around) < floe.outer + span:
				floes.append(floe)
		if floes.is_empty():
			continue
		var found := _ford_along(center, out, near_min, near_max, radius, reach, floes)
		if found.is_empty():
			continue
		var rock: Vector2 = found[0]
		var by: NelvarCraterData.Isle = found[1]
		if not by.broad or _data.lava_depth(rock) < radius + 60.0:
			continue
		var cache := _lay_cache(rng, rock, by)
		if cache != null:
			_data.cache = cache
			return


## Out along `out` from the islet: the first place the rock comes within the ford of a floe
## at rest, [place, the floe], or [] when it comes nearer first or never.
func _ford_along(center: Vector2, out: Vector2, near_min: float, near_max: float, radius: float,
		reach: float, floes: Array[NelvarCraterData.Isle]) -> Array:
	var low := near_min
	var at := near_min
	while at <= near_max:
		var gap := _nearest_floe(center + out * at, radius, floes)
		if gap[0] < reach + FORD_MAX:
			var high := at
			for i in ROCK_REFINE:
				var mid := (low + high) * 0.5
				if _nearest_floe(center + out * mid, radius, floes)[0] < reach + FORD_MAX:
					high = mid
				else:
					low = mid
			var final := _nearest_floe(center + out * high, radius, floes)
			if final[0] < reach + FORD_MIN:
				return []
			return [center + out * high, final[1]]
		low = at
		at += ROCK_STEP
	return []


## [gap, floe]: the narrowest lava between a disc and the floes at rest (negative inside one).
func _nearest_floe(point: Vector2, radius: float, floes: Array[NelvarCraterData.Isle]) -> Array:
	var best := INF
	var by: NelvarCraterData.Isle = null
	for floe in floes:
		var local := point - floe.center
		if local.length() - floe.outer - radius > best:
			continue
		var gap := INF
		if floe.signed_distance(local) > 0.0:
			gap = -1.0
		else:
			for p in floe.outline:
				gap = minf(gap, p.distance_to(local))
			gap -= radius
		if gap < best:
			best = gap
			by = floe
	return [best, by]


func _lay_cache(rng: RandomNumberGenerator, rock: Vector2, by: NelvarCraterData.Isle) -> NelvarCraterData.Cache:
	var cache := NelvarCraterData.Cache.new()
	var center := _data.vent
	cache.appearance_seed = rng.randi()
	cache.islet = center
	cache.islet_radius = _config.islet_radius
	cache.dome_radius = _config.islet_radius + DOME_OVER
	cache.rock = rock
	cache.rock_radius = _config.cache_rock_radius
	var nearest := by.center + by.outline[0]
	for p in by.outline:
		if (by.center + p).distance_to(rock) < nearest.distance_to(rock):
			nearest = by.center + p
	cache.ford = rock + rock.direction_to(nearest) * cache.rock_radius
	cache.geyser_radius = GEYSER_RADIUS
	cache.geyser = rock + rock.direction_to(center) * (cache.rock_radius - GEYSER_IN)
	cache.back = center + ISLET_BACK
	cache.landing = center + ISLET_LANDING
	if not _veins(rng, cache) or not _plugs(rng, cache):
		return null
	cache.return_landing = _open_spot(rng, cache)
	cache.tree = center + ISLET_TREE
	cache.spring = center + ISLET_FRUIT
	cache.spring_radius = _config.fruit_radius
	for side: float in [-1.0, 1.0]:
		var shed := NelvarCraterData.Shed.new()
		shed.husk = center + ISLET_HUSK * Vector2(side, 1.0)
		shed.spot = shed.husk + Vector2.DOWN * _config.shed_out
		shed.radius = _config.shed_radius
		shed.appearance_seed = rng.randi()
		cache.sheds.append(shed)
	for disc: Vector3 in [Vector3(center.x, center.y, cache.islet_radius), Vector3(rock.x, rock.y, cache.rock_radius)]:
		var shape := NelvarCraterData.Cape.new()
		shape.base = Vector2(disc.x, disc.y)
		shape.tip = shape.base
		shape.half_width = disc.z
		shape.tip_width = disc.z
		shape.wobble = 0.0
		shape.angle = (shape.base - center).angle()
		_data.rocks.append(shape)
	var tree := NelvarFireData.Thing.new()
	tree.kind = Kind.TREE
	tree.variant = Species.EMBERLEAF
	tree.solid = true
	tree.radius = TRUNK.y
	tree.size = Vector2(CROWN.y, 180.0)
	tree.position = cache.tree
	tree.appearance_seed = rng.randi()
	_data.things.append(tree)
	_islet_plants(rng, cache)
	return cache


## Two webs of veins on the rock: the geyser's from a hot crack at the rock's far edge, its
## vents on branches off the trunk; the other from a crack at a side, its vents on a branching
## line of their own. Tried until they do not cross, no vein runs by a vent not its own, the
## other web keeps off the geyser and one web passes near a vent of the other.
func _veins(rng: RandomNumberGenerator, cache: NelvarCraterData.Cache) -> bool:
	var rock := cache.rock
	var radius := cache.rock_radius
	var back := cache.geyser.direction_to(rock)
	var live_count := _config.cache_live_vents
	var count := live_count + _config.cache_dead_vents
	for attempt in VEIN_TRIES:
		var live_source := rock + back.rotated(rng.randf_range(-0.45, 0.45)) * (radius - 6.0)
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var dead_source := rock + back.rotated(side * rng.randf_range(1.35, 2.0)) * (radius - 6.0)
		var vents: Array[Vector2] = []
		for _try in 200:
			if vents.size() >= count:
				break
			var spot := rock + Vector2.from_angle(rng.randf() * TAU) * (radius - VENT_EDGE) * sqrt(rng.randf())
			if spot.distance_to(cache.geyser) < VENT_GEYSER or spot.distance_to(live_source) < VENT_APART \
					or spot.distance_to(dead_source) < VENT_APART:
				continue
			var apart := true
			for other in vents:
				if spot.distance_to(other) < VENT_APART:
					apart = false
					break
			if apart:
				vents.append(spot)
		if vents.size() < count:
			continue
		var order: Array = range(count)
		NelvarVersionMarkPlaces.shuffle(order, rng)
		var live: Array[bool] = []
		live.resize(count)
		for i in count:
			live[order[i]] = i < live_count
		var lines: Array[PackedVector2Array] = []
		var line_live: Array[bool] = []
		var line_vent: Array[int] = []
		lines.append(_wander_line(rng, live_source, cache.geyser))
		line_live.append(true)
		line_vent.append(-1)
		for web: bool in [true, false]:
			var source := live_source if web else dead_source
			var mine: Array[int] = []
			for i in count:
				if live[i] == web:
					mine.append(i)
			mine.sort_custom(func(a: int, b: int) -> bool:
				return vents[a].distance_to(source) < vents[b].distance_to(source))
			for i in mine:
				var from := source
				for k in lines.size():
					if line_live[k] == web:
						var on := _nearest_on_line(lines[k], vents[i])
						if on.distance_to(vents[i]) < from.distance_to(vents[i]):
							from = on
				lines.append(_wander_line(rng, from, vents[i]))
				line_live.append(web)
				line_vent.append(i)
		if _veins_fit(cache, vents, live, lines, line_live, line_vent):
			cache.vents = vents
			cache.live = live
			cache.sources = [live_source, dead_source]
			cache.veins = lines
			cache.vein_live = line_live
			cache.vein_vent = line_vent
			return true
	return false


## A line from `a` to `b` that bends gently (a point every 12).
func _wander_line(rng: RandomNumberGenerator, a: Vector2, b: Vector2) -> PackedVector2Array:
	var line := PackedVector2Array()
	var length := a.distance_to(b)
	var side := a.direction_to(b).orthogonal()
	var bend := rng.randf_range(-0.16, 0.16) * length
	var wiggle := rng.randf_range(-0.06, 0.06) * length
	var phase := rng.randf() * TAU
	var steps := maxi(2, ceili(length / 12.0))
	for i in steps + 1:
		var t := float(i) / steps
		var off := sin(PI * t) * bend + sin(TAU * t) * wiggle + sin(PI * t) * sin(t * 17.0 + phase) * 3.0
		line.append(a.lerp(b, t) + side * off)
	return line


func _nearest_on_line(line: PackedVector2Array, point: Vector2) -> Vector2:
	var best := line[0]
	for p in line:
		if p.distance_to(point) < best.distance_to(point):
			best = p
	return best


func _veins_fit(cache: NelvarCraterData.Cache, vents: Array[Vector2], live: Array[bool],
		lines: Array[PackedVector2Array], line_live: Array[bool], line_vent: Array[int]) -> bool:
	var tangled := false
	for k in lines.size():
		var line := lines[k]
		for p in line:
			if p.distance_to(cache.rock) > cache.rock_radius - 4.0:
				return false
			if not line_live[k] and p.distance_to(cache.geyser) < VEIN_GEYSER:
				return false
			for i in vents.size():
				if i == line_vent[k]:
					continue
				var gap := p.distance_to(vents[i])
				if gap < VEIN_CLEAR:
					return false
				if gap < TANGLE and line_live[k] != live[i]:
					tangled = true
		for j in lines.size():
			if line_live[j] == line_live[k] or j < k:
				continue
			if _lines_cross(line, lines[j]):
				return false
	return tangled


static func _lines_cross(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	for i in a.size() - 1:
		for j in b.size() - 1:
			if Geometry2D.segment_intersects_segment(a[i], a[i + 1], b[j], b[j + 1]) != null:
				return true
	return false


## The slag plugs, one for each vent that matters, on open rock away from the vents.
func _plugs(rng: RandomNumberGenerator, cache: NelvarCraterData.Cache) -> bool:
	var wanted := _config.cache_live_vents
	for _try in 400:
		if cache.plugs.size() >= wanted:
			break
		var spot := cache.rock + Vector2.from_angle(rng.randf() * TAU) \
			* (cache.rock_radius - PLUG_EDGE) * sqrt(rng.randf())
		if spot.distance_to(cache.geyser) < PLUG_GEYSER:
			continue
		var fits := true
		for vent in cache.vents:
			if spot.distance_to(vent) < PLUG_VENT:
				fits = false
		for other in cache.plugs:
			if spot.distance_to(other) < PLUG_APART:
				fits = false
		if fits:
			cache.plugs.append(spot)
	return cache.plugs.size() >= wanted


## Where the throw back from the islet comes down: the spot of the rock furthest from its
## vents, plugs and geyser.
func _open_spot(rng: RandomNumberGenerator, cache: NelvarCraterData.Cache) -> Vector2:
	var best := cache.rock
	var best_gap := -1.0
	for _try in 60:
		var spot := cache.rock + Vector2.from_angle(rng.randf() * TAU) * cache.rock_radius * 0.6 * sqrt(rng.randf())
		var gap := spot.distance_to(cache.geyser) - 60.0
		for point: Vector2 in cache.vents + cache.plugs:
			gap = minf(gap, spot.distance_to(point))
		if gap > best_gap:
			best_gap = gap
			best = spot
	return best


## Ember grass and a shrub or two round the islet's edge, off its circles and its geyser.
func _islet_plants(rng: RandomNumberGenerator, cache: NelvarCraterData.Cache) -> void:
	var keep: Array[Vector3] = [
		Vector3(cache.spring.x, cache.spring.y, cache.spring_radius + 20.0),
		Vector3(cache.back.x, cache.back.y, cache.geyser_radius + 40.0),
		Vector3(cache.landing.x, cache.landing.y, 50.0),
		Vector3(cache.tree.x, cache.tree.y, 40.0)]
	for shed in cache.sheds:
		keep.append(Vector3(shed.spot.x, shed.spot.y, shed.radius + 20.0))
		keep.append(Vector3(shed.husk.x, shed.husk.y, SHED_HUSK + 14.0))
	var placed := 0
	for _try in 80:
		if placed >= 7:
			break
		var plant := NelvarFireData.Thing.new()
		plant.kind = Kind.EMBER_GRASS if placed < 5 else Kind.SHRUB
		plant.radius = rng.randf_range(12.0, 18.0) if placed < 5 else rng.randf_range(16.0, 22.0)
		plant.position = cache.islet + Vector2.from_angle(rng.randf() * TAU) \
			* rng.randf_range(cache.islet_radius * 0.55, cache.islet_radius - plant.radius - 12.0)
		plant.variant = rng.randi_range(0, 1)
		plant.accent = rng.randf() < 0.5
		plant.appearance_seed = rng.randi()
		var fits := true
		for spot in keep:
			if plant.position.distance_to(Vector2(spot.x, spot.y)) < spot.z + plant.radius:
				fits = false
				break
		if fits:
			_data.things.append(plant)
			keep.append(Vector3(plant.position.x, plant.position.y, plant.radius + 10.0))
			placed += 1
