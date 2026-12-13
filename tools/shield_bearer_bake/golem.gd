extends RefCounted
## The Shield Bearer as an ice golem, a small 3D scene in its own coords (x forward, y to
## its right, z up), and the ray caster that turns it into the ink maps
## NelvarShieldBearerArt colours. The view is NelvarShieldBearerArt's: a point (x, y) on
## the ground and z up is drawn at PIVOT + (x, y * SQUASH - z).
##
## A hunched hulk of rock on two stumps (on a step its weight goes onto the other one, its
## free fist swinging against its legs, and it sinks a little as a foot lands): boulder shoulders, a small head sunk between them
## with glowing eyes, a glowing seam across its chest, ice crystals out of its back, a
## heavy fist on the right. The shield is a thick raw block of ice it carries on the left,
## shards jutting from its top, with a gap in them for its eyes to look over.

const S := preload("res://tools/shield_bearer_bake/sdf.gd")
const INK := NelvarShieldBearerArt.Ink
const CANVAS := NelvarShieldBearer.CANVAS
const PIVOT := NelvarShieldBearer.PIVOT
const SQUASH := NelvarShieldBearerArt.SQUASH

## How far the upper body leans onto the standing leg (to the side, down) per texel of
## lift: + lifts the right foot, so it leans left (-y).
const SWAY := Vector3(0.0, -0.45, -0.25)
## A foot down ahead (stride 1) is this far forward, the other as far back.
const STRIDE_REACH := 1.6
## How far the free fist swings back as the right foot is ahead (stride 1).
const FIST_SWING := 1.8
## How far the body sinks as a foot lands (texels).
const LAND_DROP := 0.6
## How far the shoulders, head and back rise on a breath in (texels).
const BREATH_RISE := 1.0
## The block's foot, from the body's ground point.
const BLOCK_AT := Vector3(10.0, -2.0, 0.4)
## The block's half size (thickness, width, height), its top at twice BLOCK_HALF.z.
const BLOCK_HALF := Vector3(2.5, 10.0, 7.2)
const BLOCK_TOP := BLOCK_HALF.z * 2.0
## Shards on the block: [y along it, height, lean outward]. The gap between the second
## and third is where the eyes look over.
const SHARDS := [[-8.0, 5.0, -0.6], [-4.6, 7.0, -0.3], [6.6, 6.0, 0.5], [9.2, 3.5, 0.9]]
## Cracks, one more per stage, as lines in (y, z) of the block; each runs end to end so
## that it shows from every side.
const CRACKS := [
	[Vector2(-11.0, 11.5), Vector2(-5.5, 8.5), Vector2(-1.0, 5.0), Vector2(4.5, 3.0), Vector2(11.0, 5.0)],
	[Vector2(-11.0, 3.0), Vector2(-4.5, 4.5), Vector2(1.5, 10.5), Vector2(6.5, 11.0), Vector2(11.0, 14.0)],
	[Vector2(-11.0, 7.0), Vector2(-6.5, 5.5), Vector2(-2.0, 13.0), Vector2(3.5, 7.5), Vector2(11.0, 8.5)],
]
const LIGHT := Vector3(-0.55, 0.5, 0.75)

enum { LEG, TORSO, SHOULDER, HEAD, ARM, FIST, CRYSTAL, KNOB, EYES, BLOCK }
enum Draw { BODY, SHIELD }

var draw := Draw.BODY
var f := Vector2.RIGHT
var s := Vector2.DOWN
## The lifted foot: + the right one, - the left (texels).
var lift := 0.0
## Which foot is down ahead: + the right one, - the left (0..1).
var stride := 0.0
## A breath in, 0..1.
var breath := 0.0
var bare := false
var stage := 0
var hand := Vector3()
## Set by dist(): the part nearest the point.
var part := LEG


## The body (no shield) looking `angle`: a foot lifted `foot_lift` (+ right, - left), a
## foot ahead by `foot_stride` (+ right, - left), breathing in `breath_in` (0..1), `is_bare`
## with its arm up.
func body_map(angle: float, foot_lift: float, foot_stride: float, breath_in: float, is_bare: bool) -> Image:
	draw = Draw.BODY
	lift = foot_lift
	stride = foot_stride
	breath = breath_in
	bare = is_bare
	hand = BLOCK_AT + Vector3(-3.0, -2.0, 7.0)
	if bare:
		hand = Vector3(4.0, -12.0, 19.0)
	return _render(angle)


## The block (alone) carried looking `angle`, with `cracks` of CRACKS.
func shield_map(angle: float, cracks: int) -> Image:
	draw = Draw.SHIELD
	stage = cracks
	return _render(angle)


