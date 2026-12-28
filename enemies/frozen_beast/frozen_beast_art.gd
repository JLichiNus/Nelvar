class_name NelvarFrozenBeastArt
extends RefCounted
## The Frozen Beast's pixel art (NelvarFrozenBeast): every pose in DIRECTIONS directions, seen
## from above and in front (ELEVATION). Its colours are the scene's exports, taken into a Look;
## the images of a look, pose and direction are kept for every beast. Images are
## NelvarFrozenBeast.CANVAS texels, the body's ground middle at PIVOT.
##
## The beast is a small 3D model in its own coords (x forward, y to its right, z up, texels):
## a bison's high hump over a long low body, a low head with horns out to the sides and up,
## a mole's shovel paws with long dark claws in front, white fur. A pose pitches it (up on its
## hind legs), rolls it (onto its side), lifts or sinks it (into the water, the floor: what is
## under the ground line is not drawn) and moves its legs. The model is turned to the way it
## looks and drawn into a depth buffer by casting a ray per texel at each part, lit by the
## part's normal; the outline goes round it (thick, so the white beast does not melt into the
## ice) and between two parts where one passes well in front of the other, but not between
## the trunk's own (TORSO): hump, trunk and rump read as one body, not as balls.
##
## Its three slabs of ice (the hump, the left and the right shoulder) are drawn into images
## of their own over the body, in the same depth: the beast shows each as a sprite and hides
## the one knocked off, so no pose is painted again. A slab is cut in facets (its normal
## rounded) to read as ice, not as a ball.
##
## Nine directions are painted, from straight up through right to straight down; the other
## seven are their mirrors (direction_of()). warm() paints the set on one worker thread while
## the beast sleeps in its wall, the pose in the wall first.

const Pose := NelvarFrozenBeast.Pose
const PAINTED := 9
const SLABS := 3
const ELEVATION := 0.95
const LIGHT := Vector3(-0.45, -0.65, 0.61)
const EDGE_DEPTH := 2.6
## The pivot the body pitches round (its hind hips) and the one it rolls round (its middle).
const PITCH_PIVOT := Vector3(-16.0, 0.0, 10.0)
const ROLL_PIVOT := Vector3(-4.0, 0.0, 17.0)
## Where the slabs sit on the body (model coords) and their radii.
const SLAB_CENTERS: Array[Vector3] = [Vector3(7.0, 0.0, 27.5), Vector3(12.0, -12.5, 22.5), Vector3(12.0, 12.5, 22.5)]
const SLAB_RADII: Array[Vector3] = [Vector3(8.0, 7.0, 4.2), Vector3(6.5, 3.6, 5.8), Vector3(6.5, 3.6, 5.8)]
const EYES: Array[Vector3] = [Vector3(11.0, -5.2, 1.2), Vector3(11.0, 5.2, 1.2)]
## Rig slot of the trunk's parts: no outline between them.
const TORSO := -2

enum Part { NONE, FUR, STRAND, BELLY, HORN, TIP, CLAW, NOSE, EYE, SLAB }
## Leg modes (LOOKS[pose][2]).
enum Legs { GROUND, BRACE, REARED, SWIPE_L, SWIPE_R, SPLAY, SWIM, CLIMB, DIG, TUCKED, STIFF, DANGLE, SKID,
	GALLOP }
## The gallop (Legs.GALLOP, gait 0..GAIT_FRAMES-1): the share of a stride a foot is down, where
## each foot is in the stride (the hind left leads, the front pair half a stride after, the
## right foot of a pair a little after the left), how far a foot reaches fore and back of
## where it stands and how high it lifts (texels; front, hind).
const STANCE := 0.45
const GAIT_LEAD := 0.15
const GAIT_REACH: Array[float] = [10.0, 9.0]
const GAIT_LIFT: Array[float] = [6.5, 5.0]

