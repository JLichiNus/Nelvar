class_name NelvarThicketLayout
extends RefCounted
## The first stages of the giant forest's generator and what every later stage shares:
## the generator's working state, the seeded helpers and the placement grid of things.
## The stages here lay out the big shapes: the floor and the start, the giants inside and
## the ring round the floor, the ponds, the fallen giant, the clearings and the ant trails
## between them (found by NelvarThicketRoutes).
##
## The stage chain: NelvarThicketLayout → NelvarThicketRootStage → NelvarThicketWaterStage →
## NelvarThicketHazardStage → NelvarThicketThingStage → NelvarThicketGenerator.

const Kind = NelvarEarthData.Kind
const Wood = NelvarThicketData.Wood
const Part = NelvarThicketData.Part
const STEP := NelvarThicketData.ROOT_STEP
## Placement grid of things.
const GRID := 192.0
## The south side of the ring (no giants there): directions within this of straight down.
const SOUTH_GAP := 0.8
## Oaks' acorns fall this far from the trunk.
const OAK_CROWN := Vector2(700.0, 1000.0)

var _config: NelvarThicketConfig
var _data: NelvarThicketData
var _grid := {}


# --- The floor and the giants ---------------------------------------------------------

## The floor's outline, the start on a southern clearing and the giant north of it.
func _floor(rng: RandomNumberGenerator) -> void:
	var valley := _data.valley
	valley.center = Vector2.ZERO
	valley.axes = _config.floor_radius * Vector2(rng.randf_range(0.97, 1.03), rng.randf_range(0.97, 1.03))
	_bend(valley, rng, _config.floor_wobble, 0.16)
	_data.boundary = valley.polygon(_config.boundary_vertices)
	var reach := valley.reach()
	_data.bounds = Rect2(-Vector2.ONE * (reach + 900.0), Vector2.ONE * (reach + 900.0) * 2.0)
	# The start: well south of the middle, on its own clearing.
	var south := valley.point_at(PI * 0.5)
	_data.spawn_position = Vector2(rng.randf_range(-0.2, 0.2) * valley.axes.x, south.y * rng.randf_range(0.52, 0.6))
	var start := NelvarEarthData.Clearing.new()
	start.radius = rng.randf_range(_config.start_clearing_radius.x, _config.start_clearing_radius.y)
	start.center = _data.spawn_position + Vector2(rng.randf_range(-30.0, 30.0), start.radius * 0.45)
	_data.clearings.append(start)
	_data.start_clearing = 0
	# The giant right north of it: its base fills the top of the first view (the view
	# reaches about 350 up from the player).
	var giant := NelvarThicketData.Giant.new()
	var distance := rng.randf_range(_config.start_giant_distance.x, _config.start_giant_distance.y)
	giant.radius = clampf(distance - rng.randf_range(140.0, 190.0), _config.giant_radius.x, _config.giant_radius.y)
	distance = clampf(distance, giant.radius + 140.0, giant.radius + 200.0)
	giant.center = _data.spawn_position + Vector2(rng.randf_range(-0.2, 0.2) * giant.radius, -distance)
	giant.species = [Wood.OAK, Wood.OAK, Wood.PINE, Wood.BIRCH][rng.randi_range(0, 3)]
	_finish_giant(giant, rng)


func _finish_giant(giant: NelvarThicketData.Giant, rng: RandomNumberGenerator) -> void:
	var diameter := giant.radius * 2.0
	giant.height = minf(diameter * rng.randf_range(_config.trunk_height.x, _config.trunk_height.y),
		_config.trunk_height_cap)
	if giant.ring:
		giant.height = minf(giant.height, 760.0)
	giant.crown = rng.randf_range(OAK_CROWN.x, OAK_CROWN.y)
	giant.appearance_seed = rng.randi()
	giant.id = _data.giants.size()
	_data.giants.append(giant)


## Slow bends of a NelvarRadial.
func _bend(shape: NelvarRadial, rng: RandomNumberGenerator, depth: float, limit: float) -> void:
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


