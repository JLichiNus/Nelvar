class_name NelvarSnowballArt
extends RefCounted
## The Snowballs' pixel art (NelvarSnowball, NelvarIcicle): a small ball of snow with coal
## eyes, a coal mouth, twig arms and stubby legs, holding a teal icicle; seen from the
## front (face and icicle before the body), from the side (a profile, the icicle ahead;
## the left side is the right flipped) and from behind (no face, the icicle over a
## shoulder). The clump is a big ball with lumps of snow, three pairs of eyes and three
## icicles sticking out. Every shape is outlined dark so the white reads on snow and on
## pale ice. Colours are the Snowball's exports; one texture per look is kept for every
## Snowball (NelvarEnemyArt). Images are NelvarSnowball.CANVAS (CLUMP_CANVAS) texels, the
## ground point at PIVOT (CLUMP_PIVOT).

const Pose := NelvarSnowball.Pose
const View := NelvarSnowball.View
## The small ball's radius in texels.
const RADIUS := 4.6
const CLUMP_RADIUS := 9.4
## Directions the icicle in flight is painted in.
const ICICLE_DIRECTIONS := 16


static func body(s: NelvarSnowball, view: int, pose: int) -> ImageTexture:
	return _texture(s, "body", view * 100 + pose, paint.bind(s, view, pose))


static func shadow(s: NelvarSnowball, clump: bool) -> ImageTexture:
	var radii := Vector2(9.0, 3.2) if clump else Vector2(4.6, 1.8)
	return _texture(s, "shadow", 1 if clump else 0, NelvarEnemyArt.shadow.bind(radii, s.shadow_color))


## The thrown icicle pointing the way of direction `index` (0 right, then clockwise on
## the screen); `wind` — turned back by a wave, in the player's colours.
static func icicle(i: NelvarIcicle, index: int, wind: bool) -> ImageTexture:
	var key := "icicle|%d|%s|%s" % [index * 2 + (1 if wind else 0), i.palette(false), i.palette(true)]
	return NelvarEnemyArt.texture(key, paint_icicle.bind(i.palette(wind), index))


static func icicle_shadow(i: NelvarIcicle) -> ImageTexture:
	return NelvarEnemyArt.texture("icicle_shadow|%s" % i.shadow_color,
		NelvarEnemyArt.shadow.bind(Vector2(2.6, 0.8), i.shadow_color))


static func _texture(s: NelvarSnowball, kind: String, variant: int, painter: Callable) -> ImageTexture:
	var key := "snowball|%s|%d|%s" % [kind, variant, _palette(s)]
	return NelvarEnemyArt.texture(key, painter)


static func _palette(s: NelvarSnowball) -> Array[Color]:
	return [s.snow_shade, s.snow_base, s.snow_light, s.outline_color, s.coal_color, s.twig_color,
		s.icicle_shade, s.icicle_color, s.icicle_light, s.icicle_outline, s.shadow_color]


# --- a canvas to paint on ---------------------------------------------------------

## Pixels painted part by part, each part outlined on its own as it is laid on.
class Canvas:
	var size: Vector2i
	var colors: PackedColorArray
	var filled: PackedByteArray

	func _init(canvas: Vector2i) -> void:
		size = canvas
		colors.resize(size.x * size.y)
		filled.resize(size.x * size.y)

	func inside(x: int, y: int) -> bool:
		return x >= 0 and y >= 0 and x < size.x and y < size.y

	func put(x: int, y: int, color: Color) -> void:
		if inside(x, y):
			colors[y * size.x + x] = color
			filled[y * size.x + x] = 1

	## A part given as texel -> colour, laid on with its outline round it.
	func lay(part: Dictionary, outline: Color) -> void:
		for key: Vector2i in part:
			for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n := key + offset
				if not part.has(n):
					put(n.x, n.y, outline)
		for key: Vector2i in part:
			put(key.x, key.y, part[key])

	func image() -> Image:
		var out := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
		for y in size.y:
			for x in size.x:
				if filled[y * size.x + x] != 0:
					out.set_pixel(x, y, colors[y * size.x + x])
		return out


# --- the small Snowball -------------------------------------------------------------

