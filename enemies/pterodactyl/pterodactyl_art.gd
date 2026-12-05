class_name NelvarPterodactylArt
extends RefCounted
## The Pterodactyl's pixel art (NelvarPterodactyl): every pose of it. The colours and the
## pixel size are its exports; one texture per look is kept for every Pterodactyl
## (NelvarEnemyArt). Images are NelvarPterodactyl.CANVAS texels, the body's middle at
## NelvarPterodactyl.PIVOT, facing right (the Visual is flipped to face left).
##
## In the air it is seen from above and in front, like the Butterfly: the membrane wings
## out to both sides, the body down the middle, the head turned to the way it faces so
## the long beak and the crest behind it read as one line. On the ground it is seen from
## the side, on two legs with the wings folded along its back, the feet FEET_TEXELS under
## the pivot.

const Pose := NelvarPterodactyl.Pose
## A wing seen from the shoulder (right side, texels): the leading edge (the arm, out to
## the wrist and the long finger to the tip), then the membrane's trailing edge back in.
const WING := [
	Vector2(0, 0), Vector2(7, -3), Vector2(13, -4.5), Vector2(19, -3.5), Vector2(25, -0.5),
	Vector2(21, 0.8), Vector2(18, 1.2), Vector2(15, 3.0), Vector2(11, 3.6), Vector2(8, 5.6),
	Vector2(4, 6.2), Vector2(0, 7.5),
]
## The arm along the leading edge (drawn darker), and the claw at the wrist.
const ARM := [Vector2(0, 0), Vector2(7, -3), Vector2(13, -4.5), Vector2(19, -3.5), Vector2(25, -0.5)]
const WRIST := Vector2(13, -5.5)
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

enum Part { NONE, WING, ARM, BODY, BELLY, HEAD, CREST, BEAK, EYE, LEG, CLAW, FOLD }


static func body(p: NelvarPterodactyl, pose: NelvarPterodactyl.Pose) -> ImageTexture:
	var key := "ptero|%d|%d|%s" % [pose, p.pixel_size, [p.outline_color, p.body_color, p.body_light,
		p.wing_color, p.wing_shade, p.wing_light, p.bone_color, p.crest_color, p.crest_shade,
		p.eye_color, p.claw_color]]
	return NelvarEnemyArt.texture(key, paint.bind(p, pose))


## Every pixel gets the part on top at it (and a shade), then the parts' outline.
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
			if part == Part.NONE:
				continue
			var edge := false
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n := Vector2i(x, y) + step
				if n.x < 0 or n.y < 0 or n.x >= size.x or n.y >= size.y \
						or parts[n.y * size.x + n.x] == Part.NONE:
					edge = true
					break
			var color := p.outline_color if edge and part != Part.EYE else _color(p, part, shades[y * size.x + x])
			image.set_pixel(x, y, color)
	return image


static func _color(p: NelvarPterodactyl, part: int, shade: float) -> Color:
	match part:
		Part.WING:
			if shade > 0.66:
				return p.wing_light
			return p.wing_color if shade > 0.25 else p.wing_shade
		Part.ARM, Part.FOLD:
			return p.bone_color if shade < 0.5 else p.wing_shade
		Part.BODY:
			return p.body_light if shade > 0.5 else p.body_color
		Part.BELLY:
			return p.body_light
		Part.HEAD:
			return p.body_light if shade > 0.5 else p.body_color
		Part.CREST, Part.BEAK:
			return p.crest_color if shade > 0.4 else p.crest_shade
		Part.EYE:
			return p.eye_color if shade > 0.5 else p.outline_color
		Part.LEG:
			return p.bone_color
		Part.CLAW:
			return p.claw_color
	return p.outline_color


# --- in the air -------------------------------------------------------------------

