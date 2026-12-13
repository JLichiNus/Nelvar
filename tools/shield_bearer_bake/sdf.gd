extends RefCounted
## Distance functions for the Shield Bearer bake (local coords: x forward, y right, z up).


static func sphere(p: Vector3, c: Vector3, r: float) -> float:
	return (p - c).length() - r


static func ellipsoid(p: Vector3, c: Vector3, r: Vector3) -> float:
	var q := p - c
	var k1 := (q / (r * r)).length()
	if k1 < 0.0001:
		return -minf(r.x, minf(r.y, r.z))
	var k0 := (q / r).length()
	return k0 * (k0 - 1.0) / k1


static func round_box(p: Vector3, c: Vector3, b: Vector3, rad: float) -> float:
	var q := (p - c).abs() - b + Vector3.ONE * rad
	return Vector3(maxf(q.x, 0.0), maxf(q.y, 0.0), maxf(q.z, 0.0)).length() \
		+ minf(maxf(q.x, maxf(q.y, q.z)), 0.0) - rad


static func capsule(p: Vector3, a: Vector3, b: Vector3, r: float) -> float:
	var pa := p - a
	var ba := b - a
	var h := clampf(pa.dot(ba) / ba.dot(ba), 0.0, 1.0)
	return (pa - ba * h).length() - r


## A capsule from radius r1 at `a` to r2 at `b` (iq's round cone).
static func cone(p: Vector3, a: Vector3, b: Vector3, r1: float, r2: float) -> float:
	var ba := b - a
	var l2 := ba.dot(ba)
	var rr := r1 - r2
	var a2 := l2 - rr * rr
	var il2 := 1.0 / l2
	var pa := p - a
	var y := pa.dot(ba)
	var z := y - l2
	var xv := pa * l2 - ba * y
	var x2 := xv.dot(xv)
	var y2 := y * y * l2
	var z2 := z * z * l2
	var k := signf(rr) * rr * rr * x2
	if signf(z) * a2 * z2 > k:
		return sqrt(x2 + z2) * il2 - r2
	if signf(y) * a2 * y2 < k:
		return sqrt(x2 + y2) * il2 - r1
	return (sqrt(x2 * a2 * il2) + y * rr) * il2 - r1


static func smin(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)


## Distance from 2D point `p` to the polyline `line` (for cracks and painted lines).
static func polyline(p: Vector2, line: Array) -> float:
	var best := INF
	for i in line.size() - 1:
		var c := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
		best = minf(best, p.distance_to(c))
	return best
