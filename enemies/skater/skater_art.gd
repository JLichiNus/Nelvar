class_name NelvarSkaterArt
extends RefCounted
## The Skater's pixel art (NelvarSkater): a pond skater on four long legs shod with blades of
## ice, painted from a small 3D figure, so it faces the way it skates. The colours and the
## pixel size are its exports; one texture per look is kept for all of them (NelvarEnemyArt)
## and painted when first needed. Images are NelvarSkater.CANVAS texels, its origin (the
## floor in the middle of its feet) at NelvarSkater.PIVOT.
##
## The figure's own axes: x forward, y to its right, z up (texels). A pose sets the body
## (sink, pitch, roll, sway) and the four feet; the knees follow (_knee). Headings are painted
## from straight up to straight down through the right (HEADINGS of them); the Skater flips
## them for the left. Everything is drawn into a depth buffer (Canvas), outlined at the end.

const Pose := NelvarSkater.Pose

## Headings painted, STEP apart: 0 is up the screen, the middle one right, the last down.
const HEADINGS := 9
const STEP := PI / 8.0
## Frames of the poses that move; the others have one.
const FRAMES := {Pose.GLIDE: 8, Pose.CUT: 6}
## The view from above at a slant: the floor's depth and the height on the screen.
const FLOOR := 0.55
const RISE := 0.835
## Legs: front right, front left, back right, back left. Hips on the body and feet at rest.
const HIPS: Array[Vector3] = [Vector3(3.0, 1.5, 8.5), Vector3(3.0, -1.5, 8.5), Vector3(-2.5, 1.5, 8.5), Vector3(-2.5, -1.5, 8.5)]
const FEET: Array[Vector3] = [Vector3(13.0, 10.5, 0.0), Vector3(13.0, -10.5, 0.0), Vector3(-14.0, 12.0, 0.0), Vector3(-14.0, -12.0, 0.0)]
const THIGH := 11.5
const SHIN := 17.0
## The body from the tail to the head: [along it, height, radius].
const BODY: Array[Vector3] = [
	Vector3(-14.0, 9.6, 1.4), Vector3(-12.5, 9.4, 2.2), Vector3(-11.0, 9.2, 2.8), Vector3(-9.5, 9.0, 3.3),
	Vector3(-8.0, 8.9, 3.6), Vector3(-6.5, 8.8, 3.6), Vector3(-5.0, 8.8, 3.3), Vector3(-3.5, 8.9, 2.7),
	Vector3(-0.5, 9.2, 2.6), Vector3(1.5, 9.6, 3.2), Vector3(3.5, 9.9, 2.6), Vector3(7.6, 10.8, 3.2),
]
## The glowing bands across the abdomen (along the body).
const BANDS: Array[float] = [-11.6, -8.3, -5.0]


## A pose worked out: the body and where each foot stands.
class Figure:
	var sink := 0.0
	## + head down.
	var pitch := 0.0
	## + leaning to its right, over the floor under it.
	var roll := 0.0
	var sway := 0.0
	var feet: Array[Vector3] = FEET.duplicate()
	## How far each blade is turned from the way ahead (radians, + to its right).
	var blades: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var dizzy := false

	## A point of the body (its own axes) after sink, pitch, roll and sway.
	func place(point: Vector3) -> Vector3:
		var along := Vector2(point.x, point.z - 9.0).rotated(-pitch)
		var across := Vector2(point.y, along.y + 9.0).rotated(-roll)
		return Vector3(along.x, across.x + sway, across.y - sink)


