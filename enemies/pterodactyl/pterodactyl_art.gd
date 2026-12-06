class_name NelvarPterodactylArt
extends RefCounted
## The Pterodactyl's pixel art (NelvarPterodactyl): every pose of it. It is a bare skeleton:
## the bones, an ember in the eye socket, no flesh and no membrane. The colours and the
## pixel size are its exports; one texture per look is kept for every Pterodactyl
## (NelvarEnemyArt). Images are NelvarPterodactyl.CANVAS texels, the body's middle at
## NelvarPterodactyl.PIVOT, facing right (the Visual is flipped to face left).
##
## In the air it is seen from above and in front, like the Butterfly: the wing bones out
## to both sides (the arm to the wrist, then the long finger to the tip), the spine and the
## ribs down the middle, the skull turned to the way it faces so the long beak and the
## crest behind it read as one line. On the ground it is seen from the side, on two legs
## with the wing bones folded along its back, the feet FEET_TEXELS under the pivot.
## The outline goes round the bones, outside them, so thin bones stay light.

const Pose := NelvarPterodactyl.Pose
## A wing's bones seen from the shoulder (right side, texels): the upper arm to the elbow,
## the forearm to the wrist, then the long finger in two to the tip.
const ELBOW := Vector2(5.5, -2.4)
const WRIST := Vector2(13, -4.6)
const KNUCKLE := Vector2(19, -3.6)
const TIP := Vector2(25, -0.6)
## Where each wing meets the body.
const SHOULDER := Vector2(1.5, -3.0)
## In the air, per pose: the left wing's (span, turn), then the right one's (span: share of
## its length seen; turn: radians, + tips down), the head (0 beak shut, 1 open, 2 down in a
## dive, 3 limp) and the legs (0 tucked, 1 hanging, 2 forward to land).
const AIR := {
	Pose.GLIDE: [1.0, 0.0, 1.0, 0.0, 0, 0],
	Pose.FLAP_0: [0.8, -0.6, 0.8, -0.6, 0, 0],
	Pose.FLAP_1: [0.95, 0.08, 0.95, 0.08, 0, 0],
	Pose.FLAP_2: [0.75, 0.65, 0.75, 0.65, 0, 0],
	Pose.STOOP: [0.9, -0.95, 0.9, -0.95, 2, 0],
	Pose.CARRY_0: [0.85, -0.75, 0.85, -0.75, 0, 1],
	Pose.CARRY_1: [0.8, 0.5, 0.8, 0.5, 0, 1],
	Pose.PASS: [1.08, -0.06, 1.08, -0.06, 1, 0],
	Pose.TUMBLE: [0.9, -0.7, 0.55, 0.9, 1, 1],
	Pose.LAND: [0.85, -0.85, 0.85, -0.85, 0, 2],
	Pose.TAKEOFF: [0.9, -0.35, 0.9, -0.35, 0, 1],
	Pose.DEATH: [0.6, 0.95, 0.5, 1.1, 3, 1],
}
## A bone's shade: lit, in shade, or lit on its upper side only (thick bones).
const LIT := 1.0
const SHADED := 0.0
const AUTO := -1.0

enum Part { NONE, BONE, HOLE, EYE, CLAW }


static func body(p: NelvarPterodactyl, pose: NelvarPterodactyl.Pose) -> ImageTexture:
	var key := "ptero|%d|%d|%s" % [pose, p.pixel_size, [p.outline_color, p.bone_color, p.bone_shade,
		p.bone_dark, p.eye_color, p.claw_color]]
	return NelvarEnemyArt.texture(key, paint.bind(p, pose))


## Every pixel gets the part on top at it (and a shade), then an outline round the parts.
static func paint(p: NelvarPterodactyl, pose: NelvarPterodactyl.Pose) -> Image:
	var size := NelvarPterodactyl.CANVAS
	var parts := PackedInt32Array()
	parts.resize(size.x * size.y)
	var shades := PackedFloat32Array()
	shades.resize(size.x * size.y)
	var air := AIR.has(pose)
	for y in size.y:
		for x in size.x:
			var at := Vector2(x + 0.5, y + 0.5) - NelvarPterodactyl.PIVOT
			var hit := _air_part(at, AIR[pose]) if air else _ground_part(at, pose)
			parts[y * size.x + x] = int(hit.x)
			shades[y * size.x + x] = hit.y
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			var part := parts[y * size.x + x]
			if part != Part.NONE:
				image.set_pixel(x, y, _color(p, part, shades[y * size.x + x]))
				continue
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n := Vector2i(x, y) + step
				if n.x >= 0 and n.y >= 0 and n.x < size.x and n.y < size.y \
						and parts[n.y * size.x + n.x] != Part.NONE:
					image.set_pixel(x, y, p.outline_color)
					break
	return image


