class_name NelvarWindSheet
extends RefCounted
## What the wind attacks' sprite sheets share (NelvarWindProjectile, NelvarWindWave,
## NelvarWindCompression): a sheet's rows are the angles from 0° to 90° of one quadrant,
## the other quadrants are its mirror images.


## Turns `sprite` towards `direction` by its flips; returns the sheet row of the angle.
static func aim(sprite: Sprite2D, direction: Vector2) -> int:
	var row_count := sprite.vframes
	var base_angle := atan2(absf(direction.y), absf(direction.x))
	sprite.flip_h = direction.x < 0.0
	sprite.flip_v = direction.y < 0.0
	return clampi(roundi(base_angle / (PI * 0.5) * (row_count - 1)), 0, row_count - 1)
