class_name NelvarPterodactylArt
extends RefCounted
## The Pterodactyl's pixel art (NelvarPterodactyl): every pose of it in DIRECTIONS
## directions. It is a bare skeleton: the bones, an ember in the eye socket, no flesh and no
## membrane. The colours and the pixel size are its exports; one texture per look is kept
## for every Pterodactyl (NelvarEnemyArt). Images are NelvarPterodactyl.CANVAS texels, the
## body's middle at NelvarPterodactyl.PIVOT, facing right (the Visual is flipped to face
## left).
##
## The skeleton is a small 3D model in its own coords (x forward, y to its right, z up, in
## texels), every bone a round cone (a capsule whose ends may differ). A pose bends it: the
## wings flap round the body's long axis and fold at the elbow and the wrist, the body
## pitches and rolls, the skull turns on the neck. The model is turned to the way it looks,
## then drawn as seen from above and in front (ELEVATION over the ground) cone by cone into
## a depth buffer, each texel lit by the bone's normal. The outline goes round the bones
## and between two of them where one passes well in front of the other.

const Pose := NelvarPterodactyl.Pose
## Directions it is drawn in, facing right: from straight up the screen (0) through
## straight right (FORWARD) to straight down (DIRECTIONS - 1). Left is the mirror.
const DIRECTIONS := 7
const FORWARD := 3
## The eye's height over the ground plane (radians): 0 is the side on, PI / 2 from above.
const ELEVATION := 0.6
## The light in the view (x right, y down, z toward the eye), as the other enemies have it.
const LIGHT := Vector3(-0.45, -0.65, 0.61)
## A neighbour this much nearer the eye outlines a texel (a bone passing in front).
const EDGE_DEPTH := 2.2
## A wing's bones, opened, from the shoulder (texels, out from the body and forward): the
## upper arm to the elbow, the forearm to the wrist, then the long finger in two to the tip.
const WING := [Vector2(5.5, 2.4), Vector2(13.0, 4.6), Vector2(19.0, 3.6), Vector2(25.0, 0.6)]
## How far each joint turns back as the wing folds (shoulder, elbow, wrist, knuckle).
const FOLD := [0.45, -1.5, 2.3, 0.25]
## In the air, per pose: the left wing's flap (radians, + up) and fold (0 open, 1 folded),
## the right one's, the wings' sweep (+ tips back), the body's pitch (+ nose up) and roll
## (+ the right wing down), the head (0 beak shut, 1 open, 2 down in a dive, 3 limp) and
## the legs (0 trailing, 1 hanging, 2 forward to land).
const AIR := {
	Pose.GLIDE: [0.1, 0.0, 0.1, 0.0, 0.05, 0.0, 0.0, 0, 0],
	Pose.FLAP_0: [0.95, 0.2, 0.95, 0.2, 0.15, 0.05, 0.0, 0, 0],
	Pose.FLAP_1: [0.15, 0.05, 0.15, 0.05, 0.0, 0.0, 0.0, 0, 0],
	Pose.FLAP_2: [-0.7, 0.12, -0.7, 0.12, -0.1, -0.05, 0.0, 0, 0],
	Pose.STOOP: [1.2, 0.35, 1.2, 0.35, 0.35, -0.45, 0.0, 2, 0],
	Pose.CARRY_0: [0.95, 0.2, 0.95, 0.2, 0.1, 0.3, 0.0, 0, 1],
	Pose.CARRY_1: [-0.6, 0.1, -0.6, 0.1, -0.1, 0.3, 0.0, 0, 1],
	Pose.PASS: [0.0, 0.2, 0.0, 0.2, 0.4, -0.15, 0.0, 1, 0],
	Pose.TUMBLE: [1.0, 0.45, -0.8, 0.1, 0.1, 0.3, 0.7, 1, 1],
	Pose.LAND: [0.8, 0.2, 0.8, 0.2, -0.2, 0.6, 0.0, 0, 2],
	Pose.TAKEOFF: [0.5, 0.15, 0.5, 0.15, 0.0, 0.35, 0.0, 0, 1],
	Pose.DEATH: [-0.9, 0.6, 1.1, 0.8, 0.2, -0.3, -0.5, 3, 1],
}

enum Part { NONE, BONE, HOLE, EYE, CLAW }