## Texels with their depth (the nearest to the viewer stays).
class Canvas:
	const SIZE := NelvarSkater.CANVAS
	var colors := PackedColorArray()
	var depths := PackedFloat32Array()
	var ahead := Vector2.RIGHT

	func _init(heading: float) -> void:
		ahead = Vector2.from_angle(heading)
		colors.resize(SIZE.x * SIZE.y)
		colors.fill(Color(0.0, 0.0, 0.0, 0.0))
		depths.resize(SIZE.x * SIZE.y)
		depths.fill(-1000.0)

	## A point in the figure's axes: x, y on the screen from the origin, z toward the viewer.
	func seen(point: Vector3) -> Vector3:
		var on_floor := ahead * point.x + ahead.orthogonal() * -point.y
		return Vector3(on_floor.x, on_floor.y * FLOOR - point.z * RISE, on_floor.y * RISE + point.z * FLOOR)

	func put(at: Vector2, depth: float, color: Color) -> void:
		var cell := Vector2i((at + NelvarSkater.PIVOT).floor())
		if cell.x < 0 or cell.y < 0 or cell.x >= SIZE.x or cell.y >= SIZE.y:
			return
		var index := cell.y * SIZE.x + cell.x
		if depth >= depths[index]:
			depths[index] = depth
			colors[index] = color

	## A line between two points of the figure, `width` texels thick downward.
	func line(from: Vector3, to: Vector3, color: Color, width: int = 1) -> void:
		var a := seen(from)
		var b := seen(to)
		var steps := maxi(1, ceili(maxf(absf(b.x - a.x), absf(b.y - a.y))))
		for i in steps + 1:
			var p := a.lerp(b, float(i) / steps)
			for k in width:
				put(Vector2(p.x, p.y + k), p.z, color)

	func image(outline: Color) -> Image:
		var out := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
		for y in SIZE.y:
			for x in SIZE.x:
				var index := y * SIZE.x + x
				if colors[index].a > 0.0:
					out.set_pixel(x, y, colors[index])
				elif x > 0 and colors[index - 1].a > 0.0 or x < SIZE.x - 1 and colors[index + 1].a > 0.0 \
						or y > 0 and colors[index - SIZE.x].a > 0.0 or y < SIZE.y - 1 and colors[index + SIZE.x].a > 0.0:
					out.set_pixel(x, y, outline)
		return out


static func frames(pose: Pose) -> int:
	return FRAMES.get(pose, 1)


## `heading` — 0 up … HEADINGS - 1 down; `lean` — the side the ring's middle is on (CUT): 1 its
## right, -1 its left.
static func body(s: NelvarSkater, pose: Pose, frame: int, heading: int, lean: int) -> ImageTexture:
	var key := "skater|%d|%d|%d|%d|%s" % [pose, frame, heading, lean, NelvarEnemyArt.palette_key(s.palette())]
	return NelvarEnemyArt.texture(key, paint.bind(s, pose, frame, heading, lean))


static func shadow(s: NelvarSkater) -> ImageTexture:
	return NelvarEnemyArt.texture("skater_shadow|%s" % s.shadow_color,
		NelvarEnemyArt.shadow.bind(Vector2(11.0, 4.5), s.shadow_color))


static func paint(s: NelvarSkater, pose: Pose, frame: int = 0, heading: int = 4, lean: int = 1) -> Image:
	var figure := _figure(pose, float(frame) / frames(pose), lean)
	var canvas := Canvas.new((heading - 4) * STEP)
	for i in 4:
		_leg(canvas, s, figure, i)
	_body(canvas, s, figure)
	return canvas.image(s.outline_color)


# --- poses ----------------------------------------------------------------------

