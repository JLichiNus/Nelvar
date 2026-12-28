class_name NelvarRhinoBeetleArt
extends RefCounted
## The Rhino Beetle's pixel art (NelvarRhinoBeetle): every pose of it in DIRECTIONS
## directions, as seen from above and in front (ELEVATION). Its colours are the scene's
## exports, taken into a Look; one texture per look, pose and direction is kept for every
## beetle. Images are NelvarRhinoBeetle.CANVAS texels, the body's ground middle at PIVOT.
##
## The beetle is a small 3D model in its own coords (x forward, y to its right, z up, in
## texels): the two elytra, the pronotum and the head are ellipsoids, the horns and the six
## legs round cones. A pose bends it: the elytra part and open on their hinges (the wings
## spread from under them), the head dips and lifts its horn, the body pitches and rolls
## (onto its back), the legs step, kick or flail. The model is turned to the way it looks,
## then drawn into a depth buffer by casting a ray per texel at each part, lit by the part's
## normal; the outline goes round it and between two parts where one passes well in front
## of the other.
##
## Nine directions are painted, from straight up the screen through right to straight down;
## the other seven are their mirrors (flip the sprite: direction_of()). A whole set takes
## seconds, so warm() paints it on one worker thread while the beetle waits in its lair; a
## texture asked for before it is painted is painted then.

const Pose := NelvarRhinoBeetle.Pose
## The painted directions, from straight up (0) through right to straight down (8).
const PAINTED := 9
## The eye's height over the ground plane (radians): 0 is the side on, PI / 2 from above.
const ELEVATION := 0.95
## The light in the view (x right, y down, z toward the eye).
const LIGHT := Vector3(-0.45, -0.65, 0.61)
## A neighbour this much nearer the eye outlines a texel (a part passing in front).
const EDGE_DEPTH := 2.6

enum Part { NONE, ELYTRA, SEAM, SPOT, ARMOR, HORN, TIP, LEG, BELLY, BELLY_LINE, WING, VEIN, EYE }

