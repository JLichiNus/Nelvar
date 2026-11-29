class_name NelvarCraterIsles
extends RefCounted
## The volcano's broad floes (NelvarCraterFloes lays them first): places scattered over
## the lake, each with its own reach, share it out between them (a power diagram) along
## lines bent by a slow warp, with winding channels of lava between neighbours and a ring
## of open lava along the shore, both a step wide at their fords. A floe's outline is a
## table of radii marched out from its place; where the warp squeezed a channel, the two
## floes give way to each other.

## Broad floes: darts thrown for their places, how round their corners are, the step of
## the march out along each ray from a place, and how long a ford runs along its channel.
const ISLE_DARTS := 2400
const ISLE_ROUND := 140.0
const ISLE_MARCH := 12.0
const FORD_REACH := 40.0
## Passes of the blur a broad floe's outline is held under (_isle_outline).
const ISLE_BLUR := 2
## A broad floe keeps within this many of its place's reach (a soft, warped disc): the
## far corners of its share are trimmed and it rounds into a blob. Within FORD_PULL of a
## ford it reaches further, out to the ford: a tongue of crust a step from the other side.
const ISLE_BULK := 1.3
const FORD_PULL := 300.0

var _config: NelvarCraterConfig
var _data: NelvarCraterData
## Broad floes while they are made: places (x, y, reach), the places near each, the
## fords of each place's channels and the shore's fords (directions).
var _sites: Array[Vector3] = []
var _site_near: Array[PackedInt32Array] = []
var _site_fords: Array[PackedVector2Array] = []
## The same, ready for _isle_margin: places, their reach squared (the power diagram's
## weights), and per neighbour 1 / (2 × the distance to it).
var _site_centers := PackedVector2Array()
var _site_weights := PackedFloat32Array()
var _site_lines: Array[PackedFloat32Array] = []
var _shore_fords := PackedFloat32Array()
## The warp bending the lines between the broad floes, the wander of their channels'
## width and of the ring of open lava along the shore.
var _warp_x := FastNoiseLite.new()
var _warp_y := FastNoiseLite.new()
var _narrow := FastNoiseLite.new()
var _ring := FastNoiseLite.new()


## The broad floes. Places are scattered over the lake, each with its own reach, and the
## lake is shared out between them, the bigger taking more (a power diagram), along
## lines bent by a slow warp. Between neighbours runs a channel of lava, a step wide at
## its ford (where the two shares meet in the middle) and wandering up to channel.y
## elsewhere; along the shore lies a ring of open lava, a step wide at the shore's fords;
## the vent's moat and the boiling patches stay open. Corners are rounded. A floe is the
## part of its share seen from its place (a fine table of radii); where the warp
## squeezed a channel, the two give way to each other.
func lay(data: NelvarCraterData, config: NelvarCraterConfig, rng: RandomNumberGenerator,
		place: Callable, reach: float) -> void:
	_data = data
	_config = config
	for noise: FastNoiseLite in [_warp_x, _warp_y, _narrow, _ring]:
		noise.seed = rng.randi()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = 2
		noise.fractal_lacunarity = 2.5
		noise.fractal_gain = 0.3
	# One slow octave: the lines bend in broad curves, not in jags.
	for noise: FastNoiseLite in [_warp_x, _warp_y]:
		noise.fractal_type = FastNoiseLite.FRACTAL_NONE
		noise.frequency = 1.0 / 640.0
	_narrow.frequency = 1.0 / 240.0
	_ring.frequency = 1.0 / 300.0
	_shore_fords.clear()
	var fords := rng.randi_range(_config.shore_fords.x, _config.shore_fords.y)
	var first := rng.randf() * TAU
	for i in fords:
		_shore_fords.append(first + TAU * (i + rng.randf_range(-0.3, 0.3)) / fords)
	# Places: darts over the lake, each with its own reach, well in from the open lava.
	_sites.clear()
	var span := _data.lake.reach()
	for dart in ISLE_DARTS:
		var size := rng.randf_range(_config.isle_reach.x, _config.isle_reach.y)
		var point := _data.vent + Vector2(rng.randf_range(-span, span), rng.randf_range(-span, span))
		if _open_lava(point, reach) < size * 0.4:
			continue
		var apart := true
		for site in _sites:
			if point.distance_to(Vector2(site.x, site.y)) < (size + site.z) * 0.9:
				apart = false
				break
		if apart:
			_sites.append(Vector3(point.x, point.y, size))
	var count := _sites.size()
	_site_near.resize(count)
	_site_fords.resize(count)
	_site_lines.resize(count)
	_site_centers.resize(count)
	_site_weights.resize(count)
	for i in count:
		_site_near[i] = PackedInt32Array()
		_site_fords[i] = PackedVector2Array()
		_site_lines[i] = PackedFloat32Array()
		_site_centers[i] = _site_at(i)
		_site_weights[i] = _sites[i].z * _sites[i].z
	for i in count:
		for j in range(i + 1, count):
			var distance := _site_at(i).distance_to(_site_at(j))
			if distance < (_sites[i].z + _sites[j].z) * 2.0:
				_site_near[i].append(j)
				_site_near[j].append(i)
				_site_lines[i].append(0.5 / distance)
				_site_lines[j].append(0.5 / distance)
	for i in count:
		for j in _site_near[i]:
			if j > i:
				var ford := _ford(i, j)
				if ford.is_finite():
					_site_fords[i].append(ford)
					_site_fords[j].append(ford)
	# The shore's fords: the nearest floe reaches out to a step from the shore there.
	for angle in _shore_fords:
		var ford := _data.vent + Vector2.from_angle(angle) * (_data.lake.radius_at(angle)
			- _config.shore_ring.x - reach - 30.0)
		var nearest := -1
		for i in count:
			if nearest < 0 or ford.distance_to(_site_at(i)) - _sites[i].z < ford.distance_to(_site_at(nearest)) - _sites[nearest].z:
				nearest = i
		if nearest >= 0:
			_site_fords[nearest].append(ford)
	var isles: Array[NelvarCraterData.Isle] = []
	for i in count:
		if _isle_margin(i, _site_at(i), reach) <= 0.0:
			continue
		var floe := NelvarCraterData.Isle.new()
		floe.broad = true
		floe.center = _site_at(i)
		floe.radii = _isle_outline(i, reach)
		floe.tabulate()
		floe.appearance_seed = rng.randi()
		place.call(floe)
		isles.append(floe)
	_part_isles(isles)
	_data.floes.append_array(isles)
	_sites.clear()
	_site_near.clear()
	_site_fords.clear()
	_site_lines.clear()
	_data = null
	_config = null


