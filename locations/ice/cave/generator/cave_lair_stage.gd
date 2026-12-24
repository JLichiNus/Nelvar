class_name NelvarCaveLairStage
extends NelvarCaveWaterStage
## The ice cave generator's lair of the Frozen Beast (NelvarCaveData.BeastLair): in a face
## of the biggest cold hall farther than LAIR_FAR from the start (else of the farthest cold
## hall), with thick ice behind it, no way in near it, the cone of its burst clear of drops,
## water, geyser mouths and pillars, the floor before it clear of drops. It comes after the
## geysers and before the other lakes: its own frozen lake with thin ice is laid out before
## it first (the floor is its main weapon), the other lakes keep out of its cone. A face
## looking south, at the camera, is liked best. Where nothing fits, the map has no mini-boss.

const LAIR_FAR := 1400.0
## Points on a hall's outline tried for the face.
const LAIR_ANGLES := 96
## Its body's radius plus the gap: rest is this far out from the face.
const LAIR_REST := 74.0
## Its shape lies this deep in the ice; the ice is at least LAIR_ICE thick behind the face.
const LAIR_DEPTH := 60.0
const LAIR_ICE := 140.0
const LAIR_MOUTH_GAP := 260.0
## The floor round rest + face × LAIR_FLOOR_AHEAD (where it fights) is clear of drops
## within LAIR_FLOOR.
const LAIR_FLOOR_AHEAD := 220.0
const LAIR_FLOOR := 260.0
## Where no face fits in any cold hall, a second pass takes thinner ice, a way in nearer,
## a drop nearer and asks the middle of the cone only.
const LAIR_LOOSE_ICE := 100.0
const LAIR_LOOSE_MOUTH := 150.0
const LAIR_LOOSE_FLOOR := 170.0
## Thin ice within this of where it fights; its lake this wide.
const LAIR_LAKE := 600.0
const LAIR_LAKE_RADIUS := Vector2(90.0, 240.0)
## The march to a face goes in steps of this.
const STEP := NelvarCaveData.CELL

var _lair_loose := false


func _lair(rng: RandomNumberGenerator) -> void:
	_data.beast_lair = null
	for loose: bool in [false, true]:
		_lair_loose = loose
		for h in _lair_halls():
			var spots := _lair_spots(h)
			for candidate in spots.slice(0, 8):
				if _lair_lake(rng, h, candidate):
					_place_lair(rng, h, candidate)
					return
	push_warning("Ice cave %d: no place for the Frozen Beast's lair" % _data.world_seed)


func _place_lair(rng: RandomNumberGenerator, h: int, spot: Dictionary) -> void:
	var lair := NelvarCaveData.BeastLair.new()
	lair.hall = h
	lair.edge = spot.edge
	lair.face = spot.face
	lair.wall = lair.edge - lair.face * LAIR_DEPTH
	lair.rest = lair.edge + lair.face * LAIR_REST
	lair.appearance_seed = rng.randi()
	_data.beast_lair = lair


## The cold halls in the order tried: farther than LAIR_FAR biggest first, then the rest
## farthest first.
func _lair_halls() -> Array[int]:
	var far: Array[int] = []
	var near: Array[int] = []
	for h in _data.halls.size():
		var hall := _data.halls[h]
		if hall.zone != Zone.COLD:
			continue
		if hall.shape.center.distance_to(_data.spawn_position) > LAIR_FAR:
			far.append(h)
		else:
			near.append(h)
	var area := func(h: int) -> float: return _data.halls[h].shape.axes.x * _data.halls[h].shape.axes.y
	far.sort_custom(func(a: int, b: int) -> bool: return area.call(a) > area.call(b))
	var away := func(h: int) -> float: return _data.halls[h].shape.center.distance_to(_data.spawn_position)
	near.sort_custom(func(a: int, b: int) -> bool: return away.call(a) > away.call(b))
	far.append_array(near)
	return far


## The faces of hall `h` that fit, best (most southward) first: {edge, face}.
func _lair_spots(h: int) -> Array[Dictionary]:
	var hall := _data.halls[h]
	var mouths := _mouths(h)
	var found: Array[Dictionary] = []
	for i in LAIR_ANGLES:
		var way := Vector2.from_angle(TAU * i / LAIR_ANGLES)
		# From well inside the outline (past the pillars of the middle) out to the ice.
		var edge := Vector2.INF
		for inset: float in [140.0, 220.0, 70.0]:
			var from := hall.shape.point_at(way.angle(), inset)
			if _data.wall_depth(from) < -10.0:
				edge = _face_along(from, (from - hall.shape.center).normalized(), 400.0)
				break
		if not edge.is_finite():
			continue
		var face := _face_normal(edge)
		if face == Vector2.ZERO or face.dot(hall.shape.center - edge) < 0.0:
			continue
		if not _lair_fits(hall, edge, face, mouths):
			continue
		found.append({edge = edge, face = face})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.face.y > b.face.y)
	return found


## The first point of the ice from `from` along `way` (INF if none within `length`).
func _face_along(from: Vector2, way: Vector2, length: float) -> Vector2:
	return face_along(_data, from, way, length)


