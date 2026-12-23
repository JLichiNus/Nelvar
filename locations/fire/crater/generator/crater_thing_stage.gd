class_name NelvarCraterThingStage
extends NelvarCraterRimStage
## The volcano's generator, stages of what stands on the rock: the Fire Giant's lair (a broad
## floe far from the start), geysers (a few on the capes), fumarole fields under smoke banks,
## rocks, crystals, snags and charred trees, and the few plants of the top.

const Kind = NelvarFireData.Kind
const Species = NelvarFireData.Species
const Stone = NelvarFireData.Stone

const TRUNK := Vector2(11.0, 15.0)
const CROWN := Vector2(34.0, 50.0)
const HEIGHT := Vector2(150.0, 200.0)
## The Fire Giant's lair: this far from the start at least; the giant's body (it lies this far
## in from a floe's edge or a cape's tip); a rim shore that serves must be this wide; the
## middle of the ground for the fight lies LAIR_ARENA behind it. On a floe: directions tried,
## how far in from the edge that middle is at least, how far the vent's fountains are.
const LAIR_DISTANCE := 1400.0
const LAIR_BODY := 56.0
const LAIR_RIM := 400.0
const LAIR_ARENA := 170.0
const LAIR_FLOE_SPOTS := 24
const LAIR_FLOE_ROOM := 170.0
const LAIR_VENT := 300.0
## Линька: lava this far at least from the circle and the husk (a splash's tongue,
## NelvarLavaSplashes.REACH, stops short of it); the husk's half width with its drift of ash.
const SHED_LAVA := 150.0
const SHED_HUSK := 52.0
## Следы версий: lava this far at least from a circle's rim (no splash comes within
## NelvarLavaSplashes.RANGE of the player, so one in the circle is safe from them; the
## circle need only lie on the rock); where along a cape its circle is tried, out from
## under the rim toward the tip (the furthest that fits is taken); spots tried on a
## terrace; spare spots round the rim.
const MARK_LAVA := 24.0
## On a floe the circle keeps this far from its edge (the lava all round, the splashes coming
## over a floe's edge too).
const MARK_FLOE_LAVA := 40.0
const MARK_ALONG: Array[float] = [0.6, 0.45, 0.3, 0.15, 0.0, -0.15, -0.3]
const MARK_TERRACE_TRIES := 6
const MARK_RIM_SPOTS := 48


# --- The Fire Giant's lair ------------------------------------------------------------

## A random broad floe past LAIR_DISTANCE from the start (they never sink), the giant by its
## edge facing the lava, the floe behind it clear for the fight; the lair floats with it. No
## floe fits: a random cape that far, by its tip; no such cape: a random broad enough place of
## the rim's shore. Black patches of old lava lie round it.
func _lair(rng: RandomNumberGenerator) -> void:
	var lair := NelvarCraterData.Lair.new()
	lair.appearance_seed = rng.randi()
	if not _floe_lair(rng, lair) and not _cape_lair(rng, lair) and not _shore_lair(rng, lair):
		return
	for k in rng.randi_range(6, 9):
		var radius := rng.randf_range(18.0, 36.0)
		for attempt in 12:
			var at := lair.rest + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(30.0, 210.0)
			var fits := _floe_inset(lair.floe, at) > radius + 6.0 if lair.floe != null \
				else _data.lava_depth(at) < -radius * 0.6 and _data.rim_depth(at) > radius
			if fits:
				lair.spots.append(Vector3(at.x, at.y, radius))
				break
	_data.giant_lair = lair


func _floe_lair(rng: RandomNumberGenerator, lair: NelvarCraterData.Lair) -> bool:
	for floe in _broad_floes(rng):
		var turn := rng.randf() * TAU
		for k in LAIR_FLOE_SPOTS:
			var angle := turn + TAU * k / LAIR_FLOE_SPOTS
			var out := Vector2.from_angle(angle)
			var rest := floe.center + out * (floe.radius_at(angle) - LAIR_BODY - 34.0)
			var arena := rest - out * LAIR_ARENA
			if rest.distance_to(_data.spawn_position) <= LAIR_DISTANCE \
					or rest.distance_to(_data.vent) < _data.vent_radius + LAIR_VENT:
				continue
			if _floe_inset(floe, rest) < LAIR_BODY + 20.0 or _floe_inset(floe, arena) < LAIR_FLOE_ROOM:
				continue
			lair.floe = floe
			lair.rest = rest
			lair.face = out
			lair.arena = arena
			return true
	return false


func _cape_lair(rng: RandomNumberGenerator, lair: NelvarCraterData.Lair) -> bool:
	var far: Array[int] = []
	for i in _data.capes.size():
		if _data.capes[i].apex().distance_to(_data.spawn_position) > LAIR_DISTANCE:
			far.append(i)
	if far.is_empty():
		return false
	lair.cape = far[rng.randi() % far.size()]
	var cape := _data.capes[lair.cape]
	var axis := cape.base.direction_to(cape.tip)
	lair.face = axis
	lair.rest = cape.apex() - axis * (LAIR_BODY + 34.0)
	lair.arena = lair.rest - axis * LAIR_ARENA
	return true


