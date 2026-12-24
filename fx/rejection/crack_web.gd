class_name NelvarCrackWeb
extends Node2D
## The cracks of the Rejection (NelvarRejectionTear): winding, branching lines crawling out
## from the Wanderer to past the screen's edges, then parting wide. Drawn into the tear's
## mask (a SubViewport one texel per art pixel), each crack three times over: a halo (G),
## its rim (B) and its open core (R) — the shader shows the next map through the core, the
## rim burning, the halo glowing over the old world.
##
## The web is thousands of segments, so it is one mesh in one draw call: its segments lie in
## a texture and crack_web.gdshader places every vertex from them, `reach` and `widen`; a
## frame of it costs only those two numbers.
##
## Lengths and widths are in screen units (the canvas), the node scaled down to the mask.

const SHADER := preload("res://fx/rejection/crack_web.gdshader")
## Vertices a segment (the shader's CORNERS in each of the halo, the rim and the core).
const SEGMENT_VERTICES := 12 * 3
## Texels across the segments' texture, two a segment.
const TEXELS := 512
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
var reach := 0.0:
	set(value):
		reach = value
		_material.set_shader_parameter(&"reach", value)
## 0..1: how far they have parted.
var widen := 0.0:
	set(value):
		widen = value
		_material.set_shader_parameter(&"widen", value)
## Screen units per art pixel.
var art := 4.0
## Width (screen units) of a main crack fully parted, near the Wanderer.
var full_width := 600.0
## The farthest any crack goes.
var longest := 0.0

var _origin := Vector2.ZERO
var _rng := RandomNumberGenerator.new()
var _material := ShaderMaterial.new()
## Every crack's segments (_lay_out()); null: no web.
var _mesh: ArrayMesh


func _init() -> void:
	_material.shader = SHADER
	material = _material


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
	_lay_out(bounds.grow(full_width))


## No web any more.
func clear() -> void:
	cracks.clear()
	_mesh = null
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


## The cracks' segments into the shader's texture and a mesh with room for them all, seen
## anywhere in `bounds` (the vertices themselves are placed by the shader).
func _lay_out(bounds: Rect2) -> void:
	var texels := PackedFloat32Array()
	for crack in cracks:
		var points: PackedVector2Array = crack.points
		var dists: PackedFloat32Array = crack.dists
		var widths: PackedFloat32Array = crack.widths
		var weight: float = crack.weight
		for i in range(1, points.size()):
			var a := points[i - 1]
			var b := points[i]
			texels.append_array([a.x, a.y, b.x, b.y, dists[i - 1], dists[i], weight * widths[i - 1], 0.0])
	_mesh = null
	queue_redraw()
	var count := texels.size() / 8
	if count == 0:
		return
	var rows := ceili(count * 2.0 / TEXELS)
	texels.resize(rows * TEXELS * 4)
	var image := Image.create_from_data(TEXELS, rows, false, Image.FORMAT_RGBAF, texels.to_byte_array())
	_material.set_shader_parameter(&"segments", ImageTexture.create_from_image(image))
	_material.set_shader_parameter(&"count", count)
	_material.set_shader_parameter(&"art", art)
	_material.set_shader_parameter(&"full_width", full_width)
	_material.set_shader_parameter(&"longest", longest)
	var vertices := PackedVector2Array()
	vertices.resize(count * SEGMENT_VERTICES)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh.custom_aabb = AABB(Vector3(bounds.position.x, bounds.position.y, 0.0),
		Vector3(bounds.size.x, bounds.size.y, 0.0))


func _draw() -> void:
	if _mesh != null:
		draw_mesh(_mesh, null)
