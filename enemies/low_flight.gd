class_name NelvarLowFlight
extends RefCounted
## What the low fliers of the air islands share (NelvarButterfly, NelvarMosquito): their
## mask has no NelvarGround.EDGE_LAYER, so the brinks do not stop them, but they keep to
## the land when they can, get round trunks and keep apart from their own kind.

## Angles tried, in turn, to get round a trunk (radians).
const STEER_ANGLES: Array[float] = [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3]
## Over land, it turns at most this far (radians) to stay over it; further, it crosses the sky.
const LAND_DETOUR := 1.0
## How far ahead it looks for land under its way.
const LAND_LOOKAHEAD := 36.0


## The way to fly instead of `direction`: round trunks (tried toward `side` first); over
## land, turned up to LAND_DETOUR to keep land under the way, and only past that the
## straight way over the sky.
static func steer(body: CharacterBody2D, ground: NelvarGround, direction: Vector2, side: float) -> Vector2:
	var at := body.global_position
	var keep_land := ground != null and ground.is_walkable(at)
	var first_free := Vector2.ZERO
	for angle in STEER_ANGLES:
		var candidate := direction.rotated(angle * side)
		if body.test_move(body.global_transform, candidate * 20.0):
			continue
		if not keep_land:
			return candidate
		if first_free == Vector2.ZERO:
			first_free = candidate
		if absf(angle) <= LAND_DETOUR and ground.is_walkable(at + candidate * LAND_LOOKAHEAD):
			return candidate
	return first_free if first_free != Vector2.ZERO else direction


## A push away from the others of `swarm` (enemies of its kind) closer than `radius`:
## each one's share grows as it comes nearer.
static func separation(body: NelvarEnemy, swarm: Array, radius: float) -> Vector2:
	var push := Vector2.ZERO
	var at := body.global_position
	for other: NelvarEnemy in swarm:
		if other == body or other.is_dead():
			continue
		var away := at - other.global_position
		var distance := away.length()
		if distance > 0.01 and distance < radius:
			push += away / distance * (1.0 - distance / radius)
	return push
