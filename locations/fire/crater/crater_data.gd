class_name NelvarCraterData
extends NelvarFireData
## The volcano: the top of one huge mountain. A broad rim of rock runs round
## the crater; the crater is a lake of lava filled almost to the brim, with the vent in
## its middle. Beyond the rim's outer edge is a sheer drop into clouds of ash far below;
## the camera, looking down from the south, sees the mountain's side under the southern
## edge and round the flanks (crater_ground.gdshader), not in the north.
##
## Broad floes of magma crust cover most of the lake, the ground to fight on: the lake is
## shared out between them, with winding channels of lava between neighbours (a step wide
## at their fords) and a ring of open lava along the shore (a step at its fords). Small
## floes, stepping stones, lie in the open lava. All of them sway together on one slow
## swell, hold whoever walks on them and carry them along. Some of the stones sink now
## and then (they warn first) and come up again red-hot; where a floe is and whether it is
## under depend on the time only, so every layout is reproducible.
##
## The summit's edge holds the player like a wall. The lava is a fall: a step over it
## holds for a moment (COYOTE_TIME), then the player goes down.
##
## NelvarCraterGenerator builds it; crater_ground.gdshader draws the same geometry: the
## lake and the capes are computed the same way there (lava_depth), the summit's edge is
## read from the same table of radii.

## A step over the lava or the edge holds this long (seconds) before it is a fall.
const COYOTE_TIME := 0.12
## Ground reaches this far past a floe's drawn edge (the body overhangs a little).
const EDGE_TOLERANCE := 6.0
## How round the capes meet the shore (world units).
const CAPE_BLEND := 48.0
## A gap this wide is crossed at a run (the run covers about 54 in COYOTE_TIME).
const RUN_GAP := 44.0
## Floes never come closer than this to each other.
const MIN_GAP := 8.0
## Floes: samples round the outline of a broad one and of a stone, the cells they are
## filed by, and how far past a floe's reach a query still finds it.
const ISLE_SAMPLES := 128
const STONE_SAMPLES := 64
const FLOE_CELL := 256.0
const FLOE_QUERY_MARGIN := 80.0
## Directions the lake's outline is measured in (index_floes).
const LAKE_SAMPLES := 256
## Sinking: the floe comes up red-hot (RISE), cools (COOL); warns (WARN) and goes down
## (DESCENT) before its time under.
const RISE := 1.2
const COOL := 2.0
const WARN := 3.0
const DESCENT := 1.2

## Nothing lands (a hopper, a blot of lava) this near a lava bubble's foot.
const BUBBLE_KEEP := 48.0

## What an enemy goes down into (fall_at): off the summit's edge, the lava.
enum Fall { NONE, EDGE, LAVA }


## The summit's edge: a radius per direction (a terrace pushes it out locally, which a
## few harmonics could not). Every Radial query works on it.
class Profile extends NelvarRadial:
	## Radii at TAU * i / size directions; linear in between.
	var radii := PackedFloat32Array()
	## No radius is smaller (measure(); 0: not measured).
	var inner := 0.0

	## Once the radii are final.
	func measure() -> void:
		inner = INF
		for radius in radii:
			inner = minf(inner, radius)

	func radius_at(angle: float) -> float:
		var count := radii.size()
		var t := fposmod(angle, TAU) / TAU * count
		var i := int(t)
		var f := t - float(i)
		i = i % count
		return lerpf(radii[i], radii[(i + 1) % count], f)

	func reach() -> float:
		var best := 0.0
		for radius in radii:
			best = maxf(best, radius)
		return best


## A tongue of rock from the shore into the lake, narrowing to a round tip.
class Cape:
	var angle := 0.0
	## Its axis: from under the rim to the centre of the round tip.
	var base := Vector2.ZERO
	var tip := Vector2.ZERO
	var half_width := 70.0
	var tip_width := 52.0
	var wobble := 0.06
	var wobble_phase := 0.0
	## A circle round all of it (measure(); INF: not measured): signed_distance() is never
	## more than the depth in this circle.
	var middle := Vector2.ZERO
	var span := INF

	## Once its shape is final.
	func measure() -> void:
		middle = (base + tip) * 0.5
		span = base.distance_to(tip) * 0.5 + maxf(half_width, tip_width) * (1.0 + absf(wobble)) + 1.0

	## Positive on the cape, world units (close to exact near its outline).
	func signed_distance(point: Vector2) -> float:
		var axis := tip - base
		var t := clampf((point - base).dot(axis) / maxf(axis.length_squared(), 0.0001), 0.0, 1.0)
		return width_at(t) - point.distance_to(base + axis * t)

	func width_at(t: float) -> float:
		return lerpf(half_width, tip_width, t) * (1.0 + wobble * sin(t * 9.0 + wobble_phase))

	## The point of the tip, furthest into the lake.
	func apex() -> Vector2:
		return tip + base.direction_to(tip) * width_at(1.0)