## The bones of one pose as round cones, in the model's coords; `xf` places what is added.
class Rig:
	var from := PackedVector3Array()
	var to := PackedVector3Array()
	var radius_from := PackedFloat32Array()
	var radius_to := PackedFloat32Array()
	var parts := PackedInt32Array()
	## How much nearer the eye than it is a cone counts (an eye in its socket).
	var lifts := PackedFloat32Array()
	var xf := Transform3D.IDENTITY
	## Radii are scaled with it (a smaller skull).
	var size := 1.0

	func cone(a: Vector3, b: Vector3, ra: float, rb := -1.0, part := Part.BONE, lift := 0.0) -> void:
		from.append(xf * a)
		to.append(xf * b)
		radius_from.append(ra * size)
		radius_to.append((ra if rb < 0.0 else rb) * size)
		parts.append(part)
		lifts.append(lift)

	func ball(at: Vector3, radius: float, part := Part.BONE, lift := 0.0) -> void:
		cone(at, at, radius, radius, part, lift)

	## Vertebrae from `a` to `b`, `period` apart with a gap between.
	func spine(a: Vector3, b: Vector3, ra: float, rb: float, period: float) -> void:
		var count := maxi(1, roundi(a.distance_to(b) / period))
		for i in count:
			var t0 := float(i) / count
			var t1 := (i + 0.62) / count
			cone(a.lerp(b, t0), a.lerp(b, t1), lerpf(ra, rb, t0), lerpf(ra, rb, t1))


static func body(p: NelvarPterodactyl, pose: NelvarPterodactyl.Pose, direction := FORWARD) -> ImageTexture:
	var key := "ptero|%d|%d|%d|%s" % [pose, direction, p.pixel_size, [p.outline_color, p.bone_color,
		p.bone_shade, p.bone_dark, p.eye_color, p.claw_color]]
	return NelvarEnemyArt.texture(key, paint.bind(p, pose, direction))


## The way `way` on the screen is on the art's ground plane (radians, 0 right, + down the
## screen): the screen shows that plane squashed by the view.
static func heading_of(way: Vector2) -> float:
	return Vector2(way.x, way.y / sin(ELEVATION)).angle()


## The direction a body looking `heading` (heading_of) is drawn in, its Visual flipped
## when `facing` is left; a heading behind the facing is drawn straight up or down.
static func direction_of(heading: float, facing: float) -> int:
	var local := wrapf(heading if facing >= 0.0 else PI - heading, -PI, PI)
	return clampi(roundi((local + PI * 0.5) / PI * (DIRECTIONS - 1)), 0, DIRECTIONS - 1)


static func paint(p: NelvarPterodactyl, pose: NelvarPterodactyl.Pose, direction := FORWARD) -> Image:
	var rig := Rig.new()
	if AIR.has(pose):
		_air(rig, AIR[pose])
	else:
		_ground(rig, pose)
	var turn := -PI * 0.5 + PI * direction / (DIRECTIONS - 1)
	return _render(p, rig, Basis(Vector3(cos(turn), sin(turn), 0.0), Vector3(-sin(turn), cos(turn), 0.0),
		Vector3(0.0, 0.0, 1.0)))


# --- drawing ----------------------------------------------------------------------

