class_name NelvarIceCast
extends Node2D
## Линька's look in the ice cave (NelvarShed.look): a block of clear ice grown out of the foot
## of a south face, and in it the hollow left by the one it held: a head with two long feelers,
## a body narrowing down, thin limbs folded to its sides, the front broken out below where it
## left. There is no skin at all: the ice itself is what was shed. The hollow is dark, its rim
## turquoise, and a cold light breathes in it, seen from afar through the dusk. Its origin is
## the block's front on the floor (sorted among the actors there, before the face); it is drawn
## up the face from it. While the Wanderer cannot shed (set_dim()) the light is low. Shed
## (set_spent()), the block is split in two, one half slid down and leaning away, the light
## out, all of it dull.

const STEP := NelvarIceData.PIXEL
const CLEAR := NelvarCavePainter.CLEAR
const OUTLINE := NelvarCavePainter.FLOW_OUTLINE
## The block's half width and height, art pixels.
const HALF := 19
const TALL := 34
const RIM := Color8(126, 240, 236)
const RIM_FAR := Color8(72, 164, 190)
const HOLLOW := Color8(14, 26, 54)
const HOLLOW_DEEP := Color8(8, 14, 34)
const SHADOW := Color(0.08, 0.12, 0.2, 0.35)
## The block: a tall crystal, its front facet, and two lower ones leaning out from behind it
## (art pixels, y up negative; each convex, clockwise from its lower left).
const BLOCK: Array[Vector2] = [Vector2(-14.4, 1.0), Vector2(-14.4, -21.0), Vector2(-5.0, -33.6),
	Vector2(3.0, -31.0), Vector2(14.4, -19.0), Vector2(14.4, 1.0)]
const FRONT: Array[Vector2] = [Vector2(-11.0, 1.0), Vector2(-11.0, -19.4), Vector2(-3.0, -27.6),
	Vector2(2.0, -26.4), Vector2(11.0, -17.0), Vector2(11.0, 1.0)]
const LEFT: Array[Vector2] = [Vector2(-18.4, 1.0), Vector2(-19.4, -12.0), Vector2(-17.0, -18.4),
	Vector2(-10.0, -11.0), Vector2(-10.0, 1.0)]
const RIGHT: Array[Vector2] = [Vector2(10.0, 1.0), Vector2(10.0, -9.0), Vector2(18.0, -13.4),
	Vector2(19.4, -7.0), Vector2(18.4, 1.0)]
## The break in the front, row by row from its top down to the floor: its left and right edge.
const BREAK: Array[Vector2] = [Vector2(-3.0, 2.0), Vector2(-3.0, 4.0), Vector2(-5.0, 3.0),
	Vector2(-4.0, 5.0), Vector2(-6.0, 4.0), Vector2(-5.0, 6.0), Vector2(-8.0, 5.0), Vector2(-7.0, 7.0)]
## The light in the hollow, on a canvas layer above the dusk (as NelvarSunBeam's).
const LAYER := 2
const GLOW := Color(0.2, 0.75, 0.8)
const GLOW_DIM := 0.35

## [cell position, colour], in the order drawn.
var _cells: Array[Array] = []
## The same for the light, added over the dusk.
var _lit: Array[Array] = []
var _spent := false
var _dim := false
var _seed := 0
var _time := 0.0
var _layer: CanvasLayer
var _light: Node2D


func setup(appearance_seed: int) -> void:
	_seed = appearance_seed
	_time = float(posmod(appearance_seed, 100)) * 0.1
	_build()


func set_spent() -> void:
	_spent = true
	_build()
	_show_light()


func set_dim(dim: bool) -> void:
	_dim = dim


## True while its light shows.
func is_lit() -> bool:
	return _layer != null and _layer.visible


func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "Light"
	_layer.layer = LAYER
	_layer.follow_viewport_enabled = true
	add_child(_layer)
	_light = Node2D.new()
	_light.name = "Glow"
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_light.material = add
	_light.draw.connect(_draw_light)
	_layer.add_child(_light)
	visibility_changed.connect(_show_light)
	_show_light()


## A canvas layer does not hide with its parent (Тайник's are hidden till the ice thaws).
func _show_light() -> void:
	if _layer != null:
		_layer.visible = not _spent and is_visible_in_tree()
		set_process(_layer.visible)
		# In place at once: a preview's may not be processed.
		if is_inside_tree():
			_light.global_transform = global_transform


## The light breathes, and fades in with the block (Тайник's thaw): only its strength changes,
## nothing is drawn again.
func _process(delta: float) -> void:
	_time += delta
	_light.global_transform = global_transform
	var strength := (0.8 + 0.2 * sin(_time * 1.5)) * (GLOW_DIM if _dim else 1.0) * modulate.a
	_light.modulate = Color(strength, strength, strength)