func _shore_lair(rng: RandomNumberGenerator, lair: NelvarCraterData.Lair) -> bool:
	var turn := rng.randi() % 128
	for i in 128:
		var angle := TAU * ((i + turn) % 128) / 128.0
		var out := Vector2.from_angle(angle)
		var rest := _data.vent + out * (_data.lake.radius_at(angle) + LAIR_BODY + 40.0)
		if rest.distance_to(_data.spawn_position) > LAIR_DISTANCE and _data.rim_width_at(angle) > LAIR_RIM \
				and _data.lava_depth(rest) < -(LAIR_BODY + 20.0):
			lair.rest = rest
			lair.face = -out
			lair.arena = rest + out * LAIR_ARENA
			return true
	return false


# --- Geysers and fumaroles ------------------------------------------------------------

## A few on the capes (springboards out over the floes), the rest along the rim, mostly
## near the lake.
func _geysers(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.geysers.x, _config.geysers.y)
	var order: Array[int] = []
	for i in _data.capes.size():
		order.append(i)
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := order[i]
		order[i] = order[j]
		order[j] = swap
	for c in order:
		if _data.geysers.size() >= mini(_config.cape_geysers, wanted):
			break
		# Not on the giant's cape: it is moved to the rim (the loop after this one).
		if _data.giant_lair != null and _data.giant_lair.cape == c:
			continue
		var cape := _data.capes[c]
		var shore := _data.vent + Vector2.from_angle(cape.angle) * _data.lake.radius_at(cape.angle)
		var radius := rng.randf_range(_config.geyser_radius.x, _config.geyser_radius.y)
		var point := shore.lerp(cape.apex(), rng.randf_range(0.42, 0.52))
		if _geyser_fits(point, radius, 26.0):
			_add_geyser(rng, point, radius, c)
	for attempt in 300:
		if _data.geysers.size() >= wanted:
			break
		var angle := rng.randf() * TAU
		var radius := rng.randf_range(_config.geyser_radius.x, _config.geyser_radius.y)
		var point := _data.vent + Vector2.from_angle(angle) * (_data.lake.radius_at(angle) + rng.randf_range(54.0, 170.0))
		if _geyser_fits(point, radius, 34.0) and _data.flow_clearance(point) > radius + 10.0:
			_add_geyser(rng, point, radius, -1)


func _geyser_fits(point: Vector2, radius: float, lava_gap: float) -> bool:
	if not _data.is_open_ground(point, radius + 24.0) or _data.lava_depth(point) > -(radius + lava_gap):
		return false
	if _data.giant_lair != null and _data.giant_lair.covers(point, radius + 30.0):
		return false
	if point.distance_to(_data.spawn_position) < _config.geyser_spacing:
		return false
	for other in _data.geysers:
		if point.distance_to(other.position) < _config.geyser_spacing:
			return false
	return true


func _add_geyser(rng: RandomNumberGenerator, point: Vector2, radius: float, cape: int) -> void:
	var geyser := NelvarCraterData.Geyser.new()
	geyser.position = point
	geyser.radius = radius
	geyser.period = rng.randf_range(_config.geyser_period.x, _config.geyser_period.y)
	geyser.phase = rng.randf() * geyser.period
	geyser.cape = cape
	_data.geysers.append(geyser)


## Fumarole fields on the broad places (not the spawn's terrace): vents over yellow
## sulfur under a bank of smoke.
func _vents(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.vent_fields.x, _config.vent_fields.y)
	var places: Array[float] = []
	for i in range(1, _data.terraces.size()):
		places.append(_data.terraces[i].x)
	for i in 6:
		places.append(rng.randf() * TAU)
	for angle in places:
		if _data.smoke_banks.size() >= wanted:
			break
		var radius := rng.randf_range(100.0, 140.0)
		var center := _rim_point(angle, 0.55)
		if _data.rim_width_at(angle) < radius * 1.6 or center.distance_to(_data.spawn_position) < radius + 380.0:
			continue
		var apart := true
		for other in _data.smoke_banks:
			if center.distance_to(Vector2(other.x, other.y)) < radius + other.z + 500.0:
				apart = false
		if not apart:
			continue
		var vents := 0
		var count := rng.randi_range(_config.vents_per_field.x, _config.vents_per_field.y)
		for k in count * 14:
			if vents >= count:
				break
			var point := center + Vector2.from_angle(rng.randf() * TAU) * radius * 0.7 * sqrt(rng.randf())
			var vent := NelvarFireData.Thing.new()
			vent.kind = Kind.VENT
			vent.radius = rng.randf_range(13.0, 20.0)
			vent.position = point
			vent.accent = rng.randf() < 0.35
			vent.appearance_seed = rng.randi()
			if _fits(point, vent.radius + 8.0, false, 6.0, 40.0, 1.6):
				_add(vent)
				vents += 1
		if vents > 0:
			_data.smoke_banks.append(Vector3(center.x, center.y, radius))


