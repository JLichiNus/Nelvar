class_name NelvarSpiderArt
extends RefCounted
## The spider's pixel art (NelvarSpider): every pose of it. The colours and the pixel size
## are its exports; one texture per look is kept for every spider (NelvarEnemyArt). Images
## are NelvarSpider.CANVAS texels, the waist (between the head and the abdomen) at
## NelvarSpider.PIVOT, facing right where it faces anywhere.
##
## On its thread it is seen from above with the head down, toward the camera: the
## abdomen with its pale chevrons on top, where the thread comes from, the head below with
## four reddish eyes and the fangs, eight long legs out to both sides, pale at the knees.
## Climbing it is seen from behind (the same, upside down, no eyes). Fallen it lies on its
## back, the pale belly up and the legs curled over it. Running it is seen from above,
## head to the right.

const Pose := NelvarSpider.Pose

enum Part { NONE, LEG, JOINT, ABDOMEN, CHEVRON, HEAD, EYE, FANG, BELLY }

## Legs on the thread (texels, right side; the left mirrors): per leg, front first, the hip
## on the head, then the knee and the foot as steps from the joint before.
const HIPS: Array[Vector2] = [Vector2(3.0, 4.5), Vector2(3.5, 3.0), Vector2(3.5, 1.5), Vector2(3.0, 0.0)]
const SPREAD: Array[Array] = [
	[Vector2(6.0, 4.0), Vector2(3.0, 6.0)],
	[Vector2(7.0, 1.0), Vector2(5.0, 4.0)],
	[Vector2(7.0, -2.0), Vector2(6.0, 2.0)],
	[Vector2(6.0, -5.0), Vector2(5.0, -2.0)],
]
const TUCKED: Array[Array] = [
	[Vector2(3.0, 1.0), Vector2(-1.0, 3.0)],
	[Vector2(3.5, -0.5), Vector2(-0.5, 3.0)],
	[Vector2(3.5, -2.0), Vector2(-0.5, 2.0)],
	[Vector2(3.0, -3.0), Vector2(-1.0, 1.0)],
]
const RAISED: Array[Vector2] = [Vector2(6.0, -1.0), Vector2(4.0, -5.0)]
const CURLED: Array[Array] = [
	[Vector2(2.5, 1.5), Vector2(-1.5, 1.5)],
	[Vector2(2.5, 0.5), Vector2(-1.5, 1.5)],
	[Vector2(2.5, -0.5), Vector2(-1.5, 0.5)],
	[Vector2(2.5, -1.5), Vector2(-1.5, -0.5)],
]
const ON_BACK: Array[Array] = [
	[Vector2(4.0, 1.0), Vector2(1.0, -4.0)],
	[Vector2(4.5, -1.0), Vector2(1.0, -4.0)],
	[Vector2(4.5, -2.5), Vector2(0.0, -3.5)],
	[Vector2(4.0, -4.0), Vector2(-1.0, -3.0)],
]
## Running, seen from above, head to the right: hips on the head, then knee and foot steps.
const RUN_HIPS: Array[Vector2] = [Vector2(4.0, 2.0), Vector2(3.0, 2.5), Vector2(2.0, 2.5), Vector2(1.0, 2.0)]
const RUN_LEGS: Array[Array] = [
	[Vector2(4.0, 4.0), Vector2(4.0, 2.0)],
	[Vector2(1.0, 6.0), Vector2(2.0, 4.0)],
	[Vector2(-2.0, 6.0), Vector2(-2.0, 4.0)],
	[Vector2(-4.0, 4.0), Vector2(-5.0, 3.0)],
]


static func body(s: NelvarSpider, pose: NelvarSpider.Pose) -> ImageTexture:
	var key := "spider|%d|%d|%s" % [pose, s.pixel_size, [s.outline_color, s.body_color, s.body_light,
		s.chevron_color, s.eye_color, s.leg_color, s.joint_color, s.belly_color]]
	return NelvarEnemyArt.texture(key, paint.bind(s, pose))


## The parts on the canvas, then every pixel coloured by its part (round parts shaded from
## the upper left), then a dark outline round the body (the thin legs go without).
static func paint(s: NelvarSpider, pose: NelvarSpider.Pose) -> Image:
	var size := NelvarSpider.CANVAS
	var parts := PackedInt32Array()
	parts.resize(size.x * size.y)
	var shades := PackedFloat32Array()
	shades.resize(size.x * size.y)
	var canvas := [parts, shades, size]
	match pose:
		Pose.RUN_0, Pose.RUN_1:
			_running(canvas, pose == Pose.RUN_1)
		Pose.FALLEN_0, Pose.FALLEN_1:
			_fallen(canvas, pose == Pose.FALLEN_1)
		_:
			_hanging(canvas, pose)
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			var part := parts[y * size.x + x]
			if part == Part.NONE:
				if _next_to_body(parts, size, x, y):
					image.set_pixel(x, y, s.outline_color)
				continue
			image.set_pixel(x, y, _color(s, part, shades[y * size.x + x]))
	return image


