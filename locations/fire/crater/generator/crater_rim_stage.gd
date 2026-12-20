class_name NelvarCraterRimStage
extends NelvarCraterLayout
## The volcano's generator, stages of the ground: the crater lake and its vent, the capes
## reaching into it, the broad rim with its terraces, the spawn on the southern terrace,
## the boiling patches, and the roads of cooled lava (a ring along the rim, spurs to the
## capes and terraces).

const PROFILE_SAMPLES := 1440

## Rim width without the terraces, per profile sample.
var _plain := PackedFloat32Array()


## Slow bends: harmonic k gets a share of `depth` falling with k; the sum stays below
## `limit`, so the shape never pinches.
static func _bend(shape: NelvarRadial, rng: RandomNumberGenerator, depth: float, limit: float) -> void:
	shape.amplitudes.resize(NelvarRadial.HARMONICS)
	shape.phases.resize(NelvarRadial.HARMONICS)
	var total := 0.0
	for i in NelvarRadial.HARMONICS:
		shape.amplitudes[i] = depth * rng.randf_range(0.3, 1.0) / pow(float(i + 1), 0.9)
		shape.phases[i] = rng.randf() * TAU
		total += shape.amplitudes[i]
	if total > limit:
		for i in NelvarRadial.HARMONICS:
			shape.amplitudes[i] *= limit / total


# --- The lake ----------------------------------------------------------------------

func _lake(rng: RandomNumberGenerator) -> void:
	var lake := NelvarRadial.new()
	lake.center = Vector2.ZERO
	lake.axes = _config.lake_radius * Vector2(rng.randf_range(0.97, 1.03), rng.randf_range(0.97, 1.03))
	_bend(lake, rng, _config.lake_wobble, _config.lake_wobble * 1.6)
	_data.lake = lake
	_data.lakes.append(lake)
	_data.lake_polygons.append(lake.polygon(_config.shore_vertices))
	_data.vent = lake.center
	_data.vent_radius = rng.randf_range(_config.vent_radius.x, _config.vent_radius.y)
	_data.calm = _data.vent_radius + _config.vent_moat


## Capes along the shore, reaching into the lake.
func _capes(rng: RandomNumberGenerator) -> void:
	var count := rng.randi_range(_config.capes.x, _config.capes.y)
	var angles: Array[float] = []
	for attempt in 300:
		if angles.size() >= count:
			break
		var angle := rng.randf() * TAU
		var apart := true
		for other in angles:
			if absf(angle_difference(angle, other)) < TAU / (count + 1.5):
				apart = false
		if apart:
			angles.append(angle)
	angles.sort()
	for angle in angles:
		var cape := NelvarCraterData.Cape.new()
		cape.angle = angle
		cape.half_width = rng.randf_range(_config.cape_half_width.x, _config.cape_half_width.y)
		cape.tip_width = cape.half_width * rng.randf_range(0.7, 0.85)
		cape.wobble = rng.randf_range(0.03, 0.08)
		cape.wobble_phase = rng.randf() * TAU
		var direction := Vector2.from_angle(angle)
		cape.base = _data.vent + direction * (_data.lake.radius_at(angle) + 50.0)
		var length := rng.randf_range(_config.cape_length.x, _config.cape_length.y)
		cape.tip = _data.vent + direction * (_data.lake.radius_at(angle) - length + cape.width_at(1.0))
		_data.capes.append(cape)


# --- The rim -----------------------------------------------------------------------

## The summit's edge: the lake's shore plus the rim's width, which bends slowly and
## bulges out at the terraces (the first one in the south, for the spawn).
func _summit(rng: RandomNumberGenerator) -> void:
	var base := rng.randf_range(_config.rim_width.x, _config.rim_width.y)
	var bends: Array[Vector3] = []
	for i in 3:
		bends.append(Vector3(rng.randi_range(2, 7), rng.randf_range(10.0, 26.0), rng.randf() * TAU))
	var count := rng.randi_range(_config.terraces.x, _config.terraces.y)
	var places: Array[Vector3] = []
	for attempt in 120:
		if places.size() >= count:
			break
		var angle := PI * 0.5 + rng.randf_range(-0.22, 0.22) if places.is_empty() else rng.randf() * TAU
		var apart := true
		for other in places:
			if absf(angle_difference(angle, other.x)) < 1.15:
				apart = false
		if apart:
			places.append(Vector3(angle, rng.randf_range(_config.terrace_spread.x, _config.terrace_spread.y),
				rng.randf_range(_config.terrace_bulge.x, _config.terrace_bulge.y)))
	var profile := NelvarCraterData.Profile.new()
	profile.center = _data.lake.center
	profile.axes = _data.lake.axes
	profile.radii.resize(PROFILE_SAMPLES)
	_plain.resize(PROFILE_SAMPLES)
	for i in PROFILE_SAMPLES:
		var angle := TAU * i / PROFILE_SAMPLES
		var width := base
		for bend in bends:
			width += bend.y * sin(bend.x * angle + bend.z)
		width = maxf(width, _config.rim_min)
		_plain[i] = width
		for place in places:
			width += place.z * smoothstep(place.y, place.y * 0.3, absf(angle_difference(angle, place.x)))
		profile.radii[i] = _data.lake.radius_at(angle) + width
	_data.summit = profile
	_data.basin = profile
	_data.boundary = profile.polygon(_config.shore_vertices)
	for place in places:
		_data.terraces.append(Vector2(place.x, place.y))