func _site_at(i: int) -> Vector2:
	return Vector2(_sites[i].x, _sites[i].y)


func _warp(point: Vector2) -> Vector2:
	return Vector2(_warp_x.get_noise_2dv(point), _warp_y.get_noise_2dv(point)) * _config.isle_wander


## Where the channel between two neighbouring places is a step: the middle of the line
## their shares meet on (unless a third place takes it), brought back through the warp.
## INF when they do not meet.
func _ford(i: int, j: int) -> Vector2:
	var a := _site_at(i)
	var b := _site_at(j)
	var wa := _sites[i].z * _sites[i].z
	var wb := _sites[j].z * _sites[j].z
	var t := clampf(0.5 + (wa - wb) / (2.0 * a.distance_squared_to(b)), 0.15, 0.85)
	var middle := a.lerp(b, t)
	var power := middle.distance_squared_to(a) - wa
	for k in _site_near[i]:
		if k != j and middle.distance_squared_to(_site_at(k)) - _sites[k].z * _sites[k].z < power:
			return Vector2.INF
	var point := middle
	for step in 3:
		point = middle - _warp(point)
	return point


## Positive on place i's broad floe, roughly world units: in its share of the lake with
## half a channel to spare from every neighbour's, within its bulk, and in the open lava
## (_open_lava), the corners rounded over ISLE_ROUND. The channel's width wanders between
## channel.x and channel.y and narrows to a step at the fords (both sides of a channel
## read the same, so they never overlap); round each ford a smooth hump (no point at its
## top) lets the floe reach out to it, so the tongue ends round.
func _isle_margin(i: int, point: Vector2, reach: float) -> float:
	var own := _site_centers[i]
	var warped := point + _warp(point)
	var width := lerpf(_config.channel.x, _config.channel.y, smoothstep(0.25, 0.75, _narrow.get_noise_2dv(point) * 0.5 + 0.5))
	var pull := 0.0
	for ford in _site_fords[i]:
		var near := point.distance_squared_to(ford)
		if near < FORD_PULL * FORD_PULL:
			if near < 9.0 * FORD_REACH * FORD_REACH:
				width = lerpf(width, _config.channel.x, hump(sqrt(near), FORD_REACH))
			near = 1.0 - near / (FORD_PULL * FORD_PULL)
			pull = maxf(pull, near * near * FORD_PULL)
	var half := width * 0.5
	var power := warped.distance_squared_to(own) - _site_weights[i]
	var margin := INF
	var near_sites := _site_near[i]
	var lines := _site_lines[i]
	for n in near_sites.size():
		var j := near_sites[n]
		var line := (warped.distance_squared_to(_site_centers[j]) - _site_weights[j] - power) * lines[n]
		margin = _smooth_min(margin, line - half, ISLE_ROUND)
	margin = _smooth_min(margin, _sites[i].z * ISLE_BULK + pull * 1.2 - warped.distance_to(own), ISLE_ROUND)
	return _smooth_min(margin, _open_lava(point, reach), ISLE_ROUND)


