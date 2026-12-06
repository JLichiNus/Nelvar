class_name NelvarIciclerArt
extends RefCounted
## The Icicler's pixel art (NelvarIcicler): every pose of it, with the cracks it has from
## lost health (0..3). The colours and the pixel size are its exports; one texture per look
## is kept for every Icicler (NelvarEnemyArt). Images are NelvarIcicler.CANVAS texels, its
## origin (the floor under it) at NelvarIcicler.PIVOT; facing right where it faces anywhere.
##
## A long cone of ice with a rounded base: lit from the upper left, a light streak down the
## lit side, a dark outline. Two turquoise dots of eyes near the base (shut in the fall,
## frowning in the floor and in the thrust). On foot it stands point up on two short legs.

const Pose := NelvarIcicler.Pose
const LIGHT := Vector2(-0.7, -0.7)

enum Part { NONE, BODY, STREAK, LEG, EYE, BROW, CRACK }
enum Eyes { NONE, OPEN, SHUT, ANGRY }

## The cracks by stage: polylines in the cone's own terms (x: 0 at the base, 1 at the
## point; y: -1..1 across it).
const CRACKS: Array[Array] = [
	[Vector2(0.35, -0.9), Vector2(0.42, -0.2), Vector2(0.5, 0.1), Vector2(0.55, 0.6)],
	[Vector2(0.12, 0.9), Vector2(0.2, 0.3), Vector2(0.28, 0.2), Vector2(0.3, -0.4)],
	[Vector2(0.6, 0.9), Vector2(0.66, 0.2), Vector2(0.74, -0.3), Vector2(0.78, -0.8)],
]


## A pose's cone: base, point (texels on the canvas), half width at the base, depth of the
## rounded base, its eyes, and whether its legs show (0 none, 1 and 2 the steps, 3 bent).
static func _shape(pose: Pose) -> Dictionary:
	match pose:
		Pose.FALL:
			return {"base": Vector2(18, 7), "tip": Vector2(18, 29), "half": 5.0, "cap": 2.0, "eyes": Eyes.SHUT}
		Pose.STUCK_0:
			return {"base": Vector2(18, 14), "tip": Vector2(18, 36), "half": 5.0, "cap": 2.0, "eyes": Eyes.ANGRY,
				"floor": 29}
		Pose.STUCK_1:
			return {"base": Vector2(17, 14), "tip": Vector2(19, 36), "half": 5.0, "cap": 2.0, "eyes": Eyes.ANGRY,
				"floor": 29}
		Pose.RISE_0:
			return {"base": Vector2(18, 5), "tip": Vector2(18, 27), "half": 5.0, "cap": 2.0, "eyes": Eyes.OPEN}
		Pose.RISE_1:
			return {"base": Vector2(7, 19), "tip": Vector2(29, 19), "half": 5.0, "cap": 2.0, "eyes": Eyes.OPEN}
		Pose.RISE_2:
			return {"base": Vector2(18, 25), "tip": Vector2(18, 7), "half": 6.0, "cap": 2.0, "eyes": Eyes.OPEN,
				"legs": 3}
		Pose.RUN_0, Pose.RUN_1:
			return {"base": Vector2(18, 25), "tip": Vector2(18, 3), "half": 5.0, "cap": 2.0, "eyes": Eyes.OPEN,
				"legs": 1 if pose == Pose.RUN_0 else 2}
		Pose.LANCE_SIDE:
			return {"base": Vector2(7, 21), "tip": Vector2(29, 21), "half": 5.0, "cap": 2.0, "eyes": Eyes.ANGRY}
		Pose.LANCE_UP:
			return {"base": Vector2(18, 24), "tip": Vector2(18, 12), "half": 6.0, "cap": 4.0, "eyes": Eyes.NONE}
		Pose.LANCE_DOWN:
			return {"base": Vector2(18, 13), "tip": Vector2(18, 26), "half": 6.0, "cap": 3.0, "eyes": Eyes.ANGRY}
		Pose.DEATH:
			return {"base": Vector2(18, 25), "tip": Vector2(18, 3), "half": 5.0, "cap": 2.0, "eyes": Eyes.SHUT,
				"broken": true}
	return {}