## The lake heaving before the volcano erupts (shake_floes()): all floes rock as one, over their
## own sway, harder and harder; as one, so the gaps between them stay as they were laid out.
class Quake:
	## How far (world units) and how fast (radians a second) on x and y; seconds to its height.
	const REACH := Vector2(3.0, 6.0)
	const PACE := Vector2(3.7, 5.2)
	const GROWTH := 7.0
	## The clock's time it began at.
	var since := 0.0

	func offset_at(time: float) -> Vector2:
		var turn := PACE * (time - since)
		return REACH * Vector2(sin(turn.x), sin(turn.y)) * smoothstep(0.0, GROWTH, time - since)


## A floe of magma crust swaying round its own place. Its outline is a table of radii
## round that place, evenly round the circle and straight in between: the logic, the
## art and the gaps between floes all read the same table.
class Isle:
	var id := 0
	## One of the broad floes the lake is shared out into (they never sink); else a stone.
	var broad := false
	var center := Vector2.ZERO
	## Its sway round `center`: reach on x and y, radians per second on each, phases.
	var drift := Vector4.ZERO
	var drift_phase := Vector2.ZERO
	var outline := PackedVector2Array()
	var radii := PackedFloat32Array()
	## Sinking by itself: seconds per cycle (0: never), where it starts, time under.
	var sink_period := 0.0
	var sink_phase := 0.0
	var sink_under := 6.0
	var appearance_seed := 0
	## The lake heaving, the same for all floes; null: it lies still.
	var quake: Quake
	## Smallest and largest radius of the shape.
	var inner := 0.0
	var outer := 0.0

	func position_at(time: float) -> Vector2:
		return center + offset_at(time)

	## How far the swell has taken it from its place at `time`: what stands on it moves as much.
	func offset_at(time: float) -> Vector2:
		var sway := Vector2(drift.x * sin(drift.z * time + drift_phase.x), drift.y * sin(drift.w * time + drift_phase.y))
		return sway if quake == null else sway + quake.offset_at(time)

	func sinks() -> bool:
		return sink_period > 0.0

	## Furthest a floe strays from its place.
	func drift_reach() -> float:
		return Vector2(drift.x, drift.y).length()

	## The outline's points from `radii`, its smallest and largest radius.
	func tabulate() -> void:
		var count := radii.size()
		outline.resize(count)
		inner = INF
		outer = 0.0
		for i in count:
			outline[i] = Vector2.from_angle(TAU * i / count) * radii[i]
			inner = minf(inner, radii[i])
			outer = maxf(outer, radii[i])

	## The outline's radius in a direction from its place.
	func radius_at(angle: float) -> float:
		var count := radii.size()
		var t := fposmod(angle, TAU) / TAU * count
		var i := int(t) % count
		return lerpf(radii[i], radii[(i + 1) % count], t - floorf(t))

	## Positive inside, world units, from its place: along the ray from it (exact on the
	## outline, close to it nearby).
	func signed_distance(local: Vector2) -> float:
		if local.length_squared() < 0.0001:
			return radii[0]
		return radius_at(local.angle()) - local.length()

	## How far under it is, 0..1: the lava eats it from the edge inwards.
	func sink_at(time: float) -> float:
		return _cycle(time).x

	## 0..1 in the seconds before it goes down by itself.
	func warn_at(time: float) -> float:
		return _cycle(time).y

	## 1 as it comes up red-hot, 0 once cooled.
	func hot_at(time: float) -> float:
		return _cycle(time).z

	## How deep into it the lava eats when it is fully under: past its core, so nothing
	## of it is left.
	func sink_depth() -> float:
		return outer + 8.0

	## Positive on its solid part, world units.
	func depth_at(point: Vector2, time: float) -> float:
		var local := point - position_at(time)
		var far := local.length_squared()
		if far > (outer + 200.0) * (outer + 200.0):
			return outer - sqrt(far)
		return signed_distance(local) - sink_at(time) * sink_depth()

	## (sink, warning, heat) of the cycle at `time`.
	func _cycle(time: float) -> Vector3:
		if sink_period <= 0.0:
			return Vector3.ZERO
		var c := fposmod(time + sink_phase, sink_period)
		var under_at := sink_period - sink_under
		var down_at := under_at - DESCENT
		var warn_at_time := down_at - WARN
		if c < RISE:
			return Vector3(1.0 - c / RISE, 0.0, 1.0)
		if c < RISE + COOL:
			return Vector3(0.0, 0.0, 1.0 - (c - RISE) / COOL)
		if c >= under_at:
			return Vector3(1.0, 1.0, 0.0)
		if c >= down_at:
			return Vector3((c - down_at) / DESCENT, 1.0, 0.0)
		if c >= warn_at_time:
			return Vector3(0.0, (c - warn_at_time) / WARN, 0.0)
		return Vector3.ZERO


