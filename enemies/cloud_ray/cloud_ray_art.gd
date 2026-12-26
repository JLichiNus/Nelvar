class_name NelvarCloudRayArt
extends RefCounted
## The Cloud Ray's pixel art (NelvarCloudRay), seen from above and a little in front: a
## diamond of wings with a pale leading edge, two horns at the head, a long thin tail. It
## is drawn turned to each of NelvarCloudRay.SECTORS headings (the plane is squashed down
## the screen by SQUASH), every pose the same body with its wings spread or bent, cloud
## round it as it comes up and the charge glowing through it, SIZE texels to a unit. Its shadow is its
## silhouette. The colours and the pixel size are the ray's exports; one texture per look
## is kept for every ray (NelvarEnemyArt). Images are NelvarCloudRay.CANVAS texels, the
## body's middle at NelvarCloudRay.PIVOT.

const Pose := NelvarCloudRay.Pose
## The plane as seen: its depth is squashed down the screen.
const SQUASH := 0.72
## Texels per unit of the body's shape below: the ray is drawn this many times bigger
## with the same outline, one texel thick.
const SIZE := 2.0
## Half the span, in SIZE units; the head's front and the back of the body (local x, forward +).
const HALF_SPAN := 15.0
const HEAD := 8.0
const BACK := -7.0
const TAIL := 11.0

## Per pose: the left and right wing's spread (1 flat out, less bent up or down), how far
## the tips are lifted (+ up, lighter; - down, darker), the glow's radius (units, 0 none),
## clouds round its lower half, belly up.
const POSES := {
	Pose.GLIDE_0: [1.0, 1.0, 0.0, 0.0, false, false],
	Pose.GLIDE_1: [0.92, 0.92, 0.6, 0.0, false, false],
	Pose.GLIDE_2: [0.84, 0.84, 1.0, 0.0, false, false],
	Pose.GLIDE_3: [0.94, 0.94, -0.6, 0.0, false, false],
	Pose.RISE_0: [0.86, 0.86, 0.6, 0.0, true, false],
	Pose.RISE_1: [0.92, 0.92, -0.4, 0.0, true, false],
	Pose.CHARGE_0: [1.05, 1.05, 0.0, 3.6, false, false],
	Pose.CHARGE_1: [1.05, 1.05, 0.0, 5.0, false, false],
	Pose.SHOT: [0.9, 0.9, 0.8, 6.0, false, false],
	Pose.PASS_0: [1.0, 0.7, -1.0, 0.0, false, false],
	Pose.PASS_1: [0.92, 0.62, -0.6, 0.0, false, false],
	Pose.PASS_2: [0.7, 1.0, -1.0, 0.0, false, false],
	Pose.PASS_3: [0.62, 0.92, -0.6, 0.0, false, false],
	Pose.TUMBLE_0: [0.45, 1.0, 0.5, 0.0, false, false],
	Pose.TUMBLE_1: [0.8, 0.8, 0.0, 0.0, false, true],
	Pose.TUMBLE_2: [1.0, 0.45, 0.5, 0.0, false, false],
}

enum Part { NONE, WING, BODY, EDGE }


static func body(r: NelvarCloudRay, pose: int, sector: int) -> ImageTexture:
	return _texture(r, "body", pose, sector, paint.bind(r, pose, sector))


static func shadow(r: NelvarCloudRay, sector: int) -> ImageTexture:
	return _texture(r, "shadow", 0, sector, paint_shadow.bind(r, sector))


static func _texture(r: NelvarCloudRay, kind: String, pose: int, sector: int, painter: Callable) -> ImageTexture:
	var key := "cloud_ray|%s|%d|%d|%d|%s" % [kind, pose, sector, r.pixel_size, NelvarEnemyArt.palette_key([
		r.body_color, r.wing_shade, r.belly_color, r.outline_color, r.eye_color, r.glow_color,
		r.glow_core, r.glow_rim, r.cloud_color, r.cloud_shade, r.shadow_color])]
	return NelvarEnemyArt.texture(key, painter)