## Per pose: elytra open (0 shut .. 1 spread), wings (0 none, 1 up, 2 down, 3 folded under),
## pitch (+ nose up), head (+ horn up), gait (-1 stand, -2 spread to dig, 0..1 the walk's
## phase: the two tripods take turns, each half the cycle planted and pushed back, half
## lifted and swung forward), roll (+ the right side down), lift (texels up), legs (0 on the
## ground, 1 and 2 flailing, 3 hanging, 4 tucked, 5 kicking back) and plant (1: the feet
## stay on the ground while the body lifts and rolls).
## The walk rises and rolls toward the swinging tripod and nods the horn; standing, it
## breathes (the body and the elytra rise, the horn lifts).
const LOOKS := {
	Pose.WALK_0: [0.0, 0, 0.0, 0.0, 0.0, 0.0, 0.0, 0, 1],
	Pose.WALK_1: [0.0, 0, 0.0, 0.04, 1.0 / 6.0, 0.05, 1.1, 0, 1],
	Pose.WALK_2: [0.0, 0, 0.0, -0.04, 2.0 / 6.0, 0.05, 1.1, 0, 1],
	Pose.WALK_3: [0.0, 0, 0.0, 0.0, 0.5, 0.0, 0.0, 0, 1],
	Pose.WALK_4: [0.0, 0, 0.0, 0.04, 4.0 / 6.0, -0.05, 1.1, 0, 1],
	Pose.WALK_5: [0.0, 0, 0.0, -0.04, 5.0 / 6.0, -0.05, 1.1, 0, 1],
	Pose.OPEN_0: [0.14, 3, 0.0, 0.05, 0.0, 0.0, 0.0, 0, 1],
	Pose.OPEN_1: [0.14, 3, 0.0, 0.09, 1.0 / 6.0, 0.05, 1.1, 0, 1],
	Pose.OPEN_2: [0.14, 3, 0.0, 0.01, 2.0 / 6.0, 0.05, 1.1, 0, 1],
	Pose.OPEN_3: [0.14, 3, 0.0, 0.05, 0.5, 0.0, 0.0, 0, 1],
	Pose.OPEN_4: [0.14, 3, 0.0, 0.09, 4.0 / 6.0, -0.05, 1.1, 0, 1],
	Pose.OPEN_5: [0.14, 3, 0.0, 0.01, 5.0 / 6.0, -0.05, 1.1, 0, 1],
	Pose.IDLE_0: [0.0, 0, 0.0, 0.0, -1, 0.0, 0.0, 0, 1],
	Pose.IDLE_1: [0.05, 0, 0.015, 0.06, -1, 0.0, 0.8, 0, 1],
	Pose.IDLE_2: [0.1, 0, 0.03, 0.12, -1, 0.0, 1.6, 0, 1],
	Pose.OPEN_IDLE_0: [0.14, 3, 0.0, 0.05, -1, 0.0, 0.0, 0, 1],
	Pose.OPEN_IDLE_1: [0.18, 3, 0.015, 0.11, -1, 0.0, 0.8, 0, 1],
	Pose.OPEN_IDLE_2: [0.22, 3, 0.03, 0.17, -1, 0.0, 1.6, 0, 1],
	Pose.DIG_0: [0.0, 0, -0.2, -0.55, -2, 0.0, 0.0, 0, 0],
	Pose.DIG_1: [0.0, 0, -0.24, -0.7, -2, 0.03, -0.5, 0, 0],
	Pose.TOSS: [0.0, 0, 0.12, 0.65, -1, 0.0, 0.0, 0, 0],
	Pose.BACK: [0.0, 0, -0.12, -0.35, -2, 0.0, -1.5, 0, 0],
	Pose.RAM: [0.0, 0, -0.1, -0.25, 0.0, 0.0, 0.0, 0, 0],
	Pose.STUCK_0: [0.0, 0, -0.2, -0.5, -2, 0.06, 0.0, 0, 0],
	Pose.STUCK_1: [0.0, 0, -0.2, -0.42, -2, -0.06, 0.0, 0, 0],
	Pose.KICK_0: [0.0, 0, -0.2, -0.1, -1, 0.0, 0.0, 5, 0],
	Pose.KICK_1: [0.0, 0, -0.3, -0.15, -1, 0.0, 1.0, 5, 0],
	Pose.TILT_A: [0.0, 0, 0.0, 0.0, -1, 0.34, 1.0, 0, 0],
	Pose.TILT_B: [0.0, 0, 0.0, 0.0, -1, -0.34, 1.0, 0, 0],
	Pose.FLIPPED_0: [0.0, 0, 0.0, 0.0, -1, PI, 0.0, 1, 0],
	Pose.FLIPPED_1: [0.0, 0, 0.0, 0.0, -1, PI, 0.0, 2, 0],
	Pose.ROLL: [0.0, 0, 0.0, 0.0, -1, PI * 0.55, 0.0, 1, 0],
	Pose.ROAR: [0.75, 1, 0.42, 0.35, -1, 0.0, 0.0, 0, 0],
	Pose.TAKEOFF: [1.0, 2, 0.12, 0.15, -1, 0.0, 2.0, 3, 0],
	Pose.FLY_0: [1.0, 1, 0.22, 0.1, -1, 0.0, 0.0, 3, 0],
	Pose.FLY_1: [1.0, 2, 0.22, 0.1, -1, 0.0, 0.0, 3, 0],
	Pose.LANDED: [0.55, 3, -0.05, 0.0, -2, 0.0, 0.0, 0, 0],
	Pose.DEATH: [0.0, 0, 0.0, -0.2, -1, PI, 0.0, 4, 0],
}

## Painted images (warm() fills it on a thread), and the textures made of them.
static var _images := {}
static var _textures := {}
static var _mutex := Mutex.new()
static var _warm_task := -1
static var _stop := false


## The colours a beetle is painted in, taken from its exports (warm() reads it on a thread).
class Look:
	var outline := Color.BLACK
	var elytra := PackedColorArray()
	var armor := PackedColorArray()
	var horn_tip := Color.WHITE
	var belly := PackedColorArray()
	var wing := Color.WHITE
	var leg := Color.BLACK
	var eye := Color.BLACK
	var key := ""


class Rig:
	## Ellipsoids: their middle, their axes scaled by the radii (a basis), their part.
	var centers := PackedVector3Array()
	var axes: Array[Basis] = []
	var parts := PackedInt32Array()
	## -1 the left elytron, 1 the right, 0 the rest (its seam and spots).
	var sides := PackedFloat32Array()
	## Round cones.
	var from := PackedVector3Array()
	var to := PackedVector3Array()
	var radius_from := PackedFloat32Array()
	var radius_to := PackedFloat32Array()
	var cone_parts := PackedInt32Array()
	var xf := Transform3D.IDENTITY

	func ellipsoid(center: Vector3, radii: Vector3, part: int, turn := Basis.IDENTITY, side := 0.0) -> void:
		centers.append(xf * center)
		axes.append(xf.basis * turn * Basis.from_scale(radii))
		parts.append(part)
		sides.append(side)

	func cone(a: Vector3, b: Vector3, ra: float, rb: float, part: int) -> void:
		from.append(xf * a)
		to.append(xf * b)
		radius_from.append(ra)
		radius_to.append(rb)
		cone_parts.append(part)


