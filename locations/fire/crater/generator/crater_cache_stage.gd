class_name NelvarCraterCacheStage
extends NelvarCraterThingStage
## The volcano's generator, Тайник (GDD §3.9; NelvarCraterData.Bubble, Cache): on about one
## map in ten lava bubbles on the rim's shore and at the broad floes' edges (one a floe at most;
## such a bubble floats with its floe) — humps of cooled crust right by the lava, all alike at a
## glance. One hides Тайник (the living tree with the fruit under it, two Линьки
## grown into its wall), the rest are empty. Runs last: nothing else is laid where they lie,
## and the few things in their way are cleared.
##
## A bubble opens to the Fire Shark's fire only, through its three seams: the shore seam by
## the lava (the shark's lunge from the lava there runs through it into the crust; a place
## to stand past it, by the lava, is kept), and two far seams on the land side, far enough
## from the lava that no bite reaches one who stands on them, near enough to deep lava that
## a shark spits at them. The real bubble comes first (no nearer the start than
## cache_start_distance), the empty ones after (anywhere, bubble_apart from each other). The
## real one does not fit, or fewer empty ones than false_bubbles_least: no Тайник (no hint,
## nothing to look for). The real bubble has all three signs (ash melts on it, golden light in
## its cracks, ember grass at its foot), each empty one lacks one or two, and every sign is
## on some empty one: no one sign tells the real one.

## Directions round the lake tried for a bubble, and round a broad floe; points round its
## outline its room is judged at; radii in its outline.
const BUBBLE_DIRECTIONS := 144
const FLOE_DIRECTIONS := 16
const ROOM_POINTS := 48
const RADII := 24
## Its foot on the lava side this far from the shore (negative: over the lava; it touches
## it), never further over than SHORE_OVER (on a floe FLOE_OVER: the next floe sways up to its
## edge); the rim past its foot on the far side no narrower than this (the way round it stays
## open).
const SHORE_GAP := Vector2(-6.0, 6.0)
const SHORE_OVER := 14.0
const FLOE_OVER := 2.0
const OUTER_ROOM := 70.0
## The shore seam's foot this far from the lava (rock to stand on before it, the lava in a
## bite's reach); a far seam no nearer than this (past a bite's reach, NelvarShark.bite_reach);
## deep lava for a spit at this distance from where one stands on a far seam (inside
## NelvarShark.stalk_range, inside its spit_range).
const SHORE_SEAM_LAVA := Vector2(18.0, 60.0)
const FAR_SEAM_LAVA := 140.0
const SPIT_LAVA := Vector2(290.0, 390.0)
## A seam lies this far in from the foot; one stands this far out from it; seams this far
## apart round the bubble (radians); lava for the shore seam's lunge in this reach of where
## one stands (NelvarShark.bite_reach, a little short).
const SEAM_IN := 6.0
const STAND_OUT := 22.0
const SEAM_APART := 1.0
const BITE_REACH := 104.0
## Lava a Fire Shark comes up in: this deep from the shore and from a floe's outline however
## it sways (NelvarShark.surface_depth), clear of a boil.
const SHARK_DEPTH := 26.0
## The lava a shark lunges from by the shore seam need only be this deep (NelvarShark.swim_margin
## and a little): by the shore the open lava is a narrow ring.
const LUNGE_DEPTH := 16.0
## Under the real bubble's roof (from its middle, y down as on screen; mirrored on some maps):
## the living tree's foot, the fruit under its crown, the two husks grown into the wall (their
## circles shed_out below them). A husk no nearer than this to a seam (radians: the breach is
## where the last seam burns).
const TREE_AT := Vector2(0.0, -40.0)
const FRUIT_AT := Vector2(0.0, 12.0)
const HUSKS: Array[Vector2] = [Vector2(-100.0, -58.0), Vector2(95.0, -35.0)]
const HUSK_SEAM := 0.6
## Cracks over a roof; ember grass at a foot with that sign.
const CRACKS := Vector2i(4, 6)
const SPROUTS := Vector2i(5, 7)


