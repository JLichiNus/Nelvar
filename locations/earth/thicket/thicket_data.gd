class_name NelvarThicketData
extends NelvarEarthData
## The giant forest: the floor of a forest of giants with the player the size of
## a beetle. A ring of trunks wider than the screen closes the floor in (on the south side
## a low bank of roots instead, so nothing stands between the camera and the floor);
## inside stand a few more giants. Clearings in the
## crowns are the arenas, ant trails join them; ponds with lily pads and leaves drifting
## round them as rafts; one fallen giant with a tunnel through it.
##
## Built on the earth's data (NelvarEarthData): the floor's outline is its NelvarRadial
## `valley`, the trails, clearings and ponds are its own, the things are its Things (the
## kinds of this map are in its Kind), so NelvarEarthThing, the spawner and the earth's
## painter work with it unchanged.
##
## NelvarThicketGenerator builds it; the floor shader, NelvarGiantPainter and
## NelvarThicketPainter draw it. Everything here is static except the few runtime states
## the map keeps on it (the rafts sinking, the puffballs growing back).

## A step into the water holds this long (seconds) before it is a fall.
const COYOTE_TIME := 0.12
## Ground reaches this far past a pad's or a raft's drawn edge.
const EDGE_TOLERANCE := 6.0
## A gap this wide is crossed at a run (a run covers about 54 in COYOTE_TIME).
const RUN_GAP := 44.0
## Safe ground keeps this much from the water.
const SAFE_MARGIN := 18.0
## The fallen giant's sprite is cut into pieces this long.
const PIECE := 64.0
## How far the sun of a clearing spills under the crowns.
const SUN_EDGE := 120.0
## Smallest raft that holds a standing player; smaller ones sink under them.
const SMALL_RAFT := 140.0
## Damp ground round the pond shores, the trunks' feet and the puffballs.
const DAMP_POND := 220.0
const DAMP_TRUNK := 170.0
const DAMP_SPOT := 160.0

enum Wood { OAK, PINE, BIRCH, DEAD }
## What an enemy goes down into (fall_at): the water.
enum Fall { NONE, WATER }


## A trunk wider than the screen: its collision is the circle of its base.
class Giant:
	var id := 0
	var center := Vector2.ZERO
	var radius := 300.0
	var species := Wood.OAK
	## Seen height of the trunk (world units) before it melts into the dark of the crown.
	var height := 900.0
	## Stands in the ring round the floor (outside the boundary).
	var ring := false
	## Oaks: acorns fall within this distance of the centre (not on clearings).
	var crown := 850.0
	var appearance_seed := 0
	## Тайник's giant: its hollow, from the centre (world units, up the screen); INF on the
	## others (their art may give them one of its own).
	var hollow := Vector2.INF

	func edge_distance(point: Vector2) -> float:
		return point.distance_to(center) - radius


## A lily pad: never sinks, holds the player.
class Lily:
	var id := 0
	var pond := 0
	var center := Vector2.ZERO
	var radius := 100.0
	var appearance_seed := 0


## A fallen leaf drifting round its pond on a slow loop; where it is depends on the time
## only. It never turns.
class Raft:
	var id := 0
	var pond := 0
	var length := 160.0
	var width := 72.0
	var angle := 0.0
	var period := 90.0
	var phase := 0.0
	var appearance_seed := 0
	## Runtime: how far under it is now, 0..1 (small ones sink under a standing player).
	var sink := 0.0
	var _loop: PondLoop

	func small() -> bool:
		return length < SMALL_RAFT

	func position_at(time: float) -> Vector2:
		return _loop.point_at(phase + TAU * time / period)

	## Positive inside the leaf: how far the point is from its edge along the ray from the
	## leaf's middle (never less than the true distance outside it).
	func depth_at(point: Vector2, time: float) -> float:
		var local := (point - position_at(time)).rotated(-angle)
		var axes := Vector2(length, width) * 0.5
		var q := (local / axes).length()
		if q < 0.0001:
			return minf(axes.x, axes.y)
		return local.length() * (1.0 / q - 1.0)

	func holds(point: Vector2, time: float, tolerance: float) -> bool:
		return sink < 0.5 and depth_at(point, time) > -tolerance

	## Furthest the leaf reaches from its middle along `direction`.
	func support(direction: Vector2) -> float:
		var t := Vector2.from_angle(angle)
		var n := t.orthogonal()
		return Vector2(length * 0.5 * direction.dot(t), width * 0.5 * direction.dot(n)).length()


