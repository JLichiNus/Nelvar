class_name NelvarShieldBearerArt
extends RefCounted
## The Shield Bearer's pixel art (NelvarShieldBearer): its squat body from three sides,
## its ice shield in SHIELD_DIRECTIONS directions with cracks as it wears, its shadow, and
## the spikes of its trail (NelvarSpikeTrail). The colours and the pixel size are the
## Bearer's exports; one texture per look is kept for every Bearer (NelvarEnemyArt).
## Images are NelvarShieldBearer.CANVAS texels, the body's ground point at PIVOT.
##
## The view is from the front and above: a point (x, y) on the ground and z up is drawn
## at PIVOT + (x, y * SQUASH - z).

const SQUASH := 0.5
## The body: a dome of these ground radii and height, sitting on two stubby legs.
const BODY_RADII := Vector2(10.5, 8.0)
const BODY_HEIGHT := 18.0
const LEG_HEIGHT := 2.5
## The shield: a curved plate round the body, ARC either side of the way it looks.
const SHIELD_RADIUS := 12.5
const SHIELD_ARC := 0.95
const SHIELD_LOW := 0.5
const SHIELD_HIGH := 13.0
## Teeth along its top, pointing up and out.
const TEETH := 5
const TOOTH := 4.0
## Cracks in (u along the plate 0..1, v up it 0..1), one more polyline per stage.
## Each runs across the plate, so some of it shows from every side.
const CRACKS := [
	[Vector2(0.1, 0.95), Vector2(0.35, 0.6), Vector2(0.6, 0.45), Vector2(0.92, 0.1)],
	[Vector2(0.92, 0.9), Vector2(0.7, 0.62), Vector2(0.45, 0.32), Vector2(0.08, 0.08)],
	[Vector2(0.04, 0.55), Vector2(0.3, 0.3), Vector2(0.5, 0.75), Vector2(0.72, 0.4), Vector2(0.96, 0.6)],
]
const CRACK_WIDTH := 0.03

const SIDE := NelvarShieldBearer.Side
const POSE := NelvarShieldBearer.Pose


static func body(b: NelvarShieldBearer, side: int, pose: int) -> ImageTexture:
	return _texture(b, "body", side * 10 + pose, paint_body.bind(b, side, pose))


static func shield(b: NelvarShieldBearer, index: int, stage: int) -> ImageTexture:
	return _texture(b, "shield", index * 10 + stage, paint_shield.bind(b, index, stage))


static func shadow(b: NelvarShieldBearer) -> ImageTexture:
	return _texture(b, "shadow", 0, NelvarEnemyArt.shadow.bind(Vector2(12.0, 4.5), b.shadow_color))


## A spike of the trail, `kind` of NelvarSpikeTrail.HEIGHTS.
static func spike(t: NelvarSpikeTrail, kind: int) -> ImageTexture:
	var key := "spike_trail|%d|%s" % [kind, [t.spike_body, t.spike_shade, t.spike_shine, t.spike_outline]]
	return NelvarEnemyArt.texture(key, paint_spike.bind(t, NelvarSpikeTrail.HEIGHTS[kind]))


static func _texture(b: NelvarShieldBearer, kind: String, variant: int, painter: Callable) -> ImageTexture:
	var key := "shield_bearer|%s|%d|%d|%s" % [kind, variant, b.pixel_size, [
		b.outline_color, b.body_color, b.body_light, b.frost_color, b.eye_color, b.shield_color,
		b.shield_shade, b.shield_edge, b.shield_outline, b.shadow_color]]
	return NelvarEnemyArt.texture(key, painter)


# --- body -----------------------------------------------------------------------

## The dome from `side`: DOWN shows the face, UP the flat armoured back, SIDE (to the
## right) both — the face in front, the back plates behind. BARE raises the arm the shield
## was on, with a knob of new ice on it.
static func paint_body(b: NelvarShieldBearer, side: int, pose: int) -> Image:
	var size := NelvarShieldBearer.CANVAS
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var mask := PackedByteArray()
	mask.resize(size.x * size.y)
	var colors: Array[Color] = []
	colors.resize(size.x * size.y)
	var pivot := NelvarShieldBearer.PIVOT
	var step := 1.0 if pose == POSE.WALK_1 else 0.0
	for y in size.y:
		for x in size.x:
			var p := Vector2(x + 0.5, y + 0.5) - pivot
			var color := _body_pixel(b, side, p, step)
			if color.a > 0.0:
				mask[y * size.x + x] = 1
				colors[y * size.x + x] = color
	if pose == POSE.BARE:
		_paint_arm(b, side, mask, colors)
	_outlined(image, mask, colors, b.outline_color)
	return image


