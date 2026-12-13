class_name NelvarMosquitoArt
extends RefCounted
## The Mosquito's pixel art (NelvarMosquito): its body in every pose and its shadow, seen
## from the side and a little above, facing right (the Mosquito flips it to face left).
## The colours and the pixel size are the Mosquito's exports; one texture per look is kept
## for every Mosquito (NelvarEnemyArt). Images are NelvarMosquito.CANVAS texels, the
## body's middle at NelvarMosquito.PIVOT.
##
## Drawn back to front: the wings (see-through, a pale rim), the body (abdomen, thorax and
## head) with a dark outline, then the thin legs and the nose over it. The abdomen is
## dark with white bands; sated, it is three times bigger and red.

const Pose := NelvarMosquito.Pose
## The thorax on the canvas: everything else hangs off it.
const THORAX := Vector2(19.5, 14.5)

## Each pose: how far the body leans (radians, + head down), the wing (centre from the
## thorax, radii, turn), the abdomen (centre from the thorax, radii, turn), the nose (way,
## length) and whether it is sated.
const SHAPES := {
	Pose.FLY_0: {"lean": 0.0, "wing": [Vector2(-3.0, -5.0), Vector2(6.0, 1.4), -0.8],
		"belly": [Vector2(-6.5, 1.2), Vector2(6.0, 1.5), 0.25], "nose": [Vector2(1.0, 0.45), 7.0]},
	Pose.FLY_1: {"lean": 0.0, "wing": [Vector2(-6.0, -2.0), Vector2(6.5, 1.4), -0.12],
		"belly": [Vector2(-6.5, 1.2), Vector2(6.0, 1.5), 0.25], "nose": [Vector2(1.0, 0.45), 7.0]},
	Pose.WINDUP: {"lean": -0.4, "wing": [Vector2(-4.0, -4.5), Vector2(6.5, 1.4), -0.5],
		"belly": [Vector2(-6.0, 1.8), Vector2(6.0, 1.5), 0.4], "nose": [Vector2(0.55, -0.85), 7.0],
		"glint": true},
	Pose.STAB: {"lean": 0.15, "wing": [Vector2(-6.5, -1.5), Vector2(6.5, 1.2), -0.05],
		"belly": [Vector2(-6.5, 0.8), Vector2(6.0, 1.5), 0.1], "nose": [Vector2(1.0, 0.12), 10.0]},
	Pose.RECOVER: {"lean": 0.3, "wing": [Vector2(-3.0, -5.0), Vector2(6.0, 1.4), -0.95],
		"belly": [Vector2(-6.0, 0.3), Vector2(6.0, 1.5), -0.15], "nose": [Vector2(0.55, 0.85), 7.0]},
	Pose.SHOOT: {"lean": 0.1, "wing": [Vector2(-4.5, -3.5), Vector2(6.5, 1.4), -0.3],
		"belly": [Vector2(-5.5, -2.2), Vector2(6.0, 1.5), -0.7], "nose": [Vector2(1.0, 0.3), 8.0]},
	Pose.BLOATED_0: {"lean": 0.0, "wing": [Vector2(-2.5, -5.5), Vector2(6.0, 1.4), -0.85],
		"belly": [Vector2(-6.5, 2.2), Vector2(6.0, 4.0), 0.15], "nose": [Vector2(1.0, 0.55), 6.0],
		"sated": true},
	Pose.BLOATED_1: {"lean": 0.0, "wing": [Vector2(-5.5, -3.0), Vector2(6.5, 1.4), -0.2],
		"belly": [Vector2(-6.5, 2.2), Vector2(6.0, 4.0), 0.15], "nose": [Vector2(1.0, 0.55), 6.0],
		"sated": true},
}
## The legs from the thorax: [hip, knee, foot] offsets (texels), not leaning with the body.
const LEGS := [
	[Vector2(1.0, 1.5), Vector2(3.0, 2.5), Vector2(4.5, 5.0)],
	[Vector2(0.0, 2.0), Vector2(0.5, 3.5), Vector2(0.0, 5.0)],
	[Vector2(-1.0, 1.5), Vector2(-3.0, 3.0), Vector2(-4.0, 4.5)],
	[Vector2(-0.5, 2.0), Vector2(-3.5, 3.0), Vector2(-7.0, 4.5)],
]


static func body(m: NelvarMosquito, pose: NelvarMosquito.Pose) -> ImageTexture:
	return _texture(m, "body", pose, paint.bind(m, pose))


static func shadow(m: NelvarMosquito) -> ImageTexture:
	return _texture(m, "shadow", 0, _paint_shadow.bind(m))


static func _texture(m: NelvarMosquito, kind: String, variant: int, painter: Callable) -> ImageTexture:
	var key := "mosquito|%s|%d|%d|%s" % [kind, variant, m.pixel_size, [
		m.outline_color, m.body_color, m.body_light, m.stripe_color, m.wing_color, m.wing_rim,
		m.nose_color, m.nose_tip, m.eye_color, m.blood_color, m.blood_dark, m.blood_light,
		m.shadow_color]]
	return NelvarEnemyArt.texture(key, painter)