## The loop the rafts of a pond follow: a radius per direction round the pond's middle.
class PondLoop:
	var center := Vector2.ZERO
	var radii := PackedFloat32Array()

	func radius_at(angle: float) -> float:
		var count := radii.size()
		var t := fposmod(angle, TAU) / TAU * count
		var i := int(t)
		return lerpf(radii[i % count], radii[(i + 1) % count], t - float(i))

	func point_at(angle: float) -> Vector2:
		return center + Vector2.from_angle(angle) * radius_at(angle)


## The fallen giant: a hollow trunk lying almost across the screen with its torn-out
## roots standing on edge at one end. Inside runs a tunnel, open at the broken end and
## through breaches in the south side.
class Fallen:
	## The axis: from the root plate to the broken end.
	var start := Vector2.ZERO
	var end := Vector2.ZERO
	## Outer half thickness and the tunnel's half width.
	var radius := 160.0
	var tunnel := 80.0
	## Along the axis from `start`: where each breach in the south side is, and its width.
	var breaches := PackedVector2Array()
	## The root plate: its middle, half width across the axis, half thickness along it.
	var plate_center := Vector2.ZERO
	var plate_half := 300.0
	var plate_depth := 70.0
	var appearance_seed := 0

	func axis() -> Vector2:
		return start.direction_to(end)

	## Across the axis, towards the screen's bottom.
	func normal() -> Vector2:
		var n := axis().orthogonal()
		return n if n.y >= 0.0 else -n

	func length() -> float:
		return start.distance_to(end)

	## (along from start, across towards the south side).
	func local(point: Vector2) -> Vector2:
		var offset := point - start
		return Vector2(offset.dot(axis()), offset.dot(normal()))

	## True within the trunk's footprint (shell or tunnel), `margin` beyond it.
	func covers(point: Vector2, margin: float = 0.0) -> bool:
		var l := local(point)
		return l.x > -margin and l.x < length() + margin and absf(l.y) < radius + margin

	## True in a breach's gap through the south wall.
	func in_breach(along: float) -> bool:
		for breach in breaches:
			if absf(along - breach.x) < breach.y * 0.5:
				return true
		return false

	## True on the shell (a wall), the closed end or the root plate, `margin` beyond.
	func blocks(point: Vector2, margin: float = 0.0) -> bool:
		if plate_blocks(point, margin):
			return true
		var l := local(point)
		if l.x < -margin or l.x > length() + margin or absf(l.y) > radius + margin:
			return false
		if absf(l.y) < tunnel - margin:
			# The tunnel: the plate end is closed.
			return l.x < plate_depth + margin
		if l.y > 0.0 and in_breach(l.x) and l.x > plate_depth:
			return false
		return true

	func plate_blocks(point: Vector2, margin: float = 0.0) -> bool:
		var offset := point - plate_center
		var q := Vector2(offset.dot(axis()) / (plate_depth + margin), offset.dot(normal()) / (plate_half + margin))
		return q.length_squared() < 1.0


## A puffball: bursts into a cloud of spores, grows back.
class Puffball:
	var id := 0
	var center := Vector2.ZERO
	var radius := 36.0
	var appearance_seed := 0
	## Runtime: seconds until it stands whole again (0: whole).
	var regrow := 0.0

	func solid() -> bool:
		return radius >= 40.0

	func whole() -> bool:
		return regrow <= 0.0


## A Mushroom (NelvarMushroom on the map) asleep among the puffballs, passing for one of them.
class Mushroom:
	## On the map's pixel grid (its look keeps to it).
	var center := Vector2.ZERO
	## The puffball it passes for.
	var radius := 34.0
	var appearance_seed := 0