static func _figure(pose: Pose, phase: float, lean: int) -> Figure:
	var f := Figure.new()
	match pose:
		Pose.GLIDE:
			_stroke(f, phase)
		Pose.CUT:
			_cross(f, phase, lean)
		Pose.BRAKE:
			# Sitting back, the blades set across the way.
			f.sink = 2.5
			f.pitch = -0.22
			for i in 4:
				f.feet[i] += Vector3(3.0, 0.0, 0.0)
				f.blades[i] = 1.0
		Pose.WINDUP:
			# Low, drawn back over the hind legs.
			f.sink = 4.5
			f.pitch = 0.1
			for i in 4:
				f.feet[i] += Vector3(-1.0 if i < 2 else 4.0, 2.0 * _side(i), 0.0)
				f.blades[i] = 0.35 * _side(i) if i >= 2 else 0.0
		Pose.DASH:
			# Stretched out: the front blades lead, the hind legs trail.
			f.sink = 4.0
			f.pitch = 0.06
			for i in 4:
				f.feet[i] += Vector3(3.5 if i < 2 else -4.5, -3.5 * _side(i), 0.0)
		Pose.DIZZY:
			f.sink = 6.0
			f.pitch = 0.2
			f.roll = 0.12
			f.dizzy = true
			var slips: Array[Vector3] = [Vector3(2.0, 3.0, 0.0), Vector3(-3.0, -2.0, 0.0), Vector3(3.0, 1.0, 0.0), Vector3(-2.0, -3.0, 0.0)]
			for i in 4:
				f.feet[i] += slips[i]
				f.blades[i] = [0.6, 0.3, -0.5, -0.7][i]
	return f


static func _side(leg: int) -> float:
	return 1.0 if leg % 2 == 0 else -1.0


## A stroke of the skate: the legs of one side push out and back while the body glides over
## the other side, then they are lifted and brought forward; then the other side.
static func _stroke(f: Figure, phase: float) -> void:
	f.sway = -1.8 * sin(phase * TAU)
	f.roll = -0.1 * sin(phase * TAU)
	f.sink = 1.0 + 0.8 * cos(phase * TAU * 2.0)
	f.pitch = 0.05
	for i in 4:
		var side := _side(i)
		var own := fposmod(phase + (0.0 if side > 0.0 else 0.5), 1.0)
		var push := 0.0
		if own < 0.5:
			push = smoothstep(0.0, 0.5, own)
		elif own < 0.8:
			push = 1.0 - smoothstep(0.5, 0.8, own)
			f.feet[i].z = 3.0 * sin((own - 0.5) / 0.3 * PI)
		f.feet[i] += Vector3(2.5 - 7.0 * push, side * (4.5 * push - 1.0), 0.0)
		f.blades[i] = side * 0.5 * push


## Round the ring: leaning into it on the inner blades, the outer legs pushing off in turn.
static func _cross(f: Figure, phase: float, lean: int) -> void:
	f.roll = 0.3 * lean
	f.sink = 2.2 + 0.7 * sin(phase * TAU)
	f.pitch = 0.08
	for i in 4:
		var side := _side(i)
		if side == signf(lean):
			f.feet[i] += Vector3(1.0 if i < 2 else 3.0, 0.5 * side, 0.0)
			f.blades[i] = 0.2 * lean
			continue
		var own := fposmod(phase + (0.0 if i < 2 else 0.5), 1.0)
		var push := smoothstep(0.0, 0.6, own) if own < 0.6 else 1.0 - smoothstep(0.6, 1.0, own)
		if own >= 0.6:
			f.feet[i].z = 2.5 * sin((own - 0.6) / 0.4 * PI)
		f.feet[i] += Vector3(2.0 - 5.0 * push, side * (4.0 * push - 1.0), 0.0)
		f.blades[i] = 0.2 * lean


# --- parts ----------------------------------------------------------------------