func dist(q: Vector3) -> float:
	if draw == Draw.SHIELD:
		part = BLOCK
		return _block(q - BLOCK_AT)
	var best := INF
	var d := INF
	var landing := absf(stride) * LAND_DROP
	for k in [-1.0, 1.0]:
		var up := maxf(lift * k, 0.0)
		var foot := Vector3(stride * k * STRIDE_REACH + up * 0.8, k * 4.6, 2.8 + up)
		d = S.capsule(q, foot, Vector3(-0.5, k * 4.6, 7.0 - landing), 3.0)
		if d < best:
			best = d
			part = LEG
	q -= Vector3(SWAY.x * absf(lift), SWAY.y * lift, SWAY.z * absf(lift) - landing)
	# The free fist swings against the right leg; it hangs, so a breath does not lift it.
	var fist := Vector3(-stride * FIST_SWING, 0.0, 0.0)
	var arm_end := Vector3(3.0, 12.0, 6.5) + fist
	var fist_q := q - fist
	q.z -= breath * BREATH_RISE
	# The body leans forward: a big ellipsoid over its legs, a hump at its back.
	d = S.smin(S.ellipsoid(q, Vector3(-0.5, 0.0, 12.5), Vector3(6.8, 9.0, 7.5)),
		S.ellipsoid(q, Vector3(-3.5, 0.0, 17.0), Vector3(5.0, 7.0, 4.5)), 2.0)
	if d < best:
		best = d
		part = TORSO
	for k in [-1.0, 1.0]:
		d = S.ellipsoid(q, Vector3(0.5, k * 10.0, 16.5), Vector3(5.0, 4.8, 4.4))
		if d < best:
			best = d
			part = SHOULDER
	d = S.ellipsoid(q, Vector3(4.5, 0.0, 17.5), Vector3(3.6, 4.0, 3.2))
	if d < best:
		best = d
		part = HEAD
	for k in [-1.0, 1.0]:
		d = S.ellipsoid(q, Vector3(7.6, k * 1.7, 17.8), Vector3(0.9, 1.2, 0.7))
		if d < best:
			best = d
			part = EYES
	d = S.cone(q, Vector3(1.5, 11.5, 15.0), arm_end - Vector3(0.0, 0.0, breath * BREATH_RISE), 3.2, 2.6)
	d = minf(d, S.cone(q, Vector3(1.5, -11.5, 15.0), hand, 3.2, 2.6))
	if d < best:
		best = d
		part = ARM
	d = S.round_box(fist_q, Vector3(3.2, 12.2, 4.4), Vector3(2.4, 2.4, 2.2), 1.6)
	if d < best:
		best = d
		part = FIST
	for c: Array in [[Vector3(-5.5, 0.0, 19.0), Vector3(-9.0, 0.0, 26.0), 2.0],
			[Vector3(-5.0, 3.8, 18.0), Vector3(-8.0, 6.5, 23.5), 1.5],
			[Vector3(-5.0, -3.8, 18.0), Vector3(-8.0, -6.5, 23.0), 1.5],
			[Vector3(-1.0, 11.0, 19.5), Vector3(-2.5, 12.5, 23.5), 1.2]]:
		d = S.cone(q, c[0], c[1], c[2], 0.25)
		if d < best:
			best = d
			part = CRYSTAL
	if bare:
		d = S.sphere(q, hand + Vector3(0.0, 0.0, 2.2), 2.8)
		if d < best:
			best = d
			part = KNOB
	return best


## A thick slab of ice from its foot at the origin, shards out of its top.
func _block(r: Vector3) -> float:
	var d := S.round_box(r, Vector3(0.0, 0.0, BLOCK_HALF.z + 0.2), BLOCK_HALF, 1.4)
	for c: Array in SHARDS:
		var base := Vector3(0.0, c[0], BLOCK_TOP - 1.3)
		d = minf(d, S.cone(r, base, base + Vector3(0.6, c[2] * 3.0, c[1]), 2.3, 0.3))
	return d