# --- Things ------------------------------------------------------------------------

func _rocks(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.rocks.x, _config.rocks.y)
	var placed := 0
	for attempt in wanted * 16:
		if placed >= wanted:
			break
		var radius := rng.randf_range(28.0, 40.0) if rng.randf() < 0.2 else rng.randf_range(14.0, 26.0)
		var roll := rng.randf()
		var look := Stone.PLAIN if roll < 0.5 else (Stone.ASHEN if roll < 0.82 else Stone.EMBER)
		# A third of them sit near the edge, where the slope begins.
		var point := _rim_point(rng.randf() * TAU, rng.randf_range(0.7, 0.92)) if rng.randf() < 0.33 \
			else _random_ground(rng)
		if _try_rock(rng, point, radius, look, 30.0):
			placed += 1


func _try_rock(rng: RandomNumberGenerator, point: Vector2, radius: float, look: int, lava_gap: float) -> bool:
	if not _fits(point, radius, true, _config.path_clearance, lava_gap):
		return false
	var rock := NelvarFireData.Thing.new()
	rock.kind = Kind.ROCK
	rock.variant = look
	rock.position = point
	rock.radius = radius
	rock.solid = true
	rock.appearance_seed = rng.randi()
	_add(rock)
	return true


## Blue-green crystals by the vents, the geysers and at the foot of boulders.
func _crystals(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.crystal_clusters.x, _config.crystal_clusters.y)
	var rocks: Array[NelvarFireData.Thing] = []
	for thing in _data.things:
		if thing.kind == Kind.ROCK:
			rocks.append(thing)
	var placed := 0
	for attempt in wanted * 24:
		if placed >= wanted:
			break
		var point := _random_ground(rng)
		var roll := rng.randf()
		if roll < 0.3 and not _data.geysers.is_empty():
			var geyser := _data.geysers[rng.randi_range(0, _data.geysers.size() - 1)]
			point = geyser.position + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(70.0, 120.0)
		elif roll < 0.8 and not rocks.is_empty():
			var rock := rocks[rng.randi_range(0, rocks.size() - 1)]
			point = rock.position + Vector2.from_angle(rng.randf_range(-0.3, PI + 0.3)) \
				* (rock.spread() + rng.randf_range(50.0, 80.0))
		var crystal := NelvarFireData.Thing.new()
		crystal.kind = Kind.CRYSTALS
		crystal.radius = rng.randf_range(12.0, 20.0)
		crystal.position = point
		crystal.solid = true
		crystal.variant = rng.randi_range(0, 1)
		crystal.appearance_seed = rng.randi()
		if _fits(point, crystal.radius, true, _config.path_clearance, 30.0):
			_add(crystal)
			placed += 1


## Snags of burnt trunks (сухостой), and the odd charred tree.
func _snags(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.snags.x, _config.snags.y)
	var placed := 0
	for attempt in wanted * 20:
		if placed >= wanted:
			break
		var snag := NelvarFireData.Thing.new()
		snag.kind = Kind.SNAG
		snag.solid = true
		snag.position = _random_ground(rng)
		snag.radius = rng.randf_range(13.0, 19.0)
		snag.size = Vector2(0.0, rng.randf_range(34.0, 64.0))
		snag.accent = rng.randf() < 0.5
		snag.appearance_seed = rng.randi()
		if _fits(snag.position, snag.radius, true, _config.path_clearance, 40.0):
			_add(snag)
			placed += 1
	var trees := rng.randi_range(_config.trees.x, _config.trees.y)
	var grown := 0
	for attempt in trees * 30:
		if grown >= trees:
			break
		var tree := NelvarFireData.Thing.new()
		tree.kind = Kind.TREE
		tree.variant = Species.CHARRED if rng.randf() < 0.6 else Species.SMOULDERING
		tree.solid = true
		var scale := rng.randf()
		tree.radius = lerpf(TRUNK.x, TRUNK.y, scale)
		tree.size = Vector2(lerpf(CROWN.x, CROWN.y, scale), lerpf(HEIGHT.x, HEIGHT.y, rng.randf()))
		tree.position = _rim_point(rng.randf() * TAU, rng.randf_range(0.25, 0.75))
		tree.accent = tree.variant == Species.SMOULDERING
		tree.appearance_seed = rng.randi()
		if _fits(tree.position, tree.radius, true, _config.path_clearance, 60.0) and _crown_is_clear(tree):
			_add(tree)
			grown += 1