## A spider's web at the foot of a giant (NelvarSpiderWeb on the map), stretched between
## two roots out of its trunk on the south side; the giant's spider sits in the crown over it.
class Web:
	## The giant's id.
	var giant := 0
	## Where on the bark it comes from (radians from the giant's centre).
	var angle := 0.0
	## a_from, a_to, b_from, b_to: the two roots, from the bark out to their ends.
	var roots := PackedVector2Array()
	## Its outline (world): NelvarSpiderWeb.outline(roots).
	var polygon := PackedVector2Array()
	var bounds := Rect2()
	var appearance_seed := 0

	## Inside, or within `margin` of its edge.
	func touches(point: Vector2, margin: float = 0.0) -> bool:
		if not bounds.grow(margin).has_point(point):
			return false
		if Geometry2D.is_point_in_polygon(point, polygon):
			return true
		if margin <= 0.0:
			return false
		for i in polygon.size():
			var closest := Geometry2D.get_closest_point_to_segment(point, polygon[i], polygon[(i + 1) % polygon.size()])
			if closest.distance_to(point) < margin:
				return true
		return false


## Extra things this map knows about beside the earth's: a flag for low obstacles and
## the footprints of the long ones.
## The Rhino Beetle's lair (the map's mini-boss): by the roots of an inner giant on the edge
## of a clearing far from the start, the ground before it clear for the fight.
class Lair:
	var giant := 0
	## The clearing before it (-1: open ground away from the clearings).
	var clearing := 0
	## Where it digs, out from the bark (the first: where it starts), and the way each faces
	## (into the bark).
	var spots := PackedVector2Array()
	var faces := PackedVector2Array()
	## The ground before it, kept clear of solid things.
	var arena := Vector2.ZERO
	var arena_radius := 320.0
	var appearance_seed := 0

	func covers(point: Vector2, margin: float = 0.0) -> bool:
		return point.distance_to(arena) < arena_radius + margin


## Линька (GDD §3.6): a cicada's cast skin clinging to the bark of an inner giant, low on
## its south side, and the circle before it where the Wanderer sheds.
class Shed:
	var giant := 0
	## Where the skin clings, at the foot of the bark, and the circle's middle out from it.
	var bark := Vector2.ZERO
	var spot := Vector2.ZERO
	var radius := 40.0
	var appearance_seed := 0


## A Version Mark (GDD §3.7): where one version of the Wanderer touched the forest.
class Mark:
	## NelvarMutation.Version.
	var version := 0
	var spot := Vector2.ZERO
	var radius := 40.0
	var appearance_seed := 0


## A nest (GDD §3.8): where one kind of the forest's enemies comes from.
class Nest:
	enum Kind { ANTS, WHISTLER }
	var kind := Kind.ANTS
	## The body's middle on the floor: the ants' hill, or the foot of the bubbles where they
	## cling to the bark (`bark`, else INF).
	var spot := Vector2.ZERO
	var bark := Vector2.INF
	var radius := 40.0
	var appearance_seed := 0


## An old puffball of Тайник's chain (NelvarOldPuffballs): grey, wrinkled, bigger than the
## others. A rooted one stands where it grew (`start` is its place); a loose one lies `start`,
## off its place in the chain (`place`), and is rolled there.
class OldPuff:
	var start := Vector2.ZERO
	var place := Vector2.ZERO
	var radius := 50.0
	var loose := false
	## The farthest rooted one of the chain, where it is set off.
	var fuse := false
	## A rooted one off the chain, to one side (a dead end).
	var spur := false
	var appearance_seed := 0