static func look_of(b: NelvarRhinoBeetle) -> Look:
	var look := Look.new()
	look.outline = b.outline_color
	look.elytra = PackedColorArray([b.elytra_dark, b.elytra_color, b.elytra_light, b.elytra_spot])
	look.armor = PackedColorArray([b.armor_dark, b.armor_color, b.armor_shine])
	look.horn_tip = b.horn_tip
	look.belly = PackedColorArray([b.belly_dark, b.belly_color])
	look.wing = b.wing_color
	look.leg = b.leg_color
	look.eye = b.eye_color
	look.key = "%d|%s" % [b.pixel_size, [look.outline, look.elytra, look.armor, look.horn_tip, look.belly,
		look.wing, look.leg, look.eye]]
	return look


## The texture of `pose` in painted direction `painted` (0..PAINTED-1).
static func texture(look: Look, pose: int, painted: int) -> ImageTexture:
	var key := "%s|%d|%d" % [look.key, pose, painted]
	if _textures.has(key):
		return _textures[key]
	_mutex.lock()
	var image: Image = _images.get(key)
	_mutex.unlock()
	if image == null:
		image = paint(look, pose, painted)
		_mutex.lock()
		_images[key] = image
		_mutex.unlock()
	var made := ImageTexture.create_from_image(image)
	_textures[key] = made
	return made


## Paints every pose in every direction on one worker thread (once a look).
static func warm(look: Look) -> void:
	if _warm_task >= 0 and not WorkerThreadPool.is_task_completed(_warm_task):
		return
	if _warm_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_warm_task)
	_stop = false
	_warm_task = WorkerThreadPool.add_task(_warm_all.bind(look), false, "Rhino beetle art")


## The warming stops after the image it paints (the beetle leaves; the game quits).
static func is_warming() -> bool:
	return _warm_task >= 0 and not WorkerThreadPool.is_task_completed(_warm_task)


static func stop_warming() -> void:
	if _warm_task < 0:
		return
	_stop = true
	WorkerThreadPool.wait_for_task_completion(_warm_task)
	_warm_task = -1


static func _warm_all(look: Look) -> void:
	for pose: int in LOOKS:
		for painted in PAINTED:
			if _stop:
				return
			var key := "%s|%d|%d" % [look.key, pose, painted]
			_mutex.lock()
			var done := _images.has(key)
			_mutex.unlock()
			if done:
				continue
			var image := paint(look, pose, painted)
			_mutex.lock()
			_images[key] = image
			_mutex.unlock()


## The painted direction and the mirror for a beetle looking `angle` (radians on the screen,
## 0 right, + down): [painted, flipped].
static func direction_of(angle: float, directions: int) -> Array:
	var step := posmod(roundi(angle / (TAU / directions)), directions)
	var quarter := directions / 4
	# step 0 is right; painted 0 is straight up (step -quarter).
	var from_up := posmod(step + quarter, directions)
	if from_up <= directions / 2:
		return [from_up, false]
	return [directions - from_up, true]


## The model's heading on its ground plane for the screen way `angle` (the screen shows
## that plane squashed by the view).
static func heading_of(angle: float) -> float:
	return atan2(sin(angle) / sin(ELEVATION), cos(angle))


static func paint(look: Look, pose: int, painted: int) -> Image:
	var rig := Rig.new()
	_build(rig, LOOKS[pose])
	var screen := -PI * 0.5 + PI * painted / (PAINTED - 1)
	var turn := heading_of(screen)
	var basis := Basis(Vector3(cos(turn), sin(turn), 0.0), Vector3(-sin(turn), cos(turn), 0.0), Vector3(0.0, 0.0, 1.0))
	return _render(look, rig, basis)


# --- the model --------------------------------------------------------------------

## Nose up by `angle` (round y).
static func _pitch(angle: float) -> Basis:
	return Basis(Vector3(cos(angle), 0.0, sin(angle)), Vector3(0.0, 1.0, 0.0), Vector3(-sin(angle), 0.0, cos(angle)))


## The right side down by `angle` (round x).
static func _roll(angle: float) -> Basis:
	return Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, cos(angle), -sin(angle)), Vector3(0.0, sin(angle), cos(angle)))