## The giants inside: far apart, away from the edge and the start; oaks, pines, birches.
func _inner_giants(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.giants.x, _config.giants.y)
	var species: Array[int] = []
	for i in rng.randi_range(2, 3):
		species.append(Wood.OAK)
	for i in rng.randi_range(1, 2):
		species.append(Wood.PINE)
	for i in rng.randi_range(1, 2):
		species.append(Wood.BIRCH)
	# The giant by the start is one of them.
	species.erase(_data.giants[0].species)
	while species.size() < wanted - 1:
		species.append([Wood.OAK, Wood.PINE, Wood.BIRCH][rng.randi_range(0, 2)])
	_shuffle(species, rng)
	var start := _data.clearings[0]
	for attempt in 900:
		if _data.giants.size() >= wanted:
			break
		var shrink := 1.0 - float(attempt) / 1400.0
		var radius := rng.randf_range(_config.giant_radius.x, _config.giant_radius.y) * shrink
		radius = maxf(radius, _config.giant_radius.x * 0.9)
		var point := _random_floor_point(rng, 0.9)
		if _data.valley.signed_distance(point) < radius + 230.0:
			continue
		if point.distance_to(start.center) < radius + start.radius + 300.0:
			continue
		var apart := true
		for other in _data.giants:
			if other.edge_distance(point) - radius < _config.giant_gap:
				apart = false
				break
		var fallen := _data.fallen
		if fallen != null and (fallen.covers(point, radius + 200.0) or fallen.plate_blocks(point, radius + 200.0)):
			apart = false
		for pond in _data.ponds:
			if pond.signed_distance(point) > -(radius + 220.0):
				apart = false
		if not apart:
			continue
		var giant := NelvarThicketData.Giant.new()
		giant.center = point
		giant.radius = radius
		giant.species = species[(_data.giants.size() - 1) % species.size()]
		_finish_giant(giant, rng)


## Giants shoulder to shoulder round the floor, beyond its edge (none on the south side).
func _ring(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.ring_giants.x, _config.ring_giants.y)
	var from := PI * 0.5 + SOUTH_GAP
	var span := TAU - SOUTH_GAP * 2.0
	var kinds: Array[int] = [Wood.DEAD, Wood.DEAD]
	while kinds.size() < wanted:
		kinds.append([Wood.OAK, Wood.PINE, Wood.BIRCH][kinds.size() % 3])
	_shuffle(kinds, rng)
	for i in wanted:
		var angle := from + span * (float(i) + 0.5 + rng.randf_range(-0.18, 0.18)) / wanted
		var giant := NelvarThicketData.Giant.new()
		giant.ring = true
		giant.radius = rng.randf_range(300.0, 500.0)
		giant.center = _data.valley.point_at(angle) + Vector2.from_angle(angle) * (giant.radius + rng.randf_range(4.0, 40.0))
		giant.species = kinds[i]
		_finish_giant(giant, rng)