static func _color(p: NelvarPterodactyl, part: int, shade: float) -> Color:
	match part:
		Part.BONE:
			return p.bone_color if shade > 0.5 else p.bone_shade
		Part.HOLE:
			return p.bone_dark
		Part.EYE:
			return p.eye_color
		Part.CLAW:
			return p.claw_color
	return p.outline_color


# --- bones ------------------------------------------------------------------------

## A bone from `a` to `b`, `radius` thick, over `found`.
static func _bone(found: Vector2, at: Vector2, a: Vector2, b: Vector2, radius: float,
		shade := AUTO) -> Vector2:
	var near := Geometry2D.get_closest_point_to_segment(at, a, b)
	var off := at - near
	if off.length_squared() > radius * radius:
		return found
	if shade == AUTO:
		shade = SHADED if radius >= 0.8 and off.y > radius * 0.4 else LIT
	return Vector2(Part.BONE, shade)


## A round joint, lit on top.
static func _knob(found: Vector2, at: Vector2, center: Vector2, radius: float) -> Vector2:
	if at.distance_squared_to(center) > radius * radius:
		return found
	return Vector2(Part.BONE, LIT if at.y < center.y + radius * 0.35 else SHADED)


## A row of vertebrae from `a` to `b`: bones `period` apart with a gap between.
static func _spine(found: Vector2, at: Vector2, a: Vector2, b: Vector2, radius: float,
		period := 2.0) -> Vector2:
	var near := Geometry2D.get_closest_point_to_segment(at, a, b)
	if near.distance_squared_to(at) > radius * radius:
		return found
	if fposmod(near.distance_to(a), period) > period - 0.75:
		return found
	return Vector2(Part.BONE, LIT if (at - near).x < 0.35 else SHADED)


static func _claw(found: Vector2, at: Vector2, a: Vector2, b: Vector2, radius: float) -> Vector2:
	if Geometry2D.get_closest_point_to_segment(at, a, b).distance_squared_to(at) > radius * radius:
		return found
	return Vector2(Part.CLAW, 0.0)


static func _in(found: Vector2, at: Vector2, polygon: PackedVector2Array, part: int, shade := LIT) -> Vector2:
	return Vector2(part, shade) if Geometry2D.is_point_in_polygon(at, polygon) else found


## The skull side on at `q` (from its middle, facing right): the crest swept back, the
## skull with its eye socket, the long jaws with the hole in front of the eye.
static func _skull(found: Vector2, q: Vector2, size: Vector2, socket: Vector2, open: bool,
		limp: bool, crest: PackedVector2Array) -> Vector2:
	found = _in(found, q, crest, Part.BONE, LIT if q.y < -2.2 else SHADED)
	if Vector2(q.x / size.x, q.y / size.y).length_squared() <= 1.0:
		found = Vector2(Part.BONE, LIT if q.y < 0.6 else SHADED)
	var front := size.x * 0.6
	var jaw := size.x * 3.75
	var upper := PackedVector2Array([Vector2(front, -size.y * 0.85), Vector2(front + jaw, 0.4), Vector2(front, 0.7)])
	var lower := PackedVector2Array([Vector2(front, 0.7), Vector2(front + jaw * 0.84, 1.2), Vector2(front, size.y * 0.9)])
	var hole := PackedVector2Array([Vector2(front + 0.4, -1.0), Vector2(front + 4.4, -0.1), Vector2(front + 0.4, 0.4)])
	if open:
		upper = PackedVector2Array([Vector2(front, -size.y * 0.9), Vector2(front + jaw * 0.92, -2.8), Vector2(front, 0.3)])
		lower = PackedVector2Array([Vector2(front, 1.2), Vector2(front + jaw * 0.8, 4.6), Vector2(front, size.y)])
		hole = PackedVector2Array([Vector2(front + 0.4, -1.6), Vector2(front + 4.2, -1.9), Vector2(front + 0.4, -0.2)])
	found = _in(found, q, upper, Part.BONE, LIT)
	found = _in(found, q, lower, Part.BONE, SHADED)
	found = _in(found, q, hole, Part.HOLE)
	if q.distance_to(socket) < 1.5:
		found = Vector2(Part.HOLE, 0.0)
	if not limp and q.distance_to(socket) < 0.55:
		found = Vector2(Part.EYE, 0.0)
	return found


