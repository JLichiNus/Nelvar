class_name NelvarWorldGenerator
extends RefCounted
## Bounded deterministic pipeline: layout -> shores -> wind links -> chunks -> borders ->
## the Sky Jelly's lair.

const LAYOUT_ATTEMPTS := 16
const PLACEMENT_SAMPLES := 180
const SHORE_ENVELOPE := 1.17
const GEOMETRY_EPSILON := 0.01
## Edge pieces shorter than this (cut by the chunk grid) are numerical slivers.
const MIN_BORDER_LENGTH := 0.5
## A link's current (NelvarWindCurrent): along the line between the islands' middles, bowed
## aside by BOW of its length (within BOW_LIMIT), from LANDING_IN in from the one shore to
## LANDING_IN in from the other: its ends, where it sets one down, LANDING_ROOM clear of the
## shore; a point every FLOW_STEP. Its mouths lie on it MOUTH_IN in from each shore, MOUTH_ROOM
## clear of it. Two mouths of an island at least MOUTH_APART apart, a mouth this far from
## another link's landing.
const MOUTH_IN := 30.0
const MOUTH_ROOM := 18.0
const BOW := 0.08
const BOW_LIMIT := Vector2(16.0, 70.0)
const LANDING_IN := 110.0
const LANDING_ROOM := 56.0
const FLOW_STEP := 24.0
const MOUTH_APART := 220.0
const MOUTH_LANDING := 110.0
## The Sky Jelly's clearing: no shore this near its middle, looked for on a grid this fine;
## its island is wanted this far from the start.
const LAIR_RADIUS := 240.0
const LAIR_STEP := 40.0
const LAIR_FAR := 1400.0


func generate(config: NelvarWorldConfig, world_seed: int) -> NelvarWorldData:
	var error := config.validation_error()
	if not error.is_empty():
		push_error(error)
		return null
	for attempt in LAYOUT_ATTEMPTS:
		var data := NelvarWorldData.new()
		data.world_seed = world_seed
		var rng := _rng(world_seed, "layout:%d" % attempt)
		if not _place_islands(data, config, rng):
			continue
		_shape_islands(data, config, _rng(world_seed, "shores:%d" % attempt))
		if not _connect_islands(data, config):
			continue
		rebuild(data, config)
		data.spawn_position = data.islands[0].center
		if data.has_clearance(data.spawn_position, config.character_width):
			_jelly_lair(data, _rng(world_seed, "lair"))
			return data
	push_error("Unable to build a connected map for seed %d." % world_seed)
	return null


## The chunks and the borders anew from the islands (after Тайник added its upper island:
## NelvarIslandsCacheStage).
func rebuild(data: NelvarWorldData, config: NelvarWorldConfig) -> void:
	data.leaves.clear()
	data.borders.clear()
	var island_ids: Array[int] = []
	for island in data.islands:
		island_ids.append(island.id)
		data.bounds = island.bounds if island.id == 0 else data.bounds.merge(island.bounds)
	var extent := Vector2.ONE * config.world_size
	data.root = _build_chunk(data, config, Rect2(-extent * 0.5, extent), 0, island_ids)
	_build_borders(data, config)


## A shore of lobes round `center` (as the islands' own), `vertices` points.
static func shore(center: Vector2, radius: float, vertices: int, rng: RandomNumberGenerator,
		stretch: Vector2) -> PackedVector2Array:
	var phases := Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
	var polygon := PackedVector2Array()
	for i in vertices:
		var angle := TAU * float(i) / vertices
		# Broad lobes, smaller bays, then fine shoreline detail.
		var factor := 1.0 + 0.085 * sin(angle * 3.0 + phases.x)
		factor += 0.045 * sin(angle * 7.0 + phases.y)
		factor += 0.018 * sin(angle * 13.0 + phases.z)
		polygon.append(center + Vector2.from_angle(angle) * radius * factor * stretch)
	return polygon


static func polygon_bounds(polygon: PackedVector2Array) -> Rect2:
	var rect := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon:
		rect = rect.expand(point)
	return rect