## Where its point is, texels from its origin (the windup's glint).
static func tip(pose: int) -> Vector2:
	var shape := _shape(pose as Pose)
	if shape.is_empty():
		return Vector2.ZERO
	return (shape["tip"] as Vector2) - NelvarIcicler.PIVOT


static func body(s: NelvarIcicler, pose: Pose, cracks: int) -> ImageTexture:
	var key := "icicler|%d|%d|%d|%s" % [pose, cracks, s.pixel_size, [s.body_color, s.shade_color,
		s.light_color, s.outline_color, s.eye_color, s.crack_color]]
	return NelvarEnemyArt.texture(key, paint.bind(s, pose, cracks))


## The parts on the canvas, then every pixel coloured by its part, then a dark outline
## round it all.
static func paint(s: NelvarIcicler, pose: Pose, cracks: int) -> Image:
	var size := NelvarIcicler.CANVAS
	var parts := PackedInt32Array()
	parts.resize(size.x * size.y)
	var shades := PackedFloat32Array()
	shades.resize(size.x * size.y)
	var shape := _shape(pose)
	var base: Vector2 = shape["base"]
	var point: Vector2 = shape["tip"]
	var half: float = shape["half"]
	var cap: float = shape["cap"]
	var floor_row: int = shape.get("floor", size.y)
	_cone(parts, shades, size, base, point, half, cap, floor_row)
	for stage in mini(cracks, CRACKS.size()):
		_crack(parts, size, base, point, half, CRACKS[stage], floor_row)
	if shape.get("broken", false):
		_break(parts, size, base, point, half)
	_eyes(parts, size, base, point, half, shape["eyes"])
	var legs: int = shape.get("legs", 0)
	if legs > 0:
		_legs(parts, size, base, legs)
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			var part := parts[y * size.x + x]
			if part == Part.NONE:
				if _next_to(parts, size, x, y):
					image.set_pixel(x, y, s.outline_color)
				continue
			image.set_pixel(x, y, _color(s, part, shades[y * size.x + x]))
	return image


static func _color(s: NelvarIcicler, part: int, shade: float) -> Color:
	match part:
		Part.STREAK:
			return s.light_color
		Part.LEG, Part.BROW:
			return s.outline_color
		Part.EYE:
			return s.eye_color
		Part.CRACK:
			return s.crack_color
	if shade > 0.45:
		return s.light_color
	if shade < -0.3:
		return s.shade_color
	return s.body_color


## The cone from `base` to `point`, `half` wide at the base and narrowing to the point, the
## base rounded `cap` deep; nothing below `floor_row` (stuck in the floor).
static func _cone(parts: PackedInt32Array, shades: PackedFloat32Array, size: Vector2i, base: Vector2,
		point: Vector2, half: float, cap: float, floor_row: int) -> void:
	var axis := point - base
	var length := axis.length()
	var along := axis / length
	var across := along.orthogonal()
	for y in mini(size.y, floor_row + 1):
		for x in size.x:
			var p := Vector2(x + 0.5, y + 0.5) - base
			var t := p.dot(along) / length
			var d := p.dot(across)
			var width := 0.0
			if t >= 0.0:
				if t > 1.0:
					continue
				width = half * pow(1.0 - t, 0.85)
				if absf(d) > width:
					continue
			else:
				var depth := -t * length / cap
				if depth * depth + (d / half) * (d / half) > 1.0:
					continue
				width = half
			var i := y * size.x + x
			var side := across * signf(d) if absf(d) > 0.01 else Vector2.ZERO
			var shade := side.dot(LIGHT) * absf(d) / maxf(width, 0.5)
			parts[i] = Part.BODY
			shades[i] = shade
			# The streak of light down the lit side.
			var lit := -signf(across.dot(LIGHT))
			if t > 0.08 and t < 0.72 and absf(d - lit * width * 0.45) < 0.55:
				parts[i] = Part.STREAK


static func _at(base: Vector2, point: Vector2, half: float, spot: Vector2) -> Vector2:
	var along := (point - base) / (point - base).length()
	var width := half * pow(1.0 - clampf(spot.x, 0.0, 1.0), 0.85)
	return base + (point - base) * spot.x + along.orthogonal() * spot.y * width


