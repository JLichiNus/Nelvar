class_name NelvarCaveData
extends NelvarIceData
## The ice cave: halls joined by winding passages, with loops and dead ends, cut
## into a mass of blue ice with dead creatures frozen into it. Mostly dusk; under holes
## in the roof the sun shines, snow falls and lies, pines grow. The biggest halls are
## cold, with frost, mist, pillars and geysers. Lakes — frozen, melting, open water —
## chasms crossed by ice arches, crevasses with snow bridges, crystals, boulders.
## NelvarCaveGenerator builds it; the floor shader, NelvarCavePainter and the light
## overlays draw it.
##
## The one truth about the walls is a signed distance field on a grid of CELL (two art
## pixels): positive in the ice, negative on the floor. The collision (its zero line by
## marching squares), the queries (wall_depth, bilinear) and the floor shader (bilinear
## per art pixel) all read it, so they see one boundary.
##
## It is built on NelvarIceData: the lakes, the thin ice, the crevasses and their bridges,
## the holes, the things and the creatures under the ice are the ice kit's, so its
## painter, depths, marks and hazards work on it as they are.

const CELL := 8.0
## Height of a south face (the wall turned to the camera), art pixels; every wall keeps
## FACE + FACE_SPARE above it.
const FACE := 12
const FACE_SPARE := 4
## Soft edges of the zones: the cold, the sun.
const COLD_EDGE := 120.0
const SUN_EDGE := 40.0
## The smooth ice of an icy passage reaches this far past its corridor.
const ICY_SPARE := 6.0
## The path grid of the enemy spawner (path_distance).
const PATH_CELL := 32.0
## Narrow places of a chasm: a run crosses this much (the step holds 0.09 s at 450 a
## second), the flight this much.
const LEAP_RUN := 34.0
const LEAP_FLY := 100.0
## A dark ceiling (ceiling_at) keeps this far off the walls: the Icicler's shadow does not
## crawl into them (the passages are 36..95 half wide).
const CEILING_INSET := 28.0
## Over this much sun (a hole in the roof) the ceiling is not dark.
const CEILING_SUN := 0.05
## Physics layer 9 ("Walls"): the cave's walls are on it besides World, so a sight line
## can tell them from the things (the player's sight_mask).
const WALL_SIGHT_LAYER := 256
## Seals across the ways out of a hall (hall_seals(), the Frozen Beast's fight): this far
## into a passage past the hall's outline, this thick, reaching at most this far to each
## side for the ice.
const SEAL_SPARE := 40.0
const SEAL_THICK := 28.0
const SEAL_REACH := 220.0
## Тайник's prisms (Cache.prisms): the ways each can be turned; the light falls on one when
## it passes this near its middle; it is followed in steps of LIGHT_STEP, at most
## LIGHT_REACH a leg and LIGHT_LEGS legs.
const PRISM_TURNS := 8
const PRISM_CATCH := 14.0
const LIGHT_STEP := 4.0
const LIGHT_REACH := 1400.0
const LIGHT_LEGS := 16

## Hall kinds: a dark hall, a sunny one under a hole in the roof, a cold arena, a grotto
## at the end of a dead end.
enum Zone { DARK, SUNNY, COLD, GROTTO }
## Lake kinds: frozen hard, melting (gives under a walker), open water.
enum Pool { FROZEN, MELT, OPEN }
## Crystal looks (Thing.variant of Kind.CRYSTAL).
enum Crystal { SHARD, CLUSTER, COLUMN, SLAB, FAN }
## Crystal colours (Thing.size.x).
enum Tint { CLEAR, DEEP, VIOLET }
## What sticks out of a face (Thing.variant of Kind.EMBEDDED).
enum Part { HEAD, PAW, TAIL, WING }


## A hall: its outline, its kind, its exits and the ice pillars standing in it.
class Hall:
	var shape := NelvarRadial.new()
	var zone := Zone.DARK
	## Passages leaving it (indices).
	var exits: Array[int] = []
	var columns: Array[NelvarRadial] = []

	func is_main() -> bool:
		return zone != Zone.GROTTO

	## The free middle of the hall, where nothing solid stands.
	func arena() -> float:
		return minf(shape.axes.x, shape.axes.y) * 0.34


## A winding passage between two halls: a centre line whose half width changes along it,
## and the niches beside it.
class Passage extends NelvarIceData.Crevasse:
	var from := -1
	var to := -1
	var icy := false
	var niches: Array[NelvarRadial] = []


## A hole in the roof over a sunny hall: the patch of sunlight.
class Skylight:
	var spot := NelvarRadial.new()
	var hall := -1
	## Snow lies this much further round the spot.
	var reach := 90.0


## Snow running from a sunny hall into a passage: a centre line, tapering.
class Tongue:
	var points := PackedVector2Array()
	var half_widths := PackedFloat32Array()
	## Where it lies (with its widest half width round it).
	var box := Rect2()

	func measure() -> void:
		var widest := 0.0
		for half in half_widths:
			widest = maxf(widest, half)
		box = Rect2(points[0], Vector2.ZERO)
		for point in points:
			box = box.expand(point)
		box = box.grow(widest + 2.0)