## The part at `at` (from the pivot) and its shade, as (part, shade).
static func _air_part(at: Vector2, look: Array) -> Vector2:
	var found := Vector2(Part.NONE, 0.0)
	# The wings first, the right one over the left where they cross (a tumble).
	for side in [-1.0, 1.0]:
		var i := 0 if side < 0.0 else 2
		var hit := _wing_at(at, side, look[i], look[i + 1])
		if hit.x != Part.NONE:
			found = hit
	var head: int = look[4]
	var legs: int = look[5]
	# Legs under the body.
	for side in [-1.0, 1.0]:
		var hip := Vector2(side * 1.5, 4.5)
		var foot := hip + (Vector2(side * 0.8, 3.0) if legs == 0 else
			(Vector2(side * 1.0, 7.0) if legs == 1 else Vector2(side * 0.5 + 3.0, 5.5)))
		if _near_segment(at, hip, foot, 0.75):
			found = Vector2(Part.LEG, 0.0)
		if legs != 0 and _near_segment(at, foot, foot + Vector2(side * 1.6, 0.6), 0.6):
			found = Vector2(Part.CLAW, 0.0)
	# The body: a slim spindle, lighter down the chest.
	var b := Vector2(at.x / 3.2, (at.y - 0.5) / 6.0)
	if b.length_squared() <= 1.0:
		found = Vector2(Part.BELLY if absf(at.x) < 1.0 and at.y > -2.0 and at.y < 4.0 else Part.BODY,
			1.0 if at.x < 0.0 else 0.0)
	# A short tail.
	if _near_segment(at, Vector2(0, 5), Vector2(0, 8.5), 0.6):
		found = Vector2(Part.BODY, 0.0)
	match head:
		2:
			found = _head_down(at, found)
		_:
			found = _head_side(at, found, head == 1, head == 3)
	return found


## Which wing of `side` covers the point, with how far into the membrane it is (light at
## the trailing edge); the arm along the leading edge.
static func _wing_at(at: Vector2, side: float, span: float, turn: float) -> Vector2:
	var q := at - Vector2(SHOULDER.x * side, SHOULDER.y)
	q.x *= side
	if q.x < -0.6:
		return Vector2(Part.NONE, 0.0)
	q = q.rotated(-turn)
	q.x /= maxf(span, 0.2)
	var outline := PackedVector2Array(WING)
	if not Geometry2D.is_point_in_polygon(q, outline):
		return Vector2(Part.NONE, 0.0)
	for i in ARM.size() - 1:
		if _near_segment(q, ARM[i], ARM[i + 1], 0.75):
			return Vector2(Part.ARM, 0.0)
	if q.distance_to(WRIST) < 0.9:
		return Vector2(Part.ARM, 0.0)
	# Thin and light toward the trailing edge, dark by the body.
	if not Geometry2D.is_point_in_polygon(q + Vector2(0, 1.4), outline):
		return Vector2(Part.WING, 1.0)
	return Vector2(Part.WING, 0.0 if q.x < 4.0 else 0.5)


## The head turned to the right: the long beak out in front, the crest swept back.
static func _head_side(at: Vector2, found: Vector2, open: bool, limp: bool) -> Vector2:
	var c := Vector2(0.5, -8.5) if not limp else Vector2(1.5, -6.0)
	var tilt := 0.0 if not limp else 0.6
	var q := (at - c).rotated(-tilt)
	# The neck.
	if _near_segment(at, Vector2(0, -5.5), c, 1.3):
		found = Vector2(Part.BODY, 1.0)
	var crest := PackedVector2Array([Vector2(-1.2, -2.2), Vector2(-11.5, -5.6), Vector2(-11.0, -3.6), Vector2(-0.8, 1.0)])
	if Geometry2D.is_point_in_polygon(q, crest):
		found = Vector2(Part.CREST, 1.0 if q.y < -2.4 else 0.0)
	if Vector2(q.x / 3.2, q.y / 2.8).length_squared() <= 1.0:
		found = Vector2(Part.HEAD, 1.0 if q.y < 0.0 else 0.0)
	var upper := PackedVector2Array([Vector2(2.0, -2.4), Vector2(14.5, 0.4), Vector2(2.0, 0.7)])
	var lower := PackedVector2Array([Vector2(2.0, 0.7), Vector2(12.5, 1.2), Vector2(2.0, 2.6)])
	if open:
		upper = PackedVector2Array([Vector2(2.0, -2.6), Vector2(13.5, -2.8), Vector2(2.0, 0.3)])
		lower = PackedVector2Array([Vector2(2.0, 1.2), Vector2(12.0, 4.6), Vector2(2.0, 2.9)])
	if Geometry2D.is_point_in_polygon(q, upper):
		found = Vector2(Part.BEAK, 1.0)
	if Geometry2D.is_point_in_polygon(q, lower):
		found = Vector2(Part.BEAK, 0.0)
	if q.distance_to(Vector2(0.8, -0.8)) < 0.8:
		found = Vector2(Part.EYE, 0.0 if limp else 1.0)
	return found