static func _yaw(angle: float) -> Basis:
	return Basis(Vector3(cos(angle), sin(angle), 0.0), Vector3(-sin(angle), cos(angle), 0.0), Vector3(0.0, 0.0, 1.0))


static func _build(rig: Rig, p: Array) -> void:
	var open: float = p[0]
	var wings: int = p[1]
	var pitch: float = p[2]
	var head: float = p[3]
	var gait: float = p[4]
	var roll: float = p[5]
	var lift: float = p[6]
	var legs: int = p[7]
	var plant: bool = p[8] == 1
	# The body turns round its middle, 12 up: rolled onto its back it lies on its elytra.
	var middle := Vector3(0.0, 0.0, 12.0)
	var frame := Transform3D(Basis.IDENTITY, middle + Vector3(0.0, 0.0, lift)) \
		* Transform3D(_roll(roll) * _pitch(pitch), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -middle)
	rig.xf = frame
	# The belly under it all, and the wings folded under the elytra (seen through their gap).
	rig.ellipsoid(Vector3(-4.0, 0.0, 8.0), Vector3(25.0, 15.0, 6.0), Part.BELLY)
	if wings == 3:
		for side in [-1.0, 1.0]:
			rig.ellipsoid(Vector3(-6.0, side * 6.0, 17.0), Vector3(22.0, 8.0, 1.5), Part.WING)
	# The elytra, each on its hinge at the front of its inner edge.
	for side in [-1.0, 1.0]:
		var hinge := Vector3(12.0, side * 2.0, 20.0)
		rig.xf = frame * Transform3D(_yaw(-side * open * 0.4) * _roll(-side * open * 1.15), hinge)
		rig.ellipsoid(Vector3(-18.0, side * 6.5, -8.0), Vector3(24.0, 9.5, 11.0), Part.ELYTRA, Basis.IDENTITY, side)
	rig.xf = frame
	if wings == 1 or wings == 2:
		var flap := 0.55 if wings == 1 else -0.35
		for side in [-1.0, 1.0]:
			var out := Vector3(-0.35, side * 0.94, flap).normalized()
			var chord := Vector3(0.94, side * 0.35, 0.0).normalized()
			var normal := out.cross(chord).normalized()
			var hinge := Vector3(6.0, side * 9.0, 20.0)
			rig.ellipsoid(hinge + out * 26.0, Vector3(29.0, 10.0, 0.8), Part.WING, Basis(out, chord, normal))
	# The pronotum, its horn curving forward and down over the head.
	rig.ellipsoid(Vector3(16.0, 0.0, 13.0), Vector3(11.0, 15.0, 10.0), Part.ARMOR)
	rig.cone(Vector3(19.0, 0.0, 20.0), Vector3(28.0, 0.0, 27.0), 3.6, 1.8, Part.HORN)
	rig.cone(Vector3(28.0, 0.0, 27.0), Vector3(33.0, 0.0, 24.0), 1.8, 0.7, Part.TIP)
	# The head on its neck, dipping or lifting the great horn.
	rig.xf = frame * Transform3D(_pitch(head), Vector3(25.0, 0.0, 10.0))
	rig.ellipsoid(Vector3(4.0, 0.0, -1.0), Vector3(6.5, 8.0, 5.5), Part.ARMOR)
	rig.cone(Vector3(7.0, 0.0, 0.0), Vector3(14.0, 0.0, 7.0), 3.2, 2.2, Part.HORN)
	rig.cone(Vector3(14.0, 0.0, 7.0), Vector3(14.0, 0.0, 16.0), 2.2, 1.3, Part.HORN)
	rig.cone(Vector3(14.0, 0.0, 16.0), Vector3(11.0, 0.0, 20.0), 1.3, 0.6, Part.TIP)
	for side in [-1.0, 1.0]:
		rig.ellipsoid(Vector3(5.5, side * 6.2, 0.5), Vector3(1.4, 1.4, 1.4), Part.EYE)
	rig.xf = frame
	_legs(rig, gait, legs, plant)


