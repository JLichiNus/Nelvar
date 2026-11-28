class_name NelvarRadial
extends RefCounted
## A closed shape given by its radius around a centre: an ellipse bent by a few slow
## harmonics (k = 2 .. HARMONICS + 1). The floors, lakes and ponds of the maps are such
## shapes; their ground shaders evaluate the same function. A map may bend it its own
## way (radius_at()): the volcano's summit is a table of radii.

## Harmonics a shape is bent by.
const HARMONICS := 6

var center := Vector2.ZERO
var axes := Vector2.ONE
var amplitudes := PackedFloat32Array()
var phases := PackedFloat32Array()

func radius_at(angle: float) -> float:
	var c := cos(angle)
	var s := sin(angle)
	var radius := axes.x * axes.y / sqrt(axes.y * axes.y * c * c + axes.x * axes.x * s * s)
	var bend := 1.0
	for i in amplitudes.size():
		bend += amplitudes[i] * cos(float(i + 2) * angle + phases[i])
	return radius * bend


## Positive inside, in world units: exact on the outline, close to it nearby.
func signed_distance(point: Vector2) -> float:
	var offset := point - center
	if offset.length_squared() < 0.0001:
		return radius_at(0.0)
	return radius_at(offset.angle()) - offset.length()


func point_at(angle: float, inset: float = 0.0) -> Vector2:
	return center + Vector2.from_angle(angle) * (radius_at(angle) - inset)


func polygon(vertices: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in vertices:
		points.append(point_at(TAU * float(i) / vertices))
	return points


## Largest radius: a bound for the shape.
func reach() -> float:
	var total := 1.0
	for amplitude in amplitudes:
		total += absf(amplitude)
	return maxf(axes.x, axes.y) * total