## Per pose: pitch (+ nose up, round the hind hips), head (+ up), legs (Legs), gait (-1 stand,
## 0.., the frame of a cycle), roll (+ the right side down), lift (texels up), sink (texels into
## the water or the floor; what is under the ground line is cut off); then, if given, stretch
## (the trunk longer and lower, + out, - gathered), breath (0..1, the back and flanks swell) and
## tail (-1..1, to its left or right).
##
## The gallop's frames follow one stride (the feet as Legs.GALLOP puts them): the hind feet
## push the body up, nose first (0..1), it is highest and longest as they leave (2), comes
## down on the front feet nose down (3..4) and gathers its hind legs under it (5); the head
## lags behind the body.
const LOOKS := {
	Pose.STAND: [0.0, 0.0, Legs.GROUND, -1, 0.0, 0.0, 0.0],
	Pose.STAND_1: [0.008, 0.03, Legs.GROUND, -1, 0.0, 0.0, 0.0, 0.0, 0.5, 0.6],
	Pose.STAND_2: [0.012, 0.05, Legs.GROUND, -1, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0],
	Pose.STAND_3: [0.006, 0.025, Legs.GROUND, -1, 0.0, 0.0, 0.0, 0.0, 0.5, 0.2],
	Pose.FROZEN: [-0.05, -0.3, Legs.TUCKED, -1, 0.0, -6.0, 0.0],
	Pose.STIR: [0.06, 0.05, Legs.TUCKED, -1, 0.07, -5.0, 0.0],
	Pose.BURST: [0.28, 0.3, Legs.DANGLE, -1, 0.0, 6.0, 0.0],
	Pose.RUN_0: [-0.02, -0.06, Legs.GALLOP, 0, 0.0, 1.0, 0.0, -0.03, 0.0, -0.3],
	Pose.RUN_1: [0.03, -0.12, Legs.GALLOP, 1, 0.0, 2.5, 0.0, 0.03, 0.0, -0.3],
	Pose.RUN_2: [0.02, -0.1, Legs.GALLOP, 2, 0.0, 3.0, 0.0, 0.06, 0.0, 0.0],
	Pose.RUN_3: [-0.06, -0.02, Legs.GALLOP, 3, 0.0, 1.5, 0.0, 0.04, 0.0, 0.3],
	Pose.RUN_4: [-0.11, 0.02, Legs.GALLOP, 4, 0.0, 0.0, 0.0, -0.02, 0.0, 0.3],
	Pose.RUN_5: [-0.08, -0.03, Legs.GALLOP, 5, 0.0, 0.5, 0.0, -0.06, 0.0, 0.0],
	Pose.SLIP_0: [0.04, 0.12, Legs.SPLAY, 0, 0.09, -1.0, 0.0],
	Pose.SLIP_1: [0.04, 0.08, Legs.SPLAY, 1, -0.09, -1.0, 0.0],
	Pose.BRACE_0: [-0.16, -0.5, Legs.BRACE, 0, 0.0, -1.0, 0.0],
	Pose.BRACE_1: [-0.16, -0.46, Legs.BRACE, 1, 0.0, -1.0, 0.0],
	Pose.RAM_0: [-0.11, -0.45, Legs.GALLOP, 0, 0.0, 1.0, 0.0, -0.04, 0.0, -0.5],
	Pose.RAM_1: [-0.07, -0.49, Legs.GALLOP, 1, 0.0, 2.5, 0.0, 0.04, 0.0, -0.5],
	Pose.RAM_2: [-0.075, -0.47, Legs.GALLOP, 2, 0.0, 3.0, 0.0, 0.08, 0.0, 0.0],
	Pose.RAM_3: [-0.14, -0.42, Legs.GALLOP, 3, 0.0, 1.5, 0.0, 0.05, 0.0, 0.5],
	Pose.RAM_4: [-0.18, -0.4, Legs.GALLOP, 4, 0.0, 0.0, 0.0, -0.03, 0.0, 0.5],
	Pose.RAM_5: [-0.16, -0.43, Legs.GALLOP, 5, 0.0, 0.5, 0.0, -0.08, 0.0, 0.0],
	Pose.SKID: [0.14, -0.05, Legs.SKID, -1, 0.0, 0.0, 0.0],
	Pose.STUN_0: [-0.1, -0.6, Legs.SPLAY, -1, 0.1, -3.0, 0.0],
	Pose.STUN_1: [-0.1, -0.57, Legs.SPLAY, -1, 0.0, -3.5, 0.0, 0.0, 0.0, -0.5],
	Pose.STUN_2: [-0.1, -0.52, Legs.SPLAY, -1, -0.1, -3.0, 0.0],
	Pose.STUN_3: [-0.1, -0.57, Legs.SPLAY, -1, 0.0, -3.5, 0.0, 0.0, 0.0, 0.5],
	Pose.CLIMB_0: [0.45, 0.2, Legs.CLIMB, 0, 0.0, 0.0, 12.0],
	Pose.CLIMB_1: [0.4, 0.3, Legs.CLIMB, 1, 0.04, 0.0, 10.0],
	Pose.SWIM_0: [0.1, 0.3, Legs.SWIM, 0, 0.0, 0.0, 14.0],
	Pose.SWIM_1: [0.12, 0.26, Legs.SWIM, 1, 0.03, 0.0, 13.0],
	Pose.REAR: [0.85, 0.15, Legs.REARED, -1, 0.0, 0.0, 0.0],
	Pose.SWIPE_L: [0.7, 0.05, Legs.SWIPE_L, -1, 0.0, 0.0, 0.0],
	Pose.SWIPE_R: [0.7, 0.05, Legs.SWIPE_R, -1, 0.0, 0.0, 0.0],
	Pose.LOWER: [-0.1, -0.2, Legs.GROUND, -1, 0.0, -2.0, 0.0],
	Pose.SPIN: [0.0, 0.05, Legs.SPLAY, -1, 0.18, 0.0, 0.0],
	Pose.TOSSED: [0.3, 0.3, Legs.DANGLE, -1, 0.22, 0.0, 0.0],
	Pose.ROAR: [0.9, 0.6, Legs.REARED, -1, 0.0, 0.0, 0.0],
	Pose.DIG_0: [-0.26, -0.5, Legs.DIG, 0, 0.0, -2.0, 0.0],
	Pose.DIG_1: [-0.3, -0.56, Legs.DIG, 1, 0.03, -2.0, 0.0],
	Pose.HALF: [0.2, 0.25, Legs.SWIM, -1, 0.0, 0.0, 16.0],
	Pose.DEATH_0: [0.0, -0.4, Legs.SPLAY, -1, 0.5, -2.0, 0.0],
	Pose.DEATH_1: [0.0, -0.3, Legs.STIFF, -1, 1.15, -1.0, 0.0],
	Pose.DEATH_2: [0.0, -0.2, Legs.STIFF, -1, PI * 0.5, -2.0, 0.0],
}