static func _color(s: NelvarSpider, part: int, shade: float) -> Color:
	match part:
		Part.LEG:
			return s.leg_color
		Part.JOINT:
			return s.joint_color
		Part.CHEVRON:
			return s.chevron_color if shade > -0.3 else s.chevron_color.darkened(0.2)
		Part.EYE:
			return s.eye_color
		Part.FANG:
			return s.outline_color.lightened(0.15)
		Part.BELLY:
			return _shaded(s.belly_color, s.belly_color.lightened(0.2), shade)
	return _shaded(s.body_color, s.body_light, shade)


static func _shaded(base: Color, light: Color, shade: float) -> Color:
	if shade > 0.45:
		return light
	if shade < -0.5:
		return base.darkened(0.3)
	return base


static func _next_to_body(parts: PackedInt32Array, size: Vector2i, x: int, y: int) -> bool:
	for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var n := Vector2i(x, y) + step
		if n.x < 0 or n.y < 0 or n.x >= size.x or n.y >= size.y:
			continue
		var part := parts[n.y * size.x + n.x]
		if part != Part.NONE and part != Part.LEG and part != Part.JOINT:
			return true
	return false


# On the thread (head down), climbing (from behind, head up), biting, dead.
static func _hanging(canvas: Array, pose: NelvarSpider.Pose) -> void:
	var flip := -1.0 if pose == Pose.CLIMB else 1.0
	for side in [-1.0, 1.0]:
		for i in 4:
			var steps: Array = SPREAD[i]
			match pose:
				Pose.DESCEND:
					steps = TUCKED[i]
				Pose.DEATH:
					steps = CURLED[i]
				Pose.BITE:
					if i == 0:
						steps = RAISED
				Pose.HANG_1:
					steps = [steps[0], steps[1] + Vector2(0.0, 1.0 if (i % 2 == 0) else -1.0)]
			var hip := HIPS[i]
			var points: Array[Vector2] = [hip, hip + steps[0], hip + steps[0] + steps[1]]
			for k in points.size():
				points[k] = Vector2(points[k].x * side, points[k].y * flip)
			_leg(canvas, points)
	var shrink := 0.85 if pose == Pose.DEATH else 1.0
	_ellipse(canvas, Vector2(0.0, -5.0 * flip), Vector2(5.0, 6.0) * shrink, Part.ABDOMEN)
	if pose != Pose.DEATH:
		for k in 3:
			_chevron(canvas, Vector2(0.0, (-8.5 + k * 2.2) * flip), flip)
	_ellipse(canvas, Vector2(0.0, 3.0 * flip), Vector2(4.0, 3.5) * shrink, Part.HEAD)
	if pose == Pose.CLIMB:
		return
	if pose != Pose.DEATH:
		for eye in [Vector2(-0.5, 4.5), Vector2(0.5, 4.5), Vector2(-1.5, 3.5), Vector2(1.5, 3.5)]:
			_mark(canvas, eye, Part.EYE, 0.0)
	var open := 1.0 if pose == Pose.BITE else 0.0
	for side in [-1.0, 1.0]:
		_mark(canvas, Vector2(side * (0.5 + open), 6.5), Part.FANG, 0.0)
		_mark(canvas, Vector2(side * (0.5 + open * 1.5), 7.5), Part.FANG, 0.0)


# On its back: the pale belly up, the legs curled over it, twitching.
static func _fallen(canvas: Array, twitch: bool) -> void:
	for side in [-1.0, 1.0]:
		for i in 4:
			var steps: Array = ON_BACK[i]
			var foot: Vector2 = steps[1]
			if twitch:
				foot += Vector2(0.0, 1.0) if (i + int(side > 0.0)) % 2 == 0 else Vector2(1.0, -0.5)
			var hip := HIPS[i]
			var points: Array[Vector2] = [hip, hip + steps[0], hip + steps[0] + foot]
			for k in points.size():
				points[k].x *= side
			_leg(canvas, points)
	_ellipse(canvas, Vector2(0.0, -4.0), Vector2(5.0, 5.5), Part.BELLY)
	_ellipse(canvas, Vector2(0.0, 3.0), Vector2(3.5, 3.0), Part.HEAD)
	for side in [-1.0, 1.0]:
		_mark(canvas, Vector2(side * 0.5, 6.5), Part.FANG, 0.0)