## A geyser in a cold hall: its warm ground, its mouth and its cycle — calm, then
## BUBBLE seconds of bubbling, then ERUPT seconds of eruption.
class Geyser:
	const BUBBLE := 1.5
	const ERUPT := 1.2
	## An eruption widens the warmth for this long.
	const AFTER := 4.0
	var position := Vector2.ZERO
	var radius := 200.0
	var mouth := 26.0
	var period := 18.0
	var offset := 0.0
	var hall := -1

	func phase(clock: float) -> float:
		return fposmod(clock + offset, period)

	## 0 calm, 1 bubbling, 2 erupting.
	func stage_at(clock: float) -> int:
		var p := phase(clock)
		if p >= period - ERUPT:
			return 2
		if p >= period - ERUPT - BUBBLE:
			return 1
		return 0

	## How far into the stage, 0..1.
	func progress_at(clock: float) -> float:
		var p := phase(clock)
		match stage_at(clock):
			2:
				return (p - (period - ERUPT)) / ERUPT
			1:
				return (p - (period - ERUPT - BUBBLE)) / BUBBLE
		return p / maxf(period - ERUPT - BUBBLE, 0.01)

	## Seconds since the last eruption began.
	func since_eruption(clock: float) -> float:
		var p := phase(clock)
		var start := period - ERUPT
		return p - start if p >= start else p + ERUPT

	## How far the warmth reaches now, as a share of `radius`: 1.3 just after an
	## eruption, back to 1 within AFTER seconds.
	func heat_scale(clock: float) -> float:
		var since := since_eruption(clock)
		if since > AFTER:
			return 1.0
		return 1.0 + 0.3 * (1.0 - smoothstep(AFTER * 0.5, AFTER, since))


## An ice arch over a chasm: a straight deck from `a` to `b`.
class Arch:
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var half_width := 32.0

	func distance(point: Vector2) -> float:
		return point.distance_to(Geometry2D.get_closest_point_to_segment(point, a, b))

	func length() -> float:
		return a.distance_to(b)


## A chasm: a broad crack down into the dark, tapering at its ends; arches cross it.
class Chasm extends NelvarIceData.Crevasse:
	var arches: Array[Arch] = []
	## Narrow places on open floor: where it is crossed (x, y), how wide it is there (z).
	## Up to LEAP_RUN a run gets over, up to LEAP_FLY the flight.
	var leaps := PackedVector3Array()


## A body floating on open water, drifting slowly round a loop.
class Floater:
	var lake := 0
	var position := Vector2.ZERO
	var radius := 30.0
	var variant := Creature.BEAST
	var appearance_seed := 0
	var facing_left := false
	## Half under the water.
	var sunk := false
	## A loop of radius x, one round in y seconds, from phase z.
	var drift := Vector3(20.0, 90.0, 0.0)

	func position_at(time: float) -> Vector2:
		var angle := drift.z + TAU * time / maxf(drift.y, 1.0)
		return position + Vector2(cos(angle), sin(angle) * 0.7) * drift.x


## The Frozen Beast's lair (NelvarCaveMain's mini-boss): its shape in the ice behind a face of
## its hall, the face's point and the way out of it (to the floor), where it lands on
## the floor.
class BeastLair:
	## The cone of ice it bursts out with (apex on the face): length, half angle (radians).
	const CONE := 320.0
	const CONE_HALF := 0.61
	var hall := -1
	var wall := Vector2.ZERO
	var edge := Vector2.ZERO
	var face := Vector2.DOWN
	var rest := Vector2.ZERO
	var appearance_seed := 0

	## Whether a thing of `radius` at the point would stand in the cone or where it lands.
	func covers(point: Vector2, radius: float) -> bool:
		if point.distance_to(rest) < 110.0 + radius:
			return true
		var rel := point - edge
		var along := rel.dot(face)
		if along < -radius or along > CONE + radius:
			return false
		return absf(rel.angle_to(face)) < CONE_HALF + asin(clampf(radius / maxf(rel.length(), 1.0), 0.0, 1.0)) \
			or rel.length() < radius + 40.0


## Линька (GDD §3.6): a block of ice with a hollow in it at the foot of a south face, and the
## circle on the floor before it where the Wanderer sheds.
class Shed:
	var hall := -1
	## Where the face meets the floor (the block grows out of it, NelvarIceCast), and the
	## circle's middle straight below it.
	var base := Vector2.ZERO
	var spot := Vector2.ZERO
	var radius := 40.0
	var appearance_seed := 0


## A Version Mark (GDD §3.7): where one version of the Wanderer touched the cave.
class Mark:
	var hall := -1
	## NelvarMutation.Version.
	var version := 0
	var spot := Vector2.ZERO
	var radius := 40.0
	var appearance_seed := 0


## A nest (GDD §3.8): where one kind of the cave's enemies comes from.
class Nest:
	enum Kind { SNOWBALL, SKATER }
	var kind := Kind.SNOWBALL
	var hall := -1
	## The body's middle on the floor: the drift under a hole in the roof, the clutch by a frozen lake.
	var spot := Vector2.ZERO
	var radius := 40.0
	var appearance_seed := 0