## Array.shuffle() draws from the global generator; this one from the stage's.
static func _shuffle(items: Array, rng: RandomNumberGenerator) -> void:
	for i in range(items.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: Variant = items[i]
		items[i] = items[j]
		items[j] = swap


func _random_floor_point(rng: RandomNumberGenerator, reach: float) -> Vector2:
	var angle := rng.randf() * TAU
	return _data.valley.point_at(angle).lerp(_data.valley.center, 1.0 - sqrt(rng.randf()) * reach)


func _ponds(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.ponds.x, _config.ponds.y)
	for attempt in 600:
		if _data.ponds.size() >= wanted:
			break
		var radius := rng.randf_range(_config.pond_radius.x, _config.pond_radius.y) * (1.0 - float(attempt) / 1200.0)
		radius = maxf(radius, _config.pond_radius.x)
		var center := _random_floor_point(rng, 0.85)
		if _data.valley.signed_distance(center) < radius + 220.0:
			continue
		if center.distance_to(_data.spawn_position) < radius + 600.0:
			continue
		var apart := true
		for giant in _data.giants:
			if giant.edge_distance(center) < radius + 320.0:
				apart = false
		for other in _data.ponds:
			if center.distance_to(other.center) < radius + other.reach() + 450.0:
				apart = false
		var fallen := _data.fallen
		if fallen != null and (fallen.covers(center, radius + 220.0) or fallen.plate_blocks(center, radius + 220.0)):
			apart = false
		if not apart:
			continue
		var pond := NelvarRadial.new()
		pond.center = center
		pond.axes = Vector2(radius, radius * rng.randf_range(0.82, 0.94))
		_bend(pond, rng, 0.04, 0.06)
		_data.ponds.append(pond)
		_data.pond_polygons.append(pond.polygon(72))


## One fallen giant lying almost across the screen, its root plate on one end; both ends
## leave room to walk round.
func _fallen(rng: RandomNumberGenerator) -> void:
	for attempt in 500:
		var shrink := 1.0 - float(attempt) / 700.0
		var length := maxf(rng.randf_range(_config.fallen_length.x, _config.fallen_length.y) * shrink, 1300.0)
		var radius := rng.randf_range(_config.fallen_thickness.x, _config.fallen_thickness.y) * 0.5
		var angle := rng.randf_range(-0.34, 0.34) + (PI if rng.randf() < 0.5 else 0.0)
		var axis := Vector2.from_angle(angle)
		var middle := _random_floor_point(rng, 0.75)
		var fallen := NelvarThicketData.Fallen.new()
		fallen.start = middle - axis * length * 0.5
		fallen.end = middle + axis * length * 0.5
		fallen.radius = radius
		fallen.tunnel = minf(rng.randf_range(_config.tunnel_width.x, _config.tunnel_width.y) * 0.5, radius - 44.0)
		fallen.plate_half = rng.randf_range(_config.root_plate_width.x, _config.root_plate_width.y) * 0.5
		fallen.plate_depth = rng.randf_range(56.0, 80.0)
		fallen.plate_center = fallen.start + axis * fallen.plate_depth * 0.4
		if not _fallen_fits(fallen):
			continue
		var wanted := rng.randi_range(_config.breaches.x, _config.breaches.y)
		for i in 40:
			if fallen.breaches.size() >= wanted:
				break
			var at := rng.randf_range(fallen.plate_depth + 220.0, length - 180.0)
			var width := rng.randf_range(90.0, 140.0)
			var apart := true
			for breach in fallen.breaches:
				if absf(breach.x - at) < (breach.y + width) * 0.5 + 200.0:
					apart = false
			if apart:
				fallen.breaches.append(Vector2(at, width))
		fallen.appearance_seed = rng.randi()
		_data.fallen = fallen
		return


func _fallen_fits(fallen: NelvarThicketData.Fallen) -> bool:
	var normal := fallen.normal()
	var axis := fallen.axis()
	var checks: Array[Vector2] = [fallen.end + axis * 40.0, fallen.end + normal * fallen.radius,
		fallen.end - normal * fallen.radius, fallen.plate_center + normal * fallen.plate_half,
		fallen.plate_center - normal * fallen.plate_half, fallen.start - axis * fallen.plate_depth]
	for point in checks:
		# Room to walk round both ends.
		if _data.valley.signed_distance(point) < 260.0:
			return false
	for i in 21:
		var point := fallen.start.lerp(fallen.end, i / 20.0)
		if _data.valley.signed_distance(point) < fallen.radius + 200.0:
			return false
		for giant in _data.giants:
			if giant.edge_distance(point) < fallen.radius + 260.0:
				return false
		for pond in _data.ponds:
			if pond.signed_distance(point) > -(fallen.radius + 200.0):
				return false
	for point in [fallen.plate_center + normal * fallen.plate_half, fallen.plate_center - normal * fallen.plate_half]:
		for giant in _data.giants:
			if giant.edge_distance(point) < 260.0:
				return false
	var start := _data.clearings[0]
	return not fallen.covers(start.center, start.radius + 300.0) \
		and not fallen.plate_blocks(start.center, start.radius + 300.0)


## Clearings in the crowns, as far apart as they can be; small sunny windows besides.
func _clearings(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.clearings.x, _config.clearings.y)
	var candidates: Array[Vector3] = []
	for i in 420:
		var point := _random_floor_point(rng, 0.9)
		var radius := rng.randf_range(_config.clearing_radius.x, _config.clearing_radius.y)
		# Where a big one does not fit, a smaller one may.
		while radius > _config.clearing_radius.x and not _clearing_fits(point, radius):
			radius -= 40.0
		radius = maxf(radius, _config.clearing_radius.x)
		if _clearing_fits(point, radius):
			candidates.append(Vector3(point.x, point.y, radius))
	for i in wanted:
		var best := -1
		var best_distance := 0.0
		for c in candidates.size():
			var candidate := candidates[c]
			var point := Vector2(candidate.x, candidate.y)
			var nearest := INF
			for clearing in _data.clearings:
				nearest = minf(nearest, point.distance_to(clearing.center) - clearing.radius - candidate.z)
			if nearest > best_distance:
				best_distance = nearest
				best = c
		if best < 0 or best_distance < 110.0:
			break
		var clearing := NelvarEarthData.Clearing.new()
		clearing.center = Vector2(candidates[best].x, candidates[best].y)
		clearing.radius = candidates[best].z
		_data.clearings.append(clearing)
		candidates.remove_at(best)
	for i in 80:
		if _data.windows.size() >= 8:
			break
		var point := _random_floor_point(rng, 0.88)
		var radius := rng.randf_range(50.0, 110.0)
		if _data.sun_at(point) > 0.0 or _data.giant_at(point, radius + 60.0) != null:
			continue
		if _data.valley.signed_distance(point) < 200.0:
			continue
		_data.windows.append(Vector3(point.x, point.y, radius))


func _clearing_fits(point: Vector2, radius: float) -> bool:
	if _data.valley.signed_distance(point) < radius + 130.0:
		return false
	for giant in _data.giants:
		if giant.edge_distance(point) < radius + 90.0:
			return false
	for pond in _data.ponds:
		if pond.signed_distance(point) > -(radius + 120.0):
			return false
	var fallen := _data.fallen
	return fallen == null or (not fallen.covers(point, radius + 90.0) and not fallen.plate_blocks(point, radius + 90.0))


# --- Ant trails ---------------------------------------------------------------------

## Trails join the clearings: a spanning tree and a few loops, each found on a grid round
## the trunks, the ponds and the fallen giant.
func _trails(rng: RandomNumberGenerator) -> void:
	var routes := NelvarThicketRoutes.new(_data, _config.trail_half_width.y + 40.0, rng)
	var nodes: Array[Vector2] = []
	for clearing in _data.clearings:
		nodes.append(clearing.center)
	var edges: Array[Vector2i] = []
	var joined := {0: true}
	while joined.size() < nodes.size():
		var best := Vector2i(-1, -1)
		var best_length := INF
		for a: int in joined:
			for b in nodes.size():
				if joined.has(b):
					continue
				var length := nodes[a].distance_to(nodes[b])
				if length < best_length:
					best_length = length
					best = Vector2i(a, b)
		joined[best.y] = true
		edges.append(best)
	var extra: Array[Vector2i] = []
	for a in nodes.size():
		for b in range(a + 1, nodes.size()):
			if not edges.has(Vector2i(a, b)) and not edges.has(Vector2i(b, a)):
				extra.append(Vector2i(a, b))
	extra.sort_custom(func(p: Vector2i, q: Vector2i) -> bool:
		return nodes[p.x].distance_to(nodes[p.y]) < nodes[q.x].distance_to(nodes[q.y]))
	var loops := rng.randi_range(_config.extra_trails.x, _config.extra_trails.y)
	var added := 0
	for edge in extra:
		if added >= loops:
			break
		if _clear_angle(edge, edges, nodes):
			edges.append(edge)
			added += 1
	for edge in edges:
		var points := routes.route(nodes[edge.x], nodes[edge.y])
		if points.size() < 2:
			push_warning("Thicket seed %d: no way for a trail between clearings %d and %d" % [
				_data.world_seed, edge.x, edge.y])
			continue
		var trail := NelvarTrail.new()
		trail.half_width = rng.randf_range(_config.trail_half_width.x, _config.trail_half_width.y)
		trail.points = points
		_data.trails.append(trail)


func _clear_angle(edge: Vector2i, edges: Array[Vector2i], nodes: Array[Vector2]) -> bool:
	for end: int in [edge.x, edge.y]:
		var other: int = edge.y if end == edge.x else edge.x
		var direction := nodes[end].direction_to(nodes[other])
		for existing in edges:
			if existing.x != end and existing.y != end:
				continue
			var far: int = existing.y if existing.x == end else existing.x
			if absf(direction.angle_to(nodes[end].direction_to(nodes[far]))) < deg_to_rad(45.0):
				return false
	return true


# --- Things on the placement grid ---------------------------------------------------------

func _add_item(kind: int, point: Vector2, radius: float, solid: bool, low: bool, rng: RandomNumberGenerator,
		variant: int = 0, accent: bool = false, size: Vector2 = Vector2.ZERO) -> NelvarThicketData.Item:
	var item := NelvarThicketData.Item.new()
	item.kind = kind
	item.position = point
	item.radius = radius
	item.solid = solid
	item.low = low
	item.variant = variant
	item.accent = accent
	item.size = size
	item.appearance_seed = rng.randi()
	_data.things.append(item)
	var cell := Vector2i((point / GRID).floor())
	if not _grid.has(cell):
		_grid[cell] = []
	_grid[cell].append(item)
	return item


func _nearby(point: Vector2, reach: float) -> Array:
	var result := []
	var from := Vector2i(((point - Vector2.ONE * reach) / GRID).floor())
	var to := Vector2i(((point + Vector2.ONE * reach) / GRID).floor())
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			result.append_array(_grid.get(Vector2i(x, y), []))
	return result