## A geyser on the rim: rests, warns, then throws up a column of steam and fire.
class Geyser:
	const WARN_TIME := 1.5
	const BURST_TIME := 0.9
	var position := Vector2.ZERO
	## The mouth.
	var radius := 18.0
	var period := 12.0
	var phase := 0.0
	## Index of the cape it stands on, -1 on the rim.
	var cape := -1

	## 0 at rest, 1 warning, 2 erupting.
	func stage_at(time: float) -> int:
		var c := fposmod(time + phase, period)
		if c >= period - BURST_TIME:
			return 2
		if c >= period - BURST_TIME - WARN_TIME:
			return 1
		return 0

	## Progress through the current stage, 0..1.
	func progress_at(time: float) -> float:
		var c := fposmod(time + phase, period)
		match stage_at(time):
			2:
				return (c - (period - BURST_TIME)) / BURST_TIME
			1:
				return (c - (period - BURST_TIME - WARN_TIME)) / WARN_TIME
		return c / (period - BURST_TIME - WARN_TIME)


## The Fire Giant's lair (the map's mini-boss): by the edge of a broad floe far from the start,
## or where none fits at the tip of a cape or on the rim's shore; it lies there as a heap by the
## lava. On a floe its points are where they are while the floe rests at its place.
class Lair:
	## Where it lies, and the way it faces (into the lava).
	var rest := Vector2.ZERO
	var face := Vector2.RIGHT
	## The broad floe it lies on and floats with; null on the rock.
	var floe: Isle
	## The cape it lies on, -1 on a floe or the rim's shore.
	var cape := -1
	## The ground before it, kept clear of solid things for the fight.
	var arena := Vector2.ZERO
	var arena_radius := 220.0
	## Patches of black crust round it: centre and radius (z).
	var spots: Array[Vector3] = []
	var appearance_seed := 0

	func covers(point: Vector2, margin: float = 0.0) -> bool:
		return point.distance_to(arena) < arena_radius + margin or point.distance_to(rest) < 90.0 + margin


## Линька (GDD §3.6): an empty stone husk (a fire worm's head) in cooled ash on the rim or on a broad floe, and the
## circle before it (on screen: below) where the Wanderer sheds.
class Shed:
	## The husk's foot (its origin) and the circle's middle out from it; on a floe, where they
	## are while it rests at its place.
	var husk := Vector2.ZERO
	var spot := Vector2.ZERO
	## The broad floe it stands on and floats with; null on the rim.
	var floe: Isle
	var radius := 40.0
	var appearance_seed := 0


## A Version Mark (GDD §3.7): where one version of the Wanderer touched the volcano.
class Mark:
	## NelvarMutation.Version.
	var version := 0
	## On a floe, where it is while the floe rests at its place.
	var spot := Vector2.ZERO
	## The broad floe it lies on and floats with; null on the rim.
	var floe: Isle
	var radius := 40.0
	var appearance_seed := 0


## A nest (GDD §3.8): where one kind of the volcano's enemies comes from.
class Nest:
	enum Kind { PTERODACTYL, SHARK }
	var kind := Kind.PTERODACTYL
	## The body's middle: the snag's foot on the rock, or the clutch in the lava by the shore
	## (on a floe or by one, where it is while the floe rests at its place).
	var spot := Vector2.ZERO
	## Where one stands on the shore to break the clutch (INF for the snag).
	var shore := Vector2.INF
	## The broad floe the snag stands on, or whose edge the clutch lies by, and floats with;
	## null on the rim.
	var floe: Isle
	var radius := 40.0
	var appearance_seed := 0