static func face_along(data: NelvarCaveData, from: Vector2, way: Vector2, length: float) -> Vector2:
	if data.wall_depth(from) > 0.0:
		return Vector2.INF
	var gone := 0.0
	while gone < length:
		var next := from + way * (gone + STEP)
		if data.wall_depth(next) > 0.0:
			# Back to the zero line.
			var low := gone
			var high := gone + STEP
			for k in 5:
				var middle := (low + high) * 0.5
				if data.wall_depth(from + way * middle) > 0.0:
					high = middle
				else:
					low = middle
			return from + way * low
		gone += STEP
	return Vector2.INF


## The way out of the ice at a point of a face (toward the floor).
func _face_normal(point: Vector2) -> Vector2:
	return face_normal(_data, point)


static func face_normal(data: NelvarCaveData, point: Vector2) -> Vector2:
	var d := 12.0
	var grad := Vector2(data.wall_depth(point + Vector2(d, 0.0)) - data.wall_depth(point - Vector2(d, 0.0)),
		data.wall_depth(point + Vector2(0.0, d)) - data.wall_depth(point - Vector2(0.0, d)))
	return -grad.normalized() if grad.length() > 0.01 else Vector2.ZERO


func _lair_fits(hall: NelvarCaveData.Hall, edge: Vector2, face: Vector2, mouths: PackedVector2Array) -> bool:
	# Thick ice behind: its shape fits, it is not seen from a passage behind.
	# (Halfway in the nearest floor is the face itself, unless the ice is thinner.)
	var ice := LAIR_LOOSE_ICE if _lair_loose else LAIR_ICE
	if _data.wall_depth(edge - face * ice * 0.5) < ice * 0.42:
		return false
	for side: float in [-1.0, 1.0]:
		if _data.wall_depth(edge - face * LAIR_DEPTH + face.orthogonal() * side * 60.0) < 12.0:
			return false
	for mouth in mouths:
		if mouth.distance_to(edge) < (LAIR_LOOSE_MOUTH if _lair_loose else LAIR_MOUTH_GAP):
			return false
	var rest := edge + face * LAIR_REST
	if _data.wall_depth(rest) > -50.0 or rest.distance_to(_data.spawn_position) < LAIR_FAR * 0.5:
		return false
	if _data.lake_depth(rest) > -60.0:
		return false
	# The cone of its burst: open floor, no pillar, drop, water or geyser mouth in it; the
	# hall's own wall may cut its sides short, not its middle.
	var cone := NelvarCaveData.BeastLair.CONE * (0.65 if _lair_loose else 1.0)
	var half := NelvarCaveData.BeastLair.CONE_HALF * (0.6 if _lair_loose else 1.0)
	for k in 7:
		var ray := face.rotated(lerpf(-half, half, k / 6.0))
		var along := 60.0
		while along <= cone:
			var point := edge + ray * along
			if _data.wall_depth(point) > -10.0:
				if k == 3 or hall.shape.signed_distance(point) > 40.0:
					return false
				break
			if _data.fall_kind(point, -16.0) != NelvarIceData.Fall.NONE or _data.melt_depth(point) > -16.0 \
					or _data.geyser_at(point, 30.0) != null:
				return false
			along += 16.0
	# The floor where it fights: no drop (a lake there is good).
	return _clear_of_hazards(rest + face * LAIR_FLOOR_AHEAD, LAIR_LOOSE_FLOOR if _lair_loose else LAIR_FLOOR)


## A frozen lake round where it fights, clear of where it lands, with thin ice on its side
## toward that place; false if none fits.
func _lair_lake(rng: RandomNumberGenerator, h: int, spot: Dictionary) -> bool:
	var hall := _data.halls[h]
	var fight := _fight_point(spot)
	var rest: Vector2 = spot.edge + spot.face * LAIR_REST
	for attempt in 60:
		var radius := lerpf(LAIR_LAKE_RADIUS.y, LAIR_LAKE_RADIUS.x, attempt / 60.0) * rng.randf_range(0.85, 1.0)
		radius = minf(radius, minf(hall.shape.axes.x, hall.shape.axes.y) * 0.62)
		var center := fight + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, LAIR_LAKE * 0.7)
		if center.distance_to(rest) < radius * 1.25 + 60.0:
			continue
		if _try_lake(rng, Pool.FROZEN, center, radius):
			var lake := _data.lakes[_data.lakes.size() - 1]
			_thin_patches(rng, lake, maxi(_config.thin_patches.y, 2), fight)
			if _thin_near(fight):
				return true
			# No thin ice took near enough: the lake goes.
			_data.lakes.pop_back()
			_data.lake_polygons.pop_back()
			_data.pools.remove_at(_data.pools.size() - 1)
			_data.rims.remove_at(_data.rims.size() - 1)
	return false


func _fight_point(spot: Dictionary) -> Vector2:
	return spot.edge + spot.face * (LAIR_REST + LAIR_FLOOR_AHEAD)


## Thin ice of a frozen lake within LAIR_LAKE of the point.
func _thin_near(point: Vector2) -> bool:
	for l in _data.lakes.size():
		if _data.pools[l] != Pool.FROZEN:
			continue
		for patch in _data.lakes[l].thin:
			if patch.signed_distance(point) > -LAIR_LAKE:
				return true
	return false
