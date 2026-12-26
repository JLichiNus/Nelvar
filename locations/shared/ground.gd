@abstract
class_name NelvarGround
extends RefCounted
## What is underfoot: all that enemies and the enemy spawner know of a map. A map's
## data extends it (through its reality's kit: NelvarEarthData, NelvarFireData,
## NelvarIceData) or wraps its data in one (NelvarIslandsGround), and answers four
## questions — can a body stand here, is it safe to land here, is the place free for a
## new enemy, is it a drop. A map that leaves one unanswered does not load (@abstract),
## so no enemy can quietly behave otherwise on it. Grip and walking distance have
## answers for ordinary open ground; a map changes them where its ground differs.
##
## Hazards stay the map's own: it looks for enemies over a drop (fall_at) in its own
## physics step, shows the splash or the smoke and calls NelvarEnemy.fall().

## Brinks that stop enemies but not the player (island shores) are on
## this physics layer of their own: a Runner dashing into one brakes, not stunned.
const EDGE_LAYER := 128
## An enemy goes down once it is this far over a drop: its feet are not a point.
const DROP_MARGIN := 6.0
## fall_at() on firm ground. Any other value is the map's own kind of drop (its Fall).
const NO_DROP := 0
## drop_span() probes the segment this often (world units).
const SPAN_STEP := 8.0

## Cell of the solid things' index (index_things), world units.
const _SOLID_CELL := 192.0

## Where the player appears; the spawner rings round it while there is no player.
var spawn_position := Vector2.ZERO
## The map's own maker of hopper landings, or null: the crater's lava splashes
## (NelvarLavaSplashes: can_add_blot(), add_blot(), cancel_blot()) make a fire hopper's lava.
var landing_host: Object
## Cell -> the solid things whose footprint reaches into it or a cell next to it
## (index_things): hits_solid() asks the one cell its point is in.
var _solid_grid := {}


## The drop under an enemy standing at the point, DROP_MARGIN in from its brink (the
## map's Fall), or NO_DROP. Moving ground (rafts, floes, splashes) is asked as it is
## now, at the map's clock.
@abstract func fall_at(point: Vector2) -> int


## Where a hopper may come down: asked for the landing point and for the middle of
## the jump before it jumps.
@abstract func is_safe_landing(point: Vector2) -> bool


## Free ground for a new enemy of `radius` (the spawner's question).
@abstract func can_spawn_at(point: Vector2, radius: float) -> bool


## A body can stand here: the point is not over a drop.
func is_walkable(point: Vector2) -> bool:
	return fall_at(point) == NO_DROP


## The first stretch of drop on the way from `from` to `to`: where it starts and ends,
## as distances from `from` (fall_at() every SPAN_STEP; one running on to `to` ends there).
## Vector2(-1, -1): the way crosses none. Moving ground is asked as it is now. A pusher
## that drags (the Salamander) reads from it how much lava lies between it and the player.
## A drop starting past `reach` is not looked for, and one already `enough` wide is not
## measured further (its end is then where that was seen).
func drop_span(from: Vector2, to: Vector2, reach: float = INF, enough: float = INF) -> Vector2:
	var length := from.distance_to(to)
	var steps := maxi(1, ceili(length / SPAN_STEP))
	var start := -1.0
	for i in steps + 1:
		var t := float(i) / steps
		var dropping := fall_at(from.lerp(to, t)) != NO_DROP
		if dropping and start < 0.0:
			start = length * t
		elif start >= 0.0 and (not dropping or length * t - start >= enough):
			return Vector2(start, length * t)
		if start < 0.0 and length * t > reach:
			break
	return Vector2(start, length) if start >= 0.0 else Vector2(-1.0, -1.0)


## Firm enough to drop the player on from the air (the Pterodactyl lets go only over it):
## a body of `radius` at the point stands clear of every drop and of solid things. On
## open ground that is everywhere off a brink; a map with treacherous ground (the
## volcano's lava, its sinking stones) answers stricter.
func is_firm_drop(point: Vector2, radius: float) -> bool:
	if not is_walkable(point) or hits_solid(point, radius):
		return false
	for i in 8:
		if not is_walkable(point + Vector2.from_angle(TAU * i / 8.0) * radius):
			return false
	return true