## The way a heading (in the islands' plane) is drawn: its angle in the ray's own squashed
## plane, so the sprite points where it goes on screen.
static func plane_angle(sector: int) -> float:
	return TAU * sector / NelvarCloudRay.SECTORS


## The body pixel by pixel in its own frame, its outline, the eyes and tail, then the
## glow and the clouds over it.
static func paint(r: NelvarCloudRay, pose: int, sector: int) -> Image:
	var size := NelvarCloudRay.CANVAS
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var spec: Array = POSES[pose]
	var angle := plane_angle(sector)
	var parts := PackedByteArray()
	parts.resize(size.x * size.y)
	var colors: Array[Color] = []
	colors.resize(size.x * size.y)
	for y in size.y:
		for x in size.x:
			var local := _local(Vector2(x + 0.5, y + 0.5), angle)
			var hit := _part_at(local, spec)
			if hit == Part.NONE:
				continue
			parts[y * size.x + x] = hit
			colors[y * size.x + x] = _color_at(r, local, hit, spec)
	_paint_tail(parts, colors, angle, size, r, spec)
	for y in size.y:
		for x in size.x:
			var i := y * size.x + x
			if parts[i] == Part.NONE:
				continue
			var edge := false
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n := Vector2i(x, y) + step
				if n.x < 0 or n.y < 0 or n.x >= size.x or n.y >= size.y or parts[n.y * size.x + n.x] == Part.NONE:
					edge = true
					break
			image.set_pixel(x, y, r.outline_color if edge else colors[i])
	if not spec[5]:
		for side in [-1.0, 1.0]:
			var eye := _screen(Vector2(HEAD - 2.2, side * 3.0), angle)
			for k in int(SIZE * SIZE):
				_put(image, eye + Vector2i(k % int(SIZE), k / int(SIZE)), r.eye_color)
	if spec[3] > 0.0:
		_paint_glow(image, r, spec[3])
	if spec[4]:
		_paint_clouds(image, r, pose == Pose.RISE_1)
	return image


## Its silhouette (glide, wings out) in the shadow's colour.
static func paint_shadow(r: NelvarCloudRay, sector: int) -> Image:
	var size := NelvarCloudRay.CANVAS
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var spec: Array = POSES[Pose.GLIDE_1]
	var angle := plane_angle(sector)
	for y in size.y:
		for x in size.x:
			if _part_at(_local(Vector2(x + 0.5, y + 0.5), angle), spec) != Part.NONE:
				image.set_pixel(x, y, r.shadow_color)
	return image


## A canvas point in the ray's frame, in SIZE units: x forward, y to its right.
static func _local(p: Vector2, angle: float) -> Vector2:
	var s := (p - NelvarCloudRay.PIVOT) / SIZE
	return Vector2(s.x, s.y / SQUASH).rotated(-angle)


static func _screen(local: Vector2, angle: float) -> Vector2i:
	var s := local.rotated(angle) * SIZE
	return Vector2i((NelvarCloudRay.PIVOT + Vector2(s.x, s.y * SQUASH)).floor())


## Which part covers the point. The wings' leading edge is swept and rounded, the trailing
## one curves in to the tail; they meet in a point at the tip. Two horns at the head.
static func _part_at(local: Vector2, spec: Array) -> int:
	var spread: float = spec[1] if local.y > 0.0 else spec[0]
	var half := HALF_SPAN * spread
	var s := absf(local.y) / half
	if s <= 1.0:
		var front := HEAD * (1.0 - pow(s, 1.5)) - s
		var back := BACK + (-1.0 - BACK) * sqrt(s)
		if local.x <= front and local.x >= back:
			return Part.BODY if absf(local.y) < 2.6 else Part.WING
	# The horns (cephalic fins).
	if local.x > HEAD - 0.5 and local.x < HEAD + 2.6 and absf(local.y) > 1.2 and absf(local.y) < 3.2:
		return Part.EDGE
	return Part.NONE


