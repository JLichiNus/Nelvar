class_name NelvarThicketHazardStage
extends NelvarThicketWaterStage
## The hazards stage of the giant forest's generator: puffballs on the damp ground, the
## spiders' webs at the giants' feet, the Mushrooms among the puffballs and the room rules
## they keep.

## The lair's spots keep within these angles round their trunk (degrees, 90: straight south).
const LAIR_SOUTH := Vector2(20.0, 160.0)
## Линька's skin keeps this far in from a trunk's sides (its half width and a little).
const SHED_ON_BARK := 56.0
## The Whistlers' bubbles: the ground this far beyond their body, before them, is kept open.
const NEST_FRONT := 50.0

## The floor reached from the start (_reach()), shared by the lair and Линька; the generator
## drops it at the start and the end of a layout.
var _reach_cache: _Reach


func _hazards(rng: RandomNumberGenerator) -> void:
	_puffballs(rng)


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
## start, the water, the trunks, the fallen giant and the other puffballs.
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
	for puffball in _data.puffballs:
		if point.distance_to(puffball.center) < radius + puffball.radius + _config.passage_width:
			return false
	return true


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
			if not _hazard_room(point, radius, 40.0):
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


## The Mushrooms (NelvarMushroom): each in a group of puffballs, mushroom_puffball_gap from
## the edge of one of them, with the room of a puffball (_hazard_room); far from the start,
## the lair's spots and each other (so one in a group at most), never on a web. On the map's
## pixel grid. (The generator gives this stage its own random stream: the puffballs, the
## webs and the lair stay as they were.)
func _sleeper_mushrooms(rng: RandomNumberGenerator) -> void:
	if _data.puffballs.is_empty():
		return
	var wanted := rng.randi_range(_config.mushrooms.x, _config.mushrooms.y)
	var radius := _config.mushroom_radius
	for attempt in 400:
		if _data.mushrooms.size() >= wanted:
			break
		var puffball := _data.puffballs[rng.randi_range(0, _data.puffballs.size() - 1)]
		var out := puffball.radius + rng.randf_range(_config.mushroom_puffball_gap.x, _config.mushroom_puffball_gap.y)
		var point := puffball.center + Vector2.from_angle(rng.randf() * TAU) * out
		point = (point / NelvarPixelArt.PIXEL).round() * NelvarPixelArt.PIXEL
		if _sleeper_room(point, radius):
			var mushroom := NelvarThicketData.Mushroom.new()
			mushroom.center = point
			mushroom.radius = radius
			mushroom.appearance_seed = rng.randi()
			_data.mushrooms.append(mushroom)


func _sleeper_room(point: Vector2, radius: float) -> bool:
	if point.distance_to(_data.spawn_position) < _config.mushroom_start_clearance:
		return false
	if not _hazard_room(point, radius, 40.0) or _data.web_at(point, radius + 20.0) != null:
		return false
	if _data.beetle_lair != null:
		for spot in _data.beetle_lair.spots:
			if point.distance_to(spot) < _config.mushroom_lair_gap:
				return false
	for other in _data.mushrooms:
		if point.distance_to(other.center) < _config.mushroom_gap:
			return false
	return true


