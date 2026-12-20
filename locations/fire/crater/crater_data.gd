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
## Sinking: the floe comes up red-hot (RISE), cools (COOL); warns (WARN) and goes down
## (DESCENT) before its time under.
const RISE := 1.2
const COOL := 2.0
const WARN := 3.0
const DESCENT := 1.2

## What an enemy goes down into (fall_at): off the summit's edge, the lava.
enum Fall { NONE, EDGE, LAVA }


## The summit's edge: a radius per direction (a terrace pushes it out locally, which a
## few harmonics could not). Every Radial query works on it.
class Profile extends NelvarRadial:
	## Radii at TAU * i / size directions; linear in between.
	var radii := PackedFloat32Array()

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
	## Smallest and largest radius of the shape.
	var inner := 0.0
	var outer := 0.0

	func position_at(time: float) -> Vector2:
		return center + Vector2(drift.x * sin(drift.z * time + drift_phase.x),
			drift.y * sin(drift.w * time + drift_phase.y))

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


## The Fire Giant's lair (the map's mini-boss): at the tip of a cape far from the start, or on
## the rim's shore; it lies there as a heap by the lava.
class Lair:
	## Where it lies, and the way it faces (into the lava).
	var rest := Vector2.ZERO
	var face := Vector2.RIGHT
	## The cape it lies on, -1 on the rim's shore.
	var cape := -1
	## The ground before it, kept clear of solid things for the fight.
	var arena := Vector2.ZERO
	var arena_radius := 220.0
	## Patches of black crust round it: centre and radius (z).
	var spots: Array[Vector3] = []
	var appearance_seed := 0

	func covers(point: Vector2, margin: float = 0.0) -> bool:
		return point.distance_to(arena) < arena_radius + margin or point.distance_to(rest) < 90.0 + margin


## Линька (GDD §3.6): an empty stone husk in cooled ash on the rim, and the circle before it
## (on screen: below) where the Wanderer sheds.
class Shed:
	## The husk's foot (its origin) and the circle's middle out from it.
	var husk := Vector2.ZERO
	var spot := Vector2.ZERO
	var radius := 40.0
	var appearance_seed := 0


## A Version Mark (GDD §3.7): where one version of the Wanderer touched the volcano.
class Mark:
	## NelvarMutation.Version.
	var version := 0
	var spot := Vector2.ZERO
	var radius := 40.0
	var appearance_seed := 0


## A nest (GDD §3.8): where one kind of the volcano's enemies comes from.
class Nest:
	enum Kind { PTERODACTYL, SHARK }
	var kind := Kind.PTERODACTYL
	## The body's middle: the snag's foot on the rock, or the clutch in the lava by the shore.
	var spot := Vector2.ZERO
	## Where one stands on the shore to break the clutch (INF for the snag).
	var shore := Vector2.INF
	var radius := 40.0
	var appearance_seed := 0


## Тайник (GDD §3.9): an islet of rock in the very middle of the lake (on the vent), under a
## dome of heat that lets no one in while the geyser on the rock by it sleeps. The geyser's
## pressure leaks out through vents on its veins; slag plugs stop them. In the islet the
## Источник (the fruit under a living tree) and two Линьки.
class Cache:
	## The islet (a disc of rock) and its dome.
	var islet := Vector2.ZERO
	var islet_radius := 200.0
	var dome_radius := 224.0
	## The rock with the puzzle (a disc of rock), and where its ford to a broad floe is.
	var rock := Vector2.ZERO
	var rock_radius := 190.0
	var ford := Vector2.ZERO
	## The sleeping geyser on the rock and the islet's own, their mouths' radius; where each
	## throws to (on the islet, on the rock).
	var geyser := Vector2.ZERO
	var back := Vector2.ZERO
	var geyser_radius := 20.0
	var landing := Vector2.ZERO
	var return_landing := Vector2.ZERO
	## The vents, and whether each is on the geyser's veins.
	var vents: Array[Vector2] = []
	var live: Array[bool] = []
	var vent_radius := 16.0
	## The hot cracks at the rock's edge the two webs of veins come from: the geyser's (live)
	## first.
	var sources: Array[Vector2] = []
	## The veins: each a line from its source's side outward; whether it is the geyser's;
	## the vent it ends in (-1: the trunk to the geyser on the live web, a stretch of the
	## other web on to its next vent's branch).
	var veins: Array[PackedVector2Array] = []
	var vein_live: Array[bool] = []
	var vein_vent: Array[int] = []
	## Where the slag plugs lie at first (and come back to from the lava).
	var plugs: Array[Vector2] = []
	var plug_radius := 15.0
	## The living tree's foot (its thing is among the things), the fruit under it.
	var tree := Vector2.ZERO
	var spring := Vector2.ZERO
	var spring_radius := 60.0
	var sheds: Array[Shed] = []
	var appearance_seed := 0

	## Under the dome (`margin` beyond its edge).
	func in_dome(point: Vector2, margin: float = 0.0) -> bool:
		return point.distance_to(islet) < dome_radius + margin

	## On the islet's rock.
	func on_islet(point: Vector2) -> bool:
		return point.distance_to(islet) < islet_radius


## The summit's outer edge (the same object as `basin`) and the crater lake (`lakes[0]`).
var summit: Profile
var lake: NelvarRadial
var vent := Vector2.ZERO
var vent_radius := 72.0
## Open lava round the vent the floes keep out of (its radius from the vent): the vent's moat;
## on a map with Тайник wide enough for the islet and the rock by it.
var calm := 212.0
var capes: Array[Cape] = []
## Rock standing in the lake itself, blended in as the capes are: Тайник's islet and rock.
var rocks: Array[Cape] = []
## Тайник; null when the map has none.
var cache: Cache
var geysers: Array[Geyser] = []
## Patches of boiling lava: centre and radius (z).
var boils: Array[Vector3] = []
## The Fire Giant's lair; null when none fitted.
var giant_lair: Lair
## Линька; null when none fitted.
var shed: Shed
## The Version Marks, one a version (fewer only when four did not fit).
var marks: Array[Mark] = []
## The nests (GDD §3.8), each of another kind.
var nests: Array[Nest] = []
## Floes of magma crust.
var floes: Array[Isle] = []
## Floes by cell (index_floes).
var _floe_cells := {}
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
		ground = smooth_max(ground, cape.signed_distance(point), CAPE_BLEND)
	for rock in rocks:
		ground = smooth_max(ground, rock.signed_distance(point), CAPE_BLEND)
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


## A Fire Shark may come up here: deep enough, and not by the vent (its fountains and
## haze would hide the fin).
func can_swim_at(point: Vector2, radius: float) -> bool:
	return point.distance_to(vent) > vent_radius + 80.0 and swim_depth(point) >= radius


## The drop under an enemy (NelvarGround): past the summit's edge, then the lava between
## the floes as they are now, DROP_MARGIN in.
func fall_at(point: Vector2) -> int:
	if rim_depth(point) < -DROP_MARGIN:
		return Fall.EDGE
	if lava_depth_at(point, now) > DROP_MARGIN:
		return Fall.LAVA
	return Fall.NONE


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
## carrier_at and lava_depth_at.
func index_floes() -> void:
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


## Where a hopper may come down: firm ground or a floe that never sinks, out of fresh lava.
func is_safe_landing(point: Vector2) -> bool:
	if _sealed_off(point, 22.0):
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


## Тайник's islet: no enemy appears, lands or is dropped there (`margin` round its dome).
func _sealed_off(point: Vector2, margin: float) -> bool:
	return cache != null and cache.in_dome(point, margin)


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