## Тайник (GDD §3.9, «Цепочка дождевиков»): the hollow of an inner giant. At its south foot,
## under the hollow, a sleeping bud of a fly agaric; on the ground before it the old
## puffballs of the chain. The room inside the trunk is a piece of the scene far below the
## floor (`room` its middle), with the Источник (a big dew drop) and two Линьки (cicadas' skins
## on its far wall).
class Cache:
	## The room's floor (an oval round `room`), the hole in its far wall one leaves by and
	## where one comes in under it; the Источник's middle; the skins on the far wall (from the
	## middle, as `side` -1 and 1) and their circles below them.
	const ROOM_AXES := Vector2(360.0, 230.0)
	const EXIT_REACH := 44.0
	const ARRIVAL := Vector2(0.0, -120.0)
	const SPRING := Vector2(0.0, 70.0)
	const SPRING_RADIUS := 64.0
	const SPRING_SQUASH := 0.62
	const SKIN_X := 215.0
	const SKIN_RISE := 60.0
	const SHED_OUT := 70.0
	## How far below the floor (the world's bounds) the room is.
	const ROOM_BELOW := 1800.0

	var giant := 0
	## The foot of the bark under the hollow, the hollow (on the trunk as drawn: `hollow_height`
	## above the foot), the bud below the foot.
	var bark := Vector2.ZERO
	var hollow := Vector2.ZERO
	var bud := Vector2.ZERO
	var puffs: Array[OldPuff] = []
	## Where one lands on the ground coming out (south of the trunk, off the cap and the old
	## puffballs).
	var landing := Vector2.ZERO
	var room := Vector2.ZERO
	var spring := Vector2.ZERO
	var sheds: Array[Shed] = []
	var appearance_seed := 0

	## The hole in the room's far wall.
	func exit() -> Vector2:
		return room + Vector2(0.0, -ROOM_AXES.y)

	func arrival() -> Vector2:
		return room + ARRIVAL

	## Inside the room (its oval, a little beyond).
	func in_room(point: Vector2) -> bool:
		return ((point - room) / (ROOM_AXES + Vector2.ONE * 40.0)).length() < 1.0

	## The places of the old puffballs as they lie at first, or in the chain (`solved`).
	func points(solved: bool) -> PackedVector2Array:
		var result := PackedVector2Array()
		for puff in puffs:
			result.append(puff.place if solved else puff.start)
		return result

	## The rooted ones (what an attack pops).
	func rooted() -> PackedInt32Array:
		var result := PackedInt32Array()
		for i in puffs.size():
			if not puffs[i].loose:
				result.append(i)
		return result

	func fuse() -> int:
		for i in puffs.size():
			if puffs[i].fuse:
				return i
		return -1


## The old puffballs a chain set off at `lit` (indices into `points`) pops: each popped one
## pops every one within `reach` of it, in turn.
static func chain_from(points: PackedVector2Array, lit: PackedInt32Array, reach: float) -> PackedInt32Array:
	var popped := lit.duplicate()
	var head := 0
	while head < popped.size():
		var at := points[popped[head]]
		head += 1
		for i in points.size():
			if not popped.has(i) and at.distance_to(points[i]) < reach:
				popped.append(i)
	return popped


## True when the chain set off at `lit` comes within `reach` of `bud`.
static func chain_reaches(points: PackedVector2Array, lit: PackedInt32Array, bud: Vector2, reach: float) -> bool:
	for i in chain_from(points, lit, reach):
		if points[i].distance_to(bud) < reach:
			return true
	return false


class Item extends NelvarEarthData.Thing:
	## Stands on layer 6 (low obstacles): the flight and the dash pass over it.
	var low := false

	func footprint() -> Vector2:
		match kind:
			Kind.TWIG:
				return Vector2(size.x * 0.5, radius * 0.7)
			Kind.SHELL, Kind.AMBER:
				return Vector2(radius, radius * 0.75)
			Kind.ACORN:
				return Vector2(radius, radius * 0.7)
			Kind.STATUE:
				return Vector2(radius * 1.45, radius * 0.62)
			Kind.ROCK:
				return Vector2(radius, radius * 0.56)
		return Vector2(radius, radius)


var giants: Array[Giant] = []
var lilies: Array[Lily] = []
var rafts: Array[Raft] = []
var loops: Array[PondLoop] = []
var fallen: Fallen
var puffballs: Array[Puffball] = []
var mushrooms: Array[Mushroom] = []
var webs: Array[Web] = []
## The Rhino Beetle's lair; null when none fitted.
var beetle_lair: Lair
## Линька; null when none fitted.
var shed: Shed
## The Version Marks, one a version (fewer only when four did not fit).
var marks: Array[Mark] = []
## The nests (GDD §3.8), two of a kind at most.
var nests: Array[Nest] = []
## Тайник (GDD §3.9); null on a map without one.
var cache: Cache
## Small openings in the crowns beside the clearings: (x, y, radius).
var windows: Array[Vector3] = []
## The clearing with the start.
var start_clearing := 0
## The world's bounds (the floor and the ring round it).
var bounds := Rect2()
## The shared clock (NelvarThicketMain sets it each physics frame): the rafts drift, and
## fall_at asks the water as it is now.
var now := 0.0