func _crown_is_clear(tree: NelvarFireData.Thing) -> bool:
	for other: NelvarFireData.Thing in _grid.nearby(tree.crown_center(), tree.size.x + 120.0):
		if other.kind != Kind.TREE and tree.crown_hides(other.position):
			return false
	return true


## Ember grass along the lava, ash flowers in the open and by the roads, scorched shrubs
## at the foot of stones and snags.
func _plants(rng: RandomNumberGenerator) -> void:
	var hosts: Array[NelvarFireData.Thing] = []
	for thing in _data.things:
		if thing.kind in [Kind.ROCK, Kind.SNAG, Kind.TREE]:
			hosts.append(thing)
	var by_lava := func() -> Vector2:
		# On the shore: _scatter moves it in off the lava.
		return _rim_point(rng.randf() * TAU, 0.0)
	var in_open := func() -> Vector2:
		if rng.randf() < 0.4 and not _data.flows.is_empty():
			var flow := _data.flows[rng.randi_range(0, _data.flows.size() - 1)]
			var i := rng.randi_range(0, flow.points.size() - 2)
			var along := flow.points[i].lerp(flow.points[i + 1], rng.randf())
			var side := flow.points[i].direction_to(flow.points[i + 1]).orthogonal()
			return along + side * (1.0 if rng.randf() < 0.5 else -1.0) * (flow.half_width + rng.randf_range(16.0, 40.0))
		return _random_ground(rng)
	var by_host := func() -> Vector2:
		if hosts.is_empty():
			return _random_ground(rng)
		var host: NelvarFireData.Thing = hosts[rng.randi_range(0, hosts.size() - 1)]
		return host.position + Vector2.from_angle(rng.randf_range(-0.2, PI + 0.2)) \
			* (host.spread() + rng.randf_range(14.0, 46.0))
	_scatter(rng, Kind.EMBER_GRASS, rng.randi_range(_config.ember_grass.x, _config.ember_grass.y),
		Vector2(12.0, 20.0), 2, by_lava, 2.0, 14.0)
	_scatter(rng, Kind.ASH_FLOWER, rng.randi_range(_config.ash_flowers.x, _config.ash_flowers.y),
		Vector2(10.0, 16.0), 3, in_open, 0.0, 30.0)
	_scatter(rng, Kind.SHRUB, rng.randi_range(_config.shrubs.x, _config.shrubs.y),
		Vector2(16.0, 24.0), 2, by_host, 4.0, 30.0)


func _scatter(rng: RandomNumberGenerator, kind: Kind, count: int, radius_range: Vector2,
		variants: int, pick: Callable, trail_gap: float, lava_gap: float) -> void:
	var placed := 0
	for attempt in count * 14:
		if placed >= count:
			break
		var point: Vector2 = pick.call()
		var radius := rng.randf_range(radius_range.x, radius_range.y)
		# Ember grass hugs the shore: pushed in from the lava's edge by its own size.
		if kind == Kind.EMBER_GRASS:
			var depth := _data.lava_depth(point)
			if depth > -(radius + lava_gap):
				var away := Vector2(_data.lava_depth(point + Vector2(4, 0)) - _data.lava_depth(point - Vector2(4, 0)),
					_data.lava_depth(point + Vector2(0, 4)) - _data.lava_depth(point - Vector2(0, 4)))
				if away.length_squared() > 0.0001:
					point -= away.normalized() * (depth + radius + lava_gap + rng.randf_range(2.0, 40.0))
		if not _fits(point, radius, false, trail_gap, lava_gap):
			continue
		var plant := NelvarFireData.Thing.new()
		plant.kind = kind
		plant.position = point
		plant.radius = radius
		plant.variant = rng.randi_range(0, variants - 1)
		plant.accent = rng.randf() < 0.5
		plant.appearance_seed = rng.randi()
		_add(plant)
		placed += 1


# --- Линька ---------------------------------------------------------------------------

## Линька (NelvarCraterData.Shed): an empty stone husk on the rim (off the roads) or on a broad
## floe, its circle shed_out straight below it (as seen on screen), both away from the lava (the
## splashes reach no further than SHED_LAVA), the summit's edge, the geysers and the fumarole
## fields; away from the start and from where the Fire Giant lies (shed_start_distance,
## shed_lair_distance; 3/4 and then half of them when nothing fits). On about half the maps
## the floes are tried first, on the rest the rim. Never on a cape: the rim is one ring the
## ring road runs round and every floe is a step from it or from another, so the place is
## reached on foot. Runs after the things: those on the husk and between it and the circle's
## far rim are cleared. None fits (rarely): no Линька.
func _shed(rng: RandomNumberGenerator) -> void:
	var floes := _broad_floes(rng)
	var first := rng.randf() < 0.5
	for share: float in [1.0, 0.75, 0.5]:
		for on_floes: bool in [first, not first]:
			if on_floes and floes.is_empty():
				continue
			for attempt in 240 if not on_floes else 120:
				var floe: NelvarCraterData.Isle = floes[attempt % floes.size()] if on_floes else null
				var husk := _floe_point(rng, floe, SHED_HUSK + SHED_LAVA, 1) if on_floes \
					else _rim_point(rng.randf() * TAU, rng.randf_range(0.25, 0.75))
				if husk.is_finite() and _try_shed(rng, husk, floe, share):
					return


