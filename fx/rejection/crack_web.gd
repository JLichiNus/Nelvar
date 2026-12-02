class_name NelvarCrackWeb
extends Node2D
## The cracks of the Rejection (NelvarRejectionTear): winding, branching lines crawling out
## from the Wanderer to past the screen's edges, then parting wide. Drawn into the tear's
## mask (a SubViewport one texel per art pixel), each crack three times over: a halo (G),
## its rim (B) and its open core (R) — the shader shows the next map through the core, the
## rim burning, the halo glowing over the old world.
##
## Lengths and widths are in screen units (the canvas), the node scaled down to the mask.

const HALO := Color(0.0, 1.0, 0.0)
const RIM := Color(0.0, 1.0, 1.0)
const CORE := Color(1.0, 1.0, 1.0)
## Main cracks round the Wanderer, and how deep they branch.
const MAIN := 7
const MAX_DEPTH := 3
## A step of a crack, screen units, and how much it may turn at each.
const STEP := Vector2(9.0, 20.0)
const TURN := 0.62
## How strongly a crack keeps heading away from the Wanderer.
const OUTWARD := 0.18
const BRANCH_CHANCE := 0.15

## Each crack: points, distance along the web from the Wanderer at each point, the width of
## each segment (a share), its weight (thinner the deeper it branches).
var cracks: Array[Dictionary] = []
## Screen units the cracks have crawled from the Wanderer.
var reach := 0.0
## 0..1: how far they have parted.
var widen := 0.0
## Screen units per art pixel.
var art := 4.0
## Width (screen units) of a main crack fully parted, near the Wanderer.
var full_width := 600.0
## The farthest any crack goes.
var longest := 0.0

var _origin := Vector2.ZERO
var _rng := RandomNumberGenerator.new()


## A new web from `origin` across `bounds` (the screen, in screen units).
func grow_from(origin: Vector2, bounds: Rect2, art_size: float, seed_value: int) -> void:
	_origin = origin
	art = art_size
	_rng.seed = seed_value
	cracks.clear()
	longest = 0.0
	reach = 0.0
	widen = 0.0
	full_width = bounds.size.length() * 0.42
	var start := _rng.randf_range(0.0, TAU)
	for i in MAIN:
		var angle := start + TAU * i / MAIN + _rng.randf_range(-0.3, 0.3)
		_crack(origin + Vector2.from_angle(angle) * art, angle, art, 1.0, 0, bounds.grow(art * 12.0))
	queue_redraw()


## The tips crawling now (screen units): where sparks fly from.
func tips() -> PackedVector2Array:
	var result := PackedVector2Array()
	for crack in cracks:
		var dists: PackedFloat32Array = crack.dists
		if reach <= dists[0] or reach >= dists[-1]:
			continue
		result.append(_point_at(crack, reach))
	return result


## A point somewhere on the cracks already out (screen units).
func random_point() -> Vector2:
	if cracks.is_empty():
		return _origin
	var crack: Dictionary = cracks[_rng.randi_range(0, cracks.size() - 1)]
	var dists: PackedFloat32Array = crack.dists
	if reach <= dists[0]:
		return _origin
	return _point_at(crack, _rng.randf_range(dists[0], minf(reach, dists[-1])))


func _crack(from: Vector2, angle: float, distance: float, weight: float, depth: int, bounds: Rect2) -> void:
	var points := PackedVector2Array([from])
	var dists := PackedFloat32Array([distance])
	var widths := PackedFloat32Array()
	var point := from
	var heading := angle
	var steps := 400 if depth == 0 else _rng.randi_range(5, 22 - depth * 4)
	var branches: Array = []
	for i in steps:
		var away := (point - _origin).angle()
		heading = lerp_angle(heading, away, OUTWARD) + _rng.randf_range(-TURN, TURN)
		var length := _rng.randf_range(STEP.x, STEP.y)
		point += Vector2.from_angle(heading) * length
		distance += length
		points.append(point)
		dists.append(distance)
		widths.append(_rng.randf_range(0.6, 1.35))
		if not bounds.has_point(point):
			break
		if depth < MAX_DEPTH and _rng.randf() < BRANCH_CHANCE - depth * 0.03:
			branches.append([point, heading + _rng.randf_range(0.45, 1.1) * (1.0 if _rng.randf() < 0.5 else -1.0),
				distance])
	if points.size() < 2:
		return
	cracks.append({points = points, dists = dists, widths = widths, weight = weight})
	longest = maxf(longest, distance)
	for branch in branches:
		_crack(branch[0], branch[1], branch[2], weight * 0.62, depth + 1, bounds)


func _point_at(crack: Dictionary, at: float) -> Vector2:
	var points: PackedVector2Array = crack.points
	var dists: PackedFloat32Array = crack.dists
	for i in range(1, dists.size()):
		if dists[i] >= at:
			var k := (at - dists[i - 1]) / maxf(dists[i] - dists[i - 1], 0.001)
			return points[i - 1].lerp(points[i], k)
	return points[-1]


func _draw() -> void:
	for pass_color in [HALO, RIM, CORE]:
		for crack in cracks:
			_draw_crack(crack, pass_color)


func _draw_crack(crack: Dictionary, color: Color) -> void:
	var points: PackedVector2Array = crack.points
	var dists: PackedFloat32Array = crack.dists
	var widths: PackedFloat32Array = crack.widths
	var weight: float = crack.weight
	if reach <= dists[0]:
		return
	var opened := widen * widen
	for i in range(1, points.size()):
		if dists[i - 1] >= reach:
			break
		var a := points[i - 1]
		var b := points[i]
		if dists[i] > reach:
			b = a.lerp(b, (reach - dists[i - 1]) / maxf(dists[i] - dists[i - 1], 0.001))
		# Crawling, a crack is a pixel wide, thinner at its tip; parting, wider the nearer
		# the Wanderer and the heavier the crack.
		var near := clampf(1.0 - dists[i] / maxf(longest, 1.0) * 0.55, 0.3, 1.0)
		var width := art + opened * full_width * weight * near * widths[i - 1]
		match color:
			HALO:
				width += art * 2.0
			CORE:
				width -= art * 2.0
		if width <= 0.0:
			continue
		draw_line(a, b, color, width)
		# The joints filled with a square: the mask is art pixels, a circle would look no
		# rounder and costs many times the vertices.
		if width > art * 1.5:
			draw_rect(Rect2(b - Vector2.ONE * width * 0.5, Vector2.ONE * width), color)