## What was held at a cell: "" ice, "h" the hollow, "l" a limb's or a feeler's groove, "o" the
## front broken out.
static func _held_at(x: float, y: float) -> String:
	var ax := absf(x)
	if y > -8.0:
		var edge := BREAK[clampi(int(floorf(y)) + 8, 0, BREAK.size() - 1)]
		if x >= edge.x and x <= edge.y:
			return "o"
	if _in_ellipse(ax, y, Vector2(0.0, -20.4), Vector2(3.1, 4.0)):
		return "h"
	# The body: wide at the shoulders, narrow at the waist.
	if y > -16.8 and y <= -8.0 and ax < lerpf(5.4, 2.6, clampf((y + 14.5) / 5.5, 0.0, 1.0)) - maxf(0.0, -14.8 - y) * 1.4:
		return "h"
	var at := Vector2(ax, y)
	# The feelers, then two pairs of limbs folded at the elbow.
	if _near_segment(at, Vector2(1.4, -23.0), Vector2(3.6, -26.0), 0.62) or _near_segment(at, Vector2(3.6, -26.0), Vector2(6.4, -22.4), 0.62):
		return "l"
	if _near_segment(at, Vector2(5.0, -14.0), Vector2(8.6, -18.0), 0.7) or _near_segment(at, Vector2(8.6, -18.0), Vector2(9.2, -11.4), 0.7):
		return "l"
	if _near_segment(at, Vector2(3.4, -10.6), Vector2(6.6, -12.4), 0.62) or _near_segment(at, Vector2(6.6, -12.4), Vector2(7.6, -7.6), 0.62):
		return "l"
	return ""


static func _in_ellipse(ax: float, y: float, center: Vector2, axes: Vector2) -> bool:
	return pow((ax - center.x) / axes.x, 2.0) + pow((y - center.y) / axes.y, 2.0) < 1.0


static func _near_segment(point: Vector2, a: Vector2, b: Vector2, radius: float) -> bool:
	return point.distance_to(Geometry2D.get_closest_point_to_segment(point, a, b)) < radius


## Inside a convex outline given clockwise on screen from its lower left.
static func _inside(point: Vector2, outline: Array[Vector2]) -> bool:
	for i in outline.size():
		var a := outline[i]
		if (outline[(i + 1) % outline.size()] - a).cross(point - a) < 0.0:
			return false
	return true


## Where the cell (x, y) was in the whole block; Vector2.INF in the split. Spent, the left half
## leans a little, the right one has slid down and leans away; its top is broken off.
func _whole(x: int, y: int, split: Dictionary) -> Vector2:
	var at := Vector2(x, y + 0.5)
	if not _spent:
		return at
	var left := Vector2(roundf(x + 1.0 - at.y * 0.05), at.y)
	if left.x < float(split.get(int(floorf(left.y)), 0)):
		return left
	var right := Vector2(roundf(x - 2.0 + at.y * 0.2), at.y - 3.0)
	if right.x > float(split.get(int(floorf(right.y)), 0)) and right.y > -25.0 + right.x * 0.7:
		return right
	return Vector2.INF


func _build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	_cells.clear()
	_lit.clear()
	# Half of the blocks are the other way round (the light still comes from the upper left).
	var way := -1.0 if rng.randf() < 0.5 else 1.0
	var split := {}
	var crack := rng.randf_range(-1.0, 1.0)
	for y in range(-TALL - 4, 2):
		crack = clampf(crack + rng.randf_range(-1.6, 1.6), -3.0, 3.0)
		split[y] = roundi(crack)
	var gleam := rng.randf_range(-3.0, 3.0)
	var ice := func(x: int, y: int) -> bool:
		if y >= 0:
			return false
		var from := _whole(x, y, split)
		if not from.is_finite():
			return false
		var turned := Vector2(from.x * way, from.y)
		return _inside(turned, BLOCK) or _inside(turned, LEFT) or _inside(turned, RIGHT)
	for x in range(-HALF + 1, HALF + 2):
		_cells.append([Vector2(x * STEP - STEP * 0.5, 0.0), SHADOW])
	for y in range(-TALL, 0):
		for x in range(-HALF - 4, HALF + 8):
			if not ice.call(x, y):
				continue
			var from := _whole(x, y, split)
			var color: Color
			var held := _held_at(from.x, from.y)
			if not ice.call(x - 1, y) or not ice.call(x + 1, y) or not ice.call(x, y - 1):
				color = OUTLINE
			elif held != "":
				color = _hollow_color(held, from)
			else:
				color = _ice_color(from, way, gleam)
				if rng.randf() < 0.02:
					color = color.lerp(CLEAR[4], 0.5)
			var tone := rng.randf_range(-0.015, 0.015)
			color = Color(color.r + tone, color.g + tone, color.b + tone)
			if _spent:
				color = color.lerp(Color(color.get_luminance(), color.get_luminance(), color.get_luminance()), 0.12).darkened(0.2)
			_cells.append([Vector2(x * STEP - STEP * 0.5, y * STEP), color])
	_shards(rng)
	if not _spent:
		_build_light()
	queue_redraw()
	if _light != null:
		_light.queue_redraw()