## Painted images ([body, slab 0, slab 1, slab 2]; warm() fills it on a thread), the textures.
static var _images := {}
static var _textures := {}
static var _mutex := Mutex.new()
static var _warm_task := -1
static var _stop := false


## The colours a beast is painted in, from its exports (warm() reads it on a thread).
class Look:
	var outline := Color.BLACK
	var fur := PackedColorArray()
	var belly := Color.WHITE
	var horn := Color.BLACK
	var horn_tip := Color.WHITE
	var claw := Color.BLACK
	var nose := Color.BLACK
	var eye := Color.WHITE
	var slab := PackedColorArray()
	var key := ""


class Rig:
	var centers := PackedVector3Array()
	var axes: Array[Basis] = []
	var parts := PackedInt32Array()
	## -1 for the body's parts, TORSO for the trunk's, the slot of a slab.
	var slots := PackedInt32Array()
	var from := PackedVector3Array()
	var to := PackedVector3Array()
	var radius_from := PackedFloat32Array()
	var radius_to := PackedFloat32Array()
	var cone_parts := PackedInt32Array()
	var xf := Transform3D.IDENTITY
	## Under this height (after the pose) nothing is drawn; -INF: all is.
	var clip := -INF

	func ellipsoid(center: Vector3, radii: Vector3, part: int, turn := Basis.IDENTITY, slot := -1) -> void:
		centers.append(xf * center)
		axes.append(xf.basis * turn * Basis.from_scale(radii))
		parts.append(part)
		slots.append(slot)

	func cone(a: Vector3, b: Vector3, ra: float, rb: float, part: int) -> void:
		from.append(xf * a)
		to.append(xf * b)
		radius_from.append(ra)
		radius_to.append(rb)
		cone_parts.append(part)


static func look_of(b: NelvarFrozenBeast) -> Look:
	var look := Look.new()
	look.outline = b.outline_color
	look.fur = PackedColorArray([b.fur_shade, b.fur_color, b.fur_light])
	look.belly = b.belly_color
	look.horn = b.horn_color
	look.horn_tip = b.horn_tip
	look.claw = b.claw_color
	look.nose = b.nose_color
	look.eye = b.eye_color
	look.slab = PackedColorArray([b.slab_dark, b.slab_color, b.slab_light])
	look.key = "%d|%s" % [b.pixel_size, [look.outline, look.fur, look.belly, look.horn, look.horn_tip,
		look.claw, look.nose, look.eye, look.slab]]
	return look


## The body's texture of `pose` in painted direction `painted` (0..PAINTED-1).
static func texture(look: Look, pose: int, painted: int) -> ImageTexture:
	return _texture(look, pose, painted, 0)


## Slab `slot`'s texture over that body (its pixels only, the rest clear).
static func slab_texture(look: Look, pose: int, painted: int, slot: int) -> ImageTexture:
	return _texture(look, pose, painted, 1 + slot)


