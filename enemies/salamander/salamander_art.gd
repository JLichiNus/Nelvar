class_name NelvarSalamanderArt
extends RefCounted
## The Salamander's pixel art (NelvarSalamander): every pose of it in DIRECTIONS
## directions, seen from above and in front (ELEVATION), as the other enemies are. The
## colours and the pixel size are its exports; one texture per look is kept for every
## Salamander (NelvarEnemyArt). Images are NelvarSalamander.CANVAS texels, the body's
## ground middle at NelvarSalamander.PIVOT.
##
## The lizard is a small 3D model in its own coords (x forward, y to its right, z up, in
## texels), every part a ball: the spine is a chain of them from the snout to the tip of the
## tail, bent sideways in an S as it runs; the four sprawled legs, the glowing spots along
## the back, the eyes, the collar raised round the head and the lit throat of the open mouth
## are balls too. The model is turned to the way it looks, then drawn ball by ball into a
## depth buffer, each texel lit by the ball's normal; the outline goes round it and between
## two parts where one passes well in front of the other.

const Pose := NelvarSalamander.Pose
## Directions it is drawn in, round the ground plane from straight right (0), clockwise.
const DIRECTIONS := 16
## The eye's height over the ground plane (radians): 0 is the side on, PI / 2 from above.
const ELEVATION := 0.95
## The light in the view (x right, y down, z toward the eye), as the other enemies have it.
const LIGHT := Vector3(-0.45, -0.65, 0.61)
## A neighbour this much nearer the eye outlines a texel (a part passing in front).
const EDGE_DEPTH := 2.4
## The spine from the snout back (x along it, the body's half-width): head, neck, body,
## tail. About 31 texels long with the tail.
const SPINE: Array[Vector2] = [
	Vector2(13.0, 1.4), Vector2(11.0, 2.4), Vector2(9.0, 2.7), Vector2(7.0, 2.1),
	Vector2(4.5, 2.8), Vector2(1.5, 3.2), Vector2(-1.5, 3.1), Vector2(-4.5, 2.6),
	Vector2(-7.5, 2.0), Vector2(-10.5, 1.5), Vector2(-13.5, 1.1), Vector2(-16.5, 0.8),
	Vector2(-18.5, 0.6),
]
## Where the head ends: the spine before it bends with the neck (the head's own turn).
const NECK_X := 7.0
## The spots along the back, glowing (x along the spine).
const SPOTS: Array[float] = [5.0, 2.0, -1.0, -4.0, -7.0, -10.0]
## The legs: where they join the body (x) and how far out the foot sprawls.
const HIPS: Array[float] = [4.0, -3.5]
const SPRAWL := 5.5

## Per pose: the S-wave's size (texels) and phase, the tail's curl (+ to its right), the
## head's turn (+ right), lift (texels up) and pitch (+ snout up), the body's height off
## the ground (1 lying, less crouched), the stride (-1 standing; else the phase of the
## gait), the mouth (0 shut, 1 open), the collar (0 down, 1 raised), on its back.
const LOOKS := {
	Pose.IDLE: [0.6, 0.0, 6.0, 0.0, 0.0, 0.0, 0.85, -1.0, 0.0, 0.0, false],
	Pose.RUN_0: [2.4, 0.0, 0.0, 0.0, 0.6, 0.0, 1.0, 0.0, 0.0, 0.0, false],
	Pose.RUN_1: [2.4, TAU / 3.0, 0.0, 0.0, 0.6, 0.0, 1.0, TAU / 3.0, 0.0, 0.0, false],
	Pose.RUN_2: [2.4, TAU * 2.0 / 3.0, 0.0, 0.0, 0.6, 0.0, 1.0, TAU * 2.0 / 3.0, 0.0, 0.0, false],
	Pose.LOOK: [1.0, 0.0, -2.0, 0.35, 2.2, 0.35, 1.05, -1.0, 0.0, 0.0, false],
	Pose.CROUCH: [0.8, 0.0, 0.0, 0.0, 0.0, -0.1, 0.65, -1.0, 0.0, 0.0, false],
	Pose.LEAP: [0.0, 0.0, 0.0, 0.0, 0.8, 0.2, 1.0, 9.0, 0.0, 0.0, false],
	Pose.AIM: [0.5, 0.0, 0.0, 0.0, 2.6, 0.25, 1.05, -1.0, 1.0, 1.0, false],
	Pose.PULL: [0.4, 0.0, 0.0, 0.0, 1.6, 0.45, 0.9, -2.0, 1.0, 1.0, false],
	Pose.STUCK: [0.4, 0.0, 0.0, 0.25, 1.2, 0.1, 0.9, -2.0, 1.0, 0.5, false],
	Pose.STAGGER: [1.6, 1.2, -4.0, -0.55, 0.4, -0.15, 0.85, 1.0, 0.0, 0.0, false],
	Pose.DEATH: [0.8, 0.0, 4.0, 0.3, 0.0, 0.0, 1.0, -1.0, 1.0, 0.0, true],
	Pose.COIL: [0.8, 0.0, 12.0, -0.3, 0.4, -0.1, 0.75, -1.0, 0.0, 0.0, false],
	Pose.WHIP: [1.2, 0.6, -14.0, 0.25, 0.6, 0.0, 0.95, 1.0, 0.0, 0.0, false],
}