## The hollow's inside: a turquoise rim, brighter where it faces the light, darker the deeper.
func _hollow_color(held: String, at: Vector2) -> Color:
	if held == "l":
		return HOLLOW.lerp(RIM_FAR, 0.15)
	var rim := _held_at(at.x + 1.0, at.y) == "" or _held_at(at.x, at.y + 1.0) == "" and at.y < -1.0
	var far := _held_at(at.x - 1.0, at.y) == "" or _held_at(at.x, at.y - 1.0) == ""
	if rim or far:
		return RIM if rim and held == "h" else RIM_FAR
	return HOLLOW_DEEP if absf(at.x) < 2.0 and at.y > -17.0 else HOLLOW


## The ice: each facet a flat tone (upper left bright, right dark), an edge of light where the
## front facet begins, slanting gleams across it, deeper blue toward the floor.
func _ice_color(at: Vector2, way: float, gleam: float) -> Color:
	var turned := Vector2(at.x * way, at.y)
	var low := clampf(1.0 + at.y / 22.0, 0.0, 1.0)
	if not _inside(turned, BLOCK):
		# The crystals behind: a dark seam along the tall one, a lit side and a dark one.
		if _inside(turned - Vector2(signf(turned.x), 0.0), BLOCK):
			return OUTLINE.lerp(CLEAR[0], 0.5)
		var lit := absf(at.x) > 16.0 if at.x < 0.0 else absf(at.x) < 16.5
		return (CLEAR[2] if lit else CLEAR[1]).lerp(CLEAR[0], low * 0.7 + (0.2 if at.x > 0.0 else 0.0))
	if _inside(turned, FRONT):
		if not _inside(Vector2((at.x - 1.0) * way, at.y), FRONT) or not _inside(turned + Vector2.UP, FRONT):
			return CLEAR[4]
		var color := CLEAR[2].lerp(CLEAR[1], low)
		var band := posmod(int(floorf(at.x + at.y * 0.5 + gleam)), 15)
		return color.lerp(CLEAR[3], 0.55) if band < 2 or band == 4 else color
	# Round the front: the slopes to the peak, then the sides.
	if at.y < -19.0:
		return CLEAR[3] if at.x < -3.0 * way else CLEAR[1].lerp(CLEAR[2], 0.25)
	return CLEAR[3].lerp(CLEAR[2], low) if at.x < 0.0 else CLEAR[1].lerp(CLEAR[0], 0.35 + 0.65 * low)


## Pieces of the front lying on the floor where it was broken out; spent, many more and bigger.
func _shards(rng: RandomNumberGenerator) -> void:
	for k in (9 if _spent else 5):
		var side := -1.0 if k % 2 == 0 else 1.0
		var foot := Vector2i(roundi(side * rng.randf_range(5.0, 17.0)), rng.randi_range(1, 4))
		var tall := rng.randi_range(2, 4 if _spent else 3)
		var wide := rng.randi_range(1, 2)
		for x in range(-wide, wide + 1):
			_cells.append([Vector2((foot.x + x) * STEP - STEP * 0.5, (foot.y + 1) * STEP), SHADOW])
			for up in tall - absi(x):
				var color := CLEAR[3] if x < 0 else (CLEAR[4] if x == 0 and up == tall - 1 else (CLEAR[2] if x == 0 else CLEAR[0]))
				_cells.append([Vector2((foot.x + x) * STEP - STEP * 0.5, (foot.y - up) * STEP),
					color.darkened(0.2) if _spent else color])


## The light: the hollow's rim and grooves, a glow filling the hollow from the chest, a halo
## through the ice round it in a few dithered steps, a pool on the floor before the break.
func _build_light() -> void:
	for y in range(-TALL - 4, 8):
		for x in range(-HALF - 3, HALF + 4):
			var at := Vector2(x, y + 0.5)
			var held := _held_at(at.x, at.y) if y < 0 else ""
			var strength := 0.0
			var near := 1.0 - Vector2(at.x / 17.0, (at.y + 13.0) / 19.0).length()
			if held == "l":
				strength = 0.1
			elif held == "o":
				strength = 0.12 if _held_at(at.x + 1.0, at.y) != "" and _held_at(at.x - 1.0, at.y) != "" else 0.4
			elif held != "":
				var rim := _held_at(at.x + 1.0, at.y) == "" or _held_at(at.x - 1.0, at.y) == "" \
					or _held_at(at.x, at.y - 1.0) == ""
				strength = 0.75 if rim else 0.8 * maxf(0.0, 1.0 - Vector2(at.x / 5.0, (at.y + 13.5) / 9.0).length())
			elif near > 0.0:
				var dither := 0.25 if (x + y) % 2 == 0 else 0.75
				strength = floorf(near * 4.0 + dither) / 4.0 * 0.32
			if strength > 0.0:
				_lit.append([Vector2(x * STEP - STEP * 0.5, y * STEP), Color(GLOW * strength, 1.0)])


func _draw() -> void:
	for cell in _cells:
		draw_rect(Rect2(cell[0], Vector2(STEP, STEP)), cell[1])


func _draw_light() -> void:
	for cell in _lit:
		_light.draw_rect(Rect2(cell[0], Vector2(STEP, STEP)), cell[1])