static func _texture(look: Look, pose: int, painted: int, layer: int) -> ImageTexture:
	var key := "%s|%d|%d|%d" % [look.key, pose, painted, layer]
	if _textures.has(key):
		return _textures[key]
	var images := images_of(look, pose, painted)
	var made := ImageTexture.create_from_image(images[layer])
	_textures[key] = made
	return made


## [body, slab 0, slab 1, slab 2], painted now if warm() has not got to them.
static func images_of(look: Look, pose: int, painted: int) -> Array:
	var key := "%s|%d|%d" % [look.key, pose, painted]
	_mutex.lock()
	var images: Variant = _images.get(key)
	_mutex.unlock()
	if images == null:
		images = paint(look, pose, painted)
		_mutex.lock()
		_images[key] = images
		_mutex.unlock()
	return images


## Paints every pose in every direction on one worker thread (once a look), the pose in the
## wall first.
static func warm(look: Look) -> void:
	if _warm_task >= 0 and not WorkerThreadPool.is_task_completed(_warm_task):
		return
	if _warm_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_warm_task)
	_stop = false
	_warm_task = WorkerThreadPool.add_task(_warm_all.bind(look), false, "Frozen beast art")


static func is_warming() -> bool:
	return _warm_task >= 0 and not WorkerThreadPool.is_task_completed(_warm_task)


static func stop_warming() -> void:
	if _warm_task < 0:
		return
	_stop = true
	WorkerThreadPool.wait_for_task_completion(_warm_task)
	_warm_task = -1


static func _warm_all(look: Look) -> void:
	var order: Array[int] = [Pose.FROZEN, Pose.STIR, Pose.BURST, Pose.STAND, Pose.STAND_1, Pose.STAND_2,
		Pose.STAND_3, Pose.RUN_0, Pose.RUN_1, Pose.RUN_2, Pose.RUN_3, Pose.RUN_4, Pose.RUN_5]
	for pose: int in LOOKS:
		if not order.has(pose):
			order.append(pose)
	for pose in order:
		for painted in PAINTED:
			if _stop:
				return
			var key := "%s|%d|%d" % [look.key, pose, painted]
			_mutex.lock()
			var done := _images.has(key)
			_mutex.unlock()
			if done:
				continue
			var images := paint(look, pose, painted)
			_mutex.lock()
			_images[key] = images
			_mutex.unlock()


## [painted, flipped] for a beast looking `angle` (radians on the screen, 0 right, + down).
static func direction_of(angle: float, directions: int) -> Array:
	var step := posmod(roundi(angle / (TAU / directions)), directions)
	var quarter := directions / 4
	var from_up := posmod(step + quarter, directions)
	if from_up <= directions / 2:
		return [from_up, false]
	return [directions - from_up, true]


static func heading_of(angle: float) -> float:
	return atan2(sin(angle) / sin(ELEVATION), cos(angle))


static func paint(look: Look, pose: int, painted: int) -> Array:
	var rig := Rig.new()
	_build(rig, LOOKS[pose])
	return _render(look, rig, _turn(painted))


## Where the eyes are on the image of `pose` in `painted` (texels, on the canvas).
static func eye_points(pose: int, painted: int) -> PackedVector2Array:
	return _project(pose, painted, EYES, true)


## Where each slab's middle is on that image (texels, on the canvas).
static func slab_points(pose: int, painted: int) -> PackedVector2Array:
	return _project(pose, painted, SLAB_CENTERS, false)


static func _project(pose: int, painted: int, points: Array[Vector3], head: bool) -> PackedVector2Array:
	var p: Array = LOOKS[pose]
	var frame := _frame(p)
	if head:
		frame = frame * _head_frame(p[1])
	var view := _view() * _turn(painted)
	var result := PackedVector2Array()
	for point in points:
		var at := view * (frame * point)
		result.append(Vector2(at.x, at.y) + NelvarFrozenBeast.PIVOT)
	return result


static func _turn(painted: int) -> Basis:
	var screen := -PI * 0.5 + PI * painted / (PAINTED - 1)
	var turn := heading_of(screen)
	return Basis(Vector3(cos(turn), sin(turn), 0.0), Vector3(-sin(turn), cos(turn), 0.0), Vector3(0.0, 0.0, 1.0))


## Model (turned) -> view: x right, y down the screen, z toward the eye.
static func _view() -> Basis:
	var s := sin(ELEVATION)
	var c := cos(ELEVATION)
	return Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, s, c), Vector3(0.0, -c, s))


# --- the model --------------------------------------------------------------------