enum Part { NONE, BODY, BELLY, SPOT, LEG, EYE, COLLAR, THROAT }


## The balls of one pose in the model's coords.
class Model:
	var at := PackedVector3Array()
	var radii := PackedFloat32Array()
	var parts := PackedInt32Array()

	func ball(center: Vector3, radius: float, part: Part) -> void:
		at.append(center)
		radii.append(radius)
		parts.append(part)

	## Balls every half texel from `a` to `b`, the radius going from `ra` to `rb`.
	func tube(a: Vector3, b: Vector3, ra: float, rb: float, part: Part) -> void:
		var count := maxi(1, ceili(a.distance_to(b) * 2.0))
		for i in count + 1:
			var t := float(i) / count
			ball(a.lerp(b, t), lerpf(ra, rb, t), part)


static func body(s: NelvarSalamander, pose: NelvarSalamander.Pose, direction: int) -> ImageTexture:
	var key := "salamander|%d|%d|%s" % [pose, direction, NelvarEnemyArt.palette_key([s.outline_color, s.body_color, s.body_light,
		s.body_shade, s.belly_color, s.spot_color, s.collar_color, s.throat_color, s.eye_color])]
	return NelvarEnemyArt.texture(key, paint.bind(s, pose, direction))


## The direction drawn for a heading on the ground plane (heading_of).
static func direction_of(heading: float) -> int:
	return posmod(roundi(heading / (TAU / DIRECTIONS)), DIRECTIONS)


## The way `way` on the screen is on the art's ground plane (radians, 0 right, + down the
## screen): the screen shows that plane squashed by the view.
static func heading_of(way: Vector2) -> float:
	return Vector2(way.x, way.y / sin(ELEVATION)).angle()


## The screen offset (world units of one texel: multiply by the pixel size) of the mouth
## of a body looking `heading`.
static func mouth_offset(heading: float) -> Vector2:
	var forward := Vector2.from_angle(heading) * SPINE[0].x
	return Vector2(forward.x, forward.y * sin(ELEVATION))


static func paint(s: NelvarSalamander, pose: NelvarSalamander.Pose, direction: int) -> Image:
	var model := Model.new()
	_build(model, LOOKS[pose])
	return _render(s, model, TAU * direction / DIRECTIONS)


# --- the model ----------------------------------------------------------------------

## The spine's sideways bend at `x` (texels to the right): the S of the run, the tail's curl.
static func _bend(x: float, look: Array) -> float:
	var wave: float = look[0] * sin(x * 0.32 + look[1])
	var curl := 0.0
	if x < -4.0:
		curl = look[2] * pow((-4.0 - x) / 14.5, 1.6)
	# The head stays on the line of the body (it turns on its own, below).
	var damp := clampf((NECK_X + 2.0 - x) / 6.0, 0.0, 1.0)
	return (wave + curl) * damp