static func paint(m: NelvarMosquito, pose: NelvarMosquito.Pose) -> Image:
	if pose == Pose.TUMBLE:
		# Legs up: the flight pose upside down.
		var turned := paint(m, Pose.FLY_1)
		turned.flip_y()
		return turned
	var size := NelvarMosquito.CANVAS
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var shape: Dictionary = SHAPES[pose]
	var lean: float = shape["lean"]
	var sated: bool = shape.get("sated", false)
	var solid := PackedByteArray()
	solid.resize(size.x * size.y)
	# The far wing, a little up and back, then the near one.
	var wing: Array = shape["wing"]
	for k in [1.0, 0.0]:
		_paint_wing(m, image, THORAX + (wing[0] + Vector2(1.5, -0.8) * k).rotated(lean), wing[1],
			wing[2] + lean + 0.2 * k)
	var belly: Array = shape["belly"]
	var belly_at: Vector2 = THORAX + (belly[0] as Vector2).rotated(lean)
	var belly_radii: Vector2 = belly[1]
	var belly_turn: float = belly[2] + lean
	var head := THORAX + Vector2(3.0, -0.8).rotated(lean)
	for y in size.y:
		for x in size.x:
			var p := Vector2(x + 0.5, y + 0.5)
			var color := Color(0, 0, 0, 0)
			var q := (p - belly_at).rotated(-belly_turn)
			var b := q / belly_radii
			if b.length_squared() <= 1.0:
				color = _belly_color(m, q, b, sated)
			var t := (p - THORAX).rotated(-lean) / Vector2(2.6, 2.2)
			if t.length_squared() <= 1.0:
				color = m.body_light if t.y < -0.35 else m.body_color
			if p.distance_to(head) <= 1.5:
				color = m.body_light if p.y < head.y - 0.6 else m.body_color
			if color.a > 0.0:
				image.set_pixel(x, y, color)
				solid[y * size.x + x] = 1
	for y in size.y:
		for x in size.x:
			if solid[y * size.x + x] == 1:
				continue
			for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n := Vector2i(x, y) + offset
				if n.x >= 0 and n.y >= 0 and n.x < size.x and n.y < size.y and solid[n.y * size.x + n.x] == 1:
					image.set_pixel(x, y, m.outline_color)
					break
	for leg: Array in LEGS:
		var hip: Vector2 = THORAX + (leg[0] as Vector2)
		var knee: Vector2 = THORAX + (leg[1] as Vector2)
		var foot: Vector2 = THORAX + (leg[2] as Vector2) + (Vector2(0.0, -1.0) if sated else Vector2.ZERO)
		_line_put(image, _line(hip, knee), m.outline_color, m.outline_color)
		_line_put(image, _line(knee, foot), m.outline_color, m.stripe_color)
	var nose: Array = shape["nose"]
	var from := head + Vector2(1.2, 0.5).rotated(lean)
	var way: Vector2 = (nose[0] as Vector2).normalized()
	var tip := from + way * float(nose[1])
	var dots := _line(from, tip)
	for i in dots.size():
		var color := m.nose_color
		if i == dots.size() - 1 or (shape.get("glint", false) and i >= dots.size() - 3):
			color = m.nose_tip
		_put(image, dots[i], color)
	_put(image, Vector2i((head + Vector2(0.6, -0.4).rotated(lean)).floor()), m.eye_color)
	return image


# Dark with white bands across it; sated, red and round with a light gleam on top.
static func _belly_color(m: NelvarMosquito, q: Vector2, b: Vector2, sated: bool) -> Color:
	if sated:
		if (b - Vector2(0.15, -0.5)).length() < 0.28:
			return m.blood_light
		if b.y > 0.45 or b.x < -0.8:
			return m.blood_dark
		return m.blood_color
	if fposmod(q.x, 2.4) < 0.9 and absf(b.y) < 0.9:
		return m.stripe_color
	return m.body_light if b.y < -0.5 else m.body_color


# A see-through ellipse with a pale rim.
static func _paint_wing(m: NelvarMosquito, image: Image, center: Vector2, radii: Vector2, turn: float) -> void:
	var size := image.get_size()
	var inside := func(p: Vector2) -> bool:
		return ((p - center).rotated(-turn) / radii).length_squared() <= 1.0
	for y in size.y:
		for x in size.x:
			var p := Vector2(x + 0.5, y + 0.5)
			if not inside.call(p):
				continue
			var rim := false
			for offset: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				if not inside.call(p + offset):
					rim = true
					break
			var color := m.wing_rim if rim else m.wing_color
			var under := image.get_pixel(x, y)
			image.set_pixel(x, y, color if under.a < color.a else under)


# The texels of a line from `a` to `b`, without repeats.
static func _line(a: Vector2, b: Vector2) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var steps := maxi(ceili(maxf(absf(b.x - a.x), absf(b.y - a.y))), 1)
	for i in steps + 1:
		var cell := Vector2i(a.lerp(b, float(i) / steps).floor())
		if cells.is_empty() or cells[-1] != cell:
			cells.append(cell)
	return cells


# Every other texel in the second colour (the white bands of the legs).
static func _line_put(image: Image, cells: Array[Vector2i], color: Color, band: Color) -> void:
	for i in cells.size():
		_put(image, cells[i], band if i % 2 == 1 else color)


static func _put(image: Image, at: Vector2i, color: Color) -> void:
	if at.x >= 0 and at.y >= 0 and at.x < image.get_width() and at.y < image.get_height():
		image.set_pixelv(at, color)


static func _paint_shadow(m: NelvarMosquito) -> Image:
	return NelvarEnemyArt.shadow(Vector2(5.5, 1.8), m.shadow_color)