# --- in the air -------------------------------------------------------------------

## The part at `at` (from the pivot) and its shade, as (part, shade).
static func _air_part(at: Vector2, look: Array) -> Vector2:
	var found := Vector2(Part.NONE, 0.0)
	# The wings first, the right one over the left where they cross (a tumble).
	for side in [-1.0, 1.0]:
		var i := 0 if side < 0.0 else 2
		found = _wing_at(found, at, side, look[i], look[i + 1])
	var head: int = look[4]
	var legs: int = look[5]
	# Legs from the pelvis: thigh, knee, shin, the toes spread when they hang.
	for side in [-1.0, 1.0]:
		var hip := Vector2(side * 2.0, 5.5)
		var foot := hip + (Vector2(side * 0.8, 3.0) if legs == 0 else
			(Vector2(side * 1.0, 7.0) if legs == 1 else Vector2(side * 0.5 + 3.0, 5.5)))
		var knee := (hip + foot) * 0.5 + Vector2(side * 0.8, 0.0)
		found = _bone(found, at, hip, knee, 0.6)
		found = _bone(found, at, knee, foot, 0.5)
		if legs != 0:
			found = _claw(found, at, foot, foot + Vector2(side * 1.6, 0.6), 0.55)
	# The spine down the middle, the collarbones, a rib to every other row of texels, the
	# pelvis, then the tail bone by bone.
	found = _bone(found, at, Vector2(0, -5.0), Vector2(0, 5.5), 0.85, LIT)
	found = _bone(found, at, Vector2(-SHOULDER.x - 0.5, SHOULDER.y), Vector2(SHOULDER.x + 0.5, SHOULDER.y), 0.7)
	for i in 3:
		var y := -0.5 + i * 2.0
		var reach: float = [3.2, 3.6, 2.8][i]
		found = _bone(found, at, Vector2(-reach, y), Vector2(reach, y), 0.5)
	found = _bone(found, at, Vector2(-2.2, 5.5), Vector2(2.2, 5.5), 0.5)
	found = _spine(found, at, Vector2(0, 6.0), Vector2(0, 11.0), 0.6)
	match head:
		2:
			found = _head_down(at, found)
		_:
			found = _head_side(at, found, head == 1, head == 3)
	return found


## The bones of the wing of `side` over `found`.
static func _wing_at(found: Vector2, at: Vector2, side: float, span: float, turn: float) -> Vector2:
	var q := at - Vector2(SHOULDER.x * side, SHOULDER.y)
	q.x *= side
	if q.x < -0.8:
		return found
	q = q.rotated(-turn)
	q.x /= maxf(span, 0.2)
	found = _bone(found, q, Vector2.ZERO, ELBOW, 0.95)
	found = _bone(found, q, ELBOW, WRIST, 0.7)
	found = _bone(found, q, WRIST, KNUCKLE, 0.6)
	found = _bone(found, q, KNUCKLE, TIP, 0.5)
	found = _knob(found, q, ELBOW, 1.05)
	found = _knob(found, q, WRIST, 1.15)
	found = _knob(found, q, KNUCKLE, 0.75)
	return _claw(found, q, WRIST + Vector2(0.4, -0.8), WRIST + Vector2(1.2, -2.2), 0.5)


## The skull turned to the right, on a neck of vertebrae.
static func _head_side(at: Vector2, found: Vector2, open: bool, limp: bool) -> Vector2:
	var c := Vector2(0.5, -8.5) if not limp else Vector2(1.5, -6.0)
	var tilt := 0.0 if not limp else 0.6
	found = _spine(found, at, Vector2(0, -5.0), c, 0.75, 1.6)
	var crest := PackedVector2Array([Vector2(-1.2, -2.2), Vector2(-11.5, -5.6), Vector2(-11.0, -3.6), Vector2(-0.8, 1.0)])
	return _skull(found, (at - c).rotated(-tilt), Vector2(3.2, 2.8), Vector2.ZERO, open, limp, crest)