## Diving: the head down between the raised wings, the beak pointing at the ground, the
## crest up behind it.
static func _head_down(at: Vector2, found: Vector2) -> Vector2:
	var c := Vector2(0.8, 6.5)
	var crest := PackedVector2Array([Vector2(-1.0, 5.0), Vector2(-4.5, -2.5), Vector2(-2.2, -2.8), Vector2(1.2, 4.4)])
	if Geometry2D.is_point_in_polygon(at, crest):
		found = Vector2(Part.CREST, 1.0)
	if Vector2((at.x - c.x) / 2.9, (at.y - c.y) / 2.9).length_squared() <= 1.0:
		found = Vector2(Part.HEAD, 1.0 if at.x < c.x else 0.0)
	var beak := PackedVector2Array([Vector2(-1.4, 7.8), Vector2(3.6, 19.5), Vector2(3.6, 7.0)])
	if Geometry2D.is_point_in_polygon(at, beak):
		found = Vector2(Part.BEAK, 1.0 if at.x < 1.6 else 0.0)
	if at.distance_to(c + Vector2(1.0, -0.4)) < 0.75:
		found = Vector2(Part.EYE, 1.0)
	return found


# --- on the ground ----------------------------------------------------------------

## From the side, facing right: body, the folded wing on it, legs (a step for the run
## frames), the neck up to the head; pecking, the head down in front.
static func _ground_part(at: Vector2, pose: NelvarPterodactyl.Pose) -> Vector2:
	var found := Vector2(Part.NONE, 0.0)
	var feet := NelvarPterodactyl.FEET_TEXELS
	var legs: Array = [[Vector2(0.5, 2.5), Vector2(0.0, feet)], [Vector2(-1.5, 2.5), Vector2(-2.0, feet)]]
	match pose:
		Pose.RUN_0:
			legs = [[Vector2(0.5, 2.5), Vector2(3.0, feet)], [Vector2(-1.5, 2.5), Vector2(-4.0, feet - 0.8)]]
		Pose.RUN_1:
			legs = [[Vector2(0.5, 2.5), Vector2(-2.5, feet - 0.8)], [Vector2(-1.5, 2.5), Vector2(2.0, feet)]]
	for leg: Array in legs:
		if _near_segment(at, leg[0], leg[1], 0.8):
			found = Vector2(Part.LEG, 0.0)
		if _near_segment(at, leg[1], leg[1] + Vector2(1.8, 0.0), 0.55):
			found = Vector2(Part.CLAW, 0.0)
	# The tail, then the body tipped up toward the front.
	if _near_segment(at, Vector2(-4.0, 0.5), Vector2(-7.5, 2.0), 0.6):
		found = Vector2(Part.BODY, 0.0)
	var b := (at - Vector2(0.0, -0.5)).rotated(0.35)
	if Vector2(b.x / 6.2, b.y / 4.2).length_squared() <= 1.0:
		found = Vector2(Part.BELLY if b.y > 1.2 else Part.BODY, 1.0 if b.y < -1.0 else 0.0)
	# The folded wing: a dark fold along the back, its knuckle up by the shoulder.
	var fold := PackedVector2Array([Vector2(3.0, -4.6), Vector2(5.2, -6.4), Vector2(2.0, -1.6), Vector2(-6.4, 1.6), Vector2(-5.0, -1.4)])
	if Geometry2D.is_point_in_polygon(at, fold):
		found = Vector2(Part.FOLD, 0.0 if at.y < -2.0 else 1.0)
	var peck := pose == Pose.PECK
	var head := Vector2(7.0, -8.5) if not peck else Vector2(9.0, 1.5)
	if _near_segment(at, Vector2(3.5, -2.0), head, 1.4):
		found = Vector2(Part.BODY, 1.0)
	var tilt := 0.0 if not peck else 1.1
	var q := (at - head).rotated(-tilt)
	var crest := PackedVector2Array([Vector2(-1.0, -1.8), Vector2(-9.0, -4.6), Vector2(-8.6, -2.8), Vector2(-0.8, 0.8)])
	if Geometry2D.is_point_in_polygon(q, crest):
		found = Vector2(Part.CREST, 1.0 if q.y < -2.0 else 0.0)
	if Vector2(q.x / 2.8, q.y / 2.5).length_squared() <= 1.0:
		found = Vector2(Part.HEAD, 1.0 if q.y < 0.0 else 0.0)
	var beak := PackedVector2Array([Vector2(1.6, -2.0), Vector2(11.5, 0.6), Vector2(1.6, 2.0)])
	if Geometry2D.is_point_in_polygon(q, beak):
		found = Vector2(Part.BEAK, 1.0 if q.y < 0.3 else 0.0)
	if q.distance_to(Vector2(0.6, -0.7)) < 0.75:
		found = Vector2(Part.EYE, 1.0)
	return found


static func _near_segment(point: Vector2, a: Vector2, b: Vector2, radius: float) -> bool:
	return Geometry2D.get_closest_point_to_segment(point, a, b).distance_squared_to(point) <= radius * radius
