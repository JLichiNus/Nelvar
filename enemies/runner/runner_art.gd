class_name NelvarRunnerArt
extends RefCounted
## The Runner's pixel art (NelvarRunner): its body in four variants with four looks of
## the eye, its legs in every pose and its shadow. The colours and the pixel size are
## the Runner's exports; one texture per look is kept for every Runner (NelvarEnemyArt).
## Images are NelvarRunner.CANVAS texels, the node origin at NelvarRunner.ORIGIN.

## A broad red crest reads at a distance and keeps the silhouette of each pose.
const TEMPERED_CREST_COLOR := Color("ab3048")
const TEMPERED_CREST_DARK := Color("641f39")
const TEMPERED_CREST_TIPS := [
	[Vector2(-6, -4), Vector2(-4, -5), Vector2(-2, -5), Vector2(1, -4)],
	[Vector2(-4, -5), Vector2(-2, -7), Vector2(0, -7), Vector2(3, -5)],
	[Vector2(-8, -1), Vector2(-8, -3), Vector2(-7, -4), Vector2(-5, -4)],
	[Vector2(-1, -4), Vector2(1, -3), Vector2(3, -2), Vector2(4, 0)],
]


static func body(r: NelvarRunner, pose: NelvarRunner.Pose, eye: NelvarRunner.Eye) -> ImageTexture:
	var variant := _body_variant(pose)
	var kind := "tempered_body" if r.tempered else "body"
	return _texture(r, kind, variant * 8 + eye, paint_body.bind(r, variant, eye))


static func legs(r: NelvarRunner, pose: NelvarRunner.Pose) -> ImageTexture:
	return _texture(r, "legs", pose, paint_legs.bind(r, pose))


static func shadow(r: NelvarRunner) -> ImageTexture:
	return _texture(r, "shadow", 0, _paint_shadow.bind(r))


static func _body_variant(pose: NelvarRunner.Pose) -> int:
	match pose:
		NelvarRunner.Pose.CROUCH:
			return 1
		NelvarRunner.Pose.DASH:
			return 2
		NelvarRunner.Pose.DIZZY:
			return 3
	return 0


static func _texture(r: NelvarRunner, kind: String, variant: int, painter: Callable) -> ImageTexture:
	var key := "runner|%s|%d|%d|%s" % [kind, variant, r.pixel_size, [
		r.outline_color, r.shade_color, r.base_color, r.light_color, r.wing_color, r.eye_white,
		r.eye_color, r.crest_color, r.crest_dark, r.leg_color, r.leg_back_color, r.shadow_color]]
	return NelvarEnemyArt.texture(key, painter)


# Facing right (the sprite is flipped to face left). Tail feathers and crest
# behind, then the egg-shaped body lit from the upper left with a pale belly,
# a wing, the eye and a little beak. Variants: 0 upright, 1 crouched (lower,
# crest up, ready), 2 dashing (stretched, crest and tail flat back), 3 dazed
# (sat down, crest drooping).
static func paint_body(r: NelvarRunner, variant: int, eye: NelvarRunner.Eye) -> Image:
	var image := Image.create(NelvarRunner.CANVAS.x, NelvarRunner.CANVAS.y, false, Image.FORMAT_RGBA8)
	var center := [Vector2(11.5, 10.0), Vector2(11.5, 12.0), Vector2(12.5, 11.0), Vector2(11.5, 12.0)][variant] as Vector2
	var radii := [Vector2(6.8, 5.6), Vector2(7.2, 5.0), Vector2(7.6, 4.8), Vector2(7.0, 5.2)][variant] as Vector2
	# Crest feathers: base offsets from the top of the body -> tip offsets.
	var crest_tips := [
		[Vector2(-3, -4), Vector2(-1, -5), Vector2(1, -4)],
		[Vector2(-1, -5), Vector2(1, -6), Vector2(3, -5)],
		[Vector2(-6, -1), Vector2(-6, -2), Vector2(-5, -3)],
		[Vector2(2, -2), Vector2(3, -1), Vector2(4, 0)],
	][variant] as Array
	var crest_color := r.crest_color
	var crest_dark := r.crest_dark
	if r.tempered:
		crest_tips = TEMPERED_CREST_TIPS[variant]
		crest_color = TEMPERED_CREST_COLOR
		crest_dark = TEMPERED_CREST_DARK
	var top := center + Vector2(0.5, -radii.y + 0.6)
	for i in crest_tips.size():
		var base := top + Vector2(i - 1, 0)
		_line(image, base, base + crest_tips[i], crest_color, crest_dark)
	# Tail: two feathers at the back.
	var back := center + Vector2(-radii.x + 0.8, -0.5)
	var tail := [Vector2(-3, -2), Vector2(-3, 0)] if variant != 2 else [Vector2(-4, -1), Vector2(-4, 0)]
	for tip in tail:
		_line(image, back, back + tip, r.shade_color, r.outline_color)

	var light := Vector3(-0.45, -0.65, 0.61).normalized()
	for y in NelvarRunner.CANVAS.y:
		for x in NelvarRunner.CANVAS.x:
			var p := Vector2(x + 0.5, y + 0.5)
			if not _in_ellipse(p, center, radii):
				continue
			var color := r.outline_color
			if _in_ellipse(p + Vector2.RIGHT, center, radii) and _in_ellipse(p + Vector2.LEFT, center, radii) \
					and _in_ellipse(p + Vector2.DOWN, center, radii) and _in_ellipse(p + Vector2.UP, center, radii):
				var d := (p - center) / radii
				var normal := Vector3(d.x, d.y, sqrt(maxf(0.0, 1.0 - d.length_squared())))
				var brightness := normal.dot(light)
				color = r.shade_color if brightness < 0.25 else (r.base_color if brightness < 0.8 else r.light_color)
				# Pale belly, low at the front.
				if d.y > 0.25 and d.x > -0.2 and brightness >= 0.0:
					color = r.light_color
				# The wing: a darker feathered patch on the flank.
				var w := (p - (center + Vector2(-1.5, 0.8))) / Vector2(3.6, 2.3)
				if w.length_squared() <= 1.0:
					color = r.wing_color if w.length_squared() > 0.45 or w.x < -0.3 else r.shade_color
			image.set_pixel(x, y, color)

	# Beak at the front, a little below the eye.
	var eye_at := Vector2i((center + Vector2(radii.x * 0.45, -radii.y * 0.3)).floor())
	var beak := Vector2i(roundi(center.x + radii.x - 0.5), eye_at.y + 1)
	if variant == 3:
		beak.y += 1
	image.set_pixelv(beak, r.crest_color)
	image.set_pixelv(beak + Vector2i.RIGHT, r.crest_color)
	image.set_pixelv(beak + Vector2i(2, 0), r.crest_dark)
	image.set_pixelv(beak + Vector2i.DOWN, r.crest_dark)
	image.set_pixelv(beak + Vector2i(1, 1), r.crest_dark)

	match eye:
		NelvarRunner.Eye.OPEN:
			image.set_pixelv(eye_at + Vector2i(-1, -1), r.eye_white)
			image.set_pixelv(eye_at + Vector2i(-1, 0), r.eye_white)
			image.set_pixelv(eye_at + Vector2i(0, -1), r.eye_color)
			image.set_pixelv(eye_at, r.eye_color)
		NelvarRunner.Eye.BLINK:
			image.set_pixelv(eye_at + Vector2i(-1, 0), r.eye_color)
			image.set_pixelv(eye_at, r.eye_color)
		NelvarRunner.Eye.FOCUS:
			# Narrowed, with a brow pressed down over it.
			image.set_pixelv(eye_at + Vector2i(-1, -1), r.eye_color)
			image.set_pixelv(eye_at + Vector2i(-2, -2), r.eye_color)
			image.set_pixelv(eye_at + Vector2i(-1, 0), r.eye_white)
			image.set_pixelv(eye_at, r.eye_color)
		NelvarRunner.Eye.DIZZY:
			for offset in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0),
					Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]:
				image.set_pixelv(eye_at + offset, r.eye_color)
			image.set_pixelv(eye_at, r.eye_white)
	return image


