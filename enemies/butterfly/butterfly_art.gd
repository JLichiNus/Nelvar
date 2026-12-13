class_name NelvarButterflyArt
extends RefCounted
## The Butterfly's pixel art (NelvarButterfly): its wings and body in every pose and its
## shadow. The colours and the pixel size are the Butterfly's exports; one texture per
## look is kept for every Butterfly (NelvarEnemyArt). Images are NelvarButterfly.CANVAS
## texels, the body's middle at NelvarButterfly.PIVOT.

## The wings of a pose, seen from above and a little in front: for the left wing, then
## the right one, how wide it is seen (1 — flat open, less — turned up or down toward the
## eye) and how far it is turned about the body (radians, + tips down).
const WINGS := {
	NelvarButterfly.Pose.SIT: [0.45, -1.3, 0.45, -1.3],
	NelvarButterfly.Pose.FLY_0: [0.38, -0.6, 0.38, -0.6],
	NelvarButterfly.Pose.FLY_1: [0.55, -0.05, 0.55, -0.05],
	NelvarButterfly.Pose.FLY_2: [0.32, 0.5, 0.32, 0.5],
	NelvarButterfly.Pose.FLY_3: [0.5, 0.15, 0.5, 0.15],
	NelvarButterfly.Pose.OPEN: [1.0, -0.12, 1.0, -0.12],
	NelvarButterfly.Pose.FLAP: [0.42, 0.95, 0.42, 0.95],
	NelvarButterfly.Pose.STALL: [0.7, 0.42, 0.7, 0.42],
	NelvarButterfly.Pose.TUMBLE: [0.85, -0.35, 0.28, 0.75],
}
## Wing shapes on the right side, from where the wing meets the body (texels): the
## forewing and the hindwing ellipses — centre, radii, turn.
const FORE_CENTER := Vector2(8.5, -3.5)
const FORE_RADII := Vector2(8.5, 6.0)
const FORE_TURN := -0.35
const HIND_CENTER := Vector2(5.5, 3.0)
const HIND_RADII := Vector2(5.5, 4.2)
const HIND_TURN := 0.4
## The eye spot on the forewing, from its centre.
const EYE_SPOT := Vector2(2.2, -0.6)

enum Part { NONE, FORE, HIND }


static func body(b: NelvarButterfly, pose: NelvarButterfly.Pose) -> ImageTexture:
	return _texture(b, "body", pose, paint.bind(b, pose))


static func shadow(b: NelvarButterfly) -> ImageTexture:
	return _texture(b, "shadow", 0, _paint_shadow.bind(b))


static func _texture(b: NelvarButterfly, kind: String, variant: int, painter: Callable) -> ImageTexture:
	var key := "butterfly|%s|%d|%d|%s" % [kind, variant, b.pixel_size, [
		b.outline_color, b.wing_dark, b.wing_shade, b.wing_color, b.wing_light, b.spot_color,
		b.eye_spot_color, b.body_color, b.body_light, b.shadow_color]]
	return NelvarEnemyArt.texture(key, painter)


## The wings first (each pixel knows which wing and where on it), their outline, then
## the body and the feelers over them.
static func paint(b: NelvarButterfly, pose: NelvarButterfly.Pose) -> Image:
	var size := NelvarButterfly.CANVAS
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var wings: Array = WINGS[pose]
	var parts := PackedInt32Array()
	parts.resize(size.x * size.y)
	var places := PackedVector2Array()
	places.resize(size.x * size.y)
	for y in size.y:
		for x in size.x:
			var p := Vector2(x + 0.5, y + 0.5)
			# The right wing is drawn over the left one where they cross (a tumble).
			for side in [-1.0, 1.0]:
				var i := 0 if side < 0.0 else 2
				var hit := _wing_at(p, side, wings[i], wings[i + 1])
				if hit[0] != Part.NONE:
					parts[y * size.x + x] = hit[0]
					places[y * size.x + x] = hit[1]
	for y in size.y:
		for x in size.x:
			var part := parts[y * size.x + x]
			if part == Part.NONE:
				continue
			var edge := false
			for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n := Vector2i(x, y) + offset
				if n.x < 0 or n.y < 0 or n.x >= size.x or n.y >= size.y \
						or parts[n.y * size.x + n.x] == Part.NONE:
					edge = true
			var color := b.outline_color if edge else _wing_color(b, part, places[y * size.x + x])
			image.set_pixel(x, y, color)
	_paint_body(b, image, pose)
	return image