## Тайник (GDD §3.9): a grotto of its own at the end of a passage, both frozen shut — the
## passage's mouth is a face of ice like any other — until sunlight led to the mouth by
## the prisms melts them open; in it the Источник and two Линьки.
class Cache:
	var hall := -1
	## The passage from the hall it hangs on (from) to the grotto (to).
	var passage := -1
	## The walls with the grotto and its passage frozen shut (the map plays on these until
	## they melt) and as they are: NelvarCaveData.sdf of each, the same grid.
	var sealed := PackedFloat32Array()
	var open := PackedFloat32Array()
	## Where the passage's mouth was, on the face of the ice, and how near to it the light
	## must land; the way into the ice there.
	var mouth := Vector2.INF
	var mouth_reach := 30.0
	var inward := Vector2.UP
	## The samples that differ between the two (indices into the fields), how far the thaw
	## runs to each from the mouth through them (world units), the farthest, and the box
	## round them (world).
	var thaw_cells := PackedInt32Array()
	var thaw_reach := PackedFloat32Array()
	var thaw_far := 0.0
	var thaw_box := Rect2()
	## The prisms: the first stands in a shaft of sun under a crack in the roof (a Skylight
	## of its own, `shaft`); turned right, each passes the light on to the next and the last
	## to the mouth. The rest only lead the light astray.
	var prisms: Array[Prism] = []
	var shaft := -1
	## The warm puddle: its middle and radius.
	var spring := Vector2.ZERO
	var spring_radius := 72.0
	## The two Линьки: blocks of ice at the foot of the north face.
	var sheds: Array[Shed] = []
	var appearance_seed := 0

	## The turns of the prisms that bring the light to the mouth (a stray one keeps its
	## start).
	func solution() -> PackedInt32Array:
		var turns := PackedInt32Array()
		for prism in prisms:
			turns.append(prism.aim if prism.aim >= 0 else prism.turn)
		return turns

	func start_turns() -> PackedInt32Array:
		var turns := PackedInt32Array()
		for prism in prisms:
			turns.append(prism.turn)
		return turns


## A prism of ice on the floor (Cache.prisms): light falling on it leaves it the way it is
## turned, one of PRISM_TURNS ways (turn k: the angle k * TAU / PRISM_TURNS from east,
## clockwise on screen).
class Prism:
	var spot := Vector2.ZERO
	## How it stands when the map starts, and the turn that passes the light on (-1: a
	## stray one, no turn of it is needed).
	var turn := 0
	var aim := -1
	var appearance_seed := 0


## Where the light goes (trace_light()): its way (from the first prism through each prism it
## falls on to where it stops), the prisms it falls on in order, and whether it stops on
## Тайник's mouth.
class Light:
	var points := PackedVector2Array()
	var lit := PackedInt32Array()
	var on_mouth := false

	func end() -> Vector2:
		return points[points.size() - 1]


## The cave's rectangle; solid ice all round.
var bounds := Rect2()
var halls: Array[Hall] = []
var passages: Array[Passage] = []
var skylights: Array[Skylight] = []
var tongues: Array[Tongue] = []
var geysers: Array[Geyser] = []
var chasms: Array[Chasm] = []
var floaters: Array[Floater] = []
## The Frozen Beast's lair; null where none fitted (no mini-boss on the map).
var beast_lair: BeastLair
## Линька; null where none fitted.
var shed: Shed
## The Version Marks, one a version (fewer only when four did not fit).
var marks: Array[Mark] = []
## The nests (GDD §3.8): the Snowballs' drifts and the Skaters' clutches.
var nests: Array[Nest] = []
## Тайник's grotto (-1: none): the layout makes it, the other stages keep out of it.
var cache_hall := -1
## Тайник; null where the map has none.
var cache: Cache
## Per lake: its kind (Pool) and, for open water, the band of melting ice round it.
var pools := PackedInt32Array()
var rims := PackedFloat32Array()
## Creatures frozen into the walls move round these with the parallax (after the lakes).
var wall_anchors := PackedVector2Array()
## The hall the player starts in (a sunny one).
var start_hall := -1
## The walls: signed distance, world units, positive in the ice; sample (x, y) lies at
## sdf_origin + (x, y) * CELL.
var sdf := PackedFloat32Array()
var sdf_origin := Vector2.ZERO
var sdf_size := Vector2i.ZERO
## Where the player is (NelvarCaveMain sets it every frame): path_distance() measures
## from here.
var path_origin := Vector2.INF
## The ways out closed now (set_seals()): segments (a, b) of SEAL_THICK, walls to the way on
## foot too.
var seals: Array[PackedVector2Array] = []

const _HALL_CELL := 256.0
const LINE_CELL := 128.0
const _LINE_REACH := 200.0
var _hall_grid := {}
## Cell -> [passage index, segment index] near it.
var _passage_grid := {}
## The cells of _passage_grid an icy passage lies in (finish()): most have none.
var _icy_cells := {}
## Cell of LINE_CELL -> Vector2i(chasm index, segment index) near it.
var chasm_grid := {}
## Cell of _drop_cells, world units: LINE_CELL divides by it, so each lies in one cell of the
## lines' grids.
const DROP_CELL := 32.0
## Cell of DROP_CELL -> what a point of it can fall into (_drops_in()), listed when first
## asked. Holes are not here: they come and go.
var _drop_cells := {}
## The drops are final (finish()): _drop_cells may be kept.
var _drops_known := false
## The spawner's path grid, made on the first path_distance().
var _paths: NelvarCavePaths


func zone_count(zone: Zone) -> int:
	var total := 0
	for hall in halls:
		if hall.zone == zone:
			total += 1
	return total


func pool_count(kind: Pool) -> int:
	var total := 0
	for value in pools:
		if value == kind:
			total += 1
	return total


func arch_count() -> int:
	var total := 0
	for chasm in chasms:
		total += chasm.arches.size()
	return total