## Тайник on about one map in ten (cache_chance, rolled on `roll`; the console may force it:
## NelvarCache.forced): the real bubble, then the empty ones, their signs, the things under the
## real one's roof; the things in their way cleared, ember grass at the feet that have it.
func _cache(roll: RandomNumberGenerator, rng: RandomNumberGenerator) -> void:
	if not (roll.randf() < _config.cache_chance or NelvarCache.forced):
		return
	var spots := _bubble_spots(rng)
	var real: NelvarCraterData.Bubble = null
	var cache: NelvarCraterData.Cache = null
	for bubble in spots:
		if bubble.center.distance_to(_data.spawn_position) < _config.cache_start_distance:
			continue
		cache = _lay_inside(rng, bubble)
		if cache != null:
			real = bubble
			break
	if real == null:
		return
	var chosen: Array[NelvarCraterData.Bubble] = [real]
	var wanted := rng.randi_range(_config.false_bubbles.x, _config.false_bubbles.y)
	for bubble in spots:
		if chosen.size() > wanted:
			break
		var apart := true
		for other in chosen:
			if bubble.center.distance_to(other.center) < _config.bubble_apart:
				apart = false
				break
		if apart:
			chosen.append(bubble)
	if chosen.size() - 1 < _config.false_bubbles_least:
		return
	real.real = true
	_signs(rng, chosen)
	for bubble in chosen:
		_cracks(rng, bubble)
	_data.cache = cache
	_data.bubbles = chosen
	_clear_bubbles()
	for bubble in chosen:
		if bubble.sprouts:
			_sprouts(rng, bubble)
	var tree := NelvarFireData.Thing.new()
	tree.kind = Kind.TREE
	tree.variant = Species.EMBERLEAF
	tree.solid = true
	tree.radius = TRUNK.y
	tree.size = Vector2(CROWN.y, 180.0)
	tree.position = cache.tree
	tree.appearance_seed = rng.randi()
	_data.things.append(tree)


# --- Where bubbles fit -----------------------------------------------------------------

## Every place round the lake's shore and at the broad floes' edges (one a floe) a bubble
## fits with its seams, the shore's and the floes' in turn, each in a shuffled order; none two
## nearer than bubble_apart is not asked here (the caller picks).
func _bubble_spots(rng: RandomNumberGenerator) -> Array[NelvarCraterData.Bubble]:
	var on_rim: Array[NelvarCraterData.Bubble] = []
	var start := rng.randf() * TAU
	for k in BUBBLE_DIRECTIONS:
		var angle := start + TAU * k / BUBBLE_DIRECTIONS
		var bubble := _bubble_shape(rng)
		var out := Vector2.from_angle(angle)
		bubble.center = _data.vent + out * (_data.lake.radius_at(angle) + bubble.radius_at(angle + PI)
			+ rng.randf_range(SHORE_GAP.x, SHORE_GAP.y))
		if _bubble_room(bubble) and _seams(rng, bubble):
			on_rim.append(bubble)
	NelvarVersionMarkPlaces.shuffle(on_rim, rng)
	var on_floes: Array[NelvarCraterData.Bubble] = []
	for floe in _broad_floes(rng):
		var turn := rng.randf() * TAU
		for k in FLOE_DIRECTIONS:
			# Its foot at the floe's edge on the lava side, the rest of it on the floe.
			var angle := turn + TAU * k / FLOE_DIRECTIONS
			var bubble := _bubble_shape(rng)
			bubble.floe = floe
			bubble.center = floe.center + Vector2.from_angle(angle) * (floe.radius_at(angle) - bubble.radius_at(angle)
				- rng.randf_range(SHORE_GAP.x, SHORE_GAP.y))
			if _bubble_room(bubble) and _seams(rng, bubble):
				on_floes.append(bubble)
				break
	var found: Array[NelvarCraterData.Bubble] = []
	found.assign(_interleave(on_rim, on_floes, rng))
	return found


## A bubble's outline: bubble_radius, wobbling by bubble_wobble of it.
func _bubble_shape(rng: RandomNumberGenerator) -> NelvarCraterData.Bubble:
	var bubble := NelvarCraterData.Bubble.new()
	var radius := rng.randf_range(_config.bubble_radius.x, _config.bubble_radius.y)
	var wobble := _config.bubble_wobble
	var phases := Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
	bubble.radii.resize(RADII)
	for i in RADII:
		var angle := TAU * i / RADII
		var shape := 0.55 * sin(2.0 * angle + phases.x) + 0.3 * sin(3.0 * angle + phases.y) \
			+ 0.15 * sin(5.0 * angle + phases.z)
		bubble.radii[i] = radius * (1.0 + wobble * shape)
	bubble.height = _config.bubble_height
	bubble.appearance_seed = rng.randi()
	return bubble