## A lava bubble (GDD §3.9): a hump of cooled crust by the lava, on the rim's shore or at a
## broad floe's edge (it floats with the floe: its points are where they are while the floe
## rests at its place), hollow under its roof. Its outline is a table of radii round its middle (as a floe's). Three
## seams at its foot open it to the Fire Shark's fire only: the shore seam by the lava (its
## lunge), the two far seams on the land side (its spit). One of the map's bubbles hides
## Тайник: it has all three signs (`thaw`: ash melts on it, `gold`: the light between its plates is
## golden and flickers, `sprouts`: ember grass at its foot); each empty one lacks one or two.
class Bubble:
	enum Seam { SHORE, FAR_A, FAR_B }
	var center := Vector2.ZERO
	var radii := PackedFloat32Array()
	## The hump's height over its foot; the rim of broken crust round its base once the roof is
	## down (flat: one walks over it).
	var height := 54.0
	var wall := 16.0
	var real := false
	var thaw := false
	var gold := false
	var sprouts := false
	## The seams' middles on the crust at its foot, by Seam; where one stands outside each
	## (the spit falls there; for the shore seam where the lunge's strip ends past it);
	## lava a Fire Shark comes up in by the shore seam (it lunges from there).
	var seams: Array[Vector2] = []
	var stands: Array[Vector2] = []
	var shore_lava := Vector2.ZERO
	## The broad floe it stands on; null on the rim.
	var floe: Isle
	var appearance_seed := 0

	func radius_at(angle: float) -> float:
		var count := radii.size()
		var t := fposmod(angle, TAU) / TAU * count
		var i := int(t) % count
		return lerpf(radii[i], radii[(i + 1) % count], t - floorf(t))

	func smallest() -> float:
		var best := INF
		for radius in radii:
			best = minf(best, radius)
		return best

	func largest() -> float:
		var best := 0.0
		for radius in radii:
			best = maxf(best, radius)
		return best

	## Positive inside its outline, world units (along the ray from its middle).
	func signed_distance(point: Vector2) -> float:
		var local := point - center
		if local.length_squared() < 0.0001:
			return radii[0]
		return radius_at(local.angle()) - local.length()

	## Under its crust (`margin` beyond its foot).
	func covers(point: Vector2, margin: float = 0.0) -> bool:
		return signed_distance(point) > -margin

	## On its base past the rim, once the roof is down.
	func inside(point: Vector2) -> bool:
		return signed_distance(point) > wall

	## The outline (world), `count` points evenly round, `grow` past the foot.
	func outline(count: int, grow: float = 0.0) -> PackedVector2Array:
		var points := PackedVector2Array()
		for i in count:
			var angle := TAU * i / count
			points.append(center + Vector2.from_angle(angle) * (radius_at(angle) + grow))
		return points

	## How many of the three signs it has.
	func signs() -> int:
		return int(thaw) + int(gold) + int(sprouts)


## Тайник (GDD §3.9): the real lava bubble; under its roof the living tree, the Источник (the
## fruit under it) and two Линьки (husks grown into its wall, the circles before them).
class Cache:
	var bubble: Bubble
	## The living tree's foot (its thing is among the things), the fruit under it.
	var tree := Vector2.ZERO
	var spring := Vector2.ZERO
	var spring_radius := 60.0
	var sheds: Array[Shed] = []
	var appearance_seed := 0

	## Inside the bubble's wall.
	func contains(point: Vector2) -> bool:
		return bubble.inside(point)