# --- The walls -------------------------------------------------------------------

## Signed distance to the floor's edge, world units: positive in the ice (how deep),
## negative on the floor (how far to the nearest wall). Bilinear between the samples.
func wall_depth(point: Vector2) -> float:
	var f := (point - sdf_origin) / CELL
	var x := floori(f.x)
	var y := floori(f.y)
	if x < 0 or y < 0 or x >= sdf_size.x - 1 or y >= sdf_size.y - 1:
		return 1000.0
	var tx := f.x - x
	var ty := f.y - y
	var i := y * sdf_size.x + x
	var top := lerpf(sdf[i], sdf[i + 1], tx)
	var bottom := lerpf(sdf[i + sdf_size.x], sdf[i + sdf_size.x + 1], tx)
	return lerpf(top, bottom, ty)


# --- Halls and passages ----------------------------------------------------------

## Index of the hall the point is in (the one it is deepest in), -1 in a passage.
func hall_at(point: Vector2) -> int:
	var best := -1
	var depth := 0.0
	for h: int in _hall_grid.get(_hall_cell(point), []):
		var d := halls[h].shape.signed_distance(point)
		if d > depth:
			depth = d
			best = h
	return best


## How deep in a hall's outline the point lies (most), -1000 far from any.
func hall_depth(point: Vector2) -> float:
	var best := -1000.0
	for h: int in _hall_grid.get(_hall_cell(point), []):
		best = maxf(best, halls[h].shape.signed_distance(point))
	return best


## The nearest passage: Vector3(index, distance from its centre line, running length
## there); index -1 with none within about two hundred units.
func passage_near(point: Vector2) -> Vector3:
	var best := Vector3(-1, INF, 0.0)
	for entry: Vector2i in _passage_grid.get(_line_cell(point), _NO_ENTRIES):
		var passage := passages[entry.x]
		var a := passage.points[entry.y]
		var b := passage.points[entry.y + 1]
		var closest := Geometry2D.get_closest_point_to_segment(point, a, b)
		var distance := point.distance_to(closest)
		if distance < best.y:
			best = Vector3(entry.x, distance, passage.lengths[entry.y] + a.distance_to(closest))
	return best


## The seals across the ways out of `hall`: per exit a segment (a, b) across its passage
## SEAL_SPARE past the hall's outline, where the corridor is plain floor between two walls,
## both ends in the ice; in the beast's hall clear of its lair (where it bursts out and
## lands: a lair by a passage's mouth puts the seal further in). An exit where none fits is
## left out.
func hall_seals(hall: int) -> Array[PackedVector2Array]:
	var found: Array[PackedVector2Array] = []
	var shape := halls[hall].shape
	for p in halls[hall].exits:
		var passage := passages[p]
		var total := passage.length()
		var forward := passage.from == hall
		var along := 0.0
		while along < total and shape.signed_distance(passage.point_at(along if forward else total - along)) >= 0.0:
			along += 8.0
		along += SEAL_SPARE + SEAL_THICK * 0.5
		while along < total:
			var at := along if forward else total - along
			var middle := passage.point_at(at)
			# Plain floor, off the other halls too (a short passage reaches the next one soon).
			if wall_depth(middle) < -8.0 and hall_depth(middle) < -SEAL_THICK:
				var side := passage.direction_at(at).orthogonal()
				var a := _seal_end(middle, side)
				var b := _seal_end(middle, -side)
				if a.is_finite() and b.is_finite() and not _seal_on_lair(hall, a, b):
					found.append(PackedVector2Array([a, b]))
					break
			along += 8.0
	return found


## Whether a seal from a to b in `hall` would stand where the beast bursts out of its wall
## or lands (BeastLair.covers()).
func _seal_on_lair(hall: int, a: Vector2, b: Vector2) -> bool:
	if beast_lair == null or beast_lair.hall != hall:
		return false
	var steps := maxi(1, ceili(a.distance_to(b) / 8.0))
	for i in steps + 1:
		if beast_lair.covers(a.lerp(b, float(i) / steps), SEAL_THICK * 0.5):
			return true
	return false


## From the floor at `from` along `way` to SEAL_REACH: the first point well in the ice, INF
## where there is none.
func _seal_end(from: Vector2, way: Vector2) -> Vector2:
	var gone := 0.0
	while gone <= SEAL_REACH:
		var at := from + way * gone
		if wall_depth(at) > 8.0:
			return at
		gone += 4.0
	return Vector2.INF


## Closes the ways out across `list` (hall_seals()), none for an empty one: the way on foot
## (path_distance) stops at them.
func set_seals(list: Array[PackedVector2Array]) -> void:
	seals = list
	if _paths != null:
		_paths.block(seals, SEAL_THICK)


## The walls are now `field` (a distance field on the same grid: Тайник's sealed or open
## walls); the way on foot is found again on them: a little a step where `walkable`, its cells
## with these walls (NelvarCavePaths.walkable_cells()), was made ahead, else when next asked.
func set_walls(field: PackedFloat32Array, walkable := PackedByteArray()) -> void:
	sdf = field
	if _paths == null or walkable.is_empty():
		_paths = null
		return
	_paths.rewall(walkable)
	_paths.block(seals, SEAL_THICK)