## By the lava on the rim or on its floe: its foot on the ground all round, touching the lava
## on one side, the rim wide enough past it; off the geysers, the fumarole fields, the Fire
## Giant's lair, Линька, the marks, the nests and the start's own ground.
func _bubble_room(bubble: NelvarCraterData.Bubble) -> bool:
	var center := bubble.center
	var reach := bubble.largest()
	if center.distance_to(_data.spawn_position) < reach + 400.0:
		return false
	var touches := false
	var over := FLOE_OVER if bubble.floe != null else SHORE_OVER
	for point in bubble.outline(ROOM_POINTS):
		var land := _data.land_at(point, bubble.floe)
		if land < -over or bubble.floe == null and _data.rim_depth(point) < OUTER_ROOM:
			return false
		if land <= SHORE_GAP.y + 6.0:
			touches = true
	if not touches:
		return false
	for geyser in _data.geysers:
		if center.distance_to(geyser.position) < geyser.radius + reach + 70.0:
			return false
	for bank in _data.smoke_banks:
		if center.distance_to(Vector2(bank.x, bank.y)) < bank.z + reach + 30.0:
			return false
	var lair := _data.giant_lair
	if lair != null and (lair.covers(center, reach + 60.0) or center.distance_to(lair.rest) < reach + 180.0):
		return false
	var shed := _data.shed
	if shed != null and (center.distance_to(shed.spot) < reach + 140.0 or center.distance_to(shed.husk) < reach + 140.0):
		return false
	for mark in _data.marks:
		if center.distance_to(mark.spot) < reach + mark.radius + 80.0:
			return false
	for nest in _data.nests:
		if center.distance_to(nest.spot) < reach + nest.radius + 90.0:
			return false
		if nest.shore.is_finite() and center.distance_to(nest.shore) < reach + 60.0:
			return false
	return true


## Lava a Fire Shark comes up and stays in: deep, out of the vent's haze, clear of where the
## floes sway and of the boils.
func _shark_lava(point: Vector2, depth: float = SHARK_DEPTH) -> bool:
	if _data.lava_depth(point) < depth or point.distance_to(_data.vent) < _data.vent_radius + 80.0:
		return false
	for floe in _data.floes:
		var reach := floe.drift_reach()
		var local := point - floe.center
		if local.length() < floe.outer + reach + depth and floe.signed_distance(local) > -(reach + depth):
			return false
	for boil in _data.boils:
		if point.distance_to(Vector2(boil.x, boil.y)) < boil.z + 30.0:
			return false
	return true


## The three seams: the shore seam (one stands on the rock right at it, lava a Fire Shark
## swims in within a bite's reach) and two far seams (one stands on each out of a bite's reach,
## deep lava in a spit's). False when they do not fit.
func _seams(rng: RandomNumberGenerator, bubble: NelvarCraterData.Bubble) -> bool:
	var shore := -1.0
	var far: Array[float] = []
	var order: Array = range(ROOM_POINTS)
	NelvarVersionMarkPlaces.shuffle(order, rng)
	var seams: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var stands: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	for i: int in order:
		var angle := TAU * i / ROOM_POINTS
		var out := Vector2.from_angle(angle)
		var foot := bubble.center + out * bubble.radius_at(angle)
		var seam := bubble.center + out * (bubble.radius_at(angle) - SEAM_IN)
		var land := _data.land_at(foot, bubble.floe)
		if shore < 0.0 and land >= SHORE_SEAM_LAVA.x and land <= SHORE_SEAM_LAVA.y:
			var way := _shore_way(rng, bubble, foot)
			if not way.is_empty():
				shore = angle
				seams[0] = seam
				bubble.shore_lava = way[0]
				stands[0] = way[1]
		elif land >= FAR_SEAM_LAVA and far.size() < 2:
			var stand := bubble.center + out * (bubble.radius_at(angle) + STAND_OUT)
			if not _far_stand(stand, bubble.floe):
				continue
			var apart := true
			for other in far:
				if absf(angle_difference(angle, other)) < SEAM_APART:
					apart = false
			if apart:
				far.append(angle)
				seams[far.size()] = seam
				stands[far.size()] = stand
	if shore < 0.0 or far.size() < 2:
		return false
	for other in far:
		if absf(angle_difference(shore, other)) < SEAM_APART:
			return false
	bubble.seams = seams
	bubble.stands = stands
	return true