static func _pitch(angle: float) -> Basis:
	return Basis(Vector3(cos(angle), 0.0, sin(angle)), Vector3(0.0, 1.0, 0.0), Vector3(-sin(angle), 0.0, cos(angle)))


static func _roll(angle: float) -> Basis:
	return Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, cos(angle), -sin(angle)), Vector3(0.0, sin(angle), cos(angle)))


## The body's frame for a pose: pitched round its hind hips, rolled round its middle, lifted.
static func _frame(p: Array) -> Transform3D:
	var pitch: float = p[0]
	var roll: float = p[4]
	var lift: float = p[5] - p[6]
	return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, lift)) \
		* Transform3D(Basis.IDENTITY, ROLL_PIVOT) * Transform3D(_roll(roll), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -ROLL_PIVOT) \
		* Transform3D(Basis.IDENTITY, PITCH_PIVOT) * Transform3D(_pitch(pitch), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -PITCH_PIVOT)


static func _head_frame(head: float) -> Transform3D:
	return Transform3D(_pitch(head), Vector3(20.0, 0.0, 15.0))


static func _build(rig: Rig, p: Array) -> void:
	var legs: int = p[2]
	var gait: int = p[3]
	var sink: float = p[6]
	var frame := _frame(p)
	var stretch: float = p[7] if p.size() > 7 else 0.0
	var breath: float = p[8] if p.size() > 8 else 0.0
	var tail: float = p[9] if p.size() > 9 else 0.0
	rig.clip = 0.0 if sink > 0.0 else -INF
	rig.xf = frame
	# The body: a long low trunk, the bison's hump over the shoulders, the rump, the belly.
	# Stretched, the trunk is longer (out from its middle) and lower; breathing, it swells.
	var long := Vector3(1.0 + stretch, 1.0, 1.0 - stretch * 0.6)
	var swell := Vector3(0.0, 0.6, 0.8) * breath
	rig.ellipsoid(_along(Vector3(-4.0, 0.0, 17.0), stretch), Vector3(22.0, 14.5, 12.0) * long + swell, Part.FUR,
		Basis.IDENTITY, TORSO)
	rig.ellipsoid(_along(Vector3(7.0, 0.0, 21.0), stretch) + Vector3(0.0, 0.0, 0.5 * breath),
		Vector3(17.0, 12.5, 8.0) * long + swell, Part.FUR, Basis.IDENTITY, TORSO)
	rig.ellipsoid(_along(Vector3(-15.0, 0.0, 17.0), stretch), Vector3(13.0, 11.0, 8.0) * long + swell * 0.5,
		Part.FUR, Basis.IDENTITY, TORSO)
	rig.ellipsoid(_along(Vector3(-2.0, 0.0, 10.5), stretch), Vector3(18.0, 10.0, 5.0) * long, Part.BELLY)
	var tail_root := _along(Vector3(-28.0, 0.0, 20.0), stretch)
	rig.cone(tail_root, tail_root + Vector3(-4.0, tail * 3.5, -5.0 + absf(tail) * 1.5), 2.0, 1.0, Part.FUR)
	# The slabs of ice: the hump and both shoulders, riding the body as it swells and stretches.
	for slot in SLABS:
		var turn := Basis.IDENTITY if slot == 0 else Basis(Vector3(1.0, 0.0, 0.0), (1.0 if slot == 1 else -1.0) * 0.35)
		var rise := Vector3(0.0, 0.0, (1.3 if slot == 0 else 0.6) * breath)
		rig.ellipsoid(_along(SLAB_CENTERS[slot], stretch) + rise, SLAB_RADII[slot], Part.SLAB, turn, slot)
	# The head, low on its neck: muzzle, nose, beard, eyes, the horns out and up.
	rig.xf = frame * _head_frame(p[1])
	rig.ellipsoid(Vector3(6.0, 0.0, -2.0), Vector3(10.0, 9.0, 8.5), Part.FUR)
	rig.ellipsoid(Vector3(13.0, 0.0, -5.0), Vector3(5.5, 6.0, 5.0), Part.FUR)
	rig.ellipsoid(Vector3(17.5, 0.0, -5.5), Vector3(2.0, 3.4, 2.4), Part.NOSE)
	rig.ellipsoid(Vector3(4.0, 0.0, -8.5), Vector3(6.0, 6.0, 4.0), Part.FUR)
	for eye in EYES:
		rig.ellipsoid(eye, Vector3(1.5, 1.5, 1.5), Part.EYE)
	for side: float in [-1.0, 1.0]:
		rig.cone(Vector3(5.0, side * 6.0, 4.0), Vector3(6.0, side * 15.0, 6.5), 3.5, 2.6, Part.HORN)
		rig.cone(Vector3(6.0, side * 15.0, 6.5), Vector3(9.0, side * 18.0, 13.0), 2.6, 1.6, Part.HORN)
		rig.cone(Vector3(9.0, side * 18.0, 13.0), Vector3(12.0, side * 16.5, 18.0), 1.6, 0.6, Part.TIP)
	_legs(rig, frame, legs, gait)