## Diving: the skull down between the raised wings, the beak pointing at the ground, the
## crest up behind it.
static func _head_down(at: Vector2, found: Vector2) -> Vector2:
	var c := Vector2(0.8, 6.5)
	var crest := PackedVector2Array([Vector2(-1.0, 5.0), Vector2(-4.5, -2.5), Vector2(-2.2, -2.8), Vector2(1.2, 4.4)])
	found = _in(found, at, crest, Part.BONE)
	if Vector2((at.x - c.x) / 2.9, (at.y - c.y) / 2.9).length_squared() <= 1.0:
		found = Vector2(Part.BONE, LIT if at.x < c.x + 0.8 else SHADED)
	var beak := PackedVector2Array([Vector2(-1.4, 7.8), Vector2(3.6, 19.5), Vector2(3.6, 7.0)])
	found = _in(found, at, beak, Part.BONE, LIT if at.x < 1.6 else SHADED)
	found = _in(found, at, PackedVector2Array([Vector2(0.8, 9.6), Vector2(2.6, 13.4), Vector2(2.8, 9.4)]), Part.HOLE)
	var socket := c + Vector2(0.7, 0.0)
	if at.distance_to(socket) < 1.5:
		found = Vector2(Part.HOLE, 0.0)
	if at.distance_to(socket) < 0.55:
		found = Vector2(Part.EYE, 0.0)
	return found


# --- on the ground ----------------------------------------------------------------

## From the side, facing right: legs (a step for the run frames), the spine with the ribs
## hanging from it, the wing bones folded along the back, the neck up to the skull;
## pecking, the skull down in front.
static func _ground_part(at: Vector2, pose: NelvarPterodactyl.Pose) -> Vector2:
	var found := Vector2(Part.NONE, 0.0)
	var feet := NelvarPterodactyl.FEET_TEXELS
	var legs: Array = [[Vector2(0.5, 2.0), Vector2(0.0, feet)], [Vector2(-1.5, 2.0), Vector2(-2.0, feet)]]
	match pose:
		Pose.RUN_0:
			legs = [[Vector2(0.5, 2.0), Vector2(3.0, feet)], [Vector2(-1.5, 2.0), Vector2(-4.0, feet - 0.8)]]
		Pose.RUN_1:
			legs = [[Vector2(0.5, 2.0), Vector2(-2.5, feet - 0.8)], [Vector2(-1.5, 2.0), Vector2(2.0, feet)]]
	# The legs from the pelvis at the back, knees forward.
	for i in 2:
		var hip := Vector2(-2.4 - i * 0.9, 1.2)
		var foot: Vector2 = legs[i][1]
		var knee := (hip + foot) * 0.5 + Vector2(1.4, -0.4)
		found = _bone(found, at, hip, knee, 0.6)
		found = _bone(found, at, knee, foot, 0.5)
		found = _claw(found, at, foot, foot + Vector2(1.8, 0.0), 0.55)
	# The spine tipped up toward the front, the ribs hanging from it a texel apart, the
	# pelvis at its back and the tail bone by bone.
	var back := Vector2(-3.5, -0.5)
	var neck := Vector2(3.5, -3.5)
	found = _spine(found, at, back, Vector2(-8.0, 1.5), 0.6, 1.6)
	for i in 3:
		var x := -1.5 + i * 2.0
		var top := back.lerp(neck, (x - back.x) / (neck.x - back.x))
		found = _bone(found, at, top, Vector2(x - 0.4, [2.0, 1.8, 0.6][i]), 0.5, SHADED)
	found = _knob(found, at, Vector2(-3.0, 0.4), 1.3)
	found = _bone(found, at, back, neck, 0.8, LIT)
	# The folded wing: the upper arm back from the shoulder, the forearm up to the wrist
	# above it, the long finger laid back over the body.
	var shoulder := Vector2(3.0, -3.0)
	var elbow := Vector2(-1.0, -4.6)
	var wrist := Vector2(3.5, -6.8)
	found = _bone(found, at, wrist, Vector2(-7.5, -5.0), 0.5)
	found = _bone(found, at, shoulder, elbow, 0.6)
	found = _bone(found, at, elbow, wrist, 0.55)
	found = _knob(found, at, elbow, 0.8)
	found = _knob(found, at, wrist, 1.0)
	found = _claw(found, at, wrist + Vector2(0.7, -0.4), wrist + Vector2(2.1, -0.9), 0.5)
	var peck := pose == Pose.PECK
	var head := Vector2(7.0, -8.5) if not peck else Vector2(9.0, 1.5)
	found = _spine(found, at, neck, head, 0.8, 1.6)
	var tilt := 0.0 if not peck else 1.1
	var crest := PackedVector2Array([Vector2(-1.0, -1.8), Vector2(-9.0, -4.6), Vector2(-8.6, -2.8), Vector2(-0.8, 0.8)])
	return _skull(found, (at - head).rotated(-tilt), Vector2(2.8, 2.5), Vector2(0.5, 0.0), false, false, crest)