static func _build(model: Model, look: Array) -> void:
	var turn: float = look[3]
	var lift: float = look[4]
	var pitch: float = look[5]
	var height: float = look[6]
	var stride: float = look[7]
	var mouth: float = look[8]
	var collar: float = look[9]
	var on_back: bool = look[10]
	var skin := Part.BELLY if on_back else Part.BODY
	# The spine: the body lies on the ground (its middle a little under its half-width
	# up), the head turned and raised on the neck.
	var points: Array[Vector3] = []
	for node in SPINE:
		var x := node.x
		var p := Vector3(x, _bend(x, look), node.y * 0.75 * height)
		if x > NECK_X:
			var along := x - NECK_X
			var base := Vector3(NECK_X, _bend(NECK_X, look), SPINE[3].y * 0.75 * height)
			var dir := Vector3(cos(pitch) * cos(turn), cos(pitch) * sin(turn), sin(pitch))
			p = base + dir * along + Vector3(0.0, 0.0, lift * clampf(along / 3.0, 0.0, 1.0))
		points.append(p)
	for i in points.size() - 1:
		model.tube(points[i], points[i + 1], SPINE[i].y, SPINE[i + 1].y, skin)
	var head := points[1]
	var snout := points[0]
	var ahead := (snout - points[2]).normalized()
	var right := Vector3(-ahead.y, ahead.x, 0.0).normalized()
	if not on_back:
		# The spots, on top of the back.
		for x in SPOTS:
			var k := _spine_at(points, x)
			model.ball(k + Vector3(0.0, 0.0, _half_width(x) * 0.8), 0.95 if x > -8.0 else 0.75, Part.SPOT)
		# The eyes, on top of the head at its sides.
		for side: float in [-1.0, 1.0]:
			model.ball(head + right * side * 1.7 + Vector3(0.0, 0.0, 1.5), 0.7, Part.EYE)
	if collar > 0.0:
		# The collar: two fans of balls out to the sides of the head, raised up and wide.
		for side: float in [-1.0, 1.0]:
			for k in 5:
				var spread := lerpf(-0.9, 0.9, k / 4.0)
				var out := (right * side * cos(spread * 0.6) - ahead * 0.55 + Vector3(0.0, 0.0, 0.55 * collar)).normalized()
				var root := head - ahead * 1.0 + right * side * 1.6
				var tip := root + out * (3.4 + 1.6 * collar) + ahead * spread * 1.6
				model.tube(root, tip, 1.0, 1.25, Part.COLLAR)
	if mouth > 0.0:
		# The open mouth: the jaws apart, the lit throat between them.
		model.ball(snout - ahead * 0.8 + Vector3(0.0, 0.0, 0.6), 1.25, Part.THROAT)
		model.ball(snout + ahead * 0.6 + Vector3(0.0, 0.0, 1.3), 0.7, skin)
	# The legs: from the hips out to the sides, the feet forward and back with the stride.
	for i in 2:
		var x: float = HIPS[i]
		var k := _spine_at(points, x)
		for side: float in [-1.0, 1.0]:
			var swing := 0.0
			if stride >= 0.0:
				var phase := stride + (PI if (i == 0) == (side > 0.0) else 0.0)
				swing = sin(phase) * 2.6
			elif stride <= -2.0:
				# Braced: the front feet out ahead, the back ones dug in behind.
				swing = 2.0 if i == 0 else -2.4
			var hip := k + Vector3(0.0, side * _half_width(x) * 0.8, -0.2 * height)
			var foot := Vector3(x + swing, k.y + side * SPRAWL * (0.8 + 0.2 * height), 0.3)
			if stride >= 9.0:
				# In the air the legs reach back, close to the body.
				foot = Vector3(x - 3.0, k.y + side * 3.8, k.z - 0.5)
			if on_back:
				foot = Vector3(x + 0.8, k.y + side * 3.2, k.z + 3.5 + i)
			var knee := hip.lerp(foot, 0.5) + Vector3(0.0, side * 0.8, 1.2)
			model.tube(hip, knee, 0.95, 0.85, Part.LEG)
			model.tube(knee, foot, 0.85, 0.7, Part.LEG)