## The dark ceiling over the point (the ice cave's dark halls): its number, or -1 where
## there is none. An ambusher that lives on a ceiling (the Icicler, NelvarEnemyKind.ceiling)
## comes only under one and crawls only along its own. Most maps have none.
func ceiling_at(_point: Vector2) -> int:
	return -1


## How well the feet hold: 1 on ordinary ground, less on ice, where a push dies down
## slower and a landing slides on.
func grip_at(_point: Vector2) -> float:
	return 1.0


## How far an enemy at the point would walk to the player, or -1 where the map does
## not measure it (open ground: the straight line will do). A maze measures it, so the
## spawner keeps enemies out of the passage behind a wall. `_exact`: a wall that has just come
## or gone counts already (dear: a search on the spot).
func path_distance(_point: Vector2, _exact := false) -> float:
	return -1.0


## Where an enemy that goes on foot heads from the point to get over to the player's part of
## the map by a crossing (the islands' wind currents), or Vector2.INF: it is there already,
## or there is no such crossing (most maps).
func crossing(_point: Vector2) -> Vector2:
	return Vector2.INF


## The nearest point of a brink the player can fall off (an island's shore) within `reach`
## of the point, or Vector2.INF when there is none that near (open ground: the arena, a map
## whose drops kill no one by a push). A pusher comes from the other side, so its push goes
## toward it.
func nearest_drop(_point: Vector2, _reach: float) -> Vector2:
	return Vector2.INF


## Spots within `radius` of the point where a small flier may settle (the islands'
## bushes): their ground points. None on open ground.
func resting_spots(_point: Vector2, _radius: float) -> PackedVector2Array:
	return PackedVector2Array()


## How deep the point lies in lava a swimmer (the Fire Shark) can swim in, world units:
## positive in it. -INF: no such lava here (most maps).
func swim_depth(_point: Vector2) -> float:
	return -INF


## There is lava to swim in at the point: swim_depth() over 0, and cheaper where the map can
## tell it without the depth.
func is_lava_at(point: Vector2) -> bool:
	return swim_depth(point) > 0.0


## How far from the point along `way` (a unit vector) the lava begins: is_lava_at() every
## `step`, no further than `reach` (INF: none by then). A map may know a shorter way to it.
func lava_edge(from: Vector2, way: Vector2, reach: float, step: float) -> float:
	var d := step
	while d <= reach:
		if is_lava_at(from + way * d):
			return d
		d += step
	return INF


## Room for a new swimmer of `radius` (the spawner's question for NelvarEnemyKind.swims).
func can_swim_at(_point: Vector2, _radius: float) -> bool:
	return false


## How far out in the open sky past the land's edge the point is (the Cloud Ray lives
## there, NelvarEnemyKind.sky): the distance to the nearest land, at most `reach`; 0 on
## the land itself. -1: no sky to live in here (most maps; the volcano's summit holds the
## player at its brink, nothing falls off it).
func sky_gap(_point: Vector2, _reach: float) -> float:
	return -1.0


## Numbers the things (the map's Thing: id, position, solid, footprint(), spread()) and
## indexes the solid ones for hits_solid. A kit's finish() calls it once they are final.
func index_things(things: Array) -> void:
	_solid_grid.clear()
	for i in things.size():
		var thing = things[i]
		thing.id = i
		if not thing.solid:
			continue
		var reach: float = thing.spread()
		var from := Vector2i(((thing.position - Vector2.ONE * reach) / _SOLID_CELL).floor()) - Vector2i.ONE
		var to := Vector2i(((thing.position + Vector2.ONE * reach) / _SOLID_CELL).floor()) + Vector2i.ONE
		for y in range(from.y, to.y + 1):
			for x in range(from.x, to.x + 1):
				var key := Vector2i(x, y)
				if not _solid_grid.has(key):
					_solid_grid[key] = []
				_solid_grid[key].append(thing)


## A body of `radius` at the point would overlap a solid thing's footprint.
func hits_solid(point: Vector2, radius: float) -> bool:
	for thing in _solid_grid.get(Vector2i((point / _SOLID_CELL).floor()), []):
		if ((point - thing.position) / (thing.footprint() + Vector2.ONE * radius)).length_squared() < 1.0:
			return true
	return false