## The Sky Jelly's lair: a large island other than the start's, one past LAIR_FAR first (the
## large islands lie ~1900–2200 off as a rule, so nearly all are), then the most links away
## from it, then the farthest; on it the point nearest its middle
## with LAIR_RADIUS of firm ground all round. None fits: no lair, a warning (no mini-boss then).
func _jelly_lair(data: NelvarWorldData, rng: RandomNumberGenerator) -> void:
	var start := data.islands[0]
	var ranked: Array[Array] = []
	for island in data.islands:
		if not island.large or island.id == start.id:
			continue
		var distance := island.center.distance_to(data.spawn_position)
		ranked.append([1 if distance >= LAIR_FAR else 0, _hop_distance(start.id, island.id, data), distance, island])
	ranked.sort_custom(func(a: Array, b: Array) -> bool:
		if a[0] != b[0]:
			return a[0] > b[0]
		if a[1] != b[1]:
			return a[1] > b[1]
		return a[2] > b[2])
	for entry in ranked:
		var island: NelvarWorldData.Island = entry[3]
		var clearing := _clearing(data, island)
		if not clearing.is_finite():
			continue
		var lair := NelvarWorldData.JellyLair.new()
		lair.island_id = island.id
		lair.clearing = clearing
		lair.radius = LAIR_RADIUS
		lair.appearance_seed = int(rng.randi())
		data.jelly_lair = lair
		return
	push_warning("Islands %d: no room for the Sky Jelly's lair, no mini-boss" % data.world_seed)


## The point of the island nearest its middle with LAIR_RADIUS of firm ground round it
## (a grid of LAIR_STEP), or INF.
func _clearing(data: NelvarWorldData, island: NelvarWorldData.Island) -> Vector2:
	var best := Vector2.INF
	var best_distance := INF
	var from := (island.bounds.position / LAIR_STEP).ceil() * LAIR_STEP
	var y := from.y
	while y <= island.bounds.end.y:
		var x := from.x
		while x <= island.bounds.end.x:
			var point := Vector2(x, y)
			var distance := point.distance_squared_to(island.center)
			if distance < best_distance and data.island_at(point) == island.id \
					and data.nearest_border(point, LAIR_RADIUS) == Vector2.INF:
				best = point
				best_distance = distance
			x += LAIR_STEP
		y += LAIR_STEP
	return best