## Where the light goes with Тайник's prisms turned `turns`: from the first prism (in the
## sun) the way it is turned, on through each prism it passes within PRISM_CATCH of (a
## prism already lit ends it there), until it meets the walls (as they are now).
func trace_light(turns: PackedInt32Array) -> Light:
	var light := Light.new()
	if cache == null or cache.prisms.is_empty():
		return light
	var at := 0
	light.points.append(cache.prisms[0].spot)
	light.lit.append(0)
	for _leg in LIGHT_LEGS:
		var leg := light_leg(at, turns[at])
		var caught := int(leg.z)
		if caught < 0:
			var end := Vector2(leg.x, leg.y)
			light.points.append(end)
			light.on_mouth = end.distance_to(cache.mouth) < cache.mouth_reach
			return light
		light.points.append(cache.prisms[caught].spot)
		if light.lit.has(caught):
			return light
		light.lit.append(caught)
		at = caught
	return light


## One leg of the light: out of Тайник's prism `at` turned `turn`, the next prism it falls
## on (z, its index, with x and y its spot), or where it meets the walls (z -1).
func light_leg(at: int, turn: int) -> Vector3:
	var prisms := cache.prisms
	var prism_count := prisms.size()
	var from := prisms[at].spot
	var way := Vector2.from_angle(turn * TAU / PRISM_TURNS)
	var gone := LIGHT_STEP
	var point := from
	while gone <= LIGHT_REACH:
		point = from + way * gone
		if wall_depth(point) > 0.0:
			break
		for j in prism_count:
			if j != at and point.distance_squared_to(prisms[j].spot) < PRISM_CATCH * PRISM_CATCH:
				return Vector3(prisms[j].spot.x, prisms[j].spot.y, j)
		gone += LIGHT_STEP
	return Vector3(point.x, point.y, -1)


## The fewest of Тайник's prisms (the first counted) the light can fall on on its way to
## the mouth, the prisms turned any way; `most` + 1 when it takes more than `most`.
func fewest_to_mouth(most: int) -> int:
	if cache == null or cache.prisms.is_empty():
		return most + 1
	return _fewest_from(PackedInt32Array([0]), most)


func _fewest_from(lit: PackedInt32Array, most: int) -> int:
	if lit.size() > most:
		return most + 1
	var at := lit[lit.size() - 1]
	var best := most + 1
	for turn in PRISM_TURNS:
		var leg := light_leg(at, turn)
		var caught := int(leg.z)
		if caught < 0:
			if Vector2(leg.x, leg.y).distance_to(cache.mouth) < cache.mouth_reach:
				return lit.size()
		elif not lit.has(caught):
			var next := lit.duplicate()
			next.append(caught)
			best = mini(best, _fewest_from(next, most))
	return best


## On the smooth ice of an icy passage: inside its corridor (and a little more), out of
## the halls.
func icy_at(point: Vector2) -> bool:
	# No containers: this runs several times a physics frame (the player, every hopper).
	var cell := _line_cell(point)
	if _drops_known and not _icy_cells.has(cell):
		return false
	var entries: Array = _passage_grid.get(cell, _NO_ENTRIES)
	# Most points asked about are in a hall: that is far cheaper to tell than the passages.
	if entries.is_empty() or hall_depth(point) >= -10.0:
		return false
	# A passage's segments lie together in a cell, in order (_index_lines). Only its nearest
	# one here counts (the first of equals).
	var current := -1
	var nearest := -1
	var nearest_distance := INF
	for entry: Vector2i in entries:
		if entry.x != current:
			if nearest >= 0 and _in_corridor(point, passages[current], nearest, nearest_distance):
				return true
			current = entry.x
			nearest = -1
			nearest_distance = INF
		var passage := passages[current]
		if not passage.icy:
			continue
		var distance := point.distance_to(Geometry2D.get_closest_point_to_segment(point,
			passage.points[entry.y], passage.points[entry.y + 1]))
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = entry.y
	return nearest >= 0 and _in_corridor(point, passages[current], nearest, nearest_distance)


## `distance` from segment `i` of the passage is within its icy corridor there.
func _in_corridor(point: Vector2, passage: Passage, i: int, distance: float) -> bool:
	var a := passage.points[i]
	var closest := Geometry2D.get_closest_point_to_segment(point, a, passage.points[i + 1])
	return distance < passage.half_width_at(passage.lengths[i] + a.distance_to(closest)) + ICY_SPARE


# --- Light, snow, cold, warmth ----------------------------------------------------

## Sunlight through the roof, 0..1 (a soft edge of SUN_EDGE).
func sun_at(point: Vector2) -> float:
	var best := 0.0
	for skylight in skylights:
		best = maxf(best, smoothstep(-SUN_EDGE, SUN_EDGE, skylight.spot.signed_distance(point)))
	return best


## How far inside the snow the point is, world units (positive on snow): round each
## sunny spot and in tongues into the passages, the edge ragged.
func snow_depth(point: Vector2) -> float:
	var best := -1000.0
	for skylight in skylights:
		if point.distance_squared_to(skylight.spot.center) > pow(skylight.spot.reach() + skylight.reach + 300.0, 2.0):
			continue
		best = maxf(best, skylight.spot.signed_distance(point) + skylight.reach)
	for tongue in tongues:
		if not tongue.box.has_point(point):
			continue
		for i in tongue.points.size() - 1:
			var a := tongue.points[i]
			var b := tongue.points[i + 1]
			var span := b - a
			var t := clampf((point - a).dot(span) / maxf(span.length_squared(), 0.0001), 0.0, 1.0)
			var half := lerpf(tongue.half_widths[i], tongue.half_widths[i + 1], t)
			best = maxf(best, half - point.distance_to(a + span * t))
	if best < -300.0:
		return best
	return best + (NelvarPixelArt.value_noise(point.x / 52.0, point.y / 52.0, 77) - 0.5) * 44.0