# The colour of the body at `p` (from the ground point), or clear.
static func _body_pixel(b: NelvarShieldBearer, side: int, p: Vector2, step: float) -> Color:
	# Legs: two stubs under the dome, one lifted on a step.
	for k in [-1.0, 1.0]:
		var leg_x: float = k * (5.0 if side != SIDE.SIDE else 3.5)
		var lift: float = step if k > 0.0 else 0.0
		if absf(p.x - leg_x) <= 2.0 and p.y <= -lift and p.y >= -LEG_HEIGHT - 2.0 - lift:
			return b.body_color.darkened(0.25)
	# The dome over them: a half ellipse BODY_RADII.x wide, its foot on the legs.
	var foot := -LEG_HEIGHT
	var rise := foot - p.y
	if rise < -BODY_RADII.y * SQUASH:
		return Color(0, 0, 0, 0)
	var half_width := BODY_RADII.x
	var top := BODY_HEIGHT
	var q := Vector2(p.x / half_width, rise / top)
	# The lower edge is rounded toward the eye (the front of the dome).
	if rise < 0.0:
		var under := rise / (BODY_RADII.y * SQUASH)
		if q.x * q.x + under * under > 1.0:
			return Color(0, 0, 0, 0)
	elif q.x * q.x + q.y * q.y > 1.0:
		return Color(0, 0, 0, 0)
	var color := b.body_color
	# Light from the top left; frost on the crown.
	var lit := -q.x * 0.5 + q.y
	if lit > 0.55:
		color = b.body_light
	if q.y > 0.93 or (q.y > 0.4 and fposmod(p.x * 1.7 + p.y * 0.9, 6.0) < 1.0):
		color = b.frost_color
	if side == SIDE.DOWN:
		# A dark visor slit with two glowing eyes in it, a frosted brow over it (high
		# enough to look over the shield).
		if absf(rise - 12.5) < 1.5 and absf(p.x) < 6.0:
			for k in [-1.0, 1.0]:
				if absf(p.x - k * 3.0) < 1.0 and absf(rise - 12.5) < 1.0:
					return b.eye_color
			return b.outline_color
		if absf(rise - 14.5) < 0.6 and absf(p.x) < 5.0:
			return b.frost_color
	elif side == SIDE.UP:
		# The flat armoured back: plates with frost on their upper rims.
		if q.y > 0.15 and q.y < 0.85:
			var band := fposmod(rise, 4.0)
			if band < 0.8:
				return b.frost_color
			if band < 1.6:
				return b.outline_color.lerp(b.body_color, 0.5)
	else:
		if p.x > 3.0 and absf(rise - 12.5) < 1.5:
			return b.eye_color if absf(p.x - 7.0) < 1.0 and absf(rise - 12.5) < 1.0 else b.outline_color
		if p.x < -1.0 and q.y > 0.15 and q.y < 0.85:
			var band := fposmod(p.x, 4.0)
			if band < 0.8:
				return b.frost_color
			if band < 1.6:
				return b.outline_color.lerp(b.body_color, 0.5)
	return color


# The bare arm raised at its shield side, a knob of growing ice in its fist.
static func _paint_arm(b: NelvarShieldBearer, side: int, mask: PackedByteArray, colors: Array[Color]) -> void:
	var size := NelvarShieldBearer.CANVAS
	var pivot := NelvarShieldBearer.PIVOT
	var hand := Vector2(11.0, -14.0) if side != SIDE.UP else Vector2(-11.0, -14.0)
	if side == SIDE.SIDE:
		hand = Vector2(10.0, -12.0)
	for y in size.y:
		for x in size.x:
			var p := Vector2(x + 0.5, y + 0.5) - pivot
			var color := Color(0, 0, 0, 0)
			if (p - hand).length() < 2.6:
				color = b.shield_color if (p - hand).y < 0.5 else b.shield_edge
			elif (p - (hand + Vector2(-signf(hand.x) * 3.0, 4.0))).length() < 2.0:
				color = b.body_light
			if color.a > 0.0:
				mask[y * size.x + x] = 1
				colors[y * size.x + x] = Color(color, 1.0)


# --- shield ---------------------------------------------------------------------