static func paint(s: NelvarSnowball, view: int, pose: int) -> Image:
	if pose >= Pose.CLUMP_0:
		return _paint_clump(s, pose)
	var canvas := Canvas.new(NelvarSnowball.CANVAS)
	var ground := NelvarSnowball.PIVOT.y - 1.0
	var radius := RADIUS
	var squash := 1.0
	var lean := 0.0
	var legs := true
	var arms := true
	match pose:
		Pose.ROLL_0, Pose.ROLL_1, Pose.ROLL_2, Pose.ROLL_3:
			legs = false
			arms = false
			radius = RADIUS + 0.3
		Pose.HUDDLE:
			legs = false
			arms = false
			squash = 0.85
		Pose.STAB_BACK, Pose.STAB_FLASH:
			lean = -1.0
		Pose.STAB:
			lean = 1.0
	var leg_room := 2.0 if legs else 0.0
	var center := Vector2(NelvarSnowball.PIVOT.x + lean * (1.0 if view == View.SIDE else 0.0),
		ground - leg_room - radius * squash + 0.5)
	if pose == Pose.TUMBLE:
		return _paint_tumble(s, view)
	# What is behind the body: the far arm and, from behind or in a throw's windup, the icicle.
	var held := _held_icicle(view, pose, center, radius)
	var behind: bool = held.get("behind", false)
	if arms and behind:
		_draw_arm(canvas, s, held["hand_from"], held["hand"])
		_draw_icicle(canvas, s, held["base"], held["tip"], pose == Pose.AIM_FLASH or pose == Pose.STAB_FLASH)
	if legs:
		_draw_legs(canvas, s, view, center, radius, ground, pose)
	canvas.lay(_ball(s, center, Vector2(radius, radius * squash), pose), s.outline_color)
	_draw_face(canvas, s, view, pose, center, radius * squash)
	if arms:
		_draw_far_arm(canvas, s, view, pose, center, radius)
		if not behind:
			_draw_arm(canvas, s, held["hand_from"], held["hand"])
			_draw_icicle(canvas, s, held["base"], held["tip"], pose == Pose.AIM_FLASH or pose == Pose.STAB_FLASH)
	elif pose != Pose.HUDDLE:
		# Rolling, only the icicle's point shows past the ball.
		var spin := (pose - Pose.ROLL_0) * TAU / 4.0
		var out := Vector2.from_angle(spin - PI * 0.75)
		if out.y < 0.3:
			var base := center + out * (radius - 0.5)
			_draw_icicle(canvas, s, base, base + out * 2.6, false)
	return canvas.image()


## A ball of snow: lit from the upper left, shaded down to the right; rolling, a few lumps
## of snow go round with it.
static func _ball(s: NelvarSnowball, center: Vector2, radii: Vector2, pose: int) -> Dictionary:
	var part := {}
	var light := Vector2(-0.55, -0.6)
	var rolling := pose >= Pose.ROLL_0 and pose <= Pose.ROLL_3
	var spin := (pose - Pose.ROLL_0) * TAU / 4.0 if rolling else 0.0
	var lumps: Array[Vector2] = []
	if rolling:
		for k in 3:
			lumps.append(Vector2.from_angle(spin + k * TAU / 3.0) * radii.x * 0.55)
	var x0 := floori(center.x - radii.x - 1.0)
	var y0 := floori(center.y - radii.y - 1.0)
	for y in range(y0, ceili(center.y + radii.y + 1.0)):
		for x in range(x0, ceili(center.x + radii.x + 1.0)):
			var d := (Vector2(x + 0.5, y + 0.5) - center) / radii
			if d.length_squared() > 1.0:
				continue
			var lit := d.dot(light.normalized())
			var color := s.snow_base
			if lit > 0.45:
				color = s.snow_light
			elif lit < -0.35 or d.y > 0.7:
				color = s.snow_shade
			for lump in lumps:
				if (Vector2(x + 0.5, y + 0.5) - center - lump).length() < 0.9:
					color = s.snow_shade
			part[Vector2i(x, y)] = color
	return part