## Snow lies here (marks show only on it): in the sunny places, off the ice, out of the
## cracks, the chasms and the warmth.
func is_snow(point: Vector2) -> bool:
	if snow_depth(point) <= 0.0 or wall_depth(point) > 0.0:
		return false
	return lake_depth(point) < -4.0 and crevasse_sample(point).x < -6.0 and chasm_sample(point).x < -6.0 \
		and warmth_at(point) < 0.2


## The cold of the big halls, 0..1 (frost and mist only: it does not hurt).
func cold_at(point: Vector2) -> float:
	var best := 0.0
	for h: int in _hall_grid.get(_hall_cell(point), []):
		var hall := halls[h]
		if hall.zone == Zone.COLD:
			best = maxf(best, smoothstep(-COLD_EDGE, COLD_EDGE, hall.shape.signed_distance(point)))
	return best


## The warmth round the geysers, 0..1 (as far as they reach when calm).
func warmth_at(point: Vector2) -> float:
	var best := 0.0
	for geyser in geysers:
		var d := point.distance_to(geyser.position)
		if d < geyser.radius:
			best = maxf(best, 1.0 - smoothstep(0.0, geyser.radius, d))
	return best


## The geyser whose mouth the point is in (with `margin`), null outside.
func geyser_at(point: Vector2, margin: float = 0.0) -> Geyser:
	for geyser in geysers:
		if point.distance_to(geyser.position) < geyser.mouth + margin:
			return geyser
	return null


# --- Lakes, chasms ----------------------------------------------------------------

## Depth into open water (inside the melting rim): positive in it, -1000 far away.
func water_depth(point: Vector2) -> float:
	var best := -1000.0
	var known := _lake_reaches.size() == lakes.size()
	for i in lakes.size():
		if pools[i] != Pool.OPEN:
			continue
		var shape := lakes[i].shape
		var far := (_lake_reaches[i] if known else shape.reach()) + 300.0
		if point.distance_squared_to(shape.center) > far * far:
			continue
		best = maxf(best, shape.signed_distance(point) - rims[i])
	return best


## Depth into melting ice or open water (any lake that gives): positive in it.
func melt_depth(point: Vector2) -> float:
	var best := -1000.0
	for i in lakes.size():
		if pools[i] == Pool.FROZEN:
			continue
		var shape := lakes[i].shape
		if point.distance_squared_to(shape.center) > pow(shape.reach() + 300.0, 2.0):
			continue
		best = maxf(best, shape.signed_distance(point))
	return best


## Depth into a chasm without the arches (x) and with them (y): positive in it, negative
## on the floor and on an arch (how far, within a couple of hundred units; -1000 further).
func chasm_sample(point: Vector2) -> Vector2:
	var entries: Array = chasm_grid.get(_line_cell(point), _NO_ENTRIES)
	if entries.is_empty():
		return Vector2(-1000.0, -1000.0)
	var raw := -1000.0
	var nearest := {}
	for entry: Vector2i in entries:
		var chasm := chasms[entry.x]
		var a := chasm.points[entry.y]
		var b := chasm.points[entry.y + 1]
		var closest := Geometry2D.get_closest_point_to_segment(point, a, b)
		var distance := point.distance_to(closest)
		var known: Variant = nearest.get(entry.x)
		if known == null or (known as Vector2).x > distance:
			nearest[entry.x] = Vector2(distance, chasm.lengths[entry.y] + a.distance_to(closest))
	var bridged := -1000.0
	for c: int in nearest:
		var found: Vector2 = nearest[c]
		var depth := chasms[c].raw_depth(found.x, found.y)
		raw = maxf(raw, depth)
		for arch in chasms[c].arches:
			depth = minf(depth, arch.distance(point) - arch.half_width)
		bridged = maxf(bridged, depth)
	return Vector2(raw, bridged)


## Depth into a chasm: positive over the drop, negative on the floor and on an arch.
func chasm_depth(point: Vector2) -> float:
	return chasm_sample(point).y


## The arch the point is on (null off the arches).
func arch_at(point: Vector2) -> Arch:
	for chasm in chasms:
		for arch in chasm.arches:
			if arch.distance(point) < arch.half_width:
				return arch
	return null


# --- What lies under a point -------------------------------------------------------

## Snow, bare stone, lake ice, thin ice, melting ice or open water (Surface).
func ice_at(point: Vector2) -> int:
	var lake := lake_at(point)
	if lake >= 0:
		match pools[lake]:
			Pool.OPEN:
				return Surface.WATER if lakes[lake].shape.signed_distance(point) > rims[lake] else Surface.MELT
			Pool.MELT:
				return Surface.MELT
		if thin_depth(point) > 0.0:
			return Surface.THIN
		for hole in holes:
			if point.distance_squared_to(hole.center) < hole.radius * hole.radius:
				return Surface.THIN
		return Surface.ICE
	if icy_at(point):
		return Surface.ICE
	if is_snow(point):
		return Surface.SNOW
	return Surface.STONE


