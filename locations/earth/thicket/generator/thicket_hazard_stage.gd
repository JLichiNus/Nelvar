class_name NelvarThicketHazardStage
extends NelvarThicketWaterStage
## The hazards stage of the giant forest's generator: puffballs on the damp ground and the
## room rules they keep.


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