## Линька with its husk at `husk` (on `floe`, or on the rim when null), if it fits.
func _try_shed(rng: RandomNumberGenerator, husk: Vector2, floe: NelvarCraterData.Isle, share: float) -> bool:
	var radius := _config.shed_radius
	var spot := husk + Vector2.DOWN * _config.shed_out
	if spot.distance_to(_data.spawn_position) < _config.shed_start_distance * share:
		return false
	var lair := _data.giant_lair
	if lair != null and (spot.distance_to(lair.rest) < _config.shed_lair_distance * share
			or lair.covers(spot, radius) or lair.covers(husk, SHED_HUSK)):
		return false
	if floe != null:
		if _floe_inset(floe, spot) < radius + SHED_LAVA or _floe_inset(floe, husk) < SHED_HUSK + SHED_LAVA:
			return false
	elif not _shed_room(spot, radius) or not _shed_room(husk, SHED_HUSK):
		return false
	var shed := NelvarCraterData.Shed.new()
	shed.husk = husk
	shed.spot = spot
	shed.floe = floe
	shed.radius = radius
	shed.appearance_seed = rng.randi()
	_data.shed = shed
	_clear_shed(shed)
	return true


func _shed_room(point: Vector2, radius: float) -> bool:
	if _data.rim_depth(point) < radius + 30.0 or _data.lava_depth(point) > -(radius + SHED_LAVA):
		return false
	if _data.flow_clearance(point) < radius + 8.0:
		return false
	for geyser in _data.geysers:
		if point.distance_to(geyser.position) < geyser.radius + radius + 80.0:
			return false
	for bank in _data.smoke_banks:
		if point.distance_to(Vector2(bank.x, bank.y)) < bank.z + radius + 40.0:
			return false
	return true


## The things on the husk, on the way from it to the circle's far rim, and the trees whose
## crowns would hide either.
func _clear_shed(shed: NelvarCraterData.Shed) -> void:
	var kept: Array[NelvarFireData.Thing] = []
	var top := shed.husk + Vector2(0.0, -SHED_HUSK)
	for thing in _data.things:
		var on_way := Geometry2D.get_closest_point_to_segment(thing.position, top, shed.spot)
		var gap := (_config.passage_width if thing.solid else 8.0) + thing.spread()
		if thing.position.distance_to(on_way) < maxf(shed.radius, SHED_HUSK) + gap:
			continue
		if thing.crown_hides(top, SHED_HUSK) or thing.crown_hides(shed.spot, shed.radius):
			continue
		kept.append(thing)
	_data.things = kept


# --- Следы версий ---------------------------------------------------------------------

## Следы версий (NelvarCraterData.Mark): three, one for each version but the
## map's own, out on the capes (as far toward
## the tip as the circle fits on the rock; not the Fire Giant's cape), on the terraces (not the
## start's) and on as many broad floes (one spot each, well in from its edge); spots round the
## rim and on the other broad floes fill in only when these leave no room. Away from the start,
## from each other and from where the giant lies (mark_start_distance, mark_apart; 3/4 and then
## half of them when three do not fit), away from the lava, the summit's edge, the geysers, the
## fumarole fields and Линька. The rim is one ring the ring road runs round and every floe is a
## step from it or from another, so every place is reached on foot. Runs last: the things on a
## circle and the trees whose crowns would hide it are cleared.
func _marks(rng: RandomNumberGenerator) -> void:
	var radius := _config.mark_radius
	var lair := _data.giant_lair
	var preferred: Array[Vector2] = []
	var on_floes: Array[Vector2] = []
	var floe_of := {}
	for floe in _broad_floes(rng):
		var spot := _floe_point(rng, floe, radius + MARK_FLOE_LAVA)
		if spot.is_finite() and _mark_clear(spot, radius):
			on_floes.append(spot)
			floe_of[spot] = floe
	for i in _data.capes.size():
		if lair != null and lair.cape == i:
			continue
		var cape := _data.capes[i]
		for t in MARK_ALONG:
			var spot := cape.base.lerp(cape.tip, t)
			if _mark_room(spot, radius):
				preferred.append(spot)
				break
	for i in range(1, _data.terraces.size()):
		var terrace := _data.terraces[i]
		for _try in MARK_TERRACE_TRIES:
			var spot := _rim_point(terrace.x + rng.randf_range(-0.7, 0.7) * terrace.y, rng.randf_range(0.3, 0.75))
			if _mark_room(spot, radius):
				preferred.append(spot)
				break
	var spare: Array[Vector2] = []
	for i in MARK_RIM_SPOTS:
		var spot := _rim_point(TAU * (i + rng.randf_range(-0.3, 0.3)) / MARK_RIM_SPOTS, rng.randf_range(0.3, 0.7))
		if _mark_room(spot, radius):
			spare.append(spot)
	# As many floes among the preferred as there are capes and terraces (two at least).
	var floe_share := mini(on_floes.size(), maxi(2, preferred.size()))
	preferred.append_array(on_floes.slice(0, floe_share))
	spare.append_array(on_floes.slice(floe_share))
	var away: Array[Vector2] = []
	if lair != null:
		away.append(lair.rest)
	var picked := NelvarVersionMarkPlaces.pick(preferred, spare, _data.spawn_position,
		_config.mark_start_distance, _config.mark_apart, away, rng)
	var versions := NelvarVersionMarkPlaces.versions(rng, NelvarMutation.Version.FIRE)
	for i in picked.size():
		var mark := NelvarCraterData.Mark.new()
		mark.version = versions[i]
		mark.spot = picked[i]
		mark.floe = floe_of.get(picked[i])
		mark.radius = radius
		mark.appearance_seed = rng.randi()
		_data.marks.append(mark)
	_clear_marks()