## `point` on the trunk moved out from (or in to) the trunk's middle by `stretch`.
static func _along(point: Vector3, stretch: float) -> Vector3:
	return Vector3(-4.0 + (point.x + 4.0) * (1.0 + stretch), point.y, point.z)


## Four legs: the front ones thick, on shovel paws with three long claws each; the hind ones
## on small paws. A foot on the ground is placed in the world, a raised one in the body.
static func _legs(rig: Rig, frame: Transform3D, legs: int, gait: int) -> void:
	var g := maxi(gait, 0)
	var stride: Array[float] = [6.0, -1.0, -6.0]
	for front: bool in [true, false]:
		for side: float in [-1.0, 1.0]:
			var hip := Vector3(14.0, side * 9.0, 12.0) if front else Vector3(-17.0, side * 9.0, 12.0)
			var stand := Vector3(17.0, side * 11.0, 0.0) if front else Vector3(-18.0, side * 10.0, 0.0)
			var step := 0.0
			if gait >= 0:
				step = stride[(g + (0 if side < 0.0 else 1)) % 3] * (1.0 if front else -1.0)
			# Where the foot is, and whether in the world (true) or the body's frame.
			var foot := stand + Vector3(step, 0.0, 0.0)
			var world := true
			match legs:
				Legs.BRACE:
					if front:
						var scrape := side < 0.0 == (g == 0)
						foot = stand + (Vector3(-7.0, 0.0, 3.0) if scrape else Vector3(4.0, side * 2.0, 0.0))
					else:
						foot = stand + Vector3(-5.0, side * 2.0, 0.0)
				Legs.REARED:
					if front:
						foot = hip + Vector3(9.0, side * 3.0, -5.0)
						world = false
					else:
						foot = Vector3(-14.0, side * 10.0, 0.0)
				Legs.SWIPE_L, Legs.SWIPE_R:
					if front:
						var swing := (side < 0.0) == (legs == Legs.SWIPE_L)
						foot = hip + (Vector3(7.0, side * 15.0, 3.0) if swing else Vector3(9.0, side * 3.0, -5.0))
						world = false
					else:
						foot = Vector3(-14.0, side * 10.0, 0.0)
				Legs.SPLAY:
					foot = Vector3(19.0, side * 19.0, 0.0) if front else Vector3(-21.0, side * 18.0, 0.0)
				Legs.SKID:
					foot = Vector3(27.0, side * 12.0, 0.0) if front else Vector3(-13.0, side * 11.0, 0.0)
				Legs.SWIM:
					foot = hip + (Vector3(4.0 + 5.0 * (g if side < 0.0 else 1 - g), side * 2.0, -10.0) if front \
						else Vector3(-4.0, side * 2.0, -10.0))
					world = false
				Legs.CLIMB:
					foot = hip + (Vector3(12.0 + 3.0 * (g if side < 0.0 else 1 - g), side * 2.0, 1.0) if front \
						else Vector3(-2.0, side * 2.0, -10.0))
					world = false
				Legs.DIG:
					if front:
						var down := (side < 0.0) == (g == 0)
						foot = Vector3(25.0 if down else 20.0, side * 8.0, 0.0 if down else 4.0)
					else:
						foot = Vector3(-19.0, side * 11.0, 0.0)
				Legs.TUCKED:
					foot = hip + Vector3(-3.0 if front else 3.0, side * 1.5, -8.0)
					world = false
				Legs.STIFF:
					foot = hip + Vector3(2.0, side * 9.0, -5.0)
					world = false
				Legs.DANGLE:
					foot = hip + Vector3(1.0, side * 2.0, -11.0)
					world = false
				Legs.GALLOP:
					# Down: from its reach in front back under the body; up: swung forward in an arc.
					var lead := (0.5 if front else 0.0) + (0.0 if side < 0.0 else GAIT_LEAD)
					var at := fposmod(g / float(NelvarFrozenBeast.GAIT_FRAMES) + lead, 1.0)
					var reach: float = GAIT_REACH[0 if front else 1]
					if at < STANCE:
						foot = stand + Vector3(reach * (1.0 - 2.0 * at / STANCE), 0.0, 0.0)
					else:
						var u := (at - STANCE) / (1.0 - STANCE)
						var eased := u * u * (3.0 - 2.0 * u)
						foot = stand + Vector3(reach * (2.0 * eased - 1.0), 0.0, GAIT_LIFT[0 if front else 1] * sin(PI * u))
			var at_hip := frame * hip
			var at_foot := foot if world else frame * foot
			var mid := at_hip.lerp(at_foot, 0.5) + (frame.basis * Vector3(-1.5 if front else 1.5, side * 1.5, 0.0))
			rig.xf = Transform3D.IDENTITY
			rig.cone(at_hip, mid, 4.4 if front else 4.0, 3.8 if front else 3.3, Part.FUR)
			rig.cone(mid, at_foot, 3.8 if front else 3.3, 3.2 if front else 2.8, Part.FUR)
			# The paw lies along the body's way (or the leg's raised frame).
			var paw_basis := frame.basis if not world else Basis.IDENTITY
			if legs == Legs.SPLAY or legs == Legs.SKID or legs == Legs.DIG or legs == Legs.BRACE:
				paw_basis = Basis.IDENTITY
			if front:
				rig.xf = Transform3D(paw_basis, at_foot)
				rig.ellipsoid(Vector3(2.5, 0.0, 1.5), Vector3(5.5, 4.6, 2.3), Part.FUR)
				for k in 3:
					var across := (k - 1) * 2.2
					rig.cone(Vector3(6.0, across, 1.6), Vector3(12.0, across * 1.3, 0.4), 1.4, 0.4, Part.CLAW)
			else:
				rig.xf = Transform3D(paw_basis, at_foot)
				rig.ellipsoid(Vector3(1.0, 0.0, 1.2), Vector3(4.2, 3.5, 2.0), Part.FUR)
			rig.xf = frame