static func _crack(parts: PackedInt32Array, size: Vector2i, base: Vector2, point: Vector2, half: float,
		line: Array, floor_row: int) -> void:
	for k in line.size() - 1:
		var a := _at(base, point, half, line[k])
		var b := _at(base, point, half, line[k + 1])
		var steps := maxi(1, ceili(a.distance_to(b) * 2.0))
		for j in steps + 1:
			var c := Vector2i(a.lerp(b, float(j) / steps).floor())
			if c.x < 0 or c.y < 0 or c.x >= size.x or c.y >= size.y or c.y > floor_row:
				continue
			var i := c.y * size.x + c.x
			if parts[i] == Part.BODY or parts[i] == Part.STREAK:
				parts[i] = Part.CRACK


## Split into four pieces: gaps across it.
static func _break(parts: PackedInt32Array, size: Vector2i, base: Vector2, point: Vector2, half: float) -> void:
	for spot: Vector2 in [Vector2(0.25, 0.0), Vector2(0.5, 0.0), Vector2(0.72, 0.0)]:
		var c := _at(base, point, half, spot)
		for x in size.x:
			var y := int(c.y + (x - c.x) * 0.35 * (1.0 if spot.x != 0.5 else -1.0))
			for dy in 2:
				if y + dy >= 0 and y + dy < size.y:
					parts[(y + dy) * size.x + x] = Part.NONE


## Two dots near the base, toward its face (right on the canvas); a frown or a shut slit.
static func _eyes(parts: PackedInt32Array, size: Vector2i, base: Vector2, point: Vector2, half: float,
		eyes: int) -> void:
	if eyes == Eyes.NONE:
		return
	var upright := absf(point.x - base.x) < absf(point.y - base.y)
	var spots: Array[Vector2i] = []
	if upright:
		var c := _at(base, point, half, Vector2(0.24, 0.0))
		spots = [Vector2i(int(c.x) - 1, int(c.y)), Vector2i(int(c.x) + 2, int(c.y))]
	else:
		var a := _at(base, point, half, Vector2(0.14, -0.35))
		var b := _at(base, point, half, Vector2(0.3, -0.35))
		spots = [Vector2i(a.floor()), Vector2i(b.floor())]
	for spot in spots:
		if spot.x < 0 or spot.y < 1 or spot.x >= size.x - 1 or spot.y >= size.y:
			continue
		var i := spot.y * size.x + spot.x
		match eyes:
			Eyes.SHUT:
				parts[i] = Part.BROW
				parts[i + 1] = Part.BROW
			Eyes.ANGRY:
				parts[i] = Part.EYE
				parts[i - size.x + (1 if spot == spots[0] else 0)] = Part.BROW
			_:
				parts[i] = Part.EYE
				parts[i - size.x] = Part.EYE


## Two short legs under the base: a step one way, the other way, or bent wide.
static func _legs(parts: PackedInt32Array, size: Vector2i, base: Vector2, legs: int) -> void:
	var top := int(base.y) + 2
	var feet: Array[Array] = []
	match legs:
		1:
			feet = [[Vector2i(-2, 0), Vector2i(-2, 1), Vector2i(-3, 2)], [Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2), Vector2i(3, 2)]]
		2:
			feet = [[Vector2i(-2, 0), Vector2i(-2, 1), Vector2i(-2, 2), Vector2i(-3, 2)], [Vector2i(2, 0), Vector2i(2, 1), Vector2i(3, 2)]]
		_:
			feet = [[Vector2i(-3, 0), Vector2i(-4, 1), Vector2i(-4, 2), Vector2i(-5, 2)], [Vector2i(3, 0), Vector2i(4, 1), Vector2i(4, 2), Vector2i(5, 2)]]
	for leg in feet:
		for step: Vector2i in leg:
			var c := Vector2i(int(base.x) + step.x, top + step.y)
			if c.x >= 0 and c.y >= 0 and c.x < size.x and c.y < size.y and parts[c.y * size.x + c.x] == Part.NONE:
				parts[c.y * size.x + c.x] = Part.LEG


static func _next_to(parts: PackedInt32Array, size: Vector2i, x: int, y: int) -> bool:
	for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var n := Vector2i(x, y) + step
		if n.x < 0 or n.y < 0 or n.x >= size.x or n.y >= size.y:
			continue
		var part := parts[n.y * size.x + n.x]
		if part != Part.NONE and part != Part.LEG:
			return true
	return false