static func _half_width(x: float) -> float:
	for i in SPINE.size() - 1:
		if x <= SPINE[i].x and x >= SPINE[i + 1].x:
			return lerpf(SPINE[i].y, SPINE[i + 1].y, (SPINE[i].x - x) / (SPINE[i].x - SPINE[i + 1].x))
	return SPINE[SPINE.size() - 1].y


## The spine's point at `x` (between the nodes it falls between).
static func _spine_at(points: Array[Vector3], x: float) -> Vector3:
	for i in SPINE.size() - 1:
		if x <= SPINE[i].x and x >= SPINE[i + 1].x:
			return points[i].lerp(points[i + 1], (SPINE[i].x - x) / (SPINE[i].x - SPINE[i + 1].x))
	return points[points.size() - 1]


# --- drawing ----------------------------------------------------------------------

## Every ball into the depth buffer (texels nearest the eye win), then the colours and the
## outline.
static func _render(s: NelvarSalamander, model: Model, heading: float) -> Image:
	var size := NelvarSalamander.CANVAS
	var count := size.x * size.y
	var depth := PackedFloat32Array()
	depth.resize(count)
	depth.fill(-INF)
	var parts := PackedInt32Array()
	parts.resize(count)
	var lights := PackedFloat32Array()
	lights.resize(count)
	var light := LIGHT.normalized()
	var turn := Vector2.from_angle(heading)
	var down := sin(ELEVATION)
	var up := cos(ELEVATION)
	var pivot := NelvarSalamander.PIVOT
	for i in model.parts.size():
		var p := model.at[i]
		var ground := Vector2(p.x * turn.x - p.y * turn.y, p.x * turn.y + p.y * turn.x)
		var center := Vector2(ground.x, ground.y * down - p.z * up) + pivot
		var near := ground.y * up + p.z * down
		var r := model.radii[i]
		var part := model.parts[i]
		for y in range(maxi(0, floori(center.y - r)), mini(size.y, ceili(center.y + r) + 1)):
			for x in range(maxi(0, floori(center.x - r)), mini(size.x, ceili(center.x + r) + 1)):
				var off := Vector2(x + 0.5, y + 0.5) - center
				var d2 := off.length_squared()
				if d2 > r * r:
					continue
				var rise := sqrt(r * r - d2)
				var z := near + rise
				var k := y * size.x + x
				if z <= depth[k]:
					continue
				depth[k] = z
				parts[k] = part
				lights[k] = Vector3(off.x, off.y, rise).dot(light) / maxf(r, 0.001)
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			var k := y * size.x + x
			var part := parts[k]
			var line := false
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n := Vector2i(x, y) + step
				if n.x < 0 or n.y < 0 or n.x >= size.x or n.y >= size.y:
					continue
				var j := n.y * size.x + n.x
				if parts[j] != Part.NONE and (part == Part.NONE or depth[j] > depth[k] + EDGE_DEPTH):
					line = true
					break
			if line:
				image.set_pixel(x, y, s.outline_color)
				continue
			var lit := lights[k]
			match part:
				Part.BODY, Part.LEG:
					image.set_pixel(x, y, s.body_light if lit > 0.72 else (s.body_color if lit > -0.1 else s.body_shade))
				Part.BELLY:
					image.set_pixel(x, y, s.belly_color if lit > -0.1 else s.belly_color.darkened(0.3))
				Part.SPOT:
					image.set_pixel(x, y, s.spot_color.lightened(0.35) if lit > 0.45 else s.spot_color)
				Part.EYE:
					image.set_pixel(x, y, s.eye_color)
				Part.COLLAR:
					image.set_pixel(x, y, s.collar_color if lit > -0.2 else s.collar_color.darkened(0.3))
				Part.THROAT:
					image.set_pixel(x, y, s.throat_color)
	return image