## Lit from above: a pale leading edge, a ridge down the back, the tips and the trailing
## edge in the wing's shade; lifted tips catch the light, lowered ones fall into shade.
static func _color_at(r: NelvarCloudRay, local: Vector2, part: int, spec: Array) -> Color:
	if spec[5]:
		return r.belly_color if absf(local.y) < 9.0 else r.body_color
	var spread: float = spec[1] if local.y > 0.0 else spec[0]
	var s := absf(local.y) / (HALF_SPAN * spread)
	var front := HEAD * (1.0 - pow(s, 1.5)) - s
	var back := BACK + (-1.0 - BACK) * sqrt(s)
	var lift: float = spec[2]
	if part == Part.EDGE:
		return r.body_color
	if s > 0.72:
		return r.belly_color if lift > 0.3 else r.wing_shade
	if local.x > front - 1.1 and s > 0.15:
		return r.belly_color
	if local.x < back + 1.6:
		return r.wing_shade
	if absf(local.y) < 1.3 and local.x > -4.0:
		return r.belly_color
	return r.body_color


## A thin tail from the back of the body, swaying a little; twice as thick at its root.
static func _paint_tail(parts: PackedByteArray, colors: Array[Color], angle: float, size: Vector2i,
		r: NelvarCloudRay, spec: Array) -> void:
	var sway: float = spec[2] * 0.8
	var steps := int(TAIL * 2.0 * SIZE)
	for i in steps + 1:
		var t := float(i) / steps
		var local := Vector2(BACK + 0.5 - TAIL * t, sway * t * t * 2.0)
		for k in int(SIZE * (2.0 if t < 0.25 else 1.0)):
			var at := _screen(local + Vector2(0.0, k * 0.9 / SIZE), angle)
			if at.x < 0 or at.y < 0 or at.x >= size.x or at.y >= size.y:
				continue
			var j := at.y * size.x + at.x
			if parts[j] == Part.NONE:
				parts[j] = Part.EDGE
				colors[j] = r.wing_shade


## The charge seen through the body: a white core, a pale cyan glow and a saturated rim,
## so it shows on the white clouds.
static func _paint_glow(image: Image, r: NelvarCloudRay, radius: float) -> void:
	var c := NelvarCloudRay.PIVOT
	for y in image.get_height():
		for x in image.get_width():
			var d := Vector2(x + 0.5 - c.x, (y + 0.5 - c.y) / SQUASH).length() / SIZE
			if d <= radius * 0.45:
				image.set_pixel(x, y, r.glow_core)
			elif d <= radius - 1.0 / SIZE:
				image.set_pixel(x, y, r.glow_color)
			elif d <= radius:
				image.set_pixel(x, y, r.glow_rim)


## Puffs of cloud over its lower half as it comes up through them.
static func _paint_clouds(image: Image, r: NelvarCloudRay, shifted: bool) -> void:
	var c := NelvarCloudRay.PIVOT
	var base := c.y + 2.0 * SIZE
	var offsets := [-13.0, -7.0, -1.5, 4.0, 10.0, 15.0]
	for i in offsets.size():
		var cx: float = c.x + (offsets[i] + (2.0 if shifted else 0.0)) * SIZE
		var cy := base + (1.0 if i % 2 == 0 else 3.0) * SIZE
		var radius := (4.0 if i % 2 == 0 else 5.0) * SIZE
		for y in range(floori(cy - radius) - 1, ceili(cy + radius) + 1):
			for x in range(floori(cx - radius) - 1, ceili(cx + radius) + 1):
				if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height():
					continue
				var d := Vector2(x + 0.5 - cx, y + 0.5 - cy).length()
				if d > radius:
					continue
				image.set_pixel(x, y, r.cloud_shade if y + 0.5 > cy + radius * 0.45 else r.cloud_color)


static func _put(image: Image, at: Vector2i, color: Color) -> void:
	if at.x >= 0 and at.y >= 0 and at.x < image.get_width() and at.y < image.get_height():
		image.set_pixelv(at, color)