const _HAZARD_CELL := 256.0
## Cell -> the puffballs and the Mushrooms near it.
var _hazard_grid := {}


# --- Counting -----------------------------------------------------------------------

func inner_giants() -> Array[Giant]:
	var result: Array[Giant] = []
	for giant in giants:
		if not giant.ring:
			result.append(giant)
	return result


# --- The floor ----------------------------------------------------------------------------

## How much sun reaches the floor, 0 under the crowns, 1 on a clearing.
func sun_at(point: Vector2) -> float:
	var best := 0.0
	for clearing in clearings:
		var d := clearing.radius - point.distance_to(clearing.center)
		if d > -SUN_EDGE:
			best = maxf(best, smoothstep(-SUN_EDGE, SUN_EDGE * 0.5, d))
	for window in windows:
		var d := window.z - point.distance_to(Vector2(window.x, window.y))
		if d > -SUN_EDGE * 0.5:
			best = maxf(best, smoothstep(-SUN_EDGE * 0.5, SUN_EDGE * 0.25, d) * 0.8)
	return best


## Damp ground, 0..1: by the ponds, at the trunks' feet, round the puffballs and the
## fallen giant.
func damp_at(point: Vector2) -> float:
	var best := 0.0
	for pond in ponds:
		var d := -pond.signed_distance(point)
		if d < DAMP_POND:
			best = maxf(best, 1.0 - smoothstep(0.0, DAMP_POND, d))
	for giant in giants:
		var d := giant.edge_distance(point)
		if d < DAMP_TRUNK:
			best = maxf(best, (1.0 - smoothstep(0.0, DAMP_TRUNK, d)) * 0.85)
	for puffball in puffballs:
		var d := point.distance_to(puffball.center) - puffball.radius
		if d < DAMP_SPOT:
			best = maxf(best, (1.0 - smoothstep(0.0, DAMP_SPOT, d)) * 0.8)
	if fallen != null:
		var l := fallen.local(point)
		var along := maxf(0.0, maxf(-l.x, l.x - fallen.length()))
		var d := Vector2(along, maxf(0.0, absf(l.y) - fallen.radius)).length()
		if d < DAMP_SPOT:
			best = maxf(best, (1.0 - smoothstep(0.0, DAMP_SPOT, d)) * 0.9)
		var plate := point.distance_to(fallen.plate_center - fallen.axis() * (fallen.plate_depth + 90.0)) - 150.0
		if plate < DAMP_SPOT:
			best = maxf(best, 1.0 - smoothstep(0.0, DAMP_SPOT, plate))
	return best


## The web the point is in (or within `margin` of), or null.
func web_at(point: Vector2, margin: float = 0.0) -> Web:
	for web in webs:
		if web.touches(point, margin):
			return web
	return null


## The giants with a spider (the ones with webs), by id.
func spider_giants() -> Array[int]:
	var result: Array[int] = []
	for web in webs:
		if not result.has(web.giant):
			result.append(web.giant)
	return result


func puffball_at(point: Vector2, margin: float = 0.0) -> Puffball:
	for item: Variant in _hazard_grid.get(Vector2i((point / _HAZARD_CELL).floor()), []):
		var puffball := item as Puffball
		if puffball != null and point.distance_to(puffball.center) < puffball.radius + margin:
			return puffball
	return null


## The Mushroom standing at the point (within `margin` of its look's radius), or null.
func mushroom_at(point: Vector2, margin: float = 0.0) -> Mushroom:
	for item: Variant in _hazard_grid.get(Vector2i((point / _HAZARD_CELL).floor()), []):
		var mushroom := item as Mushroom
		if mushroom != null and point.distance_to(mushroom.center) < mushroom.radius + margin:
			return mushroom
	return null