## [lava a Fire Shark swims in, the place to stand] by the shore seam, or []: one stands on
## the rock right at the seam, in a bite's reach of that lava (the nearest ring round them
## with such lava in it, as NelvarShark._shore_near() looks); a lunge at them passes over the
## seam and slams into the crust there instead of biting (NelvarLavaBubble.ram_point()).
func _shore_way(rng: RandomNumberGenerator, bubble: NelvarCraterData.Bubble, foot: Vector2) -> Array:
	var stand := foot + bubble.center.direction_to(foot) * STAND_OUT
	var ground := _floe_inset(bubble.floe, stand) >= 16.0 if bubble.floe != null else _data.is_open_ground(stand, 16.0)
	if not ground or _data.geyser_at(stand, 40.0) != null \
			or bubble.signed_distance(stand) > -(NelvarPlayer.BODY_RADIUS + 4.0):
		return []
	var turn := rng.randf() * TAU
	for ring in 3:
		var radius := BITE_REACH * (ring + 1) / 3.0
		for k in 16:
			var lava := stand + Vector2.from_angle(turn + TAU * k / 16.0) * radius
			if _shark_lava(lava, LUNGE_DEPTH):
				return [lava, stand]
	return []


## A place to stand on a far seam: rock (or `floe`), out of a bite's reach, deep lava in a spit's.
func _far_stand(stand: Vector2, floe: NelvarCraterData.Isle = null) -> bool:
	if floe != null:
		if _floe_inset(floe, stand) < FAR_SEAM_LAVA:
			return false
	elif not _data.is_open_ground(stand, 16.0) or _data.rim_depth(stand) < 40.0 or _data.geyser_at(stand, 60.0) != null \
			or -_data.lava_depth(stand) < FAR_SEAM_LAVA:
		return false
	for distance in [SPIT_LAVA.x, (SPIT_LAVA.x + SPIT_LAVA.y) * 0.5, SPIT_LAVA.y]:
		for k in 32:
			if _shark_lava(stand + Vector2.from_angle(TAU * k / 32.0) * distance):
				return true
	return false


# --- The real one ---------------------------------------------------------------------

## The things under the real bubble's roof (as HUSKS, or mirrored), when they fit inside its
## wall and no husk is by a seam; null else.
func _lay_inside(rng: RandomNumberGenerator, bubble: NelvarCraterData.Bubble) -> NelvarCraterData.Cache:
	bubble.wall = 16.0
	var first := 1.0 if rng.randf() < 0.5 else -1.0
	for side: float in [first, -first]:
		var fits := true
		var flip := Vector2(side, 1.0)
		for husk_at in HUSKS:
			var husk := bubble.center + husk_at * flip
			var circle := husk + Vector2.DOWN * _config.shed_out
			if bubble.signed_distance(circle) < bubble.wall + _config.shed_radius + 4.0 \
					or bubble.signed_distance(husk) < bubble.wall + 8.0:
				fits = false
			for seam in bubble.seams:
				if absf(angle_difference((husk - bubble.center).angle(), (seam - bubble.center).angle())) < HUSK_SEAM:
					fits = false
		if not fits:
			continue
		var cache := NelvarCraterData.Cache.new()
		cache.bubble = bubble
		cache.appearance_seed = rng.randi()
		cache.tree = bubble.center + TREE_AT
		cache.spring = bubble.center + FRUIT_AT
		cache.spring_radius = _config.fruit_radius
		for husk_at in HUSKS:
			var shed := NelvarCraterData.Shed.new()
			shed.husk = bubble.center + husk_at * flip
			shed.spot = shed.husk + Vector2.DOWN * _config.shed_out
			shed.radius = _config.shed_radius
			shed.appearance_seed = rng.randi()
			cache.sheds.append(shed)
		return cache
	return null


# --- Signs, cracks, what is round them ------------------------------------------------------