static func _draw_face(canvas: Canvas, s: NelvarSnowball, view: int, pose: int, center: Vector2, radius: float) -> void:
	if view == View.BACK or pose == Pose.HUDDLE:
		if pose == Pose.HUDDLE and view != View.BACK:
			# Eyes screwed up: short lines (one, in profile).
			var y := roundi(center.y - 1.0)
			var xs: Array[int] = [roundi(center.x) - 2, roundi(center.x) + 1]
			if view == View.SIDE:
				xs = [roundi(center.x + radius * 0.55)]
			for x in xs:
				canvas.put(x, y, s.coal_color)
				canvas.put(x + 1, y, s.coal_color)
		return
	var shift := Vector2.ZERO
	if pose >= Pose.ROLL_0 and pose <= Pose.ROLL_3:
		# The face goes round with the ball: down and away, then back up.
		var k := pose - Pose.ROLL_0
		if k == 2:
			return
		shift = [Vector2(0, 0), Vector2(0, 2), Vector2.ZERO, Vector2(0, -2)][k]
	var eye_y := roundi(center.y - radius * 0.3 + shift.y)
	var cx := roundi(center.x - 0.5)
	if view == View.FRONT:
		for x in [cx - 1, cx + 2]:
			canvas.put(x, eye_y, s.coal_color)
			canvas.put(x, eye_y - 1, s.coal_color)
		var mouth_y := eye_y + 3
		if mouth_y < center.y + radius - 0.5:
			for p: Vector2i in [Vector2i(cx - 1, mouth_y), Vector2i(cx, mouth_y + 1), Vector2i(cx + 1, mouth_y + 1),
					Vector2i(cx + 2, mouth_y)]:
				canvas.put(p.x, p.y, s.coal_color)
	else:
		var front := roundi(center.x + radius * 0.55)
		canvas.put(front, eye_y, s.coal_color)
		canvas.put(front, eye_y - 1, s.coal_color)
		var mouth_y := eye_y + 3
		if mouth_y < center.y + radius - 0.5:
			canvas.put(front + 1, mouth_y, s.coal_color)
			canvas.put(front, mouth_y + 1, s.coal_color)


static func _draw_legs(canvas: Canvas, s: NelvarSnowball, view: int, center: Vector2, radius: float,
		ground: float, pose: int) -> void:
	var top := roundi(center.y + radius * 0.8)
	var feet := roundi(ground)
	if pose == Pose.DODGE:
		feet -= 1
	var xs: Array[int] = [roundi(center.x) - 2, roundi(center.x) + 1]
	if view == View.SIDE:
		xs = [roundi(center.x) - 1, roundi(center.x) + 1]
	for x in xs:
		for y in range(top, feet + 1):
			canvas.put(x, y, s.outline_color)
		canvas.put(x + (1 if view == View.SIDE else (-1 if x < center.x else 1)), feet, s.outline_color)


## Where the icicle is held in a pose: the hand, the arm's start on the body, the base and
## the point of the icicle, and whether it is behind the body.
static func _held_icicle(view: int, pose: int, center: Vector2, radius: float) -> Dictionary:
	var side := 1.0
	var shoulder := center + Vector2(radius * 0.8 * side, -0.5)
	var hand := shoulder + Vector2(2.5, 0.5)
	var up := Vector2(0.35, -1.0).normalized()
	var length := 5.0
	var behind := view == View.BACK
	match pose:
		Pose.AIM, Pose.AIM_FLASH:
			shoulder = center + Vector2(radius * 0.6, -radius * 0.5)
			hand = center + Vector2(1.0, -radius - 2.0)
			up = Vector2(0.15, -1.0).normalized()
			length = 6.0
		Pose.THROWN:
			hand = shoulder + Vector2(3.5, -0.5)
			up = Vector2(1.0, 0.1).normalized()
			length = 0.0
		Pose.STAB_BACK, Pose.STAB_FLASH:
			hand = shoulder + Vector2(-1.0, 1.0) if view == View.SIDE else shoulder + Vector2(1.5, 1.0)
			up = Vector2(1.0, -0.2).normalized()
		Pose.STAB:
			hand = shoulder + Vector2(3.5, 0.0)
			up = Vector2(1.0, 0.0)
			length = 6.0
		Pose.DODGE:
			hand = shoulder + Vector2(1.5, -3.0)
			up = Vector2(0.2, -1.0).normalized()
	if view == View.FRONT and pose in [Pose.STAB, Pose.STAB_BACK, Pose.STAB_FLASH, Pose.THROWN]:
		# Toward the viewer: down the front of the body.
		up = Vector2(0.3, 1.0).normalized() if pose == Pose.STAB else Vector2(0.6, 0.6).normalized()
	var base := hand
	return {"hand_from": shoulder, "hand": hand, "base": base, "tip": base + up * length, "behind": behind}