## The ink of the hit at local q (part set), lit by `lit` (the light on its normal).
func ink(q: Vector3, n: Vector3, lit: float) -> int:
	match part:
		LEG, TORSO, SHOULDER, HEAD, ARM, FIST:
			if part == TORSO and q.x > 4.5 and absf(q.z - 11.0 - sin(q.y * 0.9) * 1.2) < 0.45 and absf(q.y) < 5.0:
				return INK.GLOW
			var rock := _band(INK.ROCK_DARK, lit)
			# A few darker pits in the lit stone.
			if lit > 0.4 and fposmod(floorf(q.x * 0.9) * 7.0 + floorf(q.y * 0.9) * 13.0 + floorf(q.z * 0.9) * 5.0, 11.0) < 1.0:
				rock = INK.ROCK
			return rock
		EYES:
			return INK.GLOW_CORE if lit > 0.3 else INK.GLOW
		CRYSTAL, KNOB:
			return _band(INK.ICE_DARK, lit + 0.2)
		BLOCK:
			var r := q - BLOCK_AT
			var outer := n.dot(Vector3(f.x, f.y, 0.0)) > 0.45
			if r.z < BLOCK_TOP - 0.2:
				var yz := Vector2(r.y, r.z)
				for c in mini(stage, CRACKS.size()):
					if S.polyline(yz, CRACKS[c]) < 0.45:
						return INK.ICE_LINE
			if outer and r.z < BLOCK_TOP - 0.8:
				# A shine streak across its face, a deeper core beside it.
				var w := r.y + r.z * 0.6
				if absf(w - 4.5) < 0.55 and r.z > 2.5 and r.z < BLOCK_TOP - 1.5:
					return INK.ICE_SHINE
				if Vector2(r.y + 3.0, (r.z - 6.5) * 0.7).length() < 4.0:
					return _band(INK.ICE_DARK, lit - 0.45)
			return _band(INK.ICE_DARK, lit + (0.1 if outer else -0.2))
	return INK.LINE


func _line_of(at_ink: int) -> int:
	return INK.ICE_LINE if at_ink >= INK.ICE_LINE else INK.LINE


## One of the four tones from `darkest` up, by the light.
static func _band(darkest: int, lit: float) -> int:
	if lit < -0.05:
		return darkest
	if lit < 0.4:
		return darkest + 1
	if lit < 0.82:
		return darkest + 2
	return darkest + 3


func _to_local(p: Vector3) -> Vector3:
	var g := Vector2(p.x, p.y)
	return Vector3(g.dot(f), g.dot(s), p.z)


## Casts a ray through every texel (from the eye down toward the far ground), shades the
## hits, then outlines: round the shape, and where a part stands well in front of another.
## Ink n is stored as grey n * 16, opaque; clear is clear.
func _render(angle: float) -> Image:
	f = Vector2.from_angle(angle)
	s = Vector2(-f.y, f.x)
	var light := LIGHT.normalized()
	var count := CANVAS.x * CANVAS.y
	var depth := PackedFloat32Array()
	depth.resize(count)
	depth.fill(-INF)
	var inks := PackedInt32Array()
	inks.resize(count)
	var dir := Vector3(0.0, -1.0, -SQUASH).normalized()
	var e := 0.25
	for py in CANVAS.y:
		for px in CANVAS.x:
			var start := Vector3(px + 0.5 - PIVOT.x, 26.0, 26.0 * SQUASH - (py + 0.5 - PIVOT.y))
			var t := 0.0
			var hit := false
			var p := start
			for i in 90:
				p = start + dir * t
				if p.z < -0.6 or t > 60.0:
					break
				var d := dist(_to_local(p))
				if d < 0.04:
					hit = true
					break
				t += maxf(d * 0.75, 0.05)
			if not hit:
				continue
			var n := Vector3(
				dist(_to_local(p + Vector3(e, 0, 0))) - dist(_to_local(p - Vector3(e, 0, 0))),
				dist(_to_local(p + Vector3(0, e, 0))) - dist(_to_local(p - Vector3(0, e, 0))),
				dist(_to_local(p + Vector3(0, 0, e))) - dist(_to_local(p - Vector3(0, 0, e)))).normalized()
			var q := _to_local(p)
			dist(q)
			var k := py * CANVAS.x + px
			depth[k] = -t
			inks[k] = ink(q, n, n.dot(light))
	var image := Image.create(CANVAS.x, CANVAS.y, false, Image.FORMAT_RGBA8)
	for py in CANVAS.y:
		for px in CANVAS.x:
			var k := py * CANVAS.x + px
			var nearest := -1
			var nearest_depth := -INF
			for o: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var m := Vector2i(px, py) + o
				if m.x < 0 or m.y < 0 or m.x >= CANVAS.x or m.y >= CANVAS.y:
					continue
				var j := m.y * CANVAS.x + m.x
				if inks[j] != INK.NONE and depth[j] > nearest_depth:
					nearest_depth = depth[j]
					nearest = j
			var value := inks[k]
			if value == INK.NONE:
				if nearest < 0:
					continue
				value = _line_of(inks[nearest])
			elif nearest >= 0 and nearest_depth > depth[k] + 2.5:
				value = _line_of(inks[nearest])
			var grey := value * 16 / 255.0
			image.set_pixel(px, py, Color(grey, grey, grey, 1.0))
	return image
