class_name NelvarSkaterArt
extends RefCounted
## The Skater's pixel art (NelvarSkater): a pond skater seen from the side, facing right (the
## Skater flips it), in every pose. The colours and the pixel size are its exports; one
## texture per look is kept for all of them (NelvarEnemyArt). Images are NelvarSkater.CANVAS
## texels, its origin (the floor in the middle of its feet) at NelvarSkater.PIVOT.
##
## Back to front: the far legs on their blades, the long body (abdomen with glowing bands,
## thorax, head), the near legs, a dark outline round it all, then the eye and the feeler.

const Pose := NelvarSkater.Pose

## [hip, knee, foot] from the origin (texels): the front leg, the back one.
const FAR_LEGS := [
	[Vector2(3.0, -8.5), Vector2(8.0, -17.5), Vector2(13.0, -1.5)],
	[Vector2(-3.0, -8.5), Vector2(-8.5, -17.5), Vector2(-13.0, -1.5)],
]
const NEAR_LEGS := [
	[Vector2(3.5, -7.5), Vector2(11.0, -19.0), Vector2(17.0, 3.5)],
	[Vector2(-2.5, -7.5), Vector2(-11.0, -19.5), Vector2(-18.0, 3.5)],
]
## Each pose: how far the body sinks, its tilt (radians, + head down), how far the front and
## the back feet slide (texels).
const SHAPES := {
	Pose.GLIDE_0: {"sink": 0.0, "tilt": 0.0, "front": 0.0, "back": 0.0},
	Pose.GLIDE_1: {"sink": 1.0, "tilt": 0.05, "front": -4.0, "back": -3.0},
	Pose.CUT: {"sink": 3.0, "tilt": -0.2, "front": 1.0, "back": -2.0, "edge": true},
	Pose.WINDUP: {"sink": 5.0, "tilt": 0.12, "front": -3.0, "back": 3.0},
	Pose.DASH: {"sink": 4.0, "tilt": 0.02, "front": 4.0, "back": -4.0},
	Pose.DIZZY: {"sink": 7.0, "tilt": 0.22, "front": 3.0, "back": -3.0, "dizzy": true},
}


static func body(s: NelvarSkater, pose: Pose) -> ImageTexture:
	var key := "skater|%d|%d|%s" % [pose, s.pixel_size, [s.outline_color, s.body_deep, s.body_dark,
		s.body_color, s.body_light, s.leg_color, s.leg_back_color, s.band_color, s.eye_color,
		s.blade_color, s.blade_light]]
	return NelvarEnemyArt.texture(key, paint.bind(s, pose))


static func shadow(s: NelvarSkater) -> ImageTexture:
	return NelvarEnemyArt.texture("skater_shadow|%s" % s.shadow_color,
		NelvarEnemyArt.shadow.bind(Vector2(15.0, 3.0), s.shadow_color))


static func paint(s: NelvarSkater, pose: Pose) -> Image:
	var image := Image.create(NelvarSkater.CANVAS.x, NelvarSkater.CANVAS.y, false, Image.FORMAT_RGBA8)
	var shape: Dictionary = SHAPES[pose]
	var sink := Vector2(0.0, shape["sink"])
	var tilt: float = shape["tilt"]
	var slide: Array[float] = [shape["front"], shape["back"]]
	for i in 2:
		_leg(image, FAR_LEGS[i], sink, tilt, slide[i] * 0.6, s.leg_back_color, 1)
		_blade(image, (FAR_LEGS[i][2] as Vector2) + Vector2(slide[i] * 0.6, 0.0), 2, s.leg_back_color.lerp(s.blade_color, 0.6),
			s.leg_back_color.lerp(s.blade_color, 0.35))
	var ramp: Array[Color] = [s.body_deep, s.body_dark, s.body_color, s.body_light]
	_ellipse(image, _at(Vector2(-5.0, -7.5), sink, tilt), Vector2(9.0, 2.8), tilt - 0.14, ramp)
	for i in 3:
		var top := Vector2(-10.0 + i * 3.0, -8.0 - i * 0.4)
		_line(image, _at(top, sink, tilt), _at(top + Vector2(0.0, 2.0), sink, tilt), s.band_color)
	_ellipse(image, _at(Vector2(3.0, -9.0), sink, tilt), Vector2(4.2, 2.8), tilt + 0.1, ramp)
	var head := _at(Vector2(8.0, -10.0), sink, tilt)
	_ellipse(image, head, Vector2(2.8, 2.5), 0.0, ramp)
	for i in 2:
		_leg(image, NEAR_LEGS[i], sink, tilt, slide[i], s.leg_color, 2)
		_put(image, _at(NEAR_LEGS[i][1], sink * 0.6, tilt), s.blade_light)
		_blade(image, (NEAR_LEGS[i][2] as Vector2) + Vector2(slide[i], 0.0), 4, s.blade_light, s.blade_color)
	_outline(image, s.outline_color)
	# The feeler and the eye over the outline.
	_line(image, head + Vector2(1.0, -3.0), head + Vector2(4.0, -6.0), s.leg_color)
	_line(image, head + Vector2(4.0, -6.0), head + Vector2(6.0, -6.0), s.leg_color)
	var eye := head + Vector2(1.0, -0.5)
	if shape.get("dizzy", false):
		_put(image, eye, s.outline_color)
		_put(image, eye + Vector2.RIGHT, s.outline_color)
	else:
		_put(image, eye, s.eye_color)
		_put(image, eye + Vector2.UP, s.eye_color)
	return image