static func _leg(canvas: Canvas, s: NelvarSkater, figure: Figure, index: int) -> void:
	var hip := figure.place(HIPS[index])
	var foot := figure.feet[index]
	var knee := _knee(hip, foot)
	# Near or far by where it stands at rest: it does not blink as the leg moves.
	var near := canvas.seen(FEET[index]).y > -0.5
	var color := s.leg_color if near else s.leg_back_color
	var width := 2 if near else 1
	canvas.line(hip, knee, color, width)
	canvas.line(knee, foot + Vector3(0.0, 0.0, 1.0), color, width)
	var joint := canvas.seen(knee)
	canvas.put(Vector2(joint.x, joint.y), joint.z + 0.5, s.blade_light if near else s.leg_color)
	# The skate, its toe curled up in front.
	var way := Vector3(cos(figure.blades[index]), sin(figure.blades[index]), 0.0)
	var light := s.blade_light if near else s.leg_back_color.lerp(s.blade_color, 0.7)
	var dark := s.blade_color if near else s.leg_back_color.lerp(s.blade_color, 0.4)
	var heel := foot - way * 3.5
	var toe := foot + way * 4.0
	canvas.line(heel, toe, dark)
	canvas.line(heel + Vector3(0.0, 0.0, 1.2), toe + Vector3(0.0, 0.0, 1.2), light)
	canvas.line(toe + Vector3(0.0, 0.0, 1.2), toe + way + Vector3(0.0, 0.0, 2.4), light)


## Between the hip and the foot, bent up: the thigh and the shin keep their lengths.
static func _knee(hip: Vector3, foot: Vector3) -> Vector3:
	var to := foot - hip
	var reach := clampf(to.length(), SHIN - THIGH + 0.5, SHIN + THIGH - 0.5)
	var along := to.normalized()
	var up := (Vector3(0.0, 0.0, 1.0) - along * along.z).normalized()
	var part := (THIGH * THIGH - SHIN * SHIN + reach * reach) / (2.0 * reach)
	return hip + along * part + up * sqrt(maxf(THIGH * THIGH - part * part, 0.0))


static func _body(canvas: Canvas, s: NelvarSkater, figure: Figure) -> void:
	var ramp: Array[Color] = [s.body_deep, s.body_dark, s.body_color, s.body_light]
	# The way along the body on the screen, to tell where a texel of it lies.
	var tail := figure.place(Vector3(-1.0, 0.0, 9.0))
	var axis := figure.place(Vector3(0.0, 0.0, 9.0)) - tail
	var axis_seen := canvas.seen(axis)
	for i in BODY.size():
		var part := BODY[i]
		var middle := canvas.seen(figure.place(Vector3(part.x, 0.0, part.y)))
		var reach := ceili(part.z)
		for y in range(-reach, reach + 1):
			for x in range(-reach, reach + 1):
				var cell := (Vector2(middle.x + x, middle.y + y)).floor() + Vector2(0.5, 0.5)
				var off := (cell - Vector2(middle.x, middle.y)) / part.z
				if off.length_squared() > 1.0:
					continue
				var bulge := Vector3(off.x, off.y, sqrt(1.0 - off.length_squared()))
				var level := 0.5 - 0.5 * (off.x * 0.35 + off.y * 0.75)
				var color := ramp[clampi(int(level * 4.0), 0, 3)]
				var along := part.x + bulge.dot(axis_seen) * part.z
				# The bands go over the back, not under the belly.
				if off.y * part.z < 1.3:
					for band in BANDS:
						if absf(along - band) <= 0.85:
							color = s.band_color
				canvas.put(cell, middle.z + bulge.z * part.z, color)
	_face(canvas, s, figure)


## An eye on either side of the head and two feelers; what looks away is hidden behind it.
static func _face(canvas: Canvas, s: NelvarSkater, figure: Figure) -> void:
	for side: float in [-1.0, 1.0]:
		var root := figure.place(Vector3(9.0, side * 1.0, 12.4))
		var bend := figure.place(Vector3(12.5, side * 2.2, 15.5))
		canvas.line(root, bend, s.leg_color)
		canvas.line(bend, figure.place(Vector3(15.0, side * 2.8, 15.0)), s.leg_color)
		var eye := canvas.seen(figure.place(Vector3(9.4, side * 2.2, 11.8)))
		var color := s.outline_color if figure.dizzy else s.eye_color
		for x in 2:
			for y in 2:
				canvas.put(Vector2(eye.x - 0.5 + x, eye.y - y), eye.z + 1.5, color)