func _rng(world_seed: int, stage: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:%s" % [world_seed, stage]).hash()
	return rng


func _place_islands(data: NelvarWorldData, config: NelvarWorldConfig,
		rng: RandomNumberGenerator) -> bool:
	var large_count := rng.randi_range(config.large_count_min, config.large_count_max)
	var small_count := rng.randi_range(config.small_count_min, config.small_count_max)
	for id in large_count + small_count:
		var island := NelvarWorldData.Island.new()
		island.id = id
		island.large = id < large_count
		var radius_range := config.large_radius if island.large else config.small_radius
		island.radius = rng.randf_range(radius_range.x, radius_range.y)
		if id == 0:
			island.center = Vector2.ZERO
		else:
			var best_score := INF
			for sample in PLACEMENT_SAMPLES:
				var parent := data.islands[rng.randi_range(0, data.islands.size() - 1)]
				var distance := (parent.radius + island.radius) * SHORE_ENVELOPE
				distance += rng.randf_range(config.island_gap.x, config.island_gap.y)
				var candidate := parent.center + Vector2.from_angle(rng.randf() * TAU) * distance
				if not _position_fits(candidate, island.radius, data, config):
					continue
				# Compact composition with variation, rather than a long chain.
				var score := candidate.length() + rng.randf_range(0.0, 240.0)
				if score < best_score:
					best_score = score
					island.center = candidate
			if best_score == INF:
				return false
		data.islands.append(island)
	return true


func _position_fits(center: Vector2, radius: float, data: NelvarWorldData,
		config: NelvarWorldConfig) -> bool:
	var edge := config.world_size * 0.5 - radius * SHORE_ENVELOPE - 128.0
	if absf(center.x) > edge or absf(center.y) > edge:
		return false
	for other in data.islands:
		var clearance := (radius + other.radius) * SHORE_ENVELOPE + config.island_gap.x
		if center.distance_to(other.center) < clearance:
			return false
	return true


func _shape_islands(data: NelvarWorldData, config: NelvarWorldConfig,
		rng: RandomNumberGenerator) -> void:
	for island in data.islands:
		var phases := Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
		var stretch := Vector2(rng.randf_range(0.91, 1.0), rng.randf_range(0.86, 1.0))
		for i in config.shore_vertices:
			var angle := TAU * float(i) / config.shore_vertices
			# Broad lobes, smaller bays, then fine shoreline detail.
			var factor := 1.0 + 0.085 * sin(angle * 3.0 + phases.x)
			factor += 0.045 * sin(angle * 7.0 + phases.y)
			factor += 0.018 * sin(angle * 13.0 + phases.z)
			island.polygon.append(island.center + Vector2.from_angle(angle)
				* island.radius * factor * stretch)
		island.bounds = polygon_bounds(island.polygon)
		if island.id == 0:
			data.bounds = island.bounds
		else:
			data.bounds = data.bounds.merge(island.bounds)


func _connect_islands(data: NelvarWorldData, config: NelvarWorldConfig) -> bool:
	var candidates := _candidates(data, [], -1, Callable())
	var groups: Array[int] = []
	for i in data.islands.size():
		groups.append(i)
	for link in candidates:
		if groups[link.island_a] == groups[link.island_b] or _crowded(link, data):
			continue
		_join(groups, link)
		data.links.append(link)
	if data.links.size() != data.islands.size() - 1:
		return false
	_extras(data, config, candidates, -1)
	return true


## The links anew for Тайник (NelvarIslandsCacheStage): none to the islands `left_out`, a
## single one to `leaf` (one that `leaf_ok` takes), the rest joined as _connect_islands joins
## them (the shortest first, then a few extra). False, the links left as they were, when the
## islands do not join so.
func reconnect(data: NelvarWorldData, config: NelvarWorldConfig, left_out: Array[int], leaf: int,
		leaf_ok: Callable) -> bool:
	var before := data.links
	var candidates := _candidates(data, left_out, leaf, leaf_ok)
	data.links = []
	var groups: Array[int] = []
	for i in data.islands.size():
		groups.append(i)
	var leaf_joined := false
	for link in candidates:
		var at_leaf := link.joins(leaf)
		if at_leaf and leaf_joined or groups[link.island_a] == groups[link.island_b] \
				or _crowded(link, data):
			continue
		_join(groups, link)
		data.links.append(link)
		leaf_joined = leaf_joined or at_leaf
	if data.links.size() != data.islands.size() - left_out.size() - 1:
		data.links = before
		return false
	_extras(data, config, candidates, leaf)
	return true


## Every link that fits between two islands (none of `left_out`; one at `leaf` only if
## `leaf_ok` takes it), the shortest first.
func _candidates(data: NelvarWorldData, left_out: Array, leaf: int,
		leaf_ok: Callable) -> Array[NelvarWorldData.Link]:
	var candidates: Array[NelvarWorldData.Link] = []
	for a in data.islands.size():
		for b in range(a + 1, data.islands.size()):
			if left_out.has(a) or left_out.has(b):
				continue
			var link := _link_between(data.islands[a], data.islands[b])
			if link == null or _hits_other_island(link, data):
				continue
			if link.joins(leaf) and not bool(leaf_ok.call(link)):
				continue
			candidates.append(link)
	candidates.sort_custom(func(p: NelvarWorldData.Link, q: NelvarWorldData.Link) -> bool:
		return p.length() < q.length())
	return candidates


static func _join(groups: Array[int], link: NelvarWorldData.Link) -> void:
	var old_group := groups[link.island_b]
	var new_group := groups[link.island_a]
	for i in groups.size():
		if groups[i] == old_group:
			groups[i] = new_group


## A few more links (none at `leaf`) between islands at least three links apart.
func _extras(data: NelvarWorldData, config: NelvarWorldConfig, candidates: Array[NelvarWorldData.Link],
		leaf: int) -> void:
	var extras := 0
	for link in candidates:
		if extras >= config.extra_connections:
			break
		if link.joins(leaf) or data.links.has(link) \
				or _hop_distance(link.island_a, link.island_b, data) < 3 or _crowded(link, data):
			continue
		data.links.append(link)
		extras += 1


## The current between `a` and `b`; null when an end or a mouth finds no room or it runs over
## a shore more than once.
func _link_between(a: NelvarWorldData.Island, b: NelvarWorldData.Island) -> NelvarWorldData.Link:
	var way := a.center.direction_to(b.center)
	var link := NelvarWorldData.Link.new()
	link.island_a = a.id
	link.island_b = b.id
	link.landing_a = _landing(a, way)
	link.landing_b = _landing(b, -way)
	if not link.landing_a.is_finite() or not link.landing_b.is_finite():
		return null
	link.flow = _flow(link.landing_a, link.landing_b, way.orthogonal())
	var back := link.flow.duplicate()
	back.reverse()
	link.start = _mouth(link.flow, a)
	link.finish = _mouth(back, b)
	return link if link.start.is_finite() and link.finish.is_finite() else null


## Where a current sets one down on `island`, `toward` the island across (on the pixel grid),
## or INF.
func _landing(island: NelvarWorldData.Island, toward: Vector2) -> Vector2:
	var at := _on_grid(_shore_point(island, toward) - toward * LANDING_IN)
	return at if NelvarForestGenerator.inside_shore(at, island, LANDING_ROOM) else Vector2.INF


## A current's points from `from` to `to`, bowed out to `side`.
static func _flow(from: Vector2, to: Vector2, side: Vector2) -> PackedVector2Array:
	var length := from.distance_to(to)
	var bend := (from + to) * 0.5 + side * clampf(length * BOW, BOW_LIMIT.x, BOW_LIMIT.y)
	var steps := maxi(2, ceili(length / FLOW_STEP))
	var points := PackedVector2Array()
	for i in steps + 1:
		var t := float(i) / steps
		points.append(from.lerp(bend, t).lerp(bend.lerp(to, t), t))
	# Its ends exactly where it sets one down.
	points[0] = from
	points[steps] = to
	return points


## The mouth on `island` of a current starting there (`points`): on it, MOUTH_IN short of the
## shore. INF when it runs over the shore more than once or the mouth finds no room.
static func _mouth(points: PackedVector2Array, island: NelvarWorldData.Island) -> Vector2:
	var polygon := island.polygon
	var shore := -1.0
	var along := 0.0
	for i in points.size() - 1:
		var span := points[i].distance_to(points[i + 1])
		if island.bounds.intersects(Rect2(points[i], Vector2.ZERO).expand(points[i + 1]), true):
			for j in polygon.size():
				var hit: Variant = Geometry2D.segment_intersects_segment(points[i], points[i + 1],
					polygon[j], polygon[(j + 1) % polygon.size()])
				if hit is Vector2:
					if shore >= 0.0:
						return Vector2.INF
					shore = along + points[i].distance_to(hit)
		along += span
	var left := shore - MOUTH_IN
	if left <= 0.0:
		return Vector2.INF
	for i in points.size() - 1:
		var span := points[i].distance_to(points[i + 1])
		if left <= span:
			var at := points[i].move_toward(points[i + 1], left)
			return at if NelvarForestGenerator.inside_shore(at, island, MOUTH_ROOM) else Vector2.INF
		left -= span
	return Vector2.INF


static func _on_grid(point: Vector2) -> Vector2:
	return (point / NelvarPixelArt.PIXEL).round() * NelvarPixelArt.PIXEL


## The first point of the island's shore from its middle toward `direction`.
func _shore_point(island: NelvarWorldData.Island, direction: Vector2) -> Vector2:
	var finish := island.center + direction * island.radius * 2.0
	var nearest := finish
	for i in island.polygon.size():
		var hit: Variant = Geometry2D.segment_intersects_segment(island.center, finish,
			island.polygon[i], island.polygon[(i + 1) % island.polygon.size()])
		if hit is Vector2 and island.center.distance_squared_to(hit) \
				< island.center.distance_squared_to(nearest):
			nearest = hit
	return nearest


## True when the current passes over a third island.
func _hits_other_island(link: NelvarWorldData.Link, data: NelvarWorldData) -> bool:
	var points := link.flow
	var reach := polygon_bounds(points)
	for island in data.islands:
		if link.joins(island.id) or not reach.intersects(island.bounds):
			continue
		var polygon := island.polygon
		for i in points.size() - 1:
			if not island.bounds.intersects(Rect2(points[i], Vector2.ZERO).expand(points[i + 1]), true):
				continue
			for j in polygon.size():
				if Geometry2D.segment_intersects_segment(points[i], points[i + 1],
						polygon[j], polygon[(j + 1) % polygon.size()]) != null:
					return true
	return false


## True when a mouth of `candidate` comes too near one of another link on the same island
## (or its landing).
func _crowded(candidate: NelvarWorldData.Link, data: NelvarWorldData) -> bool:
	for other in data.links:
		for id in [candidate.island_a, candidate.island_b]:
			if not other.joins(id):
				continue
			var mine := candidate.mouth_on(id)
			if mine.distance_to(other.mouth_on(id)) < MOUTH_APART \
					or mine.distance_to(other.landing_on(id)) < MOUTH_LANDING \
					or candidate.landing_on(id).distance_to(other.mouth_on(id)) < MOUTH_LANDING:
				return true
	return false


func _hop_distance(start: int, finish: int, data: NelvarWorldData) -> int:
	var distances := {start: 0}
	var queue: Array[int] = [start]
	while not queue.is_empty():
		var current: int = queue.pop_front()
		for link in data.links:
			if not link.joins(current):
				continue
			var next := link.other(current)
			if distances.has(next):
				continue
			distances[next] = distances[current] + 1
			if next == finish:
				return distances[next]
			queue.append(next)
	return -1


func _build_chunk(data: NelvarWorldData, config: NelvarWorldConfig, rect: Rect2,
		depth: int, island_ids: Array[int]) -> NelvarWorldData.Chunk:
	var chunk := NelvarWorldData.Chunk.new()
	chunk.rect = rect
	chunk.depth = depth
	var square := PackedVector2Array([rect.position,
		rect.position + Vector2(rect.size.x, 0.0), rect.end,
		rect.position + Vector2(0.0, rect.size.y)])
	var completely_covered := false
	for id in island_ids:
		if not rect.intersects(data.islands[id].bounds):
			continue
		var pieces := Geometry2D.intersect_polygons(data.islands[id].polygon, square)
		if pieces.is_empty():
			continue
		chunk.island_ids.append(id)
		for piece in pieces:
			if _polygon_area(piece) < GEOMETRY_EPSILON:
				continue
			chunk.ground_polygons.append(piece)
			chunk.ground_ids.append(id)
			if absf(_polygon_area(piece) - rect.get_area()) < 0.1:
				completely_covered = true
	if chunk.island_ids.is_empty():
		return chunk
	if depth >= config.chunk_depth or completely_covered:
		data.leaves.append(chunk)
		return chunk
	# Interior chunks can stay large; shore chunks subdivide further.
	chunk.ground_polygons.clear()
	chunk.ground_ids.clear()
	var half := rect.size * 0.5
	for y in 2:
		for x in 2:
			chunk.children.append(_build_chunk(data, config,
				Rect2(rect.position + half * Vector2(x, y), half), depth + 1,
				chunk.island_ids))
	return chunk


## Every shore, cut into the chunks (the islands never touch: every edge is open sky).
func _build_borders(data: NelvarWorldData, config: NelvarWorldConfig) -> void:
	for island in data.islands:
		var polygon := island.polygon
		for edge in polygon.size():
			_add_border(data, config, polygon[edge], polygon[(edge + 1) % polygon.size()])


func _add_border(data: NelvarWorldData, config: NelvarWorldConfig,
		start: Vector2, finish: Vector2) -> void:
	# Split at the smallest grid so collision segments belong to their own chunk.
	var cuts: Array[float] = [0.0, 1.0]
	var delta := finish - start
	var grid := config.smallest_chunk_size()
	for axis in 2:
		if absf(delta[axis]) < GEOMETRY_EPSILON:
			continue
		var low := minf(start[axis], finish[axis])
		var high := maxf(start[axis], finish[axis])
		var line := (floorf(low / grid) + 1.0) * grid
		while line < high:
			cuts.append((line - start[axis]) / delta[axis])
			line += grid
	cuts.sort()
	for i in range(1, cuts.size()):
		var a := start + delta * cuts[i - 1]
		var b := start + delta * cuts[i]
		if a.distance_to(b) < MIN_BORDER_LENGTH:
			continue
		var border := NelvarWorldData.Border.new()
		border.start = a
		border.finish = b
		data.borders.append(border)
		var middle := (a + b) * 0.5
		var leaf := data.root.find_leaf(middle)
		# A point exactly on a grid edge can resolve into an empty neighbor.
		if leaf == null or leaf.island_ids.is_empty():
			var normal := (b - a).orthogonal().normalized() * 0.1
			leaf = data.root.find_leaf(middle + normal)
			if leaf == null or leaf.island_ids.is_empty():
				leaf = data.root.find_leaf(middle - normal)
		if leaf != null:
			leaf.borders.append(border)


func _polygon_area(polygon: PackedVector2Array) -> float:
	var area := 0.0
	for i in polygon.size():
		area += polygon[i].cross(polygon[(i + 1) % polygon.size()])
	return absf(area) * 0.5