## The summit's outer edge (the same object as `basin`) and the crater lake (`lakes[0]`).
var summit: Profile
var lake: NelvarRadial
var vent := Vector2.ZERO
var vent_radius := 72.0
var capes: Array[Cape] = []
## Тайник; null when the map has none. Its bubble first, then the empty ones (none without it).
var cache: Cache
var bubbles: Array[Bubble] = []
var geysers: Array[Geyser] = []
## Patches of boiling lava: centre and radius (z).
var boils: Array[Vector3] = []
## The Fire Giant's lair; null when none fitted.
var giant_lair: Lair
## Линька; null when none fitted.
var shed: Shed
## The Version Marks, one a version (fewer only when four did not fit).
var marks: Array[Mark] = []
## The nests (GDD §3.8), two of a kind at most.
var nests: Array[Nest] = []
## Floes of magma crust.
var floes: Array[Isle] = []
## Floes by cell (index_floes).
var _floe_cells := {}
## The lake's signed_distance() changes by no more than this a world unit off the lake
## (index_floes, for lava_edge; INF: not measured).
var _lake_slope := INF
## Broad places of the rim: direction and angular half-width.
var terraces: Array[Vector2] = []
## Fresh lava on the rim (NelvarCraterMain keeps it current): centre and radius (z).
var fresh_lava: Array[Vector3] = []
## The shared clock (NelvarCraterMain sets it each physics frame): hoppers ask where to
## land without a time.
var now := 0.0


## Positive on the summit, negative past its edge, world units.
func rim_depth(point: Vector2) -> float:
	return summit.signed_distance(point)


## How wide the rim is in a direction (from the lake's shore to the edge).
func rim_width_at(angle: float) -> float:
	return summit.radius_at(angle) - lake.radius_at(angle)


## How deep the point lies in the lake's lava, world units: positive in it, negative on
## the rim and the capes. Floes are not counted (lava_depth_at).
func lava_depth(point: Vector2) -> float:
	var ground := -lake.signed_distance(point)
	if ground > 600.0:
		return -ground
	for cape in capes:
		# Too far off to change anything: smooth_max() blends over CAPE_BLEND.
		if cape.span - point.distance_to(cape.middle) <= ground - CAPE_BLEND:
			continue
		ground = smooth_max(ground, cape.signed_distance(point), CAPE_BLEND)
	return -ground


## The same with the floes as they are at `time` (sunk ones count less).
func lava_depth_at(point: Vector2, time: float) -> float:
	var depth := lava_depth(point)
	if depth <= 0.0:
		return depth
	for floe: Isle in _floes_near(point):
		depth = minf(depth, -floe.depth_at(point, time))
	return depth


## The lake's lava as it is now, round the floes (NelvarGround: the Fire Shark swims in it).
func swim_depth(point: Vector2) -> float:
	return lava_depth_at(point, now)


## Lava at the point now: on a floe (most of what is asked) the lake need not be measured.
func is_lava_at(point: Vector2) -> bool:
	for floe: Isle in _floes_near(point):
		if floe.depth_at(point, now) >= 0.0:
			return false
	return lava_depth(point) > 0.0


## The same answer as step by step (NelvarGround), cheaper: on the rim there is no lava till
## the lake's outline (the capes only add rock), on a floe none inside its smallest radius,
## and the floes the way may cross are looked up once.
func lava_edge(from: Vector2, way: Vector2, reach: float, step: float) -> float:
	var free := -lake.signed_distance(from) / _lake_slope - 0.1
	if free > reach:
		return INF
	var isles: Array[Isle] = []
	var places := PackedVector2Array()
	var eaten := PackedFloat32Array()
	var to := from + way * reach
	var lo := (from.min(to) / FLOE_CELL).floor()
	var hi := (from.max(to) / FLOE_CELL).floor()
	for y in range(int(lo.y), int(hi.y) + 1):
		for x in range(int(lo.x), int(hi.x) + 1):
			for floe: Isle in _floe_cells.get(Vector2i(x, y), []):
				var local := from - floe.position_at(now)
				var near := floe.outer + reach + 1.0
				if local.length_squared() > near * near or isles.has(floe):
					continue
				var sunk := floe.sink_at(now) * floe.sink_depth()
				isles.append(floe)
				places.append(floe.position_at(now))
				eaten.append(sunk)
				var room := floe.inner * floe.inner - local.length_squared()
				if sunk <= 0.0 and room > 0.0:
					var along := local.dot(way)
					free = maxf(free, sqrt(along * along + room) - along - 0.1)
	var d := maxf(step, ceilf(free / step) * step)
	while d <= reach:
		var point := from + way * d
		var on_floe := false
		for i in isles.size():
			if isles[i].signed_distance(point - places[i]) - eaten[i] >= 0.0:
				on_floe = true
				break
		if not on_floe and lava_depth(point) > 0.0:
			return d
		d += step
	return INF