func _plain_width(angle: float) -> float:
	var t := fposmod(angle, TAU) / TAU * PROFILE_SAMPLES
	var i := int(t) % PROFILE_SAMPLES
	return lerpf(_plain[i], _plain[(i + 1) % PROFILE_SAMPLES], t - floorf(t))


## On the southern terrace, near the lake: the camera looks north over the lava.
func _spawn() -> void:
	var angle := _data.terraces[0].x
	var shore := _data.lake.radius_at(angle)
	var spot := _data.vent + Vector2.from_angle(angle) * (shore + minf(150.0, _data.rim_width_at(angle) * 0.4))
	# Clear of a cape's root.
	for step in 12:
		if _data.lava_depth(spot) < -110.0:
			break
		spot += Vector2.from_angle(angle) * 20.0
	_data.spawn_position = spot


func _boils(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.boils.x, _config.boils.y)
	for attempt in 200:
		if _data.boils.size() >= wanted:
			break
		var angle := rng.randf() * TAU
		var shore := _data.lake.radius_at(angle)
		var radius := rng.randf_range(40.0, 76.0)
		var distance := rng.randf_range(_data.vent_radius + 150.0, shore - 70.0)
		var center := _data.vent + Vector2.from_angle(angle) * distance
		if _data.lava_depth(center) < radius + 30.0:
			continue
		# Not in the calm round Тайник's islet and rock (wider than the moat only there).
		if center.distance_to(_data.vent) < _data.calm + radius + 30.0 and _data.calm > _data.vent_radius + _config.vent_moat:
			continue
		var apart := true
		for other in _data.boils:
			if center.distance_to(Vector2(other.x, other.y)) < 320.0:
				apart = false
		if apart:
			_data.boils.append(Vector3(center.x, center.y, radius))


# --- Roads --------------------------------------------------------------------------

## A ring of cooled lava along the rim, wandering from side to side (never quite to an
## edge), and spurs from it to the capes' roots and out onto the terraces.
func _flows(rng: RandomNumberGenerator) -> void:
	var ring := NelvarTrail.new()
	ring.half_width = rng.randf_range(_config.flow_half_width.x, _config.flow_half_width.y)
	var k1 := rng.randi_range(3, 5)
	var k2 := rng.randi_range(7, 10)
	var p1 := rng.randf() * TAU
	var p2 := rng.randf() * TAU
	var steps := 180
	for i in steps + 1:
		var angle := TAU * (i % steps) / steps
		var across := 0.5 + 0.16 * sin(k1 * angle + p1) + 0.07 * sin(k2 * angle + p2)
		var width := _plain_width(angle)
		var shore := _data.lake.radius_at(angle)
		ring.points.append(_data.vent + Vector2.from_angle(angle) * (shore + width * across))
	_data.flows.append(ring)
	for terrace in _data.terraces:
		var from := _nearest_on(ring, _rim_point(terrace.x, 0.5))
		var to := _rim_point(terrace.x + rng.randf_range(-0.3, 0.3) * terrace.y, 0.72)
		_spur(rng, from, to)
	for cape in _data.capes:
		var shore := _data.vent + Vector2.from_angle(cape.angle) * (_data.lake.radius_at(cape.angle) - 30.0)
		var from := _nearest_on(ring, shore)
		_spur(rng, from, shore)


func _nearest_on(flow: NelvarTrail, point: Vector2) -> Vector2:
	var best := flow.points[0]
	for i in flow.points.size() - 1:
		var closest := Geometry2D.get_closest_point_to_segment(point, flow.points[i], flow.points[i + 1])
		if closest.distance_to(point) < best.distance_to(point):
			best = closest
	return best


## A short road from `a` to `b` with a gentle bend; dropped if it would leave the rock.
func _spur(rng: RandomNumberGenerator, a: Vector2, b: Vector2) -> void:
	var flow := NelvarTrail.new()
	flow.half_width = rng.randf_range(_config.flow_half_width.x, _config.flow_half_width.y) * 0.85
	var normal := a.direction_to(b).orthogonal()
	var bend := rng.randf_range(-0.12, 0.12) * a.distance_to(b)
	var count := maxi(3, int(a.distance_to(b) / 24.0))
	for i in count + 1:
		var t := float(i) / count
		flow.points.append(a.lerp(b, t) + normal * sin(PI * t) * bend)
	for point in flow.points:
		if _data.rim_depth(point) < flow.half_width + 20.0 or _data.lava_depth(point) > -flow.half_width * 0.6:
			return
	_data.flows.append(flow)