## Six legs, each from its hip under the body: the thigh out and up to the knee, the shin
## down to the foot, the foot a short claw. Walking, they step in two tripods (gait).
## `plant`: the feet are placed on the ground itself, under the lifted, rolled body.
static func _legs(rig: Rig, gait: float, legs: int, plant: bool) -> void:
	var to_body := rig.xf.affine_inverse()
	var hips := [Vector3(14.0, 11.0, 7.0), Vector3(2.0, 13.0, 6.0), Vector3(-10.0, 12.0, 6.0)]
	# Where each pair's foot goes, out from the hip and forward: the front reach ahead.
	var reach := [Vector3(10.0, 10.0, 0.0), Vector3(1.0, 15.0, 0.0), Vector3(-10.0, 12.0, 0.0)]
	for pair in 3:
		for side in [-1.0, 1.0]:
			var hip: Vector3 = hips[pair] * Vector3(1.0, side, 1.0)
			var out: Vector3 = reach[pair] * Vector3(1.0, side, 1.0)
			var tripod := (pair + (0 if side < 0.0 else 1)) % 2
			var foot := hip + out
			foot.z = 0.0
			match legs:
				0:
					var swing := 0.0
					if gait >= 0.0:
						# Planted half the cycle (the foot pushed back), lifted the other half
						# (swung forward on an arc).
						var at := fposmod(gait + 0.5 * tripod, 1.0)
						if at < 0.5:
							foot.x += 4.5 - 18.0 * at
						else:
							foot.x += -4.5 + 18.0 * (at - 0.5)
							swing = 4.5 * sin(PI * (at - 0.5) * 2.0)
					elif gait <= -2.0:
						foot += Vector3(-2.0 if pair == 2 else 2.0, side * 2.0, 0.0)
					if plant:
						var ground := rig.xf * foot
						ground.z = swing
						foot = to_body * ground
					else:
						foot.z += swing
				1, 2:
					# On its back: the feet wave over the belly (which is below once rolled).
					var wave := 1.0 if (tripod == 0) == (legs == 1) else -1.0
					foot = hip + Vector3(out.x * 0.4 + wave * 4.0, out.y * 0.7, -9.0 + wave * 2.0)
				3:
					foot = hip + Vector3(out.x * 0.3 - 3.0, out.y * 0.5, -11.0)
				4:
					foot = hip + Vector3(-2.0, -side * 3.0, -4.0)
				5:
					if pair == 2:
						foot = hip + Vector3(-15.0, side * 8.0, -2.0)
					else:
						foot.x += 2.0
			var knee := hip + (foot - hip) * 0.45 + Vector3(0.0, side * 3.0, 7.0 if legs == 0 or legs == 5 else 3.0)
			rig.cone(hip, knee, 2.1, 1.7, Part.LEG)
			rig.cone(knee, foot, 1.7, 1.0, Part.LEG)
			var claw := Vector3(2.5 if pair < 2 else -2.5, side * 1.5, 0.0)
			rig.cone(foot, foot + claw, 1.0, 0.5, Part.LEG)


# --- drawing ----------------------------------------------------------------------