## How far a point lies inside the lava the broad floes may take (positive inside): in
## from the ring of open lava along the shore, out of the vent's moat and the boiling
## patches, with the swell's reach to spare.
func _open_lava(point: Vector2, reach: float) -> float:
	var room := point.distance_to(_data.vent) - (_data.vent_radius + _config.vent_moat + reach)
	# Far in from the shore the ring's wander cannot matter: its widest will do.
	var shore := _data.lava_depth(point) - reach - _config.shore_ring.y
	if shore < 500.0:
		shore += _config.shore_ring.y - _ring_at(point)
	room = _smooth_min(room, shore, ISLE_ROUND)
	for boil in _data.boils:
		room = _smooth_min(room, point.distance_to(Vector2(boil.x, boil.y)) - (boil.z + reach + 10.0), ISLE_ROUND)
	return room


## Width of the open lava along the shore in the direction of `point`: wandering between
## shore_ring.x and shore_ring.y round the lake, a step at the shore's fords.
func _ring_at(point: Vector2) -> float:
	var angle := (point - _data.vent).angle()
	var n := _ring.get_noise_2d(cos(angle) * 500.0, sin(angle) * 500.0) * 0.5 + 0.5
	var ring := lerpf(_config.shore_ring.x, _config.shore_ring.y, smoothstep(0.3, 0.7, n))
	var shore := _data.lake.radius_at(angle)
	for ford in _shore_fords:
		ring = lerpf(ring, _config.shore_ring.x, hump(absf(angle_difference(angle, ford)) * shore, FORD_REACH * 4.0))
	return ring


## 1 within `flat` of a ford, easing down to 0 over twice as much: no corner anywhere, so
## the floes round off where they come close.
static func hump(distance: float, flat: float) -> float:
	var t := clampf((distance - flat) / (flat * 2.0), 0.0, 1.0)
	return 1.0 - t * t * (3.0 - 2.0 * t)


## Radii of place i's broad floe: out along each ray to where it first ends (marched in
## steps of a share of the margin, at least ISLE_MARCH, then halved down to a fraction
## of a unit). Then no ray runs out further than a little past the blurred outline: thin
## spikes and slivers between two neighbours' shares are cut back and steps round off
## (radii only shrink: nothing comes closer to anything).
func _isle_outline(i: int, reach: float) -> PackedFloat32Array:
	var center := _site_at(i)
	var count := NelvarCraterData.ISLE_SAMPLES
	var radii := PackedFloat32Array()
	radii.resize(count)
	var at_center := _isle_margin(i, center, reach)
	for k in count:
		var direction := Vector2.from_angle(TAU * k / count)
		var inside := 0.0
		var outside := 0.0
		var margin := at_center
		while margin > 0.0 and outside < 2400.0:
			inside = outside
			outside += maxf(margin * 0.4, ISLE_MARCH)
			margin = _isle_margin(i, center + direction * outside, reach)
		for halving in 5:
			var middle := (inside + outside) * 0.5
			if _isle_margin(i, center + direction * middle, reach) > 0.0:
				inside = middle
			else:
				outside = middle
		radii[k] = inside
	var blurred := radii.duplicate()
	var weights := [1.0, 2.0, 3.0, 4.0, 3.0, 2.0, 1.0]
	for blur_pass in ISLE_BLUR:
		var source := blurred.duplicate()
		for k in count:
			var sum := 0.0
			for o in 7:
				sum += source[(k + o - 3 + count) % count] * weights[o]
			blurred[k] = sum / 16.0
	for k in count:
		radii[k] = minf(radii[k], blurred[k] + 6.0)
	return radii


## Where the warp squeezed a channel, the two broad floes give way to each other until
## MIN_GAP is left however the swell moves them.
func _part_isles(isles: Array[NelvarCraterData.Isle]) -> void:
	for round_index in 6:
		var moved := false
		for a in isles.size():
			for b in range(a + 1, isles.size()):
				var first := isles[a]
				var second := isles[b]
				if first.center.distance_to(second.center) > first.outer + second.outer + 40.0:
					continue
				if _give_way(first, second):
					moved = true
				if _give_way(second, first):
					moved = true
		if not moved:
			break


## Pulls `a`'s outline back wherever it comes closer than MIN_GAP to `b`'s, wherever the
## swell takes them.
func _give_way(a: NelvarCraterData.Isle, b: NelvarCraterData.Isle) -> bool:
	var sway := NelvarCraterData.sway_between(a, b)
	var offset := b.center - a.center
	var moved := false
	for k in a.radii.size():
		var point := a.outline[k] - offset
		var gap := point.length() - b.radius_at(point.angle())
		if gap > NelvarCraterData.MIN_GAP + sway * 3.0 + 12.0:
			continue
		for s in 8:
			var shifted := point - Vector2.from_angle(TAU * s / 8.0) * sway
			gap = minf(gap, shifted.length() - b.radius_at(shifted.angle()))
		if gap < NelvarCraterData.MIN_GAP + 1.0:
			a.radii[k] = maxf(a.radii[k] - (NelvarCraterData.MIN_GAP + 1.0 - gap) * 0.6 - 0.5, 0.0)
			moved = true
	if moved:
		a.tabulate()
	return moved


static func _smooth_min(a: float, b: float, k: float) -> float:
	var h := maxf(k - absf(a - b), 0.0) / k
	return minf(a, b) - h * h * k * 0.25