## A Fire Shark may come up here: deep enough, and not by the vent (its fountains and
## haze would hide the fin).
func can_swim_at(point: Vector2, radius: float) -> bool:
	return point.distance_to(vent) > vent_radius + 80.0 and swim_depth(point) >= radius


## The drop under an enemy (NelvarGround): past the summit's edge, then the lava between
## the floes as they are now, DROP_MARGIN in.
func fall_at(point: Vector2) -> int:
	if point.distance_squared_to(summit.center) > summit.inner * summit.inner \
			and rim_depth(point) < -DROP_MARGIN:
		return Fall.EDGE
	return Fall.LAVA if _over_lava(point) else Fall.NONE


## lava_depth_at(point, now) > DROP_MARGIN, the cheap answers first (the enemies ask this
## many times a physics step): the capes only add ground, so off the lake's own outline they
## need not be measured, nor under a floe.
func _over_lava(point: Vector2) -> bool:
	if lake.signed_distance(point) <= DROP_MARGIN:
		return false
	for floe: Isle in _floes_near(point):
		if -floe.depth_at(point, now) <= DROP_MARGIN:
			return false
	return lava_depth(point) > DROP_MARGIN


## The nearest point of the lava (as it is now, round the floes) within `reach` of the point,
## or Vector2.INF (NelvarGround: a pusher stands so that the lava is behind the player). The
## summit's edge holds the player, so it is no drop here.
func nearest_drop(point: Vector2, reach: float) -> Vector2:
	if lava_depth_at(point, now) > DROP_MARGIN:
		return point
	var radius := 16.0
	while radius <= reach:
		var steps := maxi(12, ceili(TAU * radius / 24.0))
		var best := Vector2.INF
		for i in steps:
			var at := point + Vector2.from_angle(TAU * i / steps) * radius
			if lava_depth_at(at, now) > DROP_MARGIN:
				best = at
				break
		if best.is_finite():
			return best
		radius += 16.0
	return Vector2.INF


## The floe under the point at `time` (it carries whoever stands on it), or null. Ground
## past its edge by `margin` counts.
func carrier_at(point: Vector2, time: float, margin: float = EDGE_TOLERANCE) -> Isle:
	for floe: Isle in _floes_near(point):
		if floe.depth_at(point, time) > -margin:
			return floe
	return null


## Files the floes by the cells their sway can reach, with room for the margins asked of
## carrier_at and lava_depth_at; measures the lake's outline for lava_edge.
func index_floes() -> void:
	var smallest := INF
	var steepest := 0.0
	var before := lake.radius_at(0.0)
	for i in range(1, LAKE_SAMPLES + 1):
		var radius := lake.radius_at(TAU * i / LAKE_SAMPLES)
		smallest = minf(smallest, radius)
		steepest = maxf(steepest, absf(radius - before) * LAKE_SAMPLES / TAU)
		before = radius
	# A tenth to spare for what lies between the samples.
	_lake_slope = Vector2(1.0, steepest / smallest).length() * 1.1
	_floe_cells.clear()
	for floe in floes:
		var reach := floe.outer + floe.drift_reach() + FLOE_QUERY_MARGIN
		var lo := ((floe.center - Vector2.ONE * reach) / FLOE_CELL).floor()
		var hi := ((floe.center + Vector2.ONE * reach) / FLOE_CELL).floor()
		for y in range(int(lo.y), int(hi.y) + 1):
			for x in range(int(lo.x), int(hi.x) + 1):
				var key := Vector2i(x, y)
				if not _floe_cells.has(key):
					_floe_cells[key] = []
				_floe_cells[key].append(floe)


## The floes begin to rock (Quake) at `now`, or lie still again.
func shake_floes(on: bool) -> void:
	var quake: Quake = null
	if on:
		quake = Quake.new()
		quake.since = now
	for floe in floes:
		floe.quake = quake


func _floes_near(point: Vector2) -> Array:
	return _floe_cells.get(Vector2i((point / FLOE_CELL).floor()), [])


## The geyser whose mouth is under the point (`margin` beyond it), or null.
func geyser_at(point: Vector2, margin: float = 0.0) -> Geyser:
	for geyser in geysers:
		if point.distance_to(geyser.position) < geyser.radius + margin:
			return geyser
	return null


