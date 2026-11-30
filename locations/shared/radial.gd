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


## Shapes as [centres, axes, amplitudes, phases, from] for loops on many threads (where a
## call per pixel costs far more than the arithmetic): shape j's harmonics are
## from[j]..from[j + 1]. The loops write signed_distance out over these, term for term
## (radius_at(), then less the distance), so the result is the same to the bit.
static func flatten(shapes: Array[NelvarRadial]) -> Array:
	var centers := PackedVector2Array()
	var axes_list := PackedVector2Array()
	var amplitude_list := PackedFloat32Array()
	var phase_list := PackedFloat32Array()
	var from := PackedInt32Array([0])
	for shape in shapes:
		centers.append(shape.center)
		axes_list.append(shape.axes)
		amplitude_list.append_array(shape.amplitudes)
		phase_list.append_array(shape.phases)
		from.append(amplitude_list.size())
	return [centers, axes_list, amplitude_list, phase_list, from]