# Which wing of `side` covers the canvas point and where on it (its own coordinates):
# [Part, Vector2]. The forewing covers the hindwing.
static func _wing_at(p: Vector2, side: float, span: float, turn: float) -> Array:
	var root := NelvarButterfly.PIVOT + Vector2(side * 0.5, 0.0)
	var q := p - root
	q.x *= side
	if q.x < -0.5:
		return [Part.NONE, Vector2.ZERO]
	q.x /= maxf(span, 0.12)
	q = q.rotated(-turn)
	var fore := (q - FORE_CENTER).rotated(-FORE_TURN) / FORE_RADII
	if fore.length_squared() <= 1.0:
		return [Part.FORE, fore]
	var hind := (q - HIND_CENTER).rotated(-HIND_TURN) / HIND_RADII
	if hind.length_squared() <= 1.0:
		return [Part.HIND, hind]
	return [Part.NONE, Vector2.ZERO]


# A dark rim with light dots round the forewing, an eye spot on it and a light top; the
# hindwing darker, with a warm spot.
static func _wing_color(b: NelvarButterfly, part: int, at: Vector2) -> Color:
	var r := at.length()
	if part == Part.FORE:
		var eye := (at * FORE_RADII - EYE_SPOT).length()
		if eye < 0.9:
			return b.outline_color
		if eye < 2.1:
			return b.eye_spot_color
		if r > 0.74:
			# Light dots along the rim.
			var a := fposmod(atan2(at.y, at.x) * 6.0 / PI, 2.0)
			return b.spot_color if r < 0.9 and a < 0.55 else b.wing_dark
		if at.y < -0.45:
			return b.wing_light
		return b.wing_color if r > 0.3 else b.wing_shade
	if r > 0.78:
		return b.wing_dark
	if (at - Vector2(0.35, 0.25)).length() < 0.32:
		return b.spot_color
	return b.wing_shade


# A slim dark body down the middle, a round head and two feelers with light tips.
static func _paint_body(b: NelvarButterfly, image: Image, pose: NelvarButterfly.Pose) -> void:
	var c := Vector2i(NelvarButterfly.PIVOT.floor())
	var top := c.y - 4
	var bottom := c.y + 5
	if pose == NelvarButterfly.Pose.SIT:
		bottom += 1
	for y in range(top - 1, bottom + 2):
		for x in range(c.x - 2, c.x + 2):
			_put(image, Vector2i(x, y), b.outline_color)
	for y in range(top, bottom + 1):
		_put(image, Vector2i(c.x - 1, y), b.body_light if y < c.y else b.body_color)
		_put(image, Vector2i(c.x, y), b.body_color)
	# The head.
	for x in range(c.x - 2, c.x + 2):
		_put(image, Vector2i(x, top - 2), b.outline_color)
	_put(image, Vector2i(c.x - 1, top - 1), b.body_light)
	_put(image, Vector2i(c.x, top - 1), b.body_color)
	# Feelers, bent out; folded back on a tumble.
	var reach := 4 if pose != NelvarButterfly.Pose.TUMBLE else 2
	for side in [-1, 1]:
		var from := Vector2i(c.x - 1 if side < 0 else c.x, top - 3)
		var at := from
		for i in reach:
			at = from + Vector2i(side * floori((i + 1) * 0.5), -i)
			_put(image, at, b.outline_color)
		_put(image, at + Vector2i(side, -1), b.spot_color)


static func _put(image: Image, at: Vector2i, color: Color) -> void:
	if at.x >= 0 and at.y >= 0 and at.x < image.get_width() and at.y < image.get_height():
		image.set_pixelv(at, color)


static func _paint_shadow(b: NelvarButterfly) -> Image:
	return NelvarEnemyArt.shadow(Vector2(7.5, 2.2), b.shadow_color)
