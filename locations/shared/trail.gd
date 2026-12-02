class_name NelvarTrail
extends RefCounted
## A path on the ground: a polyline with a half width (the earth's trails, the fire's
## roads of cooled lava).

var points := PackedVector2Array()
var half_width := 16.0


## Distance from the point to the trail's edge (negative on the trail).
func distance_to(point: Vector2) -> float:
	return polyline_distance(points, point) - half_width


## Distance from the point to the nearest segment of the polyline (INF without one).
static func polyline_distance(line: PackedVector2Array, point: Vector2) -> float:
	var best := INF
	for i in line.size() - 1:
		var closest := Geometry2D.get_closest_point_to_segment(point, line[i], line[i + 1])
		best = minf(best, point.distance_to(closest))
	return best
