class_name NelvarObstacle
extends RefCounted
## What every map's obstacles share: their physics layers, the elliptic footprint of
## rocks and things, and the colour of colliders drawn on F3.

const FOOTPRINT_POINTS := 16
## Physics layer 1 ("World"): blocks everyone.
const WORLD_LAYER := 1
## Physics layer 6 ("LowObstacles"): small rocks. They stop walkers, enemies and
## projectiles, but the flying player passes over them.
const LOW_OBSTACLE_LAYER := 32
## Rocks up to this radius are low enough to fly over, on every map.
const LOW_ROCK_RADIUS := 28.0
## Colliders and outlines drawn on F3, on every map.
const DEBUG_COLOR := Color("ff6470")


## The layer a rock of this radius collides on.
static func rock_layer(radius: float) -> int:
	return LOW_OBSTACLE_LAYER if radius <= LOW_ROCK_RADIUS else WORLD_LAYER


## An ellipse with these half-axes around the origin.
static func footprint_polygon(axes: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in FOOTPRINT_POINTS:
		points.append(Vector2.from_angle(TAU * float(i) / FOOTPRINT_POINTS) * axes)
	return points