func _mark_room(spot: Vector2, radius: float) -> bool:
	if _data.rim_depth(spot) < radius + 40.0 or _data.lava_depth(spot) > -(radius + MARK_LAVA):
		return false
	return _mark_clear(spot, radius)


## Off the giant's lair, Линька, the geysers and the fumarole fields.
func _mark_clear(spot: Vector2, radius: float) -> bool:
	var lair := _data.giant_lair
	if lair != null and lair.covers(spot, radius):
		return false
	var shed := _data.shed
	if shed != null and (spot.distance_to(shed.spot) < 400.0 or spot.distance_to(shed.husk) < 400.0):
		return false
	for geyser in _data.geysers:
		if spot.distance_to(geyser.position) < geyser.radius + radius + 80.0:
			return false
	for bank in _data.smoke_banks:
		if spot.distance_to(Vector2(bank.x, bank.y)) < bank.z + radius + 40.0:
			return false
	return true


## The things on and round the marks' circles, and the trees whose crowns would hide a
## circle or the sign over it.
func _clear_marks() -> void:
	var kept: Array[NelvarFireData.Thing] = []
	for thing in _data.things:
		var clear := true
		for mark in _data.marks:
			var gap := (_config.passage_width if thing.solid else 8.0) + thing.spread()
			var sign_at := mark.spot + Vector2.UP * NelvarVersionMarkLook.SIGN_AT * NelvarVersionMarkLook.STEP
			if thing.position.distance_to(mark.spot) < mark.radius + gap \
					or thing.crown_hides(mark.spot, mark.radius) or thing.crown_hides(sign_at, 12.0):
				clear = false
				break
		if clear:
			kept.append(thing)
	_data.things = kept


# --- Гнёзда ---------------------------------------------------------------------------

## Гнёзда: the snag's look stands this high over its foot (kept out from under the crowns);
## shore directions tried round the lake for the clutch; the defenders come out this far
## past the clutch (NelvarNest.RELEASE_OUT) and need this much lava there.
const NEST_SNAG_HEIGHT := 170.0
const NEST_SHORE_SPOTS := 96
const NEST_RELEASE := 34.0
const NEST_SWIM := 40.0
## On a floe the snag keeps this far from its edge; directions round a floe tried for a clutch
## by it.
const NEST_FLOE_LAVA := 60.0
const NEST_FLOE_SPOTS := 24


