class_name NelvarThicketHazardStage
extends NelvarThicketWaterStage
## The hazards stage of the giant forest's generator: puffballs on the damp ground, the
## spiders' webs at the giants' feet and the room rules they keep.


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


## The spiders' webs: at the feet of 2–3 inner giants (not dead ones), 1–2 webs each on
## the south side of the trunk, each between two roots out of the bark. A web lies wholly
## on the floor in the crowns' shade, off the trails, the water, the puffballs and the
## fallen giant, far from the start; two webs of a trunk keep a passage between them.
## (The generator gives this stage its own random stream.)
func _webs(rng: RandomNumberGenerator) -> void:
	var giants: Array[NelvarThicketData.Giant] = []
	for giant in _data.inner_giants():
		if giant.species != NelvarThicketData.Wood.DEAD:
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
	return true


## Two webs of one trunk do not overlap and keep web_gap between them.
func _apart(web: NelvarThicketData.Web, others: Array[NelvarThicketData.Web]) -> bool:
	for other in others:
		if web.bounds.grow(_config.web_gap).intersects(other.bounds):
			for point in _web_samples(web):
				if other.touches(point, _config.web_gap):
					return false
	return true