# --- drawing ----------------------------------------------------------------------

static func _render(look: Look, rig: Rig, turn: Basis) -> Array:
	var size := NelvarFrozenBeast.CANVAS
	var pivot := NelvarFrozenBeast.PIVOT
	var count := size.x * size.y
	var depth := PackedFloat32Array()
	depth.resize(count)
	depth.fill(-INF)
	var parts := PackedInt32Array()
	parts.resize(count)
	var lights := PackedFloat32Array()
	lights.resize(count)
	# 1 where the trunk's parts (TORSO) are in front.
	var torso := PackedByteArray()
	torso.resize(count)
	# The slabs on their own: depth, slot (-1 none), light.
	var slab_depth := PackedFloat32Array()
	slab_depth.resize(count)
	slab_depth.fill(-INF)
	var slab_slot := PackedInt32Array()
	slab_slot.resize(count)
	slab_slot.fill(-1)
	var slab_light := PackedFloat32Array()
	slab_light.resize(count)
	var light := LIGHT.normalized()
	var half := (light + Vector3(0.0, 0.0, 1.0)).normalized()
	var view := _view() * turn
	var back := view.inverse()
	var clip := rig.clip
	var clipping := clip > -INF
	# The body's parts first, the slabs after (they are tested against the body's depth).
	for pass_slabs: bool in [false, true]:
		for i in rig.parts.size():
			var part := rig.parts[i]
			if (part == Part.SLAB) != pass_slabs:
				continue
			var center := view * rig.centers[i]
			var m := view * rig.axes[i]
			var inv := m.inverse()
			var along := inv * Vector3(0.0, 0.0, 1.0)
			var qa := along.dot(along)
			var reach := maxf(rig.axes[i].x.length(), maxf(rig.axes[i].y.length(), rig.axes[i].z.length()))
			var lo := (Vector2(center.x, center.y) - Vector2.ONE * reach + pivot).floor()
			var hi := (Vector2(center.x, center.y) + Vector2.ONE * reach + pivot).ceil()
			var trf := inv.transposed()
			var slot := rig.slots[i]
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
					if clipping and (back * Vector3(x + 0.5 - pivot.x, y + 0.5 - pivot.y, z)).z < clip:
						continue
					var u := u0 + along * t
					var normal := (trf * u).normalized()
					if pass_slabs:
						if z <= depth[k] or z <= slab_depth[k]:
							continue
						# Facets: the normal rounded, so the slab reads as cut ice.
						var facet := (normal * 1.15 + Vector3(0.21, -0.13, 0.0)).round().normalized()
						slab_depth[k] = z
						slab_slot[k] = slot
						slab_light[k] = facet.dot(light) + (0.7 if normal.dot(half) > 0.93 else 0.0)
						continue
					if z <= depth[k]:
						continue
					depth[k] = z
					var shown := part
					if part == Part.FUR and absf(sin(u.x * 6.0 + u.y * 2.0) * sin(u.y * 7.0 - u.z * 3.0)) > 0.82 \
							and normal.dot(light) < 0.75:
						shown = Part.STRAND
					parts[k] = shown
					torso[k] = 1 if slot == TORSO else 0
					lights[k] = normal.dot(light) + (0.6 if pow(maxf(normal.dot(half), 0.0), 18.0) > 0.5 else 0.0)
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
				if clipping and (back * Vector3(at.x, at.y, z)).z < clip:
					continue
				depth[k] = z
				parts[k] = part
				torso[k] = 0
				var normal := Vector3(off.x, off.y, rise) / maxf(r, 0.001)
				lights[k] = normal.dot(light) + (0.6 if pow(maxf(normal.dot(half), 0.0), 14.0) > 0.5 else 0.0)
	# A slab a body part now passes in front of is hidden there.
	for k in count:
		if slab_slot[k] >= 0 and depth[k] >= slab_depth[k]:
			slab_slot[k] = -1
	var result: Array = [_colour(look, size, depth, parts, lights, torso)]
	for slot in SLABS:
		result.append(_colour_slab(look, size, slab_slot, slab_depth, slab_light, slot))
	return result