## How well the ground holds: 1 on stone and snow, ICE_GRIP on any ice: grip_of(ice_at()),
## without telling snow from stone, which is most of ice_at()'s cost and holds the same
## (every enemy on foot asks this several times a physics step).
func grip_at(point: Vector2) -> float:
	return ICE_GRIP if lake_at(point) >= 0 or icy_at(point) else 1.0


## What a step onto the point leads into: a crevasse, a chasm, the water (an open hole or
## open water), nothing. Enemies on foot ask it a hundred times a physics step (is_walkable()),
## so it looks only at what lies in the point's cell: most have nothing. It says the same as
## the depths (crevasse_depth(), chasm_depth(), water_depth()).
func fall_kind(point: Vector2, margin: float = 0.0) -> int:
	if margin < 0.0 or not _drops_known:
		return _fall_by_depth(point, margin)
	var cell := Vector2i((point / DROP_CELL).floor())
	var known: Variant = _drop_cells.get(cell)
	if known == null:
		known = _drops_in(cell)
		_drop_cells[cell] = known
	var drops: PackedInt32Array = known
	if not drops.is_empty():
		var kind := _fall_among(drops, point, margin)
		if kind != Fall.NONE:
			return kind
	if not holes.is_empty() and hole_depth(point) > margin:
		return Fall.WATER
	return Fall.NONE


func _fall_by_depth(point: Vector2, margin: float) -> int:
	if crevasse_depth(point) > margin:
		return Fall.CREVASSE
	if chasm_depth(point) > margin:
		return Fall.CHASM
	if water_depth(point) > margin or hole_depth(point) > margin:
		return Fall.WATER
	return Fall.NONE


## The drop of `drops` (_drops_in()) the point is over by more than `margin`.
func _fall_among(drops: PackedInt32Array, point: Vector2, margin: float) -> int:
	var i := 0
	while i < drops.size():
		var kind := drops[i]
		var index := drops[i + 1]
		var end := i + 3 + drops[i + 2]
		if kind == Fall.WATER:
			if lakes[index].shape.signed_distance(point) - rims[index] > margin:
				return kind
			i = end
			continue
		var line: Crevasse = crevasses[index] if kind == Fall.CREVASSE else chasms[index]
		# By its nearest segment (the first of equals), as the samples do.
		var nearest := INF
		var along := 0.0
		var half := 0.0
		for k in range(i + 3, end):
			var segment := drops[k]
			var a := line.points[segment]
			var closest := Geometry2D.get_closest_point_to_segment(point, a, line.points[segment + 1])
			var distance := point.distance_to(closest)
			if distance < nearest:
				nearest = distance
				along = line.lengths[segment] + a.distance_to(closest)
				half = maxf(line.half_widths[segment], line.half_widths[segment + 1])
		i = end
		# Further from it than it is wide there (and a little for the rounding).
		if nearest > half + 0.1:
			continue
		if kind == Fall.CREVASSE:
			if line.depth_at(nearest, along) > margin:
				return kind
		elif line.raw_depth(nearest, along) > margin:
			var on_arch := false
			for arch in chasms[index].arches:
				if arch.distance(point) - arch.half_width <= margin:
					on_arch = true
					break
			if not on_arch:
				return kind
	return Fall.NONE


## The drops some point of the cell may be over, in fall_kind()'s order, each as its Fall, its
## index and how many segments follow: a crack's that can be the nearest to a point of the
## cell (0 for a lake). Bridges and arches are left to _fall_among().
func _drops_in(cell: Vector2i) -> PackedInt32Array:
	var drops := PackedInt32Array()
	var middle := (Vector2(cell) + Vector2(0.5, 0.5)) * DROP_CELL
	# From the middle to a corner, and a little for the rounding.
	var spare := DROP_CELL * 0.5 * sqrt(2.0) + 0.5
	_cracks_in(drops, Fall.CREVASSE, crevasses, _crevasse_grid.get(_cell(middle), _NO_ENTRIES), middle, spare)
	_cracks_in(drops, Fall.CHASM, chasms, chasm_grid.get(_line_cell(middle), _NO_ENTRIES), middle, spare)
	for i in lakes.size():
		if pools[i] == Pool.OPEN and middle.distance_to(lakes[i].shape.center) < _lake_reaches[i] + spare:
			drops.append_array([Fall.WATER, i, 0])
	return drops


func _cracks_in(drops: PackedInt32Array, kind: int, lines: Array, entries: Array, middle: Vector2, spare: float) -> void:
	# A line's segments lie together, in order (_index_lines()).
	var from := 0
	while from < entries.size():
		var index: int = entries[from].x
		var line: Crevasse = lines[index]
		var distances := PackedFloat32Array()
		var nearest := INF
		var reached := false
		var to := from
		while to < entries.size() and entries[to].x == index:
			var i: int = entries[to].y
			var distance := middle.distance_to(Geometry2D.get_closest_point_to_segment(middle,
				line.points[i], line.points[i + 1]))
			distances.append(distance)
			nearest = minf(nearest, distance)
			reached = reached or distance - spare < maxf(line.half_widths[i], line.half_widths[i + 1])
			to += 1
		if reached:
			var segments := PackedInt32Array()
			for k in distances.size():
				if distances[k] <= nearest + spare * 2.0:
					segments.append(entries[from + k].y)
			drops.append_array([kind, index, segments.size()])
			drops.append_array(segments)
		from = to


