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

## Brinks that stop enemies but not the player (island shores, bridge sides) are on
## this physics layer of their own: a Runner dashing into one brakes, not stunned.
const EDGE_LAYER := 128
## An enemy goes down once it is this far over a drop: its feet are not a point.
const DROP_MARGIN := 6.0
## fall_at() on firm ground. Any other value is the map's own kind of drop (its Fall).
const NO_DROP := 0

## Where the player appears; the spawner rings round it while there is no player.
var spawn_position := Vector2.ZERO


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


## How well the feet hold: 1 on ordinary ground, less on ice, where a push dies down
## slower and a landing slides on.
func grip_at(_point: Vector2) -> float:
	return 1.0


## How far an enemy at the point would walk to the player, or -1 where the map does
## not measure it (open ground: the straight line will do). A maze measures it, so the
## spawner keeps enemies out of the passage behind a wall.
func path_distance(_point: Vector2) -> float:
	return -1.0