## Every cone into the depth buffer (texels nearest the eye win), then the colours and the
## outline.
static func _render(p: NelvarPterodactyl, rig: Rig, turn: Basis) -> Image:
	var size := NelvarPterodactyl.CANVAS
	var count := size.x * size.y
	var depth := PackedFloat32Array()
	depth.resize(count)
	depth.fill(-INF)
	var parts := PackedInt32Array()
	parts.resize(count)
	var lights := PackedFloat32Array()
	lights.resize(count)
	var light := LIGHT.normalized()
	# The view: right, down the screen, toward the eye.
	var down := Vector3(0.0, sin(ELEVATION), -cos(ELEVATION))
	var near := Vector3(0.0, cos(ELEVATION), sin(ELEVATION))
	var pivot := NelvarPterodactyl.PIVOT
	for i in rig.parts.size():
		var a3 := turn * rig.from[i]
		var b3 := turn * rig.to[i]
		var a := Vector2(a3.x, a3.dot(down))
		var b := Vector2(b3.x, b3.dot(down))
		var za := a3.dot(near) + rig.lifts[i]
		var zb := b3.dot(near) + rig.lifts[i]
		var ra := rig.radius_from[i]
		var rb := rig.radius_to[i]
		var reach := maxf(ra, rb)
		var lo := (Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * reach + pivot).floor()
		var hi := (Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * reach + pivot).ceil()
		var axis := b - a
		var axis_length := axis.length_squared()
		var part := rig.parts[i]
		for y in range(maxi(0, int(lo.y)), mini(size.y, int(hi.y))):
			for x in range(maxi(0, int(lo.x)), mini(size.x, int(hi.x))):
				var at := Vector2(x + 0.5, y + 0.5) - pivot
				var t := 0.0
				if axis_length > 0.0001:
					t = clampf((at - a).dot(axis) / axis_length, 0.0, 1.0)
				var off := at - (a + axis * t)
				var r := lerpf(ra, rb, t)
				var d2 := off.length_squared()
				if d2 > r * r:
					continue
				var rise := sqrt(r * r - d2)
				var z := lerpf(za, zb, t) + rise
				var k := y * size.x + x
				if z <= depth[k]:
					continue
				depth[k] = z
				parts[k] = part
				lights[k] = Vector3(off.x, off.y, rise).dot(light) / maxf(r, 0.001)
	var deep := p.bone_shade.lerp(p.bone_dark, 0.45)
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
				image.set_pixel(x, y, p.outline_color)
				continue
			match part:
				Part.BONE:
					var lit := lights[k]
					image.set_pixel(x, y, p.bone_color if lit > 0.45 else (p.bone_shade if lit > -0.1 else deep))
				Part.HOLE:
					image.set_pixel(x, y, p.bone_dark)
				Part.EYE:
					image.set_pixel(x, y, p.eye_color)
				Part.CLAW:
					image.set_pixel(x, y, p.claw_color)
	return image


# --- turns ------------------------------------------------------------------------

## Nose up by `angle`.
static func _pitch(angle: float) -> Basis:
	return Basis(Vector3(cos(angle), 0.0, sin(angle)), Vector3(0.0, 1.0, 0.0), Vector3(-sin(angle), 0.0, cos(angle)))


## The right side down by `angle`.
static func _roll(angle: float) -> Basis:
	return Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, cos(angle), -sin(angle)), Vector3(0.0, sin(angle), cos(angle)))


# --- the bones --------------------------------------------------------------------

## The skull at the rig's xf (its middle, facing x): the round braincase, the long upper
## jaw and the lower one hinged under it, the crest swept back as a fan of rods, the eye
## sockets with the ember in them and the hole in front of each.
static func _skull(rig: Rig, open: bool, limp: bool) -> void:
	rig.cone(Vector3(-1.0, 0.0, 0.3), Vector3(1.2, 0.0, -0.1), 2.3, 1.9)
	var upper := Vector3(12.5, 0.0, -0.6) if not open else Vector3(12.0, 0.0, 1.0)
	rig.cone(Vector3(1.5, 0.0, 0.1), upper, 1.4, 0.3)
	var hinge := Vector3(0.2, 0.0, -1.2)
	var drop := 0.55 if open else 0.0
	var jaw := hinge + Vector3(10.6 * cos(drop), 0.0, -0.2 - 10.6 * sin(drop))
	rig.cone(hinge, jaw, 1.0, 0.3)
	var tip := Vector3(-9.5, 0.0, 6.0)
	for root: Vector3 in [Vector3(-0.2, 0.0, 2.0), Vector3(-1.3, 0.0, 1.0), Vector3(-2.0, 0.0, 0.0)]:
		rig.cone(root, tip, 0.8, 0.35)
	for side in [-1.0, 1.0]:
		rig.ball(Vector3(0.4, side * 1.35, 0.6), 0.95, Part.HOLE, 0.3)
		if not limp:
			rig.ball(Vector3(0.4, side * 1.6, 0.6), 0.62, Part.EYE, 0.9)
		var nose_from := Vector3(2.6, side * 0.85, 0.15)
		var nose_to := Vector3(5.8, side * 0.7, 0.0 if not open else 0.35)
		rig.cone(nose_from, nose_to, 0.5, 0.3, Part.HOLE, 0.3)