## Ground nobody can stand on: the ice of the walls, a crevasse, a chasm, the water
## (with `margin` to spare). Lake ice, arches and bridges are ground.
func is_open_ground(point: Vector2, margin: float = 0.0) -> bool:
	if wall_depth(point) > -margin:
		return false
	if crevasse_depth(point) > -margin or chasm_depth(point) > -margin:
		return false
	return water_depth(point) < -margin and hole_depth(point) < -margin


## Where a hopper may come down: clear of the walls (with room to spare), the falls and
## melting ice. Thin ice will do: the landing cracks it (NelvarIceHazards).
func is_safe_landing(point: Vector2) -> bool:
	return is_open_ground(point, 22.0) and wall_depth(point) < -26.0 \
		and hole_depth(point) < -30.0 and melt_depth(point) < -16.0


## The dark ceiling over the point (NelvarGround): all the cave is dark but the sun of the
## holes in the roof. A hall's ceiling is its index, a passage's halls.size() + its index;
## -1 under the sun and within CEILING_INSET of a wall.
func ceiling_at(point: Vector2) -> int:
	if wall_depth(point) > -CEILING_INSET or sun_at(point) >= CEILING_SUN:
		return -1
	var h := hall_at(point)
	if h >= 0:
		return h
	var passage := int(passage_near(point).x)
	return halls.size() + passage if passage >= 0 else -1


## Firm to drop on (NelvarGround): besides the drops and the things, clear of the walls
## and the pillars and off melting ice.
func is_firm_drop(point: Vector2, radius: float) -> bool:
	return wall_depth(point) < -radius and melt_depth(point) < -radius and super(point, radius)


## Ground a fall brings the player back to: off the lakes and the arches and bridges,
## away from the walls and every drop.
func is_safe_spot(point: Vector2) -> bool:
	var spare := NelvarPlayer.BODY_RADIUS + SAFE_MARGIN
	if wall_depth(point) > -(NelvarPlayer.BODY_RADIUS + 4.0) or lake_depth(point) > -SAFE_MARGIN:
		return false
	if crevasse_sample(point).x > -spare or chasm_sample(point).x > -spare:
		return false
	return geyser_at(point, NelvarPlayer.BODY_RADIUS + 8.0) == null


## The lakes' centres, then the anchors of the creatures in the walls.
func depth_anchors() -> PackedVector2Array:
	var anchors := super()
	anchors.append_array(wall_anchors)
	return anchors


# --- Paths for the spawner -------------------------------------------------------------

## Length of the way on foot from the player (path_origin) to the point (NelvarCavePaths);
## INF where it cannot be walked to (or is further than about 2600). For a moment after the
## walls or the seals change it is still the old way, unless `exact`.
func path_distance(point: Vector2, exact := false) -> float:
	if not path_origin.is_finite():
		return 0.0
	if _paths == null:
		_paths = NelvarCavePaths.new(self)
		_paths.block(seals, SEAL_THICK)
	return _paths.distance(path_origin, point, exact)


## Every physics step of the map: the way on foot is found again as the player moves on, a
## little a step.
func tend_paths() -> void:
	if _paths != null and path_origin.is_finite():
		_paths.tend(path_origin)


# --- Indexes ---------------------------------------------------------------------------

func _hall_cell(point: Vector2) -> Vector2i:
	return Vector2i((point / _HALL_CELL).floor())


func _line_cell(point: Vector2) -> Vector2i:
	return Vector2i((point / LINE_CELL).floor())


func index_halls() -> void:
	_hall_grid.clear()
	for h in halls.size():
		var shape := halls[h].shape
		var reach := Vector2.ONE * (shape.reach() + COLD_EDGE + 40.0)
		var from := _hall_cell(shape.center - reach)
		var to := _hall_cell(shape.center + reach)
		for y in range(from.y, to.y + 1):
			for x in range(from.x, to.x + 1):
				var key := Vector2i(x, y)
				if not _hall_grid.has(key):
					_hall_grid[key] = []
				_hall_grid[key].append(h)


## Lists each segment of `lines` (centre lines with half widths) in the cells round it.
func _index_lines(lines: Array, grid: Dictionary) -> void:
	grid.clear()
	for l in lines.size():
		var line: NelvarIceData.Crevasse = lines[l]
		var reach := Vector2.ONE * (line.widest() + _LINE_REACH)
		for i in line.points.size() - 1:
			var a := line.points[i]
			var b := line.points[i + 1]
			var from := _line_cell(a.min(b) - reach)
			var to := _line_cell(a.max(b) + reach)
			for y in range(from.y, to.y + 1):
				for x in range(from.x, to.x + 1):
					var key := Vector2i(x, y)
					if not grid.has(key):
						grid[key] = []
					grid[key].append(Vector2i(l, i))


func index_passages() -> void:
	_index_lines(passages, _passage_grid)


func index_chasms() -> void:
	_index_lines(chasms, chasm_grid)


## Called once the things are final: numbers and indexes everything. The halls and the
## passages are indexed already: the generator does it once they are laid out (the walls
## carved), and they do not change after.
func finish() -> void:
	index_chasms()
	super()
	_icy_cells.clear()
	for cell: Vector2i in _passage_grid:
		for entry: Vector2i in _passage_grid[cell]:
			if passages[entry.x].icy:
				_icy_cells[cell] = true
				break
	_drop_cells.clear()
	_drops_known = true