## A point of the body with the pose's sink and tilt (round the middle of the body).
static func _at(point: Vector2, sink: Vector2, tilt: float) -> Vector2:
	var middle := Vector2(0.0, -8.0)
	return middle + (point - middle).rotated(tilt) + sink


## The hip moves with the body, the knee half as much, the foot only slides.
static func _leg(image: Image, leg: Array, sink: Vector2, tilt: float, slide: float, color: Color, width: int) -> void:
	var hip := _at(leg[0], sink, tilt)
	var knee := _at(leg[1], sink * 0.6, tilt)
	var foot := (leg[2] as Vector2) + Vector2(slide, 0.0)
	for k in width:
		_line(image, hip + Vector2(0.0, k), knee + Vector2(0.0, k), color)
		_line(image, knee + Vector2(0.0, k), foot + Vector2(0.0, -k), color)


## A skate under the foot: `half` texels either way, its toe curled up in front.
static func _blade(image: Image, foot: Vector2, half: int, light: Color, dark: Color) -> void:
	for x in range(-half, half + 1):
		_put(image, foot + Vector2(x, 0.0), light)
		if x > -half:
			_put(image, foot + Vector2(x, 1.0), dark)
	_put(image, foot + Vector2(half + 1, -1.0), light)


static func _ellipse(image: Image, center: Vector2, radii: Vector2, turn: float, ramp: Array[Color]) -> void:
	for y in image.get_height():
		for x in image.get_width():
			var off := Vector2(x + 0.5, y + 0.5) - NelvarSkater.PIVOT - center
			var q := off.rotated(-turn) / radii
			if q.length_squared() > 1.0:
				continue
			var level := 0.5 - 0.5 * (off.x / radii.x * 0.35 + off.y / radii.y * 0.75)
			image.set_pixel(x, y, ramp[clampi(int(level * ramp.size()), 0, ramp.size() - 1)])


static func _line(image: Image, from: Vector2, to: Vector2, color: Color) -> void:
	var steps := maxi(1, ceili(maxf(absf(to.x - from.x), absf(to.y - from.y))))
	for i in steps + 1:
		_put(image, from.lerp(to, float(i) / steps), color)


static func _put(image: Image, at: Vector2, color: Color) -> void:
	var cell := Vector2i((at + NelvarSkater.PIVOT).floor())
	if Rect2i(Vector2i.ZERO, image.get_size()).has_point(cell):
		image.set_pixelv(cell, color)


static func _outline(image: Image, color: Color) -> void:
	var solid := image.duplicate() as Image
	var bounds := Rect2i(Vector2i.ZERO, image.get_size())
	for y in image.get_height():
		for x in image.get_width():
			if solid.get_pixel(x, y).a > 0.0:
				continue
			for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var near := Vector2i(x, y) + side
				if bounds.has_point(near) and solid.get_pixelv(near).a > 0.0:
					image.set_pixel(x, y, color)
					break