## The wing of `side` from `shoulder`: flapped up `flap`, folded `fold`, swept `sweep`.
static func _wing(rig: Rig, side: float, shoulder: Vector3, flap: float, fold: float, sweep: float) -> void:
	var joints: Array[Vector3] = [shoulder]
	var at := Vector2.ZERO
	var before := Vector2.ZERO
	var turn := sweep
	for i in WING.size():
		var bone: Vector2 = WING[i] - before
		before = WING[i]
		turn += fold * FOLD[i]
		# Back by `turn`: out toward -forward.
		var out := bone.x * cos(turn) + bone.y * sin(turn)
		var forward := bone.y * cos(turn) - bone.x * sin(turn)
		at += Vector2(out, forward)
		joints.append(shoulder + Vector3(at.y, side * at.x * cos(flap), at.x * sin(flap)))
	var radii := [[0.95, 0.8], [0.75, 0.65], [0.6, 0.5], [0.5, 0.25]]
	for i in 4:
		rig.cone(joints[i], joints[i + 1], radii[i][0], radii[i][1])
	rig.ball(joints[1], 1.05)
	rig.ball(joints[2], 1.15)
	rig.ball(joints[3], 0.75)
	# The little claws of the hand at the wrist, pointing forward.
	var ahead := (joints[2] - joints[1]).normalized()
	var wrist := joints[2]
	rig.cone(wrist + ahead * 0.8, wrist + ahead * 2.4 + Vector3(0.6, 0.0, 0.3), 0.45, 0.2, Part.CLAW)


## In the air: the spine with the ribs round it and the keel under them, the wings, the
## legs, the tail, the neck up to the skull.
static func _air(rig: Rig, look: Array) -> void:
	var head: int = look[7]
	var legs: int = look[8]
	rig.xf = Transform3D(_pitch(look[5]) * _roll(look[6]), Vector3.ZERO)
	var frame := rig.xf
	var neck := Vector3(3.5, 0.0, 0.4)
	rig.spine(neck, Vector3(-4.5, 0.0, 0.0), 0.8, 0.75, 1.6)
	rig.cone(Vector3(2.6, -1.9, 0.5), Vector3(2.6, 1.9, 0.5), 0.7)
	for i in 3:
		var x := 1.4 - i * 1.8
		for side in [-1.0, 1.0]:
			var mid := Vector3(x - 0.3, side * 2.7, -1.0)
			rig.cone(Vector3(x, side * 0.5, 0.2), mid, 0.45)
			rig.cone(mid, Vector3(x - 0.6, side * 1.2, -2.6), 0.45, 0.4)
	rig.cone(Vector3(2.2, 0.0, -2.4), Vector3(-1.8, 0.0, -2.8), 0.7, 0.45)
	rig.ball(Vector3(-4.5, 0.0, 0.0), 1.2)
	rig.cone(Vector3(-4.5, -1.9, -0.4), Vector3(-4.5, 1.9, -0.4), 0.55)
	rig.spine(Vector3(-5.6, 0.0, -0.1), Vector3(-11.5, 0.0, -0.8), 0.6, 0.35, 1.5)
	for side in [-1.0, 1.0]:
		var i := 0 if side < 0.0 else 2
		_wing(rig, side, Vector3(2.6, side * 1.9, 0.5), look[i], look[i + 1], look[4])
		var hip := Vector3(-4.5, side * 1.6, -0.6)
		var knee := Vector3(-6.5, side * 2.0, -1.8)
		var foot := Vector3(-9.0, side * 1.8, -1.6)
		var toe := Vector3(-1.4, side * 0.2, 0.2)
		if legs == 1:
			knee = Vector3(-4.0, side * 2.2, -3.8)
			foot = Vector3(-5.0, side * 2.0, -7.5)
			toe = Vector3(1.4, side * 0.3, -0.6)
		elif legs == 2:
			knee = Vector3(-2.5, side * 2.2, -3.0)
			foot = Vector3(0.5, side * 2.0, -6.0)
			toe = Vector3(1.5, side * 0.2, -0.5)
		rig.cone(hip, knee, 0.6)
		rig.cone(knee, foot, 0.5)
		rig.cone(foot, foot + toe, 0.55, 0.25, Part.CLAW)
		rig.cone(foot, foot + toe.rotated(Vector3(0.0, 0.0, 1.0), side * 0.5) * 0.8, 0.45, 0.2, Part.CLAW)
	# The skull: ahead and up, down at the ground in the dive, hanging limp.
	var center := Vector3(7.5, 0.0, 3.2)
	var tilt := 0.0
	var lean := 0.0
	match head:
		2:
			center = Vector3(7.0, 0.0, 0.0)
			tilt = 1.25
		3:
			center = Vector3(5.5, 0.0, -1.5)
			tilt = 1.0
			lean = 0.5
	rig.xf = frame * Transform3D(_pitch(-tilt) * _roll(lean), center)
	var nape := rig.xf * Vector3(-2.2, 0.0, -0.6)
	_skull(rig, head == 1, head == 3)
	rig.xf = frame
	rig.spine(neck, frame.affine_inverse() * nape, 0.75, 0.7, 1.6)