## The oak whose crown hangs over the point (acorns fall here), or null; never over a
## clearing.
func oak_over(point: Vector2) -> Giant:
	if sun_at(point) > 0.5:
		return null
	for giant in giants:
		if giant.species == Wood.OAK and not giant.ring and point.distance_to(giant.center) < giant.crown:
			return giant
	return null


# --- Water ----------------------------------------------------------------------------

func lily_at(point: Vector2, tolerance: float = EDGE_TOLERANCE) -> Lily:
	for lily in lilies:
		if point.distance_to(lily.center) < lily.radius + tolerance:
			return lily
	return null


## The raft holding the point at `time`, if any.
func carrier_at(point: Vector2, time: float, tolerance: float = EDGE_TOLERANCE) -> Raft:
	for raft in rafts:
		if raft.holds(point, time, tolerance):
			return raft
	return null


## True over open water at `time`: in a pond, off the pads and the rafts.
func water_at(point: Vector2, time: float, margin: float = 0.0) -> bool:
	if pond_depth(point) <= margin:
		return false
	return lily_at(point, EDGE_TOLERANCE - margin) == null and carrier_at(point, time, EDGE_TOLERANCE - margin) == null


## The drop under an enemy (NelvarGround): the water (off the pads and the rafts as they
## are now), DROP_MARGIN in.
func fall_at(point: Vector2) -> int:
	if water_at(point, now, DROP_MARGIN):
		return Fall.WATER
	return Fall.NONE


## True when the pond can be crossed from its south shore to its north shore over the pads
## and the rafts, with no step longer than RUN_GAP, waiting on the pads (or riding a raft
## that holds) as long as it takes. Small rafts only count for the moment they pass.
static func crossable(pond: NelvarRadial, pads: Array[Lily], drifts: Array[Raft]) -> bool:
	if pads.is_empty() and drifts.is_empty():
		return false
	var period := drifts[0].period if not drifts.is_empty() else 1.0
	var on_lily := PackedByteArray()
	on_lily.resize(pads.size())
	var on_raft := PackedByteArray()
	on_raft.resize(drifts.size())
	var samples := 120
	for round_index in 3:
		for s in samples:
			var time := period * s / samples
			var ridden := on_raft.duplicate()
			var changed := true
			while changed:
				changed = false
				for r in drifts.size():
					if ridden[r] == 1:
						continue
					var reach := _shore_gap(pond, drifts[r].position_at(time), drifts[r], null) <= RUN_GAP \
						and _shore_side(pond, drifts[r].position_at(time)) > 0
					for l in pads.size():
						if on_lily[l] == 1 and -drifts[r].depth_at(pads[l].center, time) - pads[l].radius <= RUN_GAP:
							reach = true
					if reach:
						ridden[r] = 1
						if not drifts[r].small():
							on_raft[r] = 1
						changed = true
				for l in pads.size():
					if on_lily[l] == 1:
						continue
					var lily := pads[l]
					var reach := _shore_gap(pond, lily.center, null, lily) <= RUN_GAP and _shore_side(pond, lily.center) > 0
					for other in pads.size():
						if on_lily[other] == 1 and lily.center.distance_to(pads[other].center) \
								- lily.radius - pads[other].radius <= RUN_GAP:
							reach = true
					for r in drifts.size():
						if ridden[r] == 1 and -drifts[r].depth_at(lily.center, time) - lily.radius <= RUN_GAP:
							reach = true
					if reach:
						on_lily[l] = 1
						changed = true
			for l in pads.size():
				if on_lily[l] == 1 and _shore_side(pond, pads[l].center) < 0 \
						and _shore_gap(pond, pads[l].center, null, pads[l]) <= RUN_GAP:
					return true
			for r in drifts.size():
				var at := drifts[r].position_at(time)
				if ridden[r] == 1 and _shore_side(pond, at) < 0 and _shore_gap(pond, at, drifts[r], null) <= RUN_GAP:
					return true
	return false