## The plate in direction `index` (of SHIELD_DIRECTIONS; 0 right, then clockwise on the
## screen) with `stage` cracks: its outer face lit and translucent, its inner face darker,
## a bright rim along its teeth, a dark outline all round.
static func paint_shield(b: NelvarShieldBearer, index: int, stage: int) -> Image:
	var size := NelvarShieldBearer.CANVAS
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var mask := PackedByteArray()
	mask.resize(size.x * size.y)
	var colors: Array[Color] = []
	colors.resize(size.x * size.y)
	var depth := PackedFloat32Array()
	depth.resize(size.x * size.y)
	depth.fill(-INF)
	var pivot := NelvarShieldBearer.PIVOT
	var way := index * TAU / NelvarShieldBearer.SHIELD_DIRECTIONS
	var steps := 240
	for i in steps + 1:
		var u := float(i) / steps
		var angle := way + lerpf(-SHIELD_ARC, SHIELD_ARC, u)
		var normal := Vector2.from_angle(angle)
		var ground := normal * SHIELD_RADIUS
		var high := _shield_top(u)
		var z := SHIELD_LOW
		while z <= high:
			var v := (z - SHIELD_LOW) / (high - SHIELD_LOW)
			var at := pivot + Vector2(ground.x, ground.y * SQUASH - z)
			var cell := Vector2i(at.floor())
			z += 0.25
			if cell.x < 0 or cell.y < 0 or cell.x >= size.x or cell.y >= size.y:
				continue
			var k := cell.y * size.x + cell.x
			if ground.y <= depth[k]:
				continue
			depth[k] = ground.y
			mask[k] = 1
			var outer := normal.y > -0.05
			var color := b.shield_color if outer else b.shield_shade
			if outer and normal.x < -0.4:
				color = b.shield_color.lightened(0.15)
			if high - (z - 0.25) < 1.1:
				color = b.shield_edge
			elif _cracked(u, v, stage):
				color = b.shield_outline
			colors[k] = color
	_outlined(image, mask, colors, b.shield_outline)
	return image


## How high the plate's top is `u` along it: teeth, lower toward its ends.
static func _shield_top(u: float) -> float:
	var tooth := fposmod(u * TEETH, 1.0)
	var spike := TOOTH * (1.0 - absf(2.0 * tooth - 1.0))
	return (SHIELD_HIGH + spike) * (0.72 + 0.28 * sin(PI * u))


static func _cracked(u: float, v: float, stage: int) -> bool:
	for c in mini(stage, CRACKS.size()):
		var line: Array = CRACKS[c]
		for i in line.size() - 1:
			var a: Vector2 = line[i]
			var d: Vector2 = line[i + 1]
			var p := Geometry2D.get_closest_point_to_segment(Vector2(u, v), a, d)
			if Vector2(u, (v - p.y) * 0.5 + p.y).distance_to(p) < CRACK_WIDTH:
				return true
	return false


# --- spike ---------------------------------------------------------------------

## An icicle standing point up, `height` texels: outlined all round, lit on its left,
## a bright line up its middle.
static func paint_spike(t: NelvarSpikeTrail, height: int) -> Image:
	var size := Vector2i(5, height + 2)
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var mask := PackedByteArray()
	mask.resize(size.x * size.y)
	var colors: Array[Color] = []
	colors.resize(size.x * size.y)
	for y in range(1, size.y - 1):
		var up := float(size.y - 1 - y) / height
		var half := 1.5 * (1.0 - up) + 0.3
		for x in range(1, size.x - 1):
			var off := x + 0.5 - size.x * 0.5
			if absf(off) > half:
				continue
			mask[y * size.x + x] = 1
			colors[y * size.x + x] = t.spike_shine if absf(off) < 0.5 else (t.spike_body if off < 0.0 else t.spike_shade)
	_outlined(image, mask, colors, t.spike_outline)
	return image


# --- shared ---------------------------------------------------------------------

## Writes the masked colours into `image`, the mask's border pixels (and the clear
## pixels round it) in `outline`.
static func _outlined(image: Image, mask: PackedByteArray, colors: Array[Color], outline: Color) -> void:
	var size := image.get_size()
	for y in size.y:
		for x in size.x:
			var k := y * size.x + x
			if mask[k] != 0:
				image.set_pixel(x, y, colors[k])
				continue
			for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n := Vector2i(x, y) + offset
				if n.x >= 0 and n.y >= 0 and n.x < size.x and n.y < size.y and mask[n.y * size.x + n.x] != 0:
					image.set_pixel(x, y, outline)
					break