## The spiders' webs: at the feet of 2–3 inner giants (not dead ones, not the Rhino
## Beetle's, and lair_web_gap from its lair), 1–2 webs each on
## the south side of the trunk, each between two roots out of the bark. A web lies wholly
## on the floor in the crowns' shade, off the trails, the water, the puffballs and the
## fallen giant, far from the start; two webs of a trunk keep a passage between them.
## (The generator gives this stage its own random stream.)
func _webs(rng: RandomNumberGenerator) -> void:
	var giants: Array[NelvarThicketData.Giant] = []
	var lair := _data.beetle_lair
	for giant in _data.inner_giants():
		if giant.species != NelvarThicketData.Wood.DEAD and (lair == null or giant.id != lair.giant):
			giants.append(giant)
	for i in range(giants.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := giants[i]
		giants[i] = giants[j]
		giants[j] = swap
	var wanted := rng.randi_range(_config.spiders.x, _config.spiders.y)
	var spiders := 0
	for giant in giants:
		if spiders >= wanted:
			break
		var count := rng.randi_range(_config.webs_per_spider.x, _config.webs_per_spider.y)
		var placed: Array[NelvarThicketData.Web] = []
		for attempt in 60:
			if placed.size() >= count:
				break
			var web := _try_web(rng, giant)
			if web != null and _apart(web, placed):
				placed.append(web)
		for web in placed:
			_data.webs.append(web)
		if not placed.is_empty():
			spiders += 1


## A web at a random spot on the giant's south side, or null if it does not fit there.
func _try_web(rng: RandomNumberGenerator, giant: NelvarThicketData.Giant) -> NelvarThicketData.Web:
	var angle := deg_to_rad(rng.randf_range(20.0, 160.0))
	var chord := rng.randf_range(_config.web_chord.x, _config.web_chord.y)
	var spread := asin(clampf(chord * 0.5 / giant.radius, 0.0, 0.9))
	var ends := PackedVector2Array()
	for side in [-1.0, 1.0]:
		var at: float = angle + spread * side
		var from: Vector2 = giant.center + Vector2.from_angle(at) * giant.radius
		var length := rng.randf_range(_config.web_root_length.x, _config.web_root_length.y)
		ends.append(from)
		ends.append(from + Vector2.from_angle(at + rng.randf_range(0.15, 0.4) * side) * length)
	# a_from, a_to, b_from, b_to.
	var web := NelvarThicketData.Web.new()
	web.giant = giant.id
	web.angle = angle
	web.roots = ends
	web.polygon = NelvarSpiderWeb.outline(ends)
	web.bounds = Rect2(web.polygon[0], Vector2.ZERO)
	for point in web.polygon:
		web.bounds = web.bounds.expand(point)
	web.appearance_seed = rng.randi()
	for point in _web_samples(web):
		if not _web_ground(point, giant):
			return null
	return web


## Points over the whole web: along its edge every 16 and in rings toward the bark.
func _web_samples(web: NelvarThicketData.Web) -> PackedVector2Array:
	var result := PackedVector2Array()
	var hub := (web.roots[0] + web.roots[2]) * 0.5
	var polygon := web.polygon
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		var steps := maxi(1, ceili(a.distance_to(b) / 16.0))
		for k in steps:
			var edge := a.lerp(b, float(k) / steps)
			result.append(edge)
			result.append(hub.lerp(edge, 0.5))
	return result


## The ground a web may cover: the floor in the shade, clear of trails, water, puffballs,
## the fallen giant, the other trunks and the start.
func _web_ground(point: Vector2, giant: NelvarThicketData.Giant) -> bool:
	if _data.valley.signed_distance(point) < 40.0:
		return false
	if _data.trail_clearance(point) < _config.web_trail_gap:
		return false
	if _data.pond_depth(point) > -_config.web_water_gap:
		return false
	if point.distance_to(_data.spawn_position) < _config.web_start_clearance:
		return false
	if _data.sun_at(point) >= 0.3:
		return false
	var other := _data.giant_at(point, 20.0)
	if other != null and other != giant:
		return false
	var fallen := _data.fallen
	if fallen != null and (fallen.covers(point, 30.0) or fallen.plate_blocks(point, 30.0)):
		return false
	for puffball in _data.puffballs:
		if point.distance_to(puffball.center) < puffball.radius + 20.0:
			return false
	if _data.beetle_lair != null:
		for spot in _data.beetle_lair.spots:
			if point.distance_to(spot) < _config.lair_web_gap:
				return false
	return true


## Two webs of one trunk do not overlap and keep web_gap between them.
func _apart(web: NelvarThicketData.Web, others: Array[NelvarThicketData.Web]) -> bool:
	for other in others:
		if web.bounds.grow(_config.web_gap).intersects(other.bounds):
			for point in _web_samples(web):
				if other.touches(point, _config.web_gap):
					return false
	return true


## The Rhino Beetle's lair (NelvarThicketData.Lair): on the edge of a clearing at least
## lair_start_distance from the start, at the roots of a giant on its rim, three dig spots
## round the bark toward the clearing on the trunk's south side. Every spot is reached on
## foot from the start and keeps off the water and the puffballs (the webs come after it and
## keep away); the ground before it (the arena) is dry floor. The clearings are tried in a
## seeded order (nearer ones, from 3/4 and then half the distance, if no far one has room),
## the giants nearest the clearing first; with no clearing that has room, the south side of
## any inner giant far enough from the start will do (`clearing` -1). None fits (rarely): no
## lair, and no mini-boss on the map.
func _lair(rng: RandomNumberGenerator) -> void:
	var reach := _reach()
	# Nearer clearings only when none far enough has room.
	for share: float in [1.0, 0.75, 0.5]:
		var order: Array[int] = []
		for i in _data.clearings.size():
			if i != _data.start_clearing and _data.clearings[i].center.distance_to(_data.spawn_position) \
					>= _config.lair_start_distance * share:
				order.append(i)
		for i in range(order.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var swap := order[i]
			order[i] = order[j]
			order[j] = swap
		for index in order:
			var lair := _lair_by(_data.clearings[index], reach)
			if lair != null:
				lair.clearing = index
				lair.appearance_seed = rng.randi()
				_data.beetle_lair = lair
				return
	# No clearing has room: the south side of any inner giant far enough, open ground before it.
	var giants := _data.inner_giants()
	for i in range(giants.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := giants[i]
		giants[i] = giants[j]
		giants[j] = swap
	for giant in giants:
		if giant.center.distance_to(_data.spawn_position) < _config.lair_start_distance * 0.5 + giant.radius:
			continue
		var lair := _try_lair(giant, null, reach)
		if lair != null:
			lair.clearing = -1
			lair.appearance_seed = rng.randi()
			_data.beetle_lair = lair
			return


## A lair at the roots of a giant on the clearing's rim (the nearest first), or null.
func _lair_by(clearing: NelvarEarthData.Clearing, reach: _Reach) -> NelvarThicketData.Lair:
	var giants: Array[NelvarThicketData.Giant] = []
	for giant in _data.giants:
		var gap := giant.edge_distance(clearing.center)
		if gap >= clearing.radius * 0.4 and gap <= clearing.radius + 320.0:
			giants.append(giant)
	giants.sort_custom(func(a: NelvarThicketData.Giant, b: NelvarThicketData.Giant) -> bool:
		return a.edge_distance(clearing.center) < b.edge_distance(clearing.center))
	for giant in giants:
		var lair := _try_lair(giant, clearing, reach)
		if lair != null:
			return lair
	return null


## A lair round the giant toward the clearing (with none: straight south), or null.
func _try_lair(giant: NelvarThicketData.Giant, clearing: NelvarEarthData.Clearing, reach: _Reach) -> NelvarThicketData.Lair:
	var toward := (clearing.center - giant.center).angle() if clearing != null else PI * 0.5
	var out := giant.radius + _config.lair_out
	# 110 apart along the bark: a walk of 60–120 between two spots.
	var spread := 110.0 / out
	# On the trunk's south side, as the webs (north of its foot the trunk is drawn over it):
	# toward the clearing as near as that allows.
	var low := deg_to_rad(LAIR_SOUTH.x) + spread
	var high := deg_to_rad(LAIR_SOUTH.y) - spread
	var facing := clampf(wrapf(toward, -PI * 0.5, PI * 1.5), low, high)
	for turn: float in [0.0, 0.25, -0.25, 0.5, -0.5]:
		var middle := facing + turn
		if middle < low or middle > high:
			continue
		var lair := NelvarThicketData.Lair.new()
		lair.giant = giant.id
		lair.arena_radius = _config.lair_arena
		for k: float in [0.0, -1.0, 1.0]:
			var angle := middle + spread * k
			lair.spots.append(giant.center + Vector2.from_angle(angle) * out)
			lair.faces.append(-Vector2.from_angle(angle))
		lair.arena = lair.spots[0] + Vector2.from_angle(middle) * (lair.arena_radius - 60.0)
		var fits := (clearing == null or lair.arena.distance_to(clearing.center) <= clearing.radius + lair.arena_radius * 0.6) \
			and _data.valley.signed_distance(lair.arena) > lair.arena_radius * 0.5 \
			and _data.pond_depth(lair.arena) < -lair.arena_radius * 0.5 \
			and _data.giant_at(lair.arena, lair.arena_radius * 0.5) == null
		for spot in lair.spots:
			fits = fits and _lair_ground(spot, giant) and reach.reaches(spot)
		if fits:
			return lair
	return null


## A dig spot: on the floor, off the water and the puffballs, no other trunk or the fallen giant
## in the way of its body.
func _lair_ground(point: Vector2, giant: NelvarThicketData.Giant) -> bool:
	if _data.valley.signed_distance(point) < 70.0 or _data.pond_depth(point) > -_config.lair_water_gap:
		return false
	var other := _data.giant_at(point, 60.0)
	if other != null and other != giant:
		return false
	for puffball in _data.puffballs:
		if point.distance_to(puffball.center) < puffball.radius + 50.0:
			return false
	var fallen := _data.fallen
	return fallen == null or not (fallen.covers(point, 80.0) or fallen.plate_blocks(point, 80.0))


## Линька (NelvarThicketData.Shed): on the south side of a giant, inner or of the ring (as
## the lair: north of its foot the trunk is drawn over it), the circle shed_out straight
## below the skin (further, up to 80 more, when the trunk, the floor's edge or a thing of the
## map is too near) on dry floor
## reached on foot, away from the start and the lair (shed_start_distance,
## shed_lair_distance; 3/4 and then half of them when nothing fits), off the webs, the
## puffballs, the Mushrooms and the fallen giant. Runs after the things: those between the
## bark and the circle's far rim are cleared. None fits (rarely): no Линька.
func _shed(rng: RandomNumberGenerator) -> void:
	var reach := _reach()
	var lair := _data.beetle_lair
	var giants := _data.giants.duplicate()
	for i in range(giants.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: NelvarThicketData.Giant = giants[i]
		giants[i] = giants[j]
		giants[j] = swap
	var radius := _config.shed_radius
	for share: float in [1.0, 0.75, 0.5]:
		for giant: NelvarThicketData.Giant in giants:
			if lair != null and lair.giant == giant.id:
				continue
			var start := rng.randf()
			for k in 8:
				var angle := deg_to_rad(lerpf(LAIR_SOUTH.x + 5.0, LAIR_SOUTH.y - 5.0, fposmod(start + k * 0.618, 1.0)))
				var bark := shed_bark(giant, angle)
				for extra: float in [0.0, 40.0, 80.0]:
					# Straight in front of the skin as seen on screen.
					var spot := bark + Vector2.DOWN * (_config.shed_out + extra)
					if spot.distance_to(_data.spawn_position) < _config.shed_start_distance * share:
						continue
					if lair != null and (lair.spots[0].distance_to(spot) < _config.shed_lair_distance * share
							or lair.covers(spot, radius)):
						continue
					if giant.edge_distance(spot) < radius + 10.0:
						continue
					if not _shed_room(spot, bark, radius, giant) or not reach.reaches(spot):
						continue
					var shed := NelvarThicketData.Shed.new()
					shed.giant = giant.id
					shed.bark = bark
					shed.spot = spot
					shed.radius = radius
					shed.appearance_seed = rng.randi()
					_data.shed = shed
					_clear_shed(shed)
					return


## Where the skin clings: the foot of the bark toward `angle` as the trunk's art draws it
## (the front of the base circle, flared: NelvarTrunkPainter), kept SHED_ON_BARK in from the
## trunk's sides as seen on screen (the skin is drawn straight up from it).
static func shed_bark(giant: NelvarThicketData.Giant, angle: float) -> Vector2:
	var r := giant.radius
	var across := clampf(cos(angle) * r, -(r - SHED_ON_BARK), r - SHED_ON_BARK)
	var foot := r * sqrt(maxf(0.0, 1.0 - pow(across / (r * (1.0 + NelvarTrunkPainter.FLARE)), 2.0)))
	return giant.center + Vector2(across, foot - 4.0)


func _shed_room(spot: Vector2, bark: Vector2, radius: float, giant: NelvarThicketData.Giant) -> bool:
	if _data.valley.signed_distance(spot) < radius + 40.0:
		return false
	if _data.pond_depth(spot) > -(radius + 60.0):
		return false
	var other := _data.giant_at(spot, radius + _config.passage_width)
	if other != null and other != giant:
		return false
	# No web on the circle nor on the way to the skin.
	for k in 5:
		if _data.web_at(spot.lerp(bark, k / 4.0), radius * 0.5 + 30.0) != null:
			return false
	for puffball in _data.puffballs:
		if spot.distance_to(puffball.center) < radius + puffball.radius + 60.0:
			return false
	for mushroom in _data.mushrooms:
		if spot.distance_to(mushroom.center) < radius + mushroom.radius + 120.0:
			return false
	var fallen := _data.fallen
	return fallen == null or not (fallen.covers(spot, radius + 60.0) or fallen.plate_blocks(spot, radius + 60.0))


## The things on the way from the bark to the circle's far rim, and round the circle.
func _clear_shed(shed: NelvarThicketData.Shed) -> void:
	var kept: Array[NelvarEarthData.Thing] = []
	for thing in _data.things:
		var on_way := Geometry2D.get_closest_point_to_segment(thing.position, shed.bark, shed.spot)
		var gap := (_config.passage_width if thing.solid else 8.0) + thing.spread()
		if thing.position.distance_to(on_way) >= shed.radius + gap:
			kept.append(thing)
	_data.things = kept


## Следы версий (NelvarThicketData.Mark): three, one for each version but the
## map's own, at the roots of the giants
## (mark_out below the south of the bark) and on the clearings, away from the start, from
## each other and from the lair's spots (mark_start_distance, mark_apart; 3/4 and then half
## of them when three do not fit), on dry floor reached on foot, off the webs, the puffballs,
## the Mushrooms, the fallen giant and Линька. Runs last: the things on a circle are
## cleared. Fewer than three only when even half the distances leave no room.
func _marks(rng: RandomNumberGenerator) -> void:
	var reach := _reach()
	var radius := _config.mark_radius
	var spots: Array[Vector2] = []
	for giant in _data.giants:
		var angle := deg_to_rad(rng.randf_range(LAIR_SOUTH.x + 10.0, LAIR_SOUTH.y - 10.0))
		spots.append(shed_bark(giant, angle) + Vector2.DOWN * _config.mark_out)
	for i in _data.clearings.size():
		if i == _data.start_clearing:
			continue
		var clearing := _data.clearings[i]
		spots.append(clearing.center + Vector2.from_angle(rng.randf() * TAU) * clearing.radius * rng.randf_range(0.0, 0.5))
	var open: Array[Vector2] = []
	for spot in spots:
		if _mark_room(spot, radius) and reach.reaches(spot):
			open.append(spot)
	var away: Array[Vector2] = []
	if _data.beetle_lair != null:
		away.append(_data.beetle_lair.spots[0])
	var best := NelvarVersionMarkPlaces.pick(open, [], _data.spawn_position,
		_config.mark_start_distance, _config.mark_apart, away, rng)
	var versions := NelvarVersionMarkPlaces.versions(rng, NelvarMutation.Version.EARTH)
	for i in best.size():
		var mark := NelvarThicketData.Mark.new()
		mark.version = versions[i]
		mark.spot = best[i]
		mark.radius = radius
		mark.appearance_seed = rng.randi()
		_data.marks.append(mark)
	_clear_marks()


func _mark_room(spot: Vector2, radius: float) -> bool:
	if _data.valley.signed_distance(spot) < radius + 40.0:
		return false
	if _data.pond_depth(spot) > -(radius + 60.0):
		return false
	if _data.giant_at(spot, radius + _config.passage_width) != null:
		return false
	if _data.web_at(spot, radius + 30.0) != null:
		return false
	for puffball in _data.puffballs:
		if spot.distance_to(puffball.center) < radius + puffball.radius + 60.0:
			return false
	for mushroom in _data.mushrooms:
		if spot.distance_to(mushroom.center) < radius + mushroom.radius + 120.0:
			return false
	var shed := _data.shed
	if shed != null and spot.distance_to(shed.spot) < 400.0:
		return false
	var fallen := _data.fallen
	return fallen == null or not (fallen.covers(spot, radius + 60.0) or fallen.plate_blocks(spot, radius + 60.0))


## The things on and round the marks' circles.
func _clear_marks() -> void:
	var kept: Array[NelvarEarthData.Thing] = []
	for thing in _data.things:
		var clear := true
		for mark in _data.marks:
			var gap := (_config.passage_width if thing.solid else 8.0) + thing.spread()
			if thing.position.distance_to(mark.spot) < mark.radius + gap:
				clear = false
				break
		if clear:
			kept.append(thing)
	_data.things = kept


## Гнёзда (NelvarThicketData.Nest, GDD §3.8): `nests` of them (config), the kinds
## in turn (NelvarNestPlaces.turns()): four are two of each. The ants' hill beside the
## middle of a clearing where their trails meet (the most trails first), off the trails; the Whistlers' bubbles low on the south bark of a giant
## (not the lair's), the ground before them clear of the trails, the webs and the other
## trunks (no passage narrowed). Both reached on foot over dry floor, away from the start
## and the lair (nest_start_distance, nest_lair_distance), each other (nest_apart,
## nest_same_apart), the marks and Линька (nest_gap) — 3/4 and then half of all these when none fits — off the
## puffballs, the Mushrooms and the fallen giant. When a kind finds no place the
## other is tried.
## Runs last: the things round them are cleared.
func _nests(rng: RandomNumberGenerator) -> void:
	var count := rng.randi_range(_config.nests.x, _config.nests.y)
	for kind in NelvarNestPlaces.turns(NelvarThicketData.Nest.Kind.size(), _config.nests.y, rng):
		if _data.nests.size() >= count:
			break
		var nest := _anthill(rng) if kind == NelvarThicketData.Nest.Kind.ANTS else _bubbles(rng)
		if nest != null:
			_data.nests.append(nest)
	_clear_nests()


## The ants' hill: round the middle of a clearing (not the start's), where the most trails meet.
func _anthill(rng: RandomNumberGenerator) -> NelvarThicketData.Nest:
	var reach := _reach()
	var radius := _config.anthill_radius
	var order: Array = []
	for i in _data.clearings.size():
		if i != _data.start_clearing:
			order.append(i)
	_shuffle(order, rng)
	var meeting := {}
	for i: int in order:
		meeting[i] = _trails_meeting(_data.clearings[i])
	order.sort_custom(func(a: int, b: int) -> bool: return meeting[a] > meeting[b])
	for share: float in [1.0, 0.75, 0.5]:
		for i: int in order:
			var clearing := _data.clearings[i]
			var turn := rng.randf() * TAU
			for out: float in [0.3, 0.45, 0.6, 0.75]:
				for k in 12:
					var spot := clearing.center + Vector2.from_angle(turn + TAU * k / 12.0) * clearing.radius * out
					if not _hazard_room(spot, radius, 24.0) \
							or not _nest_room(spot, radius, share, NelvarThicketData.Nest.Kind.ANTS) \
							or not reach.reaches(spot):
						continue
					var nest := NelvarThicketData.Nest.new()
					nest.kind = NelvarThicketData.Nest.Kind.ANTS
					nest.spot = spot
					nest.radius = radius
					nest.appearance_seed = rng.randi()
					return nest
	return null


## How many trails end in `clearing`.
func _trails_meeting(clearing: NelvarEarthData.Clearing) -> int:
	var count := 0
	for trail in _data.trails:
		for end: Vector2 in [trail.points[0], trail.points[trail.points.size() - 1]]:
			if end.distance_to(clearing.center) < clearing.radius:
				count += 1
	return count


## The Whistlers' bubbles: low on the south bark of a giant, as Линька's skin.
func _bubbles(rng: RandomNumberGenerator) -> NelvarThicketData.Nest:
	var reach := _reach()
	var radius := _config.bubbles_radius
	var lair := _data.beetle_lair
	var giants := _data.giants.duplicate()
	_shuffle(giants, rng)
	for share: float in [1.0, 0.75, 0.5]:
		for giant: NelvarThicketData.Giant in giants:
			if lair != null and lair.giant == giant.id:
				continue
			var start := rng.randf()
			for k in 8:
				var angle := deg_to_rad(lerpf(LAIR_SOUTH.x + 5.0, LAIR_SOUTH.y - 5.0, fposmod(start + k * 0.618, 1.0)))
				var bark := shed_bark(giant, angle)
				var spot := bark + Vector2.DOWN * radius * 0.5
				# Where one stands to break it.
				var front := bark + Vector2.DOWN * (radius + NEST_FRONT)
				if not _bark_nest_room(spot, front, radius, giant) \
						or not _nest_room(spot, radius, share, NelvarThicketData.Nest.Kind.WHISTLER) \
						or not reach.reaches(front):
					continue
				var nest := NelvarThicketData.Nest.new()
				nest.kind = NelvarThicketData.Nest.Kind.WHISTLER
				nest.spot = spot
				nest.bark = bark
				nest.radius = radius
				nest.appearance_seed = rng.randi()
				return nest
	return null


func _bark_nest_room(spot: Vector2, front: Vector2, radius: float, giant: NelvarThicketData.Giant) -> bool:
	if _data.valley.signed_distance(spot) < radius + 60.0 or _data.valley.signed_distance(front) < 60.0:
		return false
	if _data.pond_depth(front) > -(radius + 40.0):
		return false
	for other in _data.giants:
		if other != giant and (other.edge_distance(spot) < radius + _config.passage_width
				or other.edge_distance(front) < _config.passage_width):
			return false
	if not _clear_of_trails(spot, radius, 20.0) or not _clear_of_trails(front, 30.0, 10.0):
		return false
	if _data.web_at(front, 40.0) != null:
		return false
	for puffball in _data.puffballs:
		if front.distance_to(puffball.center) < radius + puffball.radius + 60.0:
			return false
	var fallen := _data.fallen
	return fallen == null or not (fallen.covers(front, radius + 30.0) or fallen.plate_blocks(front, radius + 30.0))


## Far enough (by `share` of the distances) from the start, the lair, the other nests
## (further from those of the same `kind`), the marks and Линька; off the Mushrooms and the
## webs.
func _nest_room(spot: Vector2, radius: float, share: float, kind: NelvarThicketData.Nest.Kind) -> bool:
	if spot.distance_to(_data.spawn_position) < _config.nest_start_distance * share:
		return false
	var lair := _data.beetle_lair
	if lair != null and (spot.distance_to(lair.spots[0]) < _config.nest_lair_distance * share
			or lair.covers(spot, radius)):
		return false
	for nest in _data.nests:
		var apart := _config.nest_same_apart if nest.kind == kind else _config.nest_apart
		if spot.distance_to(nest.spot) < apart * share:
			return false
	for mark in _data.marks:
		if spot.distance_to(mark.spot) < _config.nest_gap * share:
			return false
	var shed := _data.shed
	if shed != null and (spot.distance_to(shed.spot) < _config.nest_gap * share
			or spot.distance_to(shed.bark) < _config.nest_gap * share):
		return false
	for mushroom in _data.mushrooms:
		if spot.distance_to(mushroom.center) < radius + mushroom.radius + 120.0:
			return false
	return _data.web_at(spot, radius + 30.0) == null


## The things round the nests, and on the way to the bubbles from before them.
func _clear_nests() -> void:
	var kept: Array[NelvarEarthData.Thing] = []
	for thing in _data.things:
		var clear := true
		for nest in _data.nests:
			var gap := (_config.passage_width if thing.solid else 8.0) + thing.spread()
			var far_end := nest.spot + Vector2.DOWN * (nest.radius + NEST_FRONT) if nest.bark.is_finite() else nest.spot
			var near := Geometry2D.get_closest_point_to_segment(thing.position, nest.spot, far_end)
			if thing.position.distance_to(near) < nest.radius + gap:
				clear = false
				break
		if clear:
			kept.append(thing)
	_data.things = kept


## The floor reached on foot from the start, flooded once a layout (the things it ignores:
## they keep passages, and their index is built only at the end).
func _reach() -> _Reach:
	if _reach_cache == null:
		_reach_cache = _Reach.new(_data)
	return _reach_cache


## The floor reached on foot from the start: a flood over a coarse grid, the water and
## the trunks closed.
class _Reach:
	const CELL := 40.0
	const BODY := 24.0
	var origin := Vector2.ZERO
	var size := Vector2i.ZERO
	var seen := PackedByteArray()

	func _init(data: NelvarThicketData) -> void:
		origin = data.valley.center - data.valley.axes * 1.15
		size = Vector2i((data.valley.axes * 2.3 / CELL).ceil())
		seen.resize(size.x * size.y)
		var free := PackedByteArray()
		free.resize(size.x * size.y)
		for y in size.y:
			for x in size.x:
				var point := origin + (Vector2(x, y) + Vector2(0.5, 0.5)) * CELL
				if data.pond_depth(point) < -BODY and not data.is_blocked(point, BODY):
					free[y * size.x + x] = 1
		var start := _cell(data.spawn_position)
		if not _inside(start):
			return
		var queue: Array[Vector2i] = [start]
		seen[start.y * size.x + start.x] = 1
		var head := 0
		while head < queue.size():
			var at := queue[head]
			head += 1
			for move: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var next := at + move
				if not _inside(next):
					continue
				var i := next.y * size.x + next.x
				if seen[i] == 0 and free[i] == 1:
					seen[i] = 1
					queue.append(next)

	func reaches(point: Vector2) -> bool:
		var cell := _cell(point)
		return _inside(cell) and seen[cell.y * size.x + cell.x] == 1

	func _cell(point: Vector2) -> Vector2i:
		return Vector2i(((point - origin) / CELL).floor())

	func _inside(cell: Vector2i) -> bool:
		return cell.x >= 0 and cell.y >= 0 and cell.x < size.x and cell.y < size.y