## The real bubble all three signs; each empty one lacks one or two of them, and (as long as
## there are two empty ones) each sign is on one of them.
func _signs(rng: RandomNumberGenerator, bubbles: Array[NelvarCraterData.Bubble]) -> void:
	for attempt in 40:
		var seen := [false, false, false]
		for bubble in bubbles:
			var has := [true, true, true]
			if not bubble.real:
				var lacks := rng.randi_range(1, 2)
				var order: Array = [0, 1, 2]
				NelvarVersionMarkPlaces.shuffle(order, rng)
				for k in lacks:
					has[order[k]] = false
				for k in 3:
					seen[k] = seen[k] or has[k]
			bubble.thaw = has[0]
			bubble.gold = has[1]
			bubble.sprouts = has[2]
		if seen.all(func(on: bool) -> bool: return on):
			return


## Cracks over the roof: from near its top outward, wandering a little.
func _cracks(rng: RandomNumberGenerator, bubble: NelvarCraterData.Bubble) -> void:
	bubble.cracks.clear()
	for k in rng.randi_range(CRACKS.x, CRACKS.y):
		var angle := TAU * (k + rng.randf_range(-0.3, 0.3)) / CRACKS.y
		var from := bubble.center + Vector2.from_angle(rng.randf() * TAU) * bubble.smallest() * rng.randf_range(0.05, 0.25)
		var length := bubble.radius_at(angle) * rng.randf_range(0.55, 0.85)
		var line := PackedVector2Array()
		var at := from
		var heading := angle
		while at.distance_to(from) < length and line.size() < 40:
			line.append(at)
			heading += rng.randf_range(-0.35, 0.35)
			heading = lerp_angle(heading, angle, 0.3)
			at += Vector2.from_angle(heading) * 9.0
		bubble.cracks.append(line)


## The things on and round the bubbles, on the places by their seams and on the shore seam's
## way from the lava, and the trees whose crowns would hide a bubble.
func _clear_bubbles() -> void:
	var kept: Array[NelvarFireData.Thing] = []
	for thing in _data.things:
		var gap := (_config.passage_width if thing.solid else 8.0) + thing.spread()
		var clear := true
		for bubble in _data.bubbles:
			if bubble.covers(thing.position, gap) or thing.crown_hides(bubble.center, bubble.largest() * 0.8):
				clear = false
				break
			for stand in bubble.stands:
				if thing.position.distance_to(stand) < 30.0 + gap:
					clear = false
			var near := Geometry2D.get_closest_point_to_segment(thing.position, bubble.shore_lava, bubble.stands[0])
			if thing.position.distance_to(near) < 30.0 + gap:
				clear = false
			if not clear:
				break
		if clear:
			kept.append(thing)
	_data.things = kept


## Ember grass coming up at the foot of a bubble with that sign: on the land side, off its
## seams.
func _sprouts(rng: RandomNumberGenerator, bubble: NelvarCraterData.Bubble) -> void:
	var wanted := rng.randi_range(SPROUTS.x, SPROUTS.y)
	var placed := 0
	for _try in 80:
		if placed >= wanted:
			break
		var angle := rng.randf() * TAU
		var out := Vector2.from_angle(angle)
		var radius := rng.randf_range(9.0, 13.0)
		var at := bubble.center + out * (bubble.radius_at(angle) + rng.randf_range(2.0, 14.0) + radius * 0.5)
		if bubble.floe != null:
			if _data.land_at(at, bubble.floe) < 50.0:
				continue
		elif -_data.lava_depth(at) < 50.0 or not _data.is_open_ground(at, radius):
			continue
		var fits := true
		for seam in bubble.seams:
			if absf(angle_difference(angle, (seam - bubble.center).angle())) < 0.3:
				fits = false
		for thing in _data.things:
			if thing.position.distance_to(at) < thing.spread() + radius + 6.0:
				fits = false
				break
		if not fits:
			continue
		var plant := NelvarFireData.Thing.new()
		plant.kind = Kind.EMBER_GRASS
		plant.radius = radius
		plant.position = at
		plant.variant = rng.randi_range(0, 1)
		plant.accent = rng.randf() < 0.5
		plant.appearance_seed = rng.randi()
		_data.things.append(plant)
		placed += 1