# Seen from above running right: the legs in step (alternate pairs forward and back).
static func _running(canvas: Array, stride: bool) -> void:
	for side in [-1.0, 1.0]:
		for i in 4:
			var steps: Array = RUN_LEGS[i]
			var swing := 1.5 if (i + int(side > 0.0) + int(stride)) % 2 == 0 else -1.5
			var hip := Vector2(RUN_HIPS[i].x, RUN_HIPS[i].y * side)
			var knee := hip + Vector2(steps[0].x + swing * 0.5, steps[0].y * side)
			var foot := knee + Vector2(steps[1].x + swing, steps[1].y * side)
			_leg(canvas, [hip, knee, foot])
	_ellipse(canvas, Vector2(-5.0, 0.0), Vector2(6.0, 4.5), Part.ABDOMEN)
	for k in 3:
		_chevron_side(canvas, Vector2(-8.0 + k * 2.2, 0.0))
	_ellipse(canvas, Vector2(3.0, 0.0), Vector2(3.5, 3.0), Part.HEAD)
	for eye in [Vector2(5.5, -0.5), Vector2(5.5, 0.5), Vector2(4.5, -1.5), Vector2(4.5, 1.5)]:
		_mark(canvas, eye, Part.EYE, 0.0)
	for side in [-1.0, 1.0]:
		_mark(canvas, Vector2(7.0, side * 0.5), Part.FANG, 0.0)


# A leg along `points` (hip, knee, foot), one texel thick, pale at the knee and the foot.
static func _leg(canvas: Array, points: Array[Vector2]) -> void:
	for k in points.size() - 1:
		var from := points[k]
		var to := points[k + 1]
		var steps := ceili(from.distance_to(to) * 2.0) + 1
		for i in steps:
			_mark(canvas, from.lerp(to, float(i) / maxf(steps - 1, 1)), Part.LEG, 0.0, true)
	_mark(canvas, points[1], Part.JOINT, 0.0, true)
	_mark(canvas, points[points.size() - 1], Part.JOINT, 0.0, true)


static func _ellipse(canvas: Array, center: Vector2, radii: Vector2, part: int) -> void:
	var size: Vector2i = canvas[2]
	var light := Vector2(-0.55, -0.65).normalized()
	for y in size.y:
		for x in size.x:
			var at := Vector2(x + 0.5, y + 0.5) - NelvarSpider.PIVOT
			var n := (at - center) / radii
			if n.length_squared() <= 1.0:
				var shade := n.dot(light) * 1.2
				_put(canvas, x, y, part, shade)


# A pale chevron (a V pointing away from the head) across the abdomen at `at`.
static func _chevron(canvas: Array, at: Vector2, flip: float) -> void:
	for x in [-2.5, -1.5, -0.5, 0.5, 1.5, 2.5]:
		var y: float = at.y + (absf(x) * 0.6 - 0.3) * flip
		_mark(canvas, Vector2(x, y), Part.CHEVRON, 0.0, false, Part.ABDOMEN)


static func _chevron_side(canvas: Array, at: Vector2) -> void:
	for y in [-2.5, -1.5, -0.5, 0.5, 1.5, 2.5]:
		var x: float = at.x + absf(y) * 0.6 - 0.3
		_mark(canvas, Vector2(x, y), Part.CHEVRON, 0.0, false, Part.ABDOMEN)


## The part at a point (texels from the pivot); `under` set: only over that part; `soft`:
## never over a part already there that is not a leg (legs go under the body).
static func _mark(canvas: Array, at: Vector2, part: int, shade: float, soft := false, under := -1) -> void:
	var size: Vector2i = canvas[2]
	var cell := (at + NelvarSpider.PIVOT).floor()
	var x := int(cell.x)
	var y := int(cell.y)
	if x < 0 or y < 0 or x >= size.x or y >= size.y:
		return
	var parts: PackedInt32Array = canvas[0]
	var now := parts[y * size.x + x]
	if under >= 0 and now != under:
		return
	if soft and now != Part.NONE and now != Part.LEG:
		return
	_put(canvas, x, y, part, shade)


static func _put(canvas: Array, x: int, y: int, part: int, shade: float) -> void:
	var size: Vector2i = canvas[2]
	var parts: PackedInt32Array = canvas[0]
	var shades: PackedFloat32Array = canvas[1]
	parts[y * size.x + x] = part
	shades[y * size.x + x] = shade