## On the ground, from the side when it looks right: legs (a step for the run frames), the
## spine tipped up toward the front with the ribs hanging from it, the wing bones folded
## along the back, the neck up to the skull; pecking, the skull down in front.
static func _ground(rig: Rig, pose: NelvarPterodactyl.Pose) -> void:
	var feet := -NelvarPterodactyl.FEET_TEXELS / cos(ELEVATION)
	var steps := [Vector3(0.0, 0.0, feet), Vector3(-2.0, 0.0, feet)]
	match pose:
		Pose.RUN_0:
			steps = [Vector3(3.0, 0.0, feet), Vector3(-4.0, 0.0, feet + 0.8)]
		Pose.RUN_1:
			steps = [Vector3(-2.5, 0.0, feet + 0.8), Vector3(2.0, 0.0, feet)]
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var hip := Vector3(-2.6, side * 1.5, -1.2)
		var foot: Vector3 = steps[i] + Vector3(0.0, side * 1.6, 0.0)
		var knee := (hip + foot) * 0.5 + Vector3(1.4, side * 0.3, 0.4)
		rig.cone(hip, knee, 0.6)
		rig.cone(knee, foot, 0.5)
		rig.cone(foot, foot + Vector3(1.8, side * 0.3, 0.0), 0.55, 0.25, Part.CLAW)
		rig.cone(foot, foot + Vector3(1.3, side * 1.0, 0.0), 0.45, 0.2, Part.CLAW)
	var back := Vector3(-3.5, 0.0, 0.5)
	var neck := Vector3(3.5, 0.0, 3.5)
	rig.spine(back, Vector3(-8.0, 0.0, -1.5), 0.6, 0.35, 1.6)
	for i in 3:
		var x := -1.5 + i * 2.0
		var top := back.lerp(neck, (x - back.x) / (neck.x - back.x))
		var bottom: float = [-2.0, -1.8, -0.6][i]
		for side in [-1.0, 1.0]:
			var mid := Vector3(x - 0.2, side * 2.3, top.z - 1.3)
			rig.cone(top, mid, 0.45)
			rig.cone(mid, Vector3(x - 0.4, side * 0.9, bottom), 0.45, 0.4)
	rig.ball(Vector3(-3.0, 0.0, -0.4), 1.3)
	rig.cone(back, neck, 0.8)
	for side in [-1.0, 1.0]:
		var shoulder := Vector3(3.0, side * 1.8, 3.0)
		var elbow := Vector3(-1.5, side * 2.6, 2.6)
		var wrist := Vector3(2.5, side * 2.4, 4.8)
		rig.cone(wrist, Vector3(-8.0, side * 1.9, 2.8), 0.5, 0.3)
		rig.cone(shoulder, elbow, 0.6)
		rig.cone(elbow, wrist, 0.55)
		rig.ball(elbow, 0.8)
		rig.ball(wrist, 1.0)
		rig.cone(wrist + Vector3(0.7, 0.0, 0.4), wrist + Vector3(2.1, side * 0.2, 0.9), 0.5, 0.2, Part.CLAW)
	var peck := pose == Pose.PECK
	var head := Vector3(8.5, 0.0, 12.5) if not peck else Vector3(10.0, 0.0, -2.0)
	rig.xf = Transform3D(_pitch(-1.1 if peck else 0.0), head)
	rig.size = 0.88
	rig.xf.basis = rig.xf.basis.scaled(Vector3.ONE * rig.size)
	var nape := rig.xf * Vector3(-2.2, 0.0, -0.6)
	_skull(rig, false, false)
	rig.xf = Transform3D.IDENTITY
	rig.size = 1.0
	rig.spine(neck, nape, 0.8, 0.75, 1.6)