## The gap between a pad or a raft (at `point`) and the shore beyond it, along the ray
## from the pond's middle.
static func _shore_gap(pond: NelvarRadial, point: Vector2, raft: Raft, lily: Lily) -> float:
	var offset := point - pond.center
	var direction := offset.normalized() if offset.length() > 0.001 else Vector2.DOWN
	var extent := lily.radius if lily != null else raft.support(direction)
	return pond.radius_at(direction.angle()) - offset.length() - extent


## 1 on the south side of the pond, -1 on the north, 0 at the sides.
static func _shore_side(pond: NelvarRadial, point: Vector2) -> int:
	var offset := point - pond.center
	if offset.length() < 0.001:
		return 0
	var y := offset.normalized().y
	return 1 if y > 0.5 else (-1 if y < -0.5 else 0)


# --- Giants -------------------------------------------------------------------------------

## The giant whose trunk covers the point (`margin` beyond its bark).
func giant_at(point: Vector2, margin: float = 0.0) -> Giant:
	for giant in giants:
		if giant.edge_distance(point) < margin:
			return giant
	return null


## Files each puffball and Mushroom in the cells within 120 beyond it (puffball_at and
## mushroom_at ask one cell).
func index_hazards() -> void:
	_hazard_grid.clear()
	for puffball in puffballs:
		_file_hazard(puffball, puffball.center, puffball.radius)
	for mushroom in mushrooms:
		_file_hazard(mushroom, mushroom.center, mushroom.radius)


func _file_hazard(item: Object, center: Vector2, radius: float) -> void:
	var reach := radius + 120.0
	var from := Vector2i(((center - Vector2.ONE * reach) / _HAZARD_CELL).floor())
	var to := Vector2i(((center + Vector2.ONE * reach) / _HAZARD_CELL).floor())
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			var key := Vector2i(x, y)
			if not _hazard_grid.has(key):
				_hazard_grid[key] = []
			_hazard_grid[key].append(item)


# --- Standing, landing, spawning --------------------------------------------------------

## Solid under the point for a body of `radius`: the ring, a trunk, the fallen giant's shell
## or a solid thing.
func is_blocked(point: Vector2, radius: float) -> bool:
	if valley.signed_distance(point) < radius:
		return true
	if giant_at(point, radius) != null:
		return true
	if fallen != null and fallen.blocks(point, radius):
		return true
	return hits_solid(point, radius)


## Free ground for a body of `radius` (the enemy spawner's question): on the floor, out of
## the water, clear of trunks, the fallen giant (and its tunnel), solid things, the
## puffballs, the Mushrooms and the spiders' webs.
func has_clearance(point: Vector2, radius: float) -> bool:
	if not super.has_clearance(point, radius):
		return false
	if giant_at(point, radius) != null:
		return false
	if fallen != null and fallen.covers(point, radius):
		return false
	if web_at(point, radius) != null:
		return false
	if cache != null and cache_at(point, radius):
		return false
	return puffball_at(point, radius) == null and mushroom_at(point, radius) == null


## On Тайник's bud or an old puffball (where it lies or its place), `margin` beyond.
func cache_at(point: Vector2, margin: float = 0.0) -> bool:
	if cache == null:
		return false
	if point.distance_to(cache.bud) < 70.0 + margin:
		return true
	for puff in cache.puffs:
		if point.distance_to(puff.start) < puff.radius + margin or point.distance_to(puff.place) < puff.radius + margin:
			return true
	return false


## Where a fall brings the player back: firm ground well away from the water (a lily pad
## counts; a raft does not).
func is_safe_spot(point: Vector2) -> bool:
	var spare := NelvarPlayer.BODY_RADIUS + SAFE_MARGIN
	if valley.signed_distance(point) < spare:
		return false
	if pond_depth(point) > -spare:
		var lily := lily_at(point, 0.0)
		if lily == null or point.distance_to(lily.center) > lily.radius - spare:
			return false
	return true


## A hopper never jumps into the water or onto a raft, nor over a trunk or the fallen
## giant's shell (the middle of its jump is asked too).
func is_safe_landing(point: Vector2) -> bool:
	if valley.signed_distance(point) < 30.0 or pond_depth(point) > -12.0:
		return false
	if giant_at(point, 24.0) != null:
		return false
	return fallen == null or not fallen.blocks(point, 22.0)