## Standing ground: on the summit, off the lava (capes count), out of the
## geysers' mouths; `margin` to spare.
func is_open_ground(point: Vector2, margin: float = 0.0) -> bool:
	if rim_depth(point) < margin:
		return false
	if lava_depth(point) > -margin:
		return false
	return geyser_at(point, margin) == null


## Where a hopper may come down: firm ground or a floe that never sinks, out of fresh lava;
## not on or by a lava bubble (a Fire Shark's clot falling on a seam leaves no lava there).
func is_safe_landing(point: Vector2) -> bool:
	if _sealed_off(point, BUBBLE_KEEP):
		return false
	if not is_open_ground(point, 22.0) and steady_floe_at(point, 22.0) == null:
		return false
	return not _in_fresh_lava(point, 16.0)


## Where the Pterodactyl may drop the player: a safe landing (rock or a floe that never
## sinks, well in from the lava and the edge, out of fresh lava) clear of solid things.
func is_firm_drop(point: Vector2, radius: float) -> bool:
	return is_safe_landing(point) and not hits_solid(point, radius)


## Where an enemy may appear: clear rock on the rim or a floe that never sinks (as it is
## at `now`), `radius` in from its edge, out of fresh lava.
func can_spawn_at(point: Vector2, radius: float) -> bool:
	if _sealed_off(point, radius):
		return false
	if not has_clearance(point, radius) and steady_floe_at(point, radius) == null:
		return false
	return not _in_fresh_lava(point, radius)


## The floe that never sinks under the point at `now`, `margin` in from its edge, or null.
func steady_floe_at(point: Vector2, margin: float = 0.0) -> Isle:
	for floe: Isle in _floes_near(point):
		if not floe.sinks() and floe.depth_at(point, now) >= margin:
			return floe
	return null


## The lava bubbles: no enemy appears, lands or is dropped on or in one (`margin` round it);
## no blot of lava comes there (a clot of the Fire Shark falling on a seam burns it instead).
func _sealed_off(point: Vector2, margin: float) -> bool:
	return bubble_at(point, margin) != null


## The lava bubble covering the point (`margin` beyond its foot) at `now`, or null.
func bubble_at(point: Vector2, margin: float = 0.0) -> Bubble:
	for bubble in bubbles:
		var at := point - bubble.floe.offset_at(now) if bubble.floe != null else point
		if bubble.covers(at, margin):
			return bubble
	return null


## The broad floe a point lies on while the floes rest at their places (what stands there
## floats with it), or null.
func floe_under(point: Vector2) -> Isle:
	for floe: Isle in _floes_near(point):
		if floe.broad and floe.signed_distance(point - floe.center) > 0.0:
			return floe
	return null


## How far in from the lava a point lies while the floes rest at their places: on the rim
## (`floe` null; capes count) or on `floe` (along the ray from its place, as its outline).
## Negative over the lava.
func land_at(point: Vector2, floe: Isle = null) -> float:
	return floe.signed_distance(point - floe.center) if floe != null else -lava_depth(point)


func _in_fresh_lava(point: Vector2, margin: float) -> bool:
	for area in fresh_lava:
		if point.distance_to(Vector2(area.x, area.y)) < area.z + margin:
			return true
	return false


## Smooth maximum: rounds the corner where two shapes meet over about `k`.
static func smooth_max(a: float, b: float, k: float) -> float:
	var h := maxf(k - absf(a - b), 0.0) / k
	return maxf(a, b) + h * h * k * 0.25


## Narrowest lava between two floes at `time`, measured from each one's outline along rays
## from the other's place: never less than the true gap, exact in sign (negative once
## they overlap). Fit for long and lobed shapes.
static func floe_gap(a: Isle, b: Isle, time: float) -> float:
	return gap_at(a, b, b.position_at(time) - a.position_at(time))


## floe_gap with b's place `offset` from a's.
static func gap_at(a: Isle, b: Isle, offset: Vector2) -> float:
	var best := INF
	for point in a.outline:
		var p := point - offset
		best = minf(best, p.length() - b.radius_at(p.angle()))
	for point in b.outline:
		var q := point + offset
		best = minf(best, q.length() - a.radius_at(q.angle()))
	return best


## Most two floes on the same swell move apart or together.
static func sway_between(a: Isle, b: Isle) -> float:
	var d := (a.drift_phase - b.drift_phase) * 0.5
	return Vector2(2.0 * a.drift.x * absf(sin(d.x)), 2.0 * a.drift.y * absf(sin(d.y))).length()