## Гнёзда (NelvarCraterData.Nest): three or four, two of a kind at most (NelvarNestPlaces: away
## from the start, where the Fire Giant lies, the marks, Линька and each other). The
## Pterodactyls' snag on the rock (the capes and the terraces first, then round the rim, off the
## roads) or on a broad floe, in turn; the Fire Sharks' clutch in
## the lava right by the rim's shore or by a broad floe's edge (in turn), open lava behind it
## for the sharks and firm ground before it to stand on, clear of the other floes, the boils,
## the vent and the geysers. The rim is one ring and every floe is a step from it or from
## another, so every place is reached on foot. A nest on a floe or by one floats with it.
## Runs last: the things round them and the trees whose crowns would hide the snag are
## cleared.
func _nests(rng: RandomNumberGenerator) -> void:
	var snags: Array[Vector2] = []
	var floe_of := {}
	var floes := _broad_floes(rng)
	var on_floes: Array[Vector2] = []
	for floe in floes:
		var spot := _floe_point(rng, floe, _config.snag_nest_radius + NEST_FLOE_LAVA)
		if spot.is_finite() and _nest_clear(spot, _config.snag_nest_radius):
			on_floes.append(spot)
			floe_of[spot] = floe
	var lair := _data.giant_lair
	var capes: Array[Vector2] = []
	for i in _data.capes.size():
		if lair == null or lair.cape != i:
			var cape := _data.capes[i]
			capes.append(cape.base.lerp(cape.tip, rng.randf_range(0.0, 0.5)))
	for i in range(1, _data.terraces.size()):
		var terrace := _data.terraces[i]
		capes.append(_rim_point(terrace.x + rng.randf_range(-0.6, 0.6) * terrace.y, rng.randf_range(0.3, 0.7)))
	NelvarVersionMarkPlaces.shuffle(capes, rng)
	var rim: Array[Vector2] = []
	for i in MARK_RIM_SPOTS:
		rim.append(_rim_point(TAU * (i + rng.randf_range(-0.3, 0.3)) / MARK_RIM_SPOTS, rng.randf_range(0.3, 0.7)))
	NelvarVersionMarkPlaces.shuffle(rim, rng)
	var open_capes := capes.filter(func(spot: Vector2) -> bool: return _snag_nest_room(spot, _config.snag_nest_radius))
	var open_rim := rim.filter(func(spot: Vector2) -> bool: return _snag_nest_room(spot, _config.snag_nest_radius))
	snags.assign(_interleave(open_capes + open_rim, on_floes, rng))
	var clutches: Array[Vector2] = []
	var shores: Array[Vector2] = []
	var turn := rng.randf() * TAU
	var order: Array = range(NEST_SHORE_SPOTS)
	NelvarVersionMarkPlaces.shuffle(order, rng)
	for i: int in order:
		var out := Vector2.from_angle(turn + TAU * i / NEST_SHORE_SPOTS)
		var radius := _config.clutch_radius
		# In from the shore along the way to the vent until the clutch lies in the lava.
		var shore := _data.vent + out * _data.lake.radius_at(out.angle())
		for step in 8:
			var spot := shore - out * (radius * 0.6 + step * 8.0)
			if _clutch_room(spot, out, radius):
				clutches.append(spot)
				shores.append(_stand_by(spot, out, radius))
				break
	var by_floes := _floe_clutches(rng, floes)
	var mixed := _interleave(range(clutches.size()), range(clutches.size(), clutches.size() + by_floes.size()), rng)
	var all_clutches: Array[Vector2] = []
	var all_shores: Array[Vector2] = []
	for i: int in mixed:
		if i < clutches.size():
			all_clutches.append(clutches[i])
			all_shores.append(shores[i])
		else:
			var by: Array = by_floes[i - clutches.size()]
			all_clutches.append(by[0])
			all_shores.append(by[1])
			floe_of[by[0]] = by[2]
	clutches = all_clutches
	shores = all_shores
	var lairs: Array[Vector2] = []
	if lair != null:
		lairs.append(lair.rest)
	var gaps: Array[Vector2] = []
	for mark in _data.marks:
		gaps.append(mark.spot)
	if _data.shed != null:
		gaps.append_array([_data.shed.spot, _data.shed.husk])
	for picked: Array in NelvarNestPlaces.pick([snags, clutches], _data.spawn_position, lairs, gaps, rng):
		var nest := NelvarCraterData.Nest.new()
		nest.kind = picked[0] as NelvarCraterData.Nest.Kind
		var of_snag := nest.kind == NelvarCraterData.Nest.Kind.PTERODACTYL
		nest.spot = snags[picked[1]] if of_snag else clutches[picked[1]]
		nest.floe = floe_of.get(nest.spot)
		if not of_snag:
			nest.shore = shores[picked[1]]
		nest.radius = _config.snag_nest_radius if of_snag else _config.clutch_radius
		nest.appearance_seed = rng.randi()
		_data.nests.append(nest)
	_clear_nests()


func _snag_nest_room(spot: Vector2, radius: float) -> bool:
	if _data.rim_depth(spot) < radius + 60.0 or _data.lava_depth(spot) > -(radius + 60.0):
		return false
	if _data.flow_clearance(spot) < radius + 12.0:
		return false
	return _nest_clear(spot, radius)


## Lava under the clutch, the shore within reach before it (firm rock to stand on) and open
## lava behind it for the sharks it lets out.
func _clutch_room(spot: Vector2, out: Vector2, radius: float) -> bool:
	var depth := _data.lava_depth(spot)
	if depth < radius * 0.5 or depth > radius + 16.0:
		return false
	if not _stand_by(spot, out, radius).is_finite():
		return false
	if spot.distance_to(_data.vent) < _data.vent_radius + 300.0:
		return false
	if not _data.can_swim_at(spot - out * (radius + NEST_RELEASE), NEST_SWIM):
		return false
	for floe in _data.floes:
		if spot.distance_to(floe.center) < floe.outer + floe.drift_reach() + radius + 40.0:
			return false
	for boil in _data.boils:
		if spot.distance_to(Vector2(boil.x, boil.y)) < boil.z + radius + 40.0:
			return false
	return _nest_clear(spot, radius)