static func _draw_arm(canvas: Canvas, s: NelvarSnowball, from: Vector2, to: Vector2) -> void:
	_line(canvas, from, to, s.twig_color)
	# A twig's little fork near the hand.
	var way := (to - from).normalized()
	var fork := to - way * 1.0 + way.orthogonal() * -1.2
	canvas.put(floori(fork.x), floori(fork.y), s.twig_color)


## The empty arm on the far side of the body.
static func _draw_far_arm(canvas: Canvas, s: NelvarSnowball, view: int, pose: int, center: Vector2, radius: float) -> void:
	if view == View.SIDE:
		return
	var shoulder := center + Vector2(-radius * 0.8, -0.5)
	var hand := shoulder + Vector2(-2.5, 1.5)
	if pose == Pose.DODGE or pose == Pose.AIM or pose == Pose.AIM_FLASH:
		hand = shoulder + Vector2(-2.0, -3.0)
	_line(canvas, shoulder, hand, s.twig_color)


static func _draw_icicle(canvas: Canvas, s: NelvarSnowball, base: Vector2, tip: Vector2, flash: bool) -> void:
	if base.distance_to(tip) < 0.5:
		return
	var palette := [s.icicle_shade, s.icicle_color, s.icicle_light, s.icicle_outline]
	if flash:
		palette = [s.icicle_light, s.snow_light, s.snow_light, s.icicle_outline]
	canvas.lay(_spike(base, tip, 1.1, palette), palette[3])


## A tapered spike from `base` (`width` texels either side) to a point at `tip`, lit along
## its middle, shaded on one side.
static func _spike(base: Vector2, tip: Vector2, width: float, palette: Array) -> Dictionary:
	var part := {}
	var axis := tip - base
	var length := axis.length()
	var way := axis / length
	var normal := way.orthogonal()
	var lo := Vector2(minf(base.x, tip.x), minf(base.y, tip.y)) - Vector2.ONE * (width + 1.0)
	var hi := Vector2(maxf(base.x, tip.x), maxf(base.y, tip.y)) + Vector2.ONE * (width + 1.0)
	for y in range(floori(lo.y), ceili(hi.y)):
		for x in range(floori(lo.x), ceili(hi.x)):
			var rel := Vector2(x + 0.5, y + 0.5) - base
			var along := rel.dot(way)
			if along < -0.5 or along > length + 0.3:
				continue
			var half := width * (1.0 - clampf(along / length, 0.0, 1.0)) + 0.35
			var off := rel.dot(normal)
			if absf(off) > half:
				continue
			var color: Color = palette[1]
			if absf(off) < 0.45 and along < length * 0.8:
				color = palette[2]
			elif off > 0.45:
				color = palette[0]
			part[Vector2i(x, y)] = color
	return part


## Knocked over: on its back, legs up, arms out.
static func _paint_tumble(s: NelvarSnowball, view: int) -> Image:
	var canvas := Canvas.new(NelvarSnowball.CANVAS)
	var ground := NelvarSnowball.PIVOT.y - 1.0
	var center := Vector2(NelvarSnowball.PIVOT.x, ground - RADIUS * 0.85 + 0.5)
	var top := roundi(center.y - RADIUS * 0.8)
	for x in [roundi(center.x) - 2, roundi(center.x) + 1]:
		for y in range(top - 3, top + 1):
			canvas.put(x, y, s.outline_color)
	canvas.lay(_ball(s, center, Vector2(RADIUS + 0.4, RADIUS * 0.85), Pose.STAND), s.outline_color)
	if view != View.BACK:
		# Dazed: crossed eyes (one, in profile).
		var y := roundi(center.y)
		var xs: Array[int] = [roundi(center.x) - 2, roundi(center.x) + 1]
		if view == View.SIDE:
			xs = [roundi(center.x + RADIUS * 0.5)]
		for x in xs:
			canvas.put(x, y, s.coal_color)
			canvas.put(x + 1, y + 1, s.coal_color)
			canvas.put(x + 1, y - 1, s.coal_color)
			canvas.put(x - 1, y + 1, s.coal_color)
			canvas.put(x - 1, y - 1, s.coal_color)
	_line(canvas, center + Vector2(-RADIUS, 0.0), center + Vector2(-RADIUS - 3.0, -2.0), s.twig_color)
	_line(canvas, center + Vector2(RADIUS, 0.0), center + Vector2(RADIUS + 3.0, -2.0), s.twig_color)
	return canvas.image()