# Two thin legs from the hips to the feet, the far one darker; each foot has
# a toe pointing forward (backward when the legs trail behind in a dash).
static func paint_legs(r: NelvarRunner, pose: NelvarRunner.Pose) -> Image:
	var image := Image.create(NelvarRunner.CANVAS.x, NelvarRunner.CANVAS.y, false, Image.FORMAT_RGBA8)
	var g := float(NelvarRunner.GROUND_ROW)
	# Joints from the hip to the foot (a knee between when it is bent), for
	# the far leg, then the near one.
	var legs_of := {
		NelvarRunner.Pose.STAND: [[Vector2(10, 15), Vector2(9, g)], [Vector2(12, 15), Vector2(13, g)]],
		NelvarRunner.Pose.RUN_0: [[Vector2(10, 15), Vector2(7, g)], [Vector2(12, 15), Vector2(15, g)]],
		NelvarRunner.Pose.RUN_1: [[Vector2(10, 15), Vector2(10, g)], [Vector2(12, 15), Vector2(14, 17), Vector2(12, g - 2)]],
		NelvarRunner.Pose.RUN_2: [[Vector2(10, 15), Vector2(14, g)], [Vector2(12, 15), Vector2(8, g)]],
		NelvarRunner.Pose.RUN_3: [[Vector2(10, 15), Vector2(12, 17), Vector2(10, g - 2)], [Vector2(12, 15), Vector2(11, g)]],
		NelvarRunner.Pose.CROUCH: [[Vector2(10, 16), Vector2(12, 18), Vector2(10, g)], [Vector2(12, 16), Vector2(14, 18), Vector2(13, g)]],
		NelvarRunner.Pose.DASH: [[Vector2(10, 15), Vector2(4, 16)], [Vector2(11, 15), Vector2(5, 18)]],
		NelvarRunner.Pose.DIZZY: [[Vector2(10, 16), Vector2(7, g)], [Vector2(13, 16), Vector2(16, g)]],
	}
	var pair: Array = legs_of[pose]
	for i in 2:
		var leg: Array = pair[i]
		var color := r.leg_back_color if i == 0 else r.leg_color
		for j in leg.size() - 1:
			_line(image, leg[j], leg[j + 1], color, color)
		var foot: Vector2 = leg[leg.size() - 1]
		var toe := -1 if pose == NelvarRunner.Pose.DASH else 1
		_put(image, Vector2i(foot) + Vector2i(toe, 0), color)
	return image


static func _line(image: Image, from: Vector2, to: Vector2, color: Color, tip_color: Color) -> void:
	var steps := maxi(int(maxf(absf(to.x - from.x), absf(to.y - from.y))), 1)
	for i in steps + 1:
		var at := Vector2i(from.lerp(to, float(i) / steps).round())
		_put(image, at, tip_color if i == steps else color)


static func _put(image: Image, at: Vector2i, color: Color) -> void:
	if at.x >= 0 and at.y >= 0 and at.x < image.get_width() and at.y < image.get_height():
		image.set_pixelv(at, color)


static func _in_ellipse(p: Vector2, center: Vector2, radii: Vector2) -> bool:
	return ((p - center) / radii).length_squared() <= 1.0


static func _paint_shadow(r: NelvarRunner) -> Image:
	return NelvarEnemyArt.shadow(Vector2(6.5, 2.2), r.shadow_color)