static func _render(look: Look, rig: Rig, turn: Basis) -> Image:
	var size := NelvarRhinoBeetle.CANVAS
	var pivot := NelvarRhinoBeetle.PIVOT
	var count := size.x * size.y
	var depth := PackedFloat32Array()
	depth.resize(count)
	depth.fill(-INF)
	var parts := PackedInt32Array()
	parts.resize(count)
	var lights := PackedFloat32Array()
	lights.resize(count)
	var light := LIGHT.normalized()
	var half := (light + Vector3(0.0, 0.0, 1.0)).normalized()
	var s := sin(ELEVATION)
	var c := cos(ELEVATION)
	# Model (turned) -> view: x right, y down the screen, z toward the eye.
	var view := Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, s, c), Vector3(0.0, -c, s)) * turn
	for i in rig.parts.size():
		var center := view * rig.centers[i]
		var m := view * rig.axes[i]
		var inv := m.inverse()
		var along := inv * Vector3(0.0, 0.0, 1.0)
		var qa := along.dot(along)
		var reach := maxf(rig.axes[i].x.length(), maxf(rig.axes[i].y.length(), rig.axes[i].z.length()))
		var lo := (Vector2(center.x, center.y) - Vector2.ONE * reach + pivot).floor()
		var hi := (Vector2(center.x, center.y) + Vector2.ONE * reach + pivot).ceil()
		var part := rig.parts[i]
		var side := rig.sides[i]
		var trf := inv.transposed()
		for y in range(maxi(0, int(lo.y)), mini(size.y, int(hi.y) + 1)):
			for x in range(maxi(0, int(lo.x)), mini(size.x, int(hi.x) + 1)):
				var at := Vector3(x + 0.5 - pivot.x, y + 0.5 - pivot.y, 0.0) - center
				var u0 := inv * at
				var qb := 2.0 * u0.dot(along)
				var qc := u0.dot(u0) - 1.0
				var disc := qb * qb - 4.0 * qa * qc
				if disc < 0.0:
					continue
				var t := (-qb + sqrt(disc)) / (2.0 * qa)
				var z := center.z + t
				var k := y * size.x + x
				if z <= depth[k]:
					continue
				var u := u0 + along * t
				var normal := (trf * u).normalized()
				depth[k] = z
				var lit := normal.dot(light)
				var shown := part
				match part:
					Part.ELYTRA:
						if u.y * side < -0.86:
							shown = Part.SEAM
						elif sin(u.x * 7.5 + 1.1 + side) * sin(u.y * 5.5 + 0.6 * side) > 0.5 and u.z > -0.3:
							shown = Part.SPOT
					Part.BELLY:
						if fmod(u.x * 5.0 + 5.0, 1.0) < 0.22:
							shown = Part.BELLY_LINE
					Part.WING:
						if absf(sin(u.x * 9.0 + u.y * 3.0)) < 0.18:
							shown = Part.VEIN
				parts[k] = shown
				lights[k] = lit + (0.6 if pow(maxf(normal.dot(half), 0.0), 18.0) > 0.5 else 0.0)
	for i in rig.cone_parts.size():
		var a3 := view * rig.from[i]
		var b3 := view * rig.to[i]
		var a := Vector2(a3.x, a3.y)
		var b := Vector2(b3.x, b3.y)
		var ra := rig.radius_from[i]
		var rb := rig.radius_to[i]
		var reach := maxf(ra, rb)
		var lo := (a.min(b) - Vector2.ONE * reach + pivot).floor()
		var hi := (a.max(b) + Vector2.ONE * reach + pivot).ceil()
		var axis := b - a
		var axis_length := axis.length_squared()
		var part := rig.cone_parts[i]
		for y in range(maxi(0, int(lo.y)), mini(size.y, int(hi.y) + 1)):
			for x in range(maxi(0, int(lo.x)), mini(size.x, int(hi.x) + 1)):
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
				var z := lerpf(a3.z, b3.z, t) + rise
				var k := y * size.x + x
				if z <= depth[k]:
					continue
				depth[k] = z
				parts[k] = part
				var normal := Vector3(off.x, off.y, rise) / maxf(r, 0.001)
				lights[k] = normal.dot(light) + (0.6 if pow(maxf(normal.dot(half), 0.0), 14.0) > 0.5 else 0.0)
	return _colour(look, size, depth, parts, lights)


static func _colour(look: Look, size: Vector2i, depth: PackedFloat32Array, parts: PackedInt32Array,
		lights: PackedFloat32Array) -> Image:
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
				if parts[j] != Part.NONE and parts[j] != Part.WING and parts[j] != Part.VEIN \
						and (part == Part.NONE or depth[j] > depth[k] + EDGE_DEPTH):
					line = true
					break
			if line:
				image.set_pixel(x, y, look.outline)
				continue
			if part == Part.NONE:
				continue
			var lit := lights[k]
			var color := Color.TRANSPARENT
			match part:
				Part.ELYTRA:
					color = look.elytra[2] if lit > 0.62 else (look.elytra[1] if lit > 0.0 else look.elytra[0])
					if lit > 1.1:
						color = look.elytra[2].lightened(0.35)
				Part.SEAM:
					color = look.elytra[0].darkened(0.25)
				Part.SPOT:
					color = look.elytra[3] if lit > 0.2 else look.elytra[3].darkened(0.3)
				Part.ARMOR, Part.HORN:
					color = look.armor[2] if lit > 1.0 else (look.armor[1] if lit > 0.25 else look.armor[0])
				Part.TIP:
					color = look.horn_tip if lit > 0.0 else look.horn_tip.darkened(0.35)
				Part.LEG:
					color = look.leg.lightened(0.25) if lit > 0.8 else (look.leg if lit > -0.1 else look.leg.darkened(0.4))
				Part.BELLY:
					color = look.belly[1] if lit > 0.1 else look.belly[0]
				Part.BELLY_LINE:
					color = look.belly[0].darkened(0.2)
				Part.WING:
					color = look.wing if lit > 0.0 else look.wing.darkened(0.2)
				Part.VEIN:
					color = Color(look.wing.darkened(0.45), minf(look.wing.a + 0.25, 1.0))
				Part.EYE:
					color = look.eye if lit < 0.9 else look.eye.lightened(0.6)
			image.set_pixel(x, y, color)
	return image