# --- the clump -------------------------------------------------------------------

## A big ball of snow with lumps, three pairs of eyes and three icicles sticking out; the
## lumps, eyes and icicles go round as it rolls. WINDUP: squashed, leaning back; BRAKE:
## the eyes dizzy.
static func _paint_clump(s: NelvarSnowball, pose: int) -> Image:
	var canvas := Canvas.new(NelvarSnowball.CLUMP_CANVAS)
	var ground := NelvarSnowball.CLUMP_PIVOT.y - 1.0
	var radii := Vector2(CLUMP_RADIUS, CLUMP_RADIUS)
	var spin := 0.0
	if pose <= Pose.CLUMP_3:
		spin = (pose - Pose.CLUMP_0) * TAU / 16.0
	elif pose == Pose.CLUMP_WINDUP:
		radii = Vector2(CLUMP_RADIUS + 1.0, CLUMP_RADIUS - 1.0)
		spin = -0.2
	var center := Vector2(NelvarSnowball.CLUMP_PIVOT.x, ground - radii.y + 0.5)
	# Icicles first: the ball covers their roots.
	var palette := [s.icicle_shade, s.icicle_color, s.icicle_light, s.icicle_outline]
	for angle in [-2.2, -0.9, 0.35]:
		var out := Vector2.from_angle(angle + spin)
		var base := center + out * (radii.x - 2.0)
		canvas.lay(_spike(base, base + out * 6.0, 1.4, palette), s.icicle_outline)
	var part := {}
	var light := Vector2(-0.55, -0.6).normalized()
	var lumps: Array[Vector2] = []
	for k in 7:
		lumps.append(Vector2.from_angle(spin + k * 2.4) * radii.x * (0.35 + 0.08 * (k % 4)))
	for y in range(floori(center.y - radii.y - 1.0), ceili(center.y + radii.y + 1.0)):
		for x in range(floori(center.x - radii.x - 1.0), ceili(center.x + radii.x + 1.0)):
			var p := Vector2(x + 0.5, y + 0.5)
			var d := (p - center) / radii
			# A lumpy rim: a few bumps on the circle.
			var bump := 0.06 * sin(d.angle() * 7.0 + spin * 3.0)
			if d.length() > 1.0 + bump:
				continue
			var lit := d.dot(light)
			var color := s.snow_base
			if lit > 0.5:
				color = s.snow_light
			elif lit < -0.35 or d.y > 0.75:
				color = s.snow_shade
			for lump in lumps:
				var q := p - center - lump
				if q.length() < 1.3 and q.dot(light) > 0.0:
					color = s.snow_light
				elif q.length() < 1.3:
					color = s.snow_shade
			part[Vector2i(x, y)] = color
	canvas.lay(part, s.outline_color)
	# Three pairs of eyes, the faces of the three in it.
	var dizzy := pose == Pose.CLUMP_BRAKE
	for k in 3:
		var at := center + Vector2.from_angle(spin + k * TAU / 3.0 - PI * 0.5) * radii.x * 0.48
		var ex := roundi(at.x)
		var ey := roundi(at.y)
		for x in [ex - 1, ex + 1]:
			canvas.put(x, ey, s.coal_color)
			if not dizzy:
				canvas.put(x, ey - 1, s.coal_color)
	return canvas.image()


# --- the thrown icicle -----------------------------------------------------------

## An icicle in flight, its point the way of direction `index`: [shade, body, light,
## outline] in `palette`.
static func paint_icicle(palette: Array, index: int) -> Image:
	var size := 13
	var canvas := Canvas.new(Vector2i(size, size))
	var way := Vector2.from_angle(index * TAU / ICICLE_DIRECTIONS)
	var center := Vector2(size, size) * 0.5
	var base := center - way * 3.6
	canvas.lay(_spike(base, center + way * 3.6, 1.2, palette), palette[3])
	return canvas.image()


# --- shared ---------------------------------------------------------------------

static func _line(canvas: Canvas, from: Vector2, to: Vector2, color: Color) -> void:
	var steps := maxi(ceili(from.distance_to(to) * 2.0), 1)
	for i in steps + 1:
		var at := from.lerp(to, float(i) / steps)
		canvas.put(floori(at.x), floori(at.y), color)