static func _colour(look: Look, size: Vector2i, depth: PackedFloat32Array, parts: PackedInt32Array,
		lights: PackedFloat32Array, torso: PackedByteArray) -> Image:
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var near: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
	var round_near: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1), Vector2i(0, 2)]
	for y in size.y:
		for x in size.x:
			var k := y * size.x + x
			var part := parts[k]
			var line := false
			for step in near:
				var n := Vector2i(x, y) + step
				if n.x < 0 or n.y < 0 or n.x >= size.x or n.y >= size.y:
					continue
				var j := n.y * size.x + n.x
				if parts[j] != Part.NONE and (part == Part.NONE or depth[j] > depth[k] + EDGE_DEPTH \
						and (torso[j] == 0 or torso[k] == 0)):
					line = true
					break
			# The outline outside is thick: the corners too, and a second texel under it.
			if not line and part == Part.NONE:
				for step in round_near:
					var n := Vector2i(x, y) - step if step.y == 2 else Vector2i(x, y) + step
					if n.x < 0 or n.y < 0 or n.x >= size.x or n.y >= size.y:
						continue
					if parts[n.y * size.x + n.x] != Part.NONE:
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
				Part.FUR:
					color = look.fur[2] if lit > 0.62 else (look.fur[1] if lit > 0.05 else look.fur[0])
					if lit < -0.45:
						color = look.fur[0].darkened(0.22)
				Part.STRAND:
					color = look.fur[1] if lit > 0.3 else look.fur[0].darkened(0.1)
				Part.BELLY:
					color = look.belly if lit > -0.1 else look.belly.darkened(0.28)
				Part.HORN:
					color = look.horn.lightened(0.3) if lit > 0.9 else (look.horn if lit > -0.2 else look.horn.darkened(0.4))
				Part.TIP:
					color = look.horn_tip if lit > 0.0 else look.horn_tip.darkened(0.3)
				Part.CLAW:
					color = look.claw.lightened(0.35) if lit > 0.9 else look.claw
				Part.NOSE:
					color = look.nose.lightened(0.4) if lit > 1.0 else look.nose
				Part.EYE:
					color = look.eye
			image.set_pixel(x, y, color)
	return image


static func _colour_slab(look: Look, size: Vector2i, slots: PackedInt32Array, depth: PackedFloat32Array,
		lights: PackedFloat32Array, slot: int) -> Image:
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var line_color := look.slab[0].darkened(0.45)
	for y in size.y:
		for x in size.x:
			var k := y * size.x + x
			if slots[k] == slot:
				var lit := lights[k]
				var color := look.slab[2] if lit > 0.95 else (look.slab[1].lightened(0.25) if lit > 0.5 \
					else (look.slab[1] if lit > 0.0 else look.slab[0]))
				if lit > 1.3:
					color = Color.WHITE
				image.set_pixel(x, y, color)
				continue
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n := Vector2i(x, y) + step
				if n.x < 0 or n.y < 0 or n.x >= size.x or n.y >= size.y:
					continue
				var j := n.y * size.x + n.x
				if slots[j] == slot and (slots[k] < 0 or depth[j] > depth[k]):
					image.set_pixel(x, y, line_color)
					break
	return image