## Clutches by the broad floes' edges: [the clutch, where one stands on the floe before it,
## the floe] each, one a floe at most. The clutch floats with its floe, so the lava under it
## and behind it is judged from that floe as it is, and from everything else however the swell
## moves them.
func _floe_clutches(rng: RandomNumberGenerator, floes: Array[NelvarCraterData.Isle]) -> Array:
	var found := []
	var radius := _config.clutch_radius
	for floe in floes:
		var turn := rng.randf() * TAU
		for k in NEST_FLOE_SPOTS:
			var angle := turn + TAU * k / NEST_FLOE_SPOTS
			# `out` points from the clutch to the floe (to the ground one stands on), as on the rim.
			var out := -Vector2.from_angle(angle)
			var edge := floe.center - out * floe.radius_at(angle)
			var placed := false
			for step in 8:
				var spot := edge - out * (radius * 0.6 + step * 8.0)
				if not _floe_clutch_room(floe, spot, out, radius):
					continue
				var stand := _floe_stand_by(floe, spot, out, radius)
				if stand.is_finite():
					found.append([spot, stand, floe])
					placed = true
					break
			if placed:
				break
	return found


## Lava under a clutch by `floe` (not too deep in it), open lava behind it for the sharks, clear
## of the rim, the other floes, the boils, the vent and the geysers however the swell moves them.
func _floe_clutch_room(floe: NelvarCraterData.Isle, spot: Vector2, out: Vector2, radius: float) -> bool:
	var depth := -floe.signed_distance(spot - floe.center)
	if depth < radius * 0.5 or depth > radius + 16.0:
		return false
	if spot.distance_to(_data.vent) < _data.vent_radius + 300.0:
		return false
	var release := spot - out * (radius + NEST_RELEASE)
	var reach := floe.drift_reach()
	if -floe.signed_distance(release - floe.center) < NEST_SWIM:
		return false
	if _data.lava_depth(spot) < radius + 40.0 + reach or _data.lava_depth(release) < NEST_SWIM + reach:
		return false
	for other in _data.floes:
		if other == floe:
			continue
		var sway := other.drift_reach() + reach
		if spot.distance_to(other.center) > other.outer + radius + 40.0 + sway + NEST_RELEASE + NEST_SWIM:
			continue
		if -other.signed_distance(spot - other.center) < radius + 40.0 + sway \
				or -other.signed_distance(release - other.center) < NEST_SWIM + sway:
			return false
	for boil in _data.boils:
		if spot.distance_to(Vector2(boil.x, boil.y)) < boil.z + radius + 40.0 + reach:
			return false
	return _nest_clear(spot, radius)


## Where one stands on `floe` before a clutch by it: INF when it has no firm ground within reach.
func _floe_stand_by(floe: NelvarCraterData.Isle, spot: Vector2, out: Vector2, radius: float) -> Vector2:
	for step in 6:
		var stand := spot + out * (radius + 20.0 + step * 8.0)
		if _floe_inset(floe, stand) > 16.0:
			return stand
	return Vector2.INF


## Where one stands on the rock before the clutch (out from it toward the rim): INF when
## there is no firm rock within reach.
func _stand_by(spot: Vector2, out: Vector2, radius: float) -> Vector2:
	for step in 6:
		var stand := spot + out * (radius + 20.0 + step * 8.0)
		if _data.is_open_ground(stand, 16.0) and _data.rim_depth(stand) > 40.0:
			return stand
	return Vector2.INF


## Off the giant's lair, the geysers, the fumarole fields and the start's own ground.
func _nest_clear(spot: Vector2, radius: float) -> bool:
	var lair := _data.giant_lair
	if lair != null and lair.covers(spot, radius):
		return false
	for geyser in _data.geysers:
		if spot.distance_to(geyser.position) < geyser.radius + radius + 80.0:
			return false
	for bank in _data.smoke_banks:
		if spot.distance_to(Vector2(bank.x, bank.y)) < bank.z + radius + 40.0:
			return false
	return true


## The things round the nests and on the way to a clutch from where one stands, and the
## trees whose crowns would hide the snag.
func _clear_nests() -> void:
	var kept: Array[NelvarFireData.Thing] = []
	for thing in _data.things:
		var clear := true
		for nest in _data.nests:
			var gap := (_config.passage_width if thing.solid else 8.0) + thing.spread()
			var far_end := nest.shore if nest.shore.is_finite() else nest.spot
			var near := Geometry2D.get_closest_point_to_segment(thing.position, nest.spot, far_end)
			var top := nest.spot + Vector2.UP * NEST_SNAG_HEIGHT
			if thing.position.distance_to(near) < nest.radius + gap \
					or not nest.shore.is_finite() and (thing.crown_hides(nest.spot, nest.radius) or thing.crown_hides(top, 24.0)):
				clear = false
				break
		if clear:
			kept.append(thing)
	_data.things = kept
