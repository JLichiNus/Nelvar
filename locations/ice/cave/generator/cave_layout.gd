class_name NelvarCaveLayout
extends RefCounted
## The first stages of the ice cave's generator and the state every later stage shares
## (the config, the data being built, a seeded generator per stage): the halls (cold
## arenas, sunny halls, dark halls), the passages between them — a spanning tree of the
## Delaunay triangulation of the halls plus a share of its other edges, winding, with
## slits — the grottos at the ends of dead ends, the niches beside the passages, the ice
## pillars; and, once the walls are carved (NelvarCaveCarver), the zones: the sunny spots
## and their snow, the icy passages and the start.
##
## The bottom of the generator's chain of stages: NelvarCaveLayout → NelvarCaveDropStage
## → NelvarCaveWaterStage → NelvarCaveThingStage → NelvarCaveGenerator.

const Kind = NelvarIceData.Kind
const Zone = NelvarCaveData.Zone
const Pool = NelvarCaveData.Pool
const Crystal = NelvarCaveData.Crystal
const PIXEL := NelvarIceData.PIXEL

var _config: NelvarCaveConfig
var _data: NelvarCaveData


func _rng(stage: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:cave:%s" % [_data.world_seed, stage]).hash()
	return rng


## Slow bends: harmonic k gets a share of `depth` falling with k; the sum stays below
## `limit`, so the shape never pinches.
static func bend(shape: NelvarRadial, rng: RandomNumberGenerator, depth: float, limit: float) -> void:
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


static func radial(center: Vector2, axes: Vector2, rng: RandomNumberGenerator, depth: float,
		limit: float) -> NelvarRadial:
	var shape := NelvarRadial.new()
	shape.center = center
	shape.axes = axes
	bend(shape, rng, depth, limit)
	return shape


# --- Halls ---------------------------------------------------------------------------

## The cold arenas first (the biggest), then the sunny halls, then the dark ones; each at
## the best of a dozen tries: the one whose room to its neighbours comes nearest a
## passage's length, so the halls fill the cave evenly.
func _halls(rng: RandomNumberGenerator) -> void:
	var plan: Array[Array] = []
	for i in rng.randi_range(_config.cold_halls.x, _config.cold_halls.y):
		plan.append([Zone.COLD, _config.cold_radius, i < _config.cold_halls.x])
	for i in rng.randi_range(_config.sunny_halls.x, _config.sunny_halls.y):
		plan.append([Zone.SUNNY, _config.sunny_radius, i < _config.sunny_halls.x])
	for i in rng.randi_range(_config.plain_halls.x, _config.plain_halls.y):
		plan.append([Zone.DARK, _config.plain_radius, i < _config.plain_halls.x])
	for entry in plan:
		_place_hall(rng, entry[0], entry[1], entry[2], _config.hall_gap)


func _place_hall(rng: RandomNumberGenerator, zone: Zone, radii: Vector2, needed: bool, gap: float) -> bool:
	var inner := _data.bounds.grow(-_config.margin)
	for round_index in (6 if needed else 2):
		var shrink := 1.0 - 0.16 * round_index
		var best: NelvarRadial = null
		var best_room := -INF
		for attempt in 14:
			var radius := lerpf(radii.x, radii.y, rng.randf() * maxf(shrink, 0.0))
			var axes := Vector2(radius, radius * rng.randf_range(0.74, 0.94))
			if rng.randf() < 0.4:
				axes = Vector2(axes.y, axes.x)
			var shape := radial(Vector2.ZERO, axes, rng, _config.hall_wobble, 0.2)
			var reach := shape.reach()
			var box := inner.grow(-reach)
			if box.size.x <= 0.0 or box.size.y <= 0.0:
				continue
			shape.center = box.position + Vector2(rng.randf(), rng.randf()) * box.size
			var room := INF
			for hall in _data.halls:
				# _between() is at least the distance less both reaches (radius_at() never
				# passes reach()): a hall that far off cannot lower the room.
				if shape.center.distance_to(hall.shape.center) - reach - hall.shape.reach() - 1.0 >= room:
					continue
				room = minf(room, _between(shape, hall.shape))
			if room < gap:
				continue
			var score := -absf(room - gap - 160.0) if room < INF else rng.randf()
			if score > best_room:
				best_room = score
				best = shape
		if best != null:
			var hall := NelvarCaveData.Hall.new()
			hall.shape = best
			hall.zone = zone
			_data.halls.append(hall)
			return true
	return false


# --- The graph of passages ---------------------------------------------------------

## A spanning tree of the Delaunay triangulation of the main halls plus a share of its
## other edges; edges that would graze a third hall are left out; every main hall gets at
## least two ways out.
func _graph(rng: RandomNumberGenerator) -> void:
	var centers := PackedVector2Array()
	for hall in _data.halls:
		centers.append(hall.shape.center)
	var edges := {}
	if centers.size() >= 3:
		var triangles := Geometry2D.triangulate_delaunay(centers)
		for t in range(0, triangles.size(), 3):
			for k in 3:
				var a := triangles[t + k]
				var b := triangles[t + (k + 1) % 3]
				edges[Vector2i(mini(a, b), maxi(a, b))] = true
	else:
		for a in centers.size():
			for b in range(a + 1, centers.size()):
				edges[Vector2i(a, b)] = true
	var valid: Array[Vector2i] = []
	var grazing: Array[Vector2i] = []
	for edge: Vector2i in edges:
		if _edge_clear(edge.x, edge.y):
			valid.append(edge)
		else:
			grazing.append(edge)
	var by_length := func(p: Vector2i, q: Vector2i) -> bool:
		return _edge_length(p) < _edge_length(q)
	valid.sort_custom(by_length)
	grazing.sort_custom(by_length)
	# Kruskal's spanning tree, over the grazing edges only where the clear ones fail.
	var parent: Array[int] = []
	for i in centers.size():
		parent.append(i)
	var chosen: Array[Vector2i] = []
	for edge in valid + grazing:
		var ra := _root(parent, edge.x)
		var rb := _root(parent, edge.y)
		if ra != rb:
			parent[ra] = rb
			chosen.append(edge)
	var rest: Array[Vector2i] = []
	for edge in valid:
		if not chosen.has(edge):
			rest.append(edge)
	# Loops: a share of the rest, the shorter ones likelier.
	var share := rng.randf_range(_config.extra_passages.x, _config.extra_passages.y)
	var wanted := roundi(rest.size() * share)
	var weighted: Array[Array] = []
	for edge in rest:
		weighted.append([_edge_length(edge) * rng.randf_range(0.7, 1.4), edge])
	weighted.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	for i in mini(wanted, weighted.size()):
		chosen.append(weighted[i][1])
		rest.erase(weighted[i][1])
	# Two ways out of every hall.
	for h in centers.size():
		if _degree(chosen, h) >= 2:
			continue
		for edge in rest:
			if edge.x == h or edge.y == h:
				chosen.append(edge)
				rest.erase(edge)
				break
	for edge in chosen:
		_add_passage(rng, edge.x, edge.y)


func _root(parent: Array[int], i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


func _degree(edges: Array[Vector2i], h: int) -> int:
	var total := 0
	for edge in edges:
		if edge.x == h or edge.y == h:
			total += 1
	return total


## Ice between the two halls' edges along the straight line.
func _edge_length(edge: Vector2i) -> float:
	return _between(_data.halls[edge.x].shape, _data.halls[edge.y].shape)


## Ice between two outlines along the line joining their centres (a little less to the
## sides: their bends).
static func _between(a: NelvarRadial, b: NelvarRadial) -> float:
	var angle := a.center.angle_to_point(b.center)
	var straight := a.center.distance_to(b.center) - a.radius_at(angle) - b.radius_at(angle + PI)
	var side := a.center.distance_to(b.center) - maxf(a.radius_at(angle + 0.3), a.radius_at(angle - 0.3)) \
		- maxf(b.radius_at(angle + PI + 0.3), b.radius_at(angle + PI - 0.3))
	return minf(straight, side + 40.0)


## The straight way between two halls keeps clear of every other hall.
func _edge_clear(a: int, b: int) -> bool:
	var from := _data.halls[a].shape.center
	var to := _data.halls[b].shape.center
	for h in _data.halls.size():
		if h == a or h == b:
			continue
		var shape := _data.halls[h].shape
		var closest := Geometry2D.get_closest_point_to_segment(shape.center, from, to)
		if shape.signed_distance(closest) > -(_config.passage_half_width.y + 70.0):
			return false
	return true


## A winding passage from hall a to hall b: it starts and ends well inside them, bends,
## keeps off the other halls, and its width wanders, now and then narrowing to a slit.
func _add_passage(rng: RandomNumberGenerator, a: int, b: int, slit_ok: bool = true) -> NelvarCaveData.Passage:
	var from_shape := _data.halls[a].shape
	var to_shape := _data.halls[b].shape
	var direction := from_shape.center.direction_to(to_shape.center)
	var start := from_shape.center + direction * from_shape.radius_at(direction.angle()) * 0.55
	var end := to_shape.center - direction * to_shape.radius_at((-direction).angle()) * 0.55
	var passage := NelvarCaveData.Passage.new()
	passage.from = a
	passage.to = b
	passage.points = _wind(rng, start, end, [a, b])
	passage.measure()
	var total := passage.length()
	var base := rng.randf_range(_config.passage_half_width.x, _config.passage_half_width.y)
	var salt := rng.randi() & 0xffff
	var slit := Vector2(-1.0, 0.0)
	if slit_ok and total > 420.0 and rng.randf() < _config.slit_chance:
		slit = Vector2(total * rng.randf_range(0.35, 0.65), rng.randf_range(40.0, 80.0))
	passage.half_widths.resize(passage.points.size())
	for i in passage.points.size():
		var along := passage.lengths[i]
		var wander := NelvarPixelArt.value_noise(along * 0.005, 0.5, salt)
		var half := clampf(base * (0.72 + 0.56 * wander), _config.passage_half_width.x, _config.passage_half_width.y)
		if slit.x >= 0.0:
			var off := absf(along - slit.x)
			half = lerpf(_config.slit_half_width, half, smoothstep(slit.y, slit.y + 70.0, off))
		passage.half_widths[i] = half
	_data.passages.append(passage)
	_data.halls[a].exits.append(_data.passages.size() - 1)
	_data.halls[b].exits.append(_data.passages.size() - 1)
	return passage


## A bending line from a to b that keeps off the halls but `own`.
func _wind(rng: RandomNumberGenerator, a: Vector2, b: Vector2, own: Array) -> PackedVector2Array:
	var length := a.distance_to(b)
	var count := maxi(4, int(length / 55.0))
	var normal := a.direction_to(b).orthogonal()
	var amplitude := minf(length * 0.16, 150.0) * rng.randf_range(0.35, 1.0)
	var waves := rng.randf_range(0.8, 2.3)
	var phase := rng.randf() * TAU
	var jitter := rng.randf_range(10.0, 26.0)
	var salt := rng.randi() & 0xffff
	var points: Array[Vector2] = []
	for i in count + 1:
		var t := float(i) / count
		var wave := sin(PI * t) * (sin(phase + t * PI * waves) * amplitude
			+ (NelvarPixelArt.value_noise(t * 6.0, 1.5, salt) - 0.5) * 2.0 * jitter)
		points.append(a.lerp(b, t) + normal * wave)
	var keep := _config.passage_half_width.y + 60.0
	var centers := PackedVector2Array()
	var reaches := PackedFloat64Array()
	for hall in _data.halls:
		centers.append(hall.shape.center)
		reaches.append(hall.shape.reach())
	for iteration in 6:
		for i in range(1, points.size() - 1):
			var p := points[i]
			for h in _data.halls.size():
				if own.has(h):
					continue
				# signed_distance() is at most reach() less the distance from the centre.
				if p.distance_to(centers[h]) - reaches[h] > keep + 1.0:
					continue
				var shape := _data.halls[h].shape
				var depth := shape.signed_distance(p)
				if depth > -keep:
					p += shape.center.direction_to(p) * (depth + keep)
			var inner := _data.bounds.grow(-_config.margin - keep)
			points[i] = p.clamp(inner.position, inner.end)
		var smooth: Array[Vector2] = points.duplicate()
		for i in range(1, points.size() - 1):
			smooth[i] = points[i - 1] * 0.25 + points[i] * 0.5 + points[i + 1] * 0.25
		points = smooth
	for pass_index in 2:
		var cut: Array[Vector2] = [points[0]]
		for i in points.size() - 1:
			cut.append(points[i].lerp(points[i + 1], 0.25))
			cut.append(points[i].lerp(points[i + 1], 0.75))
		cut.append(points[points.size() - 1])
		points = cut
	return PackedVector2Array(points)


## Grottos at the ends of dead ends: small halls hung on one passage from the nearest
## main hall, clear of the other halls and passages.
func _grottos(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.grottos.x, _config.grottos.y)
	var placed := 0
	var inner := _data.bounds.grow(-_config.margin)
	# Each hall's centre and reach, kept beside the halls as grottos come and go.
	var centers := PackedVector2Array()
	var reaches := PackedFloat64Array()
	for hall in _data.halls:
		centers.append(hall.shape.center)
		reaches.append(hall.shape.reach())
	for attempt in 1200:
		if placed >= wanted:
			break
		var radius := rng.randf_range(_config.grotto_radius.x, _config.grotto_radius.y)
		var shape := radial(Vector2.ZERO, Vector2(radius, radius * rng.randf_range(0.78, 0.95)), rng, 0.12, 0.2)
		var own := shape.reach()
		var box := inner.grow(-own)
		shape.center = box.position + Vector2(rng.randf(), rng.randf()) * box.size
		var nearest := -1
		var nearest_gap := INF
		var fits := true
		for h in _data.halls.size():
			# radius_at() never passes reach(), so _between() is at least the distance less
			# both reaches: a hall farther than 680 off is neither too near nor a host.
			if shape.center.distance_to(centers[h]) - own - reaches[h] > 681.0:
				continue
			var other := _data.halls[h].shape
			var gap := _between(shape, other)
			if gap < 140.0:
				fits = false
				break
			# On a map with Тайник no grotto hangs on a sunny hall: a new way out of one could
			# move the start (_cache_grotto() measures from where it will be).
			if _data.halls[h].is_main() and gap < nearest_gap \
					and not (_data.cache_hall >= 0 and _data.halls[h].zone == Zone.SUNNY):
				nearest_gap = gap
				nearest = h
		if not fits or nearest < 0 or nearest_gap > 680.0:
			continue
		var host := _data.halls[nearest].shape
		var straight := [host.center, shape.center]
		var clear := true
		for h in _data.halls.size():
			if h == nearest:
				continue
			var other := _data.halls[h].shape
			var closest := Geometry2D.get_closest_point_to_segment(other.center, straight[0], straight[1])
			if other.signed_distance(closest) > -(_config.passage_half_width.y + 90.0):
				clear = false
		if not clear:
			continue
		var way_from := host.center.lerp(shape.center, 0.35)
		var way := Rect2(way_from, Vector2.ZERO).expand(shape.center)
		for passage in _data.passages:
			var limit := passage.widest() + _config.passage_half_width.y + 70.0
			# Farther than its box, the line is farther than the limit.
			if not _points_box(passage.points).grow(limit + 1.0).intersects(way, true):
				continue
			if _polyline_gap(passage, way_from, shape.center) < limit:
				clear = false
				break
		if not clear:
			continue
		var grotto := NelvarCaveData.Hall.new()
		grotto.shape = shape
		grotto.zone = Zone.GROTTO
		_data.halls.append(grotto)
		centers.append(shape.center)
		reaches.append(own)
		var passage := _add_passage(rng, nearest, _data.halls.size() - 1, false)
		# The way in stays narrow-ish and never touches another passage.
		var touching := false
		for other in _data.passages:
			if other == passage:
				continue
			var limit := other.widest() + passage.widest() + 60.0
			var near := _points_box(other.points).grow(limit + 1.0)
			for i in range(passage.points.size() / 3, passage.points.size()):
				if near.has_point(passage.points[i]) and NelvarTrail.polyline_distance(other.points,
						passage.points[i]) < limit:
					touching = true
					break
			if touching:
				break
		if touching:
			_data.passages.pop_back()
			_data.halls[nearest].exits.pop_back()
			_data.halls.pop_back()
			centers.resize(centers.size() - 1)
			reaches.resize(reaches.size() - 1)
			continue
		placed += 1


## Тайник's grotto: the smallest share of cache_axes it is made at, and how much further
## than cache_start_distance its middle keeps from the start hall's.
const CACHE_SHRINK := 0.85
const CACHE_START_SPARE := 100.0
## The hall it hangs on lies no further north than this (the way's heading, y).
const CACHE_NORTH := -0.2


## Тайник's grotto (GDD §3.9; only on a map that has one): wider than tall, its north face
## flattened, so two hides fit side by side at its foot; hung like a grotto on one passage
## from the nearest main hall that is no sunny one and not to the north of it (the way would
## cut its north face), clear of the other halls and passages, its middle at least
## cache_start_distance and a little more from the middle of the hall the start will be in
## (_start_hall(): no way out is added to a sunny hall after this, so it stays; the last
## stage measures from the start itself). Before the grottos, so it has the first pick of
## the room; later tries make it a little smaller (no less than CACHE_SHRINK). Sets
## _data.cache_hall; none fits: none, and no Тайник.
func _cache_grotto(rng: RandomNumberGenerator) -> void:
	var start := _start_hall()
	if start < 0:
		return
	var start_at := _data.halls[start].shape.center
	var inner := _data.bounds.grow(-_config.margin)
	var tries := 900
	for attempt in tries:
		var shape := NelvarRadial.new()
		shape.axes = _config.cache_axes * rng.randf_range(0.95, 1.05) * lerpf(1.0, CACHE_SHRINK, float(attempt) / tries)
		shape.amplitudes.resize(NelvarRadial.HARMONICS)
		shape.phases.resize(NelvarRadial.HARMONICS)
		# k = 4 against the axes: the sides flattened, the corners full.
		shape.amplitudes[2] = _config.cache_square
		shape.phases[2] = PI
		# A little unevenness from k = 6 up, too slight to bend the north face.
		for i in range(4, NelvarRadial.HARMONICS):
			shape.amplitudes[i] = rng.randf_range(0.0, 0.01)
			shape.phases[i] = rng.randf() * TAU
		var own := shape.reach()
		var box := inner.grow(-own)
		if box.size.x <= 0.0 or box.size.y <= 0.0:
			return
		shape.center = box.position + Vector2(rng.randf(), rng.randf()) * box.size
		if shape.center.distance_to(start_at) < _config.cache_start_distance + CACHE_START_SPARE:
			continue
		var nearest := -1
		var nearest_gap := INF
		var fits := true
		for h in _data.halls.size():
			var other := _data.halls[h].shape
			if shape.center.distance_to(other.center) - own - other.reach() > 681.0:
				continue
			var gap := _between(shape, other)
			if gap < 140.0:
				fits = false
				break
			# The way in comes from below or the side: from above it would cut the north face.
			if _data.halls[h].is_main() and _data.halls[h].zone != Zone.SUNNY and gap < nearest_gap \
					and shape.center.direction_to(other.center).y > CACHE_NORTH:
				nearest_gap = gap
				nearest = h
		if not fits or nearest < 0 or nearest_gap > 680.0:
			continue
		var host := _data.halls[nearest].shape
		var clear := true
		for h in _data.halls.size():
			if h == nearest:
				continue
			var other := _data.halls[h].shape
			var closest := Geometry2D.get_closest_point_to_segment(other.center, host.center, shape.center)
			if other.signed_distance(closest) > -(_config.passage_half_width.y + 90.0):
				clear = false
				break
		if not clear:
			continue
		var way_from := host.center.lerp(shape.center, 0.35)
		var way := Rect2(way_from, Vector2.ZERO).expand(shape.center)
		for passage in _data.passages:
			var limit := passage.widest() + _config.passage_half_width.y + 70.0
			if _points_box(passage.points).grow(limit + 1.0).intersects(way, true) \
					and _polyline_gap(passage, way_from, shape.center) < limit:
				clear = false
				break
		if not clear:
			continue
		var grotto := NelvarCaveData.Hall.new()
		grotto.shape = shape
		grotto.zone = Zone.GROTTO
		_data.halls.append(grotto)
		var passage := _add_passage(rng, nearest, _data.halls.size() - 1, false)
		var touching := false
		for other in _data.passages:
			if other == passage:
				continue
			var limit := other.widest() + passage.widest() + 60.0
			var near := _points_box(other.points).grow(limit + 1.0)
			for i in range(passage.points.size() / 3, passage.points.size()):
				if near.has_point(passage.points[i]) and NelvarTrail.polyline_distance(other.points,
						passage.points[i]) < limit:
					touching = true
					break
			if touching:
				break
		if touching:
			_data.passages.pop_back()
			_data.halls[nearest].exits.pop_back()
			_data.halls.pop_back()
			continue
		_data.cache_hall = _data.halls.size() - 1
		return
	push_warning("Ice cave %d: no place for Тайник's grotto" % _data.world_seed)


## The hall the start will be in (_start(), before the zones): the sunny hall with the way
## out heading most to the north; -1 with no sunny hall.
func _start_hall() -> int:
	var best := -1
	var best_north := INF
	for h in _data.halls.size():
		var hall := _data.halls[h]
		if hall.zone != Zone.SUNNY:
			continue
		var north := INF
		for exit in hall.exits:
			var passage := _data.passages[exit]
			var mouth := passage.point_at(passage.length() * (0.22 if passage.from == h else 0.78))
			north = minf(north, hall.shape.center.direction_to(mouth).y)
		if north < best_north:
			best_north = north
			best = h
	return best


## The box of a line's points.
static func _points_box(points: PackedVector2Array) -> Rect2:
	var low := points[0]
	var high := points[0]
	for point in points:
		low = low.min(point)
		high = high.max(point)
	return Rect2(low, high - low)


## Shortest distance between a passage's centre line and the segment a-b.
func _polyline_gap(passage: NelvarCaveData.Passage, a: Vector2, b: Vector2) -> float:
	var best := INF
	for i in passage.points.size() - 1:
		var p := Geometry2D.get_closest_points_between_segments(a, b, passage.points[i], passage.points[i + 1])
		best = minf(best, p[0].distance_to(p[1]))
	return best


## Niches and pockets beside the passages (things stand in them, the way stays free).
func _niches(rng: RandomNumberGenerator) -> void:
	for passage in _data.passages:
		var total := passage.length()
		for i in rng.randi_range(_config.niches.x, _config.niches.y):
			var along := total * rng.randf_range(0.25, 0.75)
			var point := passage.point_at(along)
			if _data.halls[passage.from].shape.signed_distance(point) > -60.0 \
					or _data.halls[passage.to].shape.signed_distance(point) > -60.0:
				continue
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var radius := rng.randf_range(40.0, 72.0)
			var normal := passage.direction_at(along).orthogonal() * side
			var center := point + normal * (passage.half_width_at(along) + radius * 0.35)
			passage.niches.append(radial(center, Vector2(radius, radius * rng.randf_range(0.7, 0.95)), rng, 0.14, 0.22))


## Ice pillars in the big halls: off the middle, the ways in and each other.
func _columns(rng: RandomNumberGenerator) -> void:
	for hall in _data.halls:
		var small := minf(hall.shape.axes.x, hall.shape.axes.y)
		var wanted := 0
		if hall.zone == Zone.COLD:
			wanted = rng.randi_range(_config.columns.x, _config.columns.y)
		elif hall.zone == Zone.DARK and small > 260.0:
			wanted = rng.randi_range(0, 2)
		for attempt in wanted * 20:
			if hall.columns.size() >= wanted:
				break
			var radius := rng.randf_range(_config.column_radius.x, _config.column_radius.y) * clampf(small / 450.0, 0.6, 1.0)
			var angle := rng.randf() * TAU
			var center := hall.shape.point_at(angle, 0.0).lerp(hall.shape.center, 1.0 - rng.randf_range(0.42, 0.76))
			if hall.shape.signed_distance(center) < radius + 110.0:
				continue
			var free := true
			for exit in hall.exits:
				var passage := _data.passages[exit]
				if NelvarTrail.polyline_distance(passage.points, center) < passage.widest() + radius + 80.0:
					free = false
			for other in hall.columns:
				if center.distance_to(other.center) < radius + other.reach() + 140.0:
					free = false
			if free:
				hall.columns.append(radial(center, Vector2(radius, radius * rng.randf_range(0.72, 0.95)), rng, 0.14, 0.22))



# --- Zones and the start ---------------------------------------------------------------

## The sunny spots (snow round them and into the passages), the icy passages, and the
## start: a sunny hall with a way out to the north, on its snow.
func _zones(rng: RandomNumberGenerator) -> void:
	for h in _data.halls.size():
		var hall := _data.halls[h]
		if hall.zone != Zone.SUNNY:
			continue
		var small := minf(hall.shape.axes.x, hall.shape.axes.y)
		var skylight := NelvarCaveData.Skylight.new()
		skylight.hall = h
		var radius := minf(rng.randf_range(_config.skylight_radius.x, _config.skylight_radius.y), small * 0.78)
		var center := hall.shape.center + Vector2.from_angle(rng.randf() * TAU) * small * rng.randf_range(0.0, 0.18)
		skylight.spot = radial(center, Vector2(radius, radius * rng.randf_range(0.74, 0.94)), rng, 0.12, 0.2)
		skylight.reach = rng.randf_range(_config.snow_reach.x, _config.snow_reach.y)
		_data.skylights.append(skylight)
		for exit in hall.exits:
			_tongue(rng, _data.passages[exit], h)
	# Icy passages: between dark or cold halls.
	var candidates: Array[int] = []
	for p in _data.passages.size():
		var passage := _data.passages[p]
		var ends := [_data.halls[passage.from].zone, _data.halls[passage.to].zone]
		if not ends.has(Zone.SUNNY) and not ends.has(Zone.GROTTO) and passage.length() > 300.0:
			candidates.append(p)
	for i in candidates.size():
		var j := rng.randi_range(i, candidates.size() - 1)
		var swap := candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = swap
	for i in mini(rng.randi_range(_config.icy_passages.x, _config.icy_passages.y), candidates.size()):
		_data.passages[candidates[i]].icy = true
	_start(rng)


## Snow running from a sunny hall into one of its passages, tapering.
func _tongue(rng: RandomNumberGenerator, passage: NelvarCaveData.Passage, hall: int) -> void:
	var total := passage.length()
	var shape := _data.halls[hall].shape
	var forward := passage.from == hall
	var edge := -1.0
	var along := 0.0
	while along <= total:
		var at := along if forward else total - along
		if shape.signed_distance(passage.point_at(at)) < 0.0:
			edge = along
			break
		along += 10.0
	if edge < 0.0:
		return
	var reach := rng.randf_range(_config.snow_tongue.x, _config.snow_tongue.y)
	var tongue := NelvarCaveData.Tongue.new()
	var from := maxf(0.0, edge - 60.0)
	var to := minf(total, edge + reach)
	var step := 0.0
	while true:
		var t := minf(from + step, to)
		var at := t if forward else total - t
		tongue.points.append(passage.point_at(at))
		var fade := 1.0 - smoothstep(edge, to, t)
		tongue.half_widths.append(passage.half_width_at(at) * (0.25 + 0.7 * fade))
		if t >= to:
			break
		step += 20.0
	if tongue.points.size() >= 2:
		tongue.measure()
		_data.tongues.append(tongue)


func _start(_unused_rng: RandomNumberGenerator) -> void:
	var best := -1
	var best_north := INF
	for s in _data.skylights.size():
		var lit_hall := _data.halls[_data.skylights[s].hall]
		var north := INF
		for exit in lit_hall.exits:
			var passage := _data.passages[exit]
			var mouth := passage.point_at(passage.length() * (0.22 if passage.from == _data.skylights[s].hall else 0.78))
			var heading := lit_hall.shape.center.direction_to(mouth)
			north = minf(north, heading.y)
		if north < best_north:
			best_north = north
			best = s
	var skylight := _data.skylights[maxi(best, 0)]
	_data.start_hall = skylight.hall
	var hall := _data.halls[skylight.hall]
	var spot := skylight.spot
	var options: Array[Vector2] = [spot.center + Vector2(0.0, spot.axes.y * 0.25), spot.center,
		hall.shape.center + Vector2(0.0, hall.shape.axes.y * 0.2), hall.shape.center]
	for option in options:
		if _data.wall_depth(option) < -90.0:
			_data.spawn_position = option
			return
	_data.spawn_position = hall.shape.center

