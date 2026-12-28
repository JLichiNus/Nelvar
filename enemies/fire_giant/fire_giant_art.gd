class_name NelvarFireGiantArt
extends RefCounted
## The Fire Giant's pixel art (NelvarFireGiant): every pose in DIRECTIONS directions, seen
## from above and in front (ELEVATION, lower than the beetle's: it is tall). Two images a pose
## and direction: the rock (texture()) and its seams' mask (mask(): R seam, G height up the
## body, B the core in its chest), which fire_giant.gdshader lights by its heat, so nothing is
## painted again when the heat changes. Its colours are the scene's exports, taken into a
## Look. Images are NelvarFireGiant.CANVAS texels, its feet at PIVOT.
##
## The giant is a small 3D model in its own coords (x forward, y to its right, z up, in
## texels, scaled by SCALE): blocks for the chest, belly, pelvis, neck, head and brow,
## shoulders, fists (knuckles and a thumb) and feet, round cones for the arms and legs. A
## block is an ellipsoid cut by a box a little smaller (Rig.block: flat faces, rounded edges).
## A pose moves the joints; `heap` lets the whole body fall apart into a pile on the ground
## (its lair, waking, its death). Each texel is the nearest part under it (a ray per texel),
## lit by its normal; where two blocks meet the texel is a seam (also where one sits a little
## in front of the other: only a big step in depth is outlined), and thin cracks run over each
## block: a crack is where a wave over the block changes its sign between neighbouring
## texels, so it is an unbroken line.
##
## Nine directions are painted, from straight up the screen through right to straight down;
## the other seven are their mirrors (direction_of()). warm() paints the whole set on one
## worker thread while the giant lies in its lair; a texture asked for before it is painted
## is painted then.

const Pose := NelvarFireGiant.Pose
const PAINTED := 9
const ELEVATION := 0.55
const LIGHT := Vector3(-0.45, -0.6, 0.66)
const EDGE_DEPTH := 3.0
## A step in depth up to this between two parts is a glowing seam, not an outline.
const SEAM_DEPTH := 9.0
## Model texels to art texels.
const SCALE := 1.2
## The model's height (unscaled), for the mask's height.
const HEIGHT := 66.0
const BOULDER_CANVAS := Vector2i(28, 28)
## How much of an ellipsoid a block keeps: the box that cuts it, in its radii.
const SQUARE := 0.8
## The cracks over a block run this much sparser than over a round boulder.
const BLOCK_CRACKS := 0.5

enum Kind { NONE, ROCK, CHEST }

## Per pose: [drop, pitch, legs, arms, heap, held boulder]. legs: 0 stand, 1/2 step, 3 kneel,
## 4 crouch, 5 tucked (air), 6 wide (landed), 7 walking (MOTION). arms: see _arms().
const LOOKS := {
	Pose.HEAP_0: [0.0, 0.0, 0, 0, 1.0, false],
	Pose.HEAP_1: [0.0, 0.0, 0, 0, 0.94, false],
	Pose.RISE_HALF: [10.0, 0.25, 3, 6, 0.45, false],
	Pose.SCOOP: [10.0, 0.3, 3, 7, 0.35, false],
	Pose.WAKE_0: [0.0, 0.0, 0, 0, 0.72, false],
	Pose.WAKE_1: [4.0, 0.2, 4, 11, 0.42, false],
	Pose.WAKE_2: [2.0, 0.1, 0, 0, 0.14, false],
	Pose.STAND: [0.0, 0.05, 0, 0, 0.0, false],
	Pose.STAND_1: [0.0, 0.05, 0, 0, 0.0, false],
	Pose.STAND_2: [0.0, 0.04, 0, 0, 0.0, false],
	Pose.WALK_0: [1.0, 0.08, 7, 18, 0.0, false],
	Pose.WALK_1: [3.0, 0.12, 7, 18, 0.0, false],
	Pose.WALK_2: [0.5, 0.1, 7, 18, 0.0, false],
	Pose.WALK_3: [-0.5, 0.08, 7, 18, 0.0, false],
	Pose.WALK_4: [1.0, 0.08, 7, 18, 0.0, false],
	Pose.WALK_5: [3.0, 0.12, 7, 18, 0.0, false],
	Pose.WALK_6: [0.5, 0.1, 7, 18, 0.0, false],
	Pose.WALK_7: [-0.5, 0.08, 7, 18, 0.0, false],
	Pose.FISTS_UP: [-1.0, -0.1, 0, 3, 0.0, false],
	Pose.FISTS_DOWN_0: [6.0, 0.45, 6, 4, 0.0, false],
	Pose.FISTS_DOWN_1: [7.0, 0.5, 6, 5, 0.0, false],
	Pose.WAVE_BACK: [2.0, -0.05, 0, 8, 0.0, false],
	Pose.WAVE_SWEEP: [5.0, 0.35, 6, 9, 0.0, false],
	Pose.THROW_UP: [0.0, -0.12, 0, 10, 0.0, true],
	Pose.THROW: [2.0, 0.25, 1, 12, 0.0, false],
	Pose.PULL: [1.0, -0.1, 0, 13, 0.0, false],
	Pose.STAGGER: [1.0, -0.25, 6, 11, 0.0, false],
	Pose.ERUPT: [6.0, 0.4, 6, 4, 0.0, false],
	Pose.CROUCH: [8.0, 0.3, 4, 15, 0.0, false],
	Pose.AIR: [0.0, 0.0, 5, 16, 0.0, false],
	Pose.LAND: [7.0, 0.35, 6, 17, 0.0, false],
	Pose.DEATH_0: [9.0, 0.35, 3, 6, 0.0, false],
	Pose.DEATH_1: [8.0, 0.5, 3, 6, 0.55, false],
	Pose.DEATH_2: [0.0, 0.0, 0, 0, 1.15, false],
}
## The walk's and the breath's poses (legs 7, arms 18): [right foot forward, its lift, left
## foot forward, its lift, the right arm's swing (+ forward, the left one swings back), the
## roll onto the foot it stands on (+ the right), the pelvis's shift that way, the breath
## (the chest and shoulders up)]. A step is four frames: the contact (the front foot just
## down, the back one on its toes), the body sinking onto it, the back leg passing high, then
## reaching forward; the second step is the first one's mirror.
const MOTION := {
	Pose.STAND_1: [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.9],
	Pose.STAND_2: [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.8],
	Pose.WALK_0: [8.0, 0.0, -8.0, 1.5, -1.0, 0.0, 0.0, 0.0],
	Pose.WALK_1: [4.0, 0.0, -9.0, 3.5, -0.6, 0.07, 1.5, -0.6],
	Pose.WALK_2: [0.0, 0.0, -1.0, 8.0, 0.0, 0.06, 2.0, 0.0],
	Pose.WALK_3: [-4.0, 0.5, 6.0, 4.5, 0.6, 0.03, 1.0, 0.6],
	Pose.WALK_4: [-8.0, 1.5, 8.0, 0.0, 1.0, 0.0, 0.0, 0.0],
	Pose.WALK_5: [-9.0, 3.5, 4.0, 0.0, 0.6, -0.07, -1.5, -0.6],
	Pose.WALK_6: [-1.0, 8.0, 0.0, 0.0, 0.0, -0.06, -2.0, 0.0],
	Pose.WALK_7: [6.0, 4.5, -4.0, 0.5, -0.6, -0.03, -1.0, 0.6],
}
## The leg's two bones (unscaled texels): the knee bends forward when the foot is nearer the
## hip than both of them end to end.
const THIGH := 8.0
const SHIN := 8.0

static var _images := {}
static var _masks := {}
static var _textures := {}
static var _mask_textures := {}
static var _mutex := Mutex.new()
static var _warm_task := -1
static var _stop := false


class Look:
	var outline := Color.BLACK
	var rock := PackedColorArray()
	var seam_hot := Color.ORANGE
	var seam_bright := Color.YELLOW
	var seam_cool := Color.GRAY
	var key := ""


class Rig:
	var centers := PackedVector3Array()
	var axes: Array[Basis] = []
	var ids := PackedInt32Array()
	var kinds := PackedInt32Array()
	## Per ellipsoid: the box cutting it, in its radii (1: none, a plain ellipsoid).
	var squares := PackedFloat32Array()
	var from := PackedVector3Array()
	var to := PackedVector3Array()
	var radius_from := PackedFloat32Array()
	var radius_to := PackedFloat32Array()
	var cone_ids := PackedInt32Array()
	var next_id := 1

	func ellipsoid(center: Vector3, radii: Vector3, kind := Kind.ROCK, turn := Basis.IDENTITY, square := 1.0) -> int:
		centers.append(center)
		axes.append(turn * Basis.from_scale(radii))
		ids.append(next_id)
		kinds.append(kind)
		squares.append(square)
		next_id += 1
		return next_id - 1

	## An ellipsoid cut by a box SQUARE of its size: flat faces, rounded edges.
	func block(center: Vector3, radii: Vector3, turn := Basis.IDENTITY, kind := Kind.ROCK) -> int:
		return ellipsoid(center, radii, kind, turn, SQUARE)

	func cone(a: Vector3, b: Vector3, ra: float, rb: float) -> void:
		from.append(a)
		to.append(b)
		radius_from.append(ra)
		radius_to.append(rb)
		cone_ids.append(next_id)
		next_id += 1


static func look_of(g: NelvarFireGiant) -> Look:
	var look := Look.new()
	look.outline = g.outline_color
	look.rock = PackedColorArray([g.rock_dark, g.rock_color, g.rock_light, g.rock_ash])
	look.seam_hot = g.seam_hot
	look.seam_bright = g.seam_bright
	look.seam_cool = g.seam_cool
	look.key = "%s" % [[look.outline, look.rock, look.seam_hot, look.seam_bright, look.seam_cool]]
	return look


## The rock of `pose` in painted direction `painted` (0..PAINTED-1).
static func texture(look: Look, pose: int, painted: int) -> ImageTexture:
	var key := "%s|%d|%d" % [look.key, pose, painted]
	if not _textures.has(key):
		_ensure(look, pose, painted)
		_mutex.lock()
		var image: Image = _images[key]
		_mutex.unlock()
		_textures[key] = ImageTexture.create_from_image(image)
	return _textures[key]


## The seams' mask of the same.
static func mask(look: Look, pose: int, painted: int) -> ImageTexture:
	var key := "%s|%d|%d" % [look.key, pose, painted]
	if not _mask_textures.has(key):
		_ensure(look, pose, painted)
		_mutex.lock()
		var image: Image = _masks[key]
		_mutex.unlock()
		_mask_textures[key] = ImageTexture.create_from_image(image)
	return _mask_textures[key]


## A thrown boulder, its seams burning (`hot`) or grey.
static func boulder_texture(look: Look, hot: bool) -> ImageTexture:
	var key := "%s|boulder|%s" % [look.key, hot]
	if not _textures.has(key):
		_textures[key] = ImageTexture.create_from_image(paint_boulder(look, hot))
	return _textures[key]


static func _ensure(look: Look, pose: int, painted: int) -> void:
	var key := "%s|%d|%d" % [look.key, pose, painted]
	_mutex.lock()
	var done := _images.has(key)
	_mutex.unlock()
	if done:
		return
	var made := paint(look, pose, painted)
	_mutex.lock()
	_images[key] = made[0]
	_masks[key] = made[1]
	_mutex.unlock()


## Paints every pose in every direction on one worker thread (once a look).
static func warm(look: Look) -> void:
	if _warm_task >= 0 and not WorkerThreadPool.is_task_completed(_warm_task):
		return
	if _warm_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_warm_task)
	_stop = false
	_warm_task = WorkerThreadPool.add_task(_warm_all.bind(look), false, "Fire giant art")


static func is_warming() -> bool:
	return _warm_task >= 0 and not WorkerThreadPool.is_task_completed(_warm_task)


static func stop_warming() -> void:
	if _warm_task < 0:
		return
	_stop = true
	WorkerThreadPool.wait_for_task_completion(_warm_task)
	_warm_task = -1


static func _warm_all(look: Look) -> void:
	# The lair's and the fight's first poses first.
	var order: Array[int] = [Pose.HEAP_0, Pose.HEAP_1, Pose.RISE_HALF, Pose.SCOOP, Pose.WAKE_0, Pose.WAKE_1,
		Pose.WAKE_2, Pose.STAND, Pose.STAND_1, Pose.STAND_2, Pose.WALK_0, Pose.WALK_1, Pose.WALK_2,
		Pose.WALK_3, Pose.WALK_4, Pose.WALK_5, Pose.WALK_6, Pose.WALK_7]
	for pose: int in LOOKS:
		if not order.has(pose):
			order.append(pose)
	for pose in order:
		for painted in PAINTED:
			if _stop:
				return
			_ensure(look, pose, painted)


## [painted, flipped] for a giant looking `angle` (screen radians, 0 right, + down).
static func direction_of(angle: float, directions: int) -> Array:
	var step := posmod(roundi(angle / (TAU / directions)), directions)
	var quarter := directions / 4
	var from_up := posmod(step + quarter, directions)
	if from_up <= directions / 2:
		return [from_up, false]
	return [directions - from_up, true]


static func heading_of(angle: float) -> float:
	return atan2(sin(angle) / sin(ELEVATION), cos(angle))


## [rock, mask] of a pose in a painted direction.
static func paint(look: Look, pose: int, painted: int) -> Array:
	var rig := Rig.new()
	_build(rig, LOOKS[pose], MOTION.get(pose, []))
	var screen := -PI * 0.5 + PI * painted / (PAINTED - 1)
	var turn := heading_of(screen)
	var basis := Basis(Vector3(cos(turn), sin(turn), 0.0), Vector3(-sin(turn), cos(turn), 0.0), Vector3(0.0, 0.0, 1.0))
	return _render(look, rig, basis, NelvarFireGiant.CANVAS, NelvarFireGiant.PIVOT)


static func paint_boulder(look: Look, hot: bool) -> Image:
	var rig := Rig.new()
	rig.ellipsoid(Vector3(0.0, 0.0, 0.0), Vector3(9.0, 9.5, 8.5))
	rig.ellipsoid(Vector3(3.0, -4.0, 4.0), Vector3(5.0, 5.0, 4.5))
	var made := _render(look, rig, Basis.IDENTITY, BOULDER_CANVAS, Vector2(BOULDER_CANVAS) * 0.5, 1.0)
	var image: Image = made[0]
	var seams: Image = made[1]
	for y in image.get_height():
		for x in image.get_width():
			var s := seams.get_pixel(x, y).r
			if s > 0.05 and image.get_pixel(x, y).a > 0.0:
				var c := look.seam_cool
				if hot:
					c = look.seam_bright if s > 0.9 and (x + y) % 3 == 0 else look.seam_hot
				image.set_pixel(x, y, c)
	return image


# --- the model --------------------------------------------------------------------

static func _pitch(angle: float) -> Basis:
	return Basis(Vector3(cos(angle), 0.0, sin(angle)), Vector3(0.0, 1.0, 0.0), Vector3(-sin(angle), 0.0, cos(angle)))


## A small stable jitter per part (the heap's spread).
static func _jitter(i: int, k: float) -> float:
	return sin(i * 12.9898 + k * 78.233) * 0.5


static func _build(rig: Rig, p: Array, motion: Array) -> void:
	var drop: float = p[0]
	var pitch: float = p[1]
	var legs: int = p[2]
	var arms: int = p[3]
	var heap: float = p[4]
	var held: bool = p[5]
	if motion.is_empty():
		motion = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var pelvis := Vector3(0.0, motion[6], 21.0 - drop)
	# The upper body leans round the pelvis (and rolls onto the foot it stands on); a breath
	# lifts it more the higher up it is, the shoulders most.
	var lean := _pitch(-pitch) * _turn(motion[5], 0.0)
	var breath: float = motion[7]
	var up := func(point: Vector3) -> Vector3:
		var lift := breath * clampf((point.z - 24.0) / 22.0, 0.0, 1.0)
		return pelvis + lean * (point + Vector3(0.0, 0.0, lift) - Vector3(0.0, 0.0, 21.0))
	if legs == 7:
		_walk_legs(rig, pelvis, motion)
	else:
		_legs(rig, legs, pelvis)
	rig.block(pelvis + Vector3(0.0, 0.0, 1.0), Vector3(10.0, 13.0, 7.0), lean)
	rig.block(up.call(Vector3(4.0, 0.0, 29.0)), Vector3(8.5, 12.0, 7.0), lean)
	rig.block(up.call(Vector3(1.0, 0.0, 41.0)), Vector3(12.5, 18.5, 13.5), lean, Kind.CHEST)
	# The head: on a short neck, above the shoulders, a brow jutting over its face.
	rig.ellipsoid(up.call(Vector3(3.0, 0.0, 53.0)), Vector3(4.5, 5.5, 4.5), Kind.ROCK, lean, 0.85)
	rig.ellipsoid(up.call(Vector3(6.5, 0.0, 59.5)), Vector3(7.0, 7.5, 7.5), Kind.ROCK, lean * _turn(0.0, 0.12), 0.78)
	rig.block(up.call(Vector3(11.8, 0.0, 62.3)), Vector3(2.6, 7.5, 2.0), lean * _turn(0.0, 0.25))
	for side in [-1.0, 1.0]:
		rig.block(up.call(Vector3(0.0, side * 21.0, 48.0)), Vector3(8.5, 8.0, 7.5), lean * _turn(side * 0.15, 0.0))
	_arms(rig, arms, up, held, motion[4], breath)
	if heap > 0.0:
		_fall_apart(rig, heap)


## Two short thick legs on block feet.
static func _legs(rig: Rig, legs: int, pelvis: Vector3) -> void:
	for side in [-1.0, 1.0]:
		var hip := pelvis + Vector3(0.0, side * 10.0, -3.0)
		var foot := Vector3(0.0, side * 12.0, 0.0)
		var knee := Vector3(2.0, side * 11.5, 0.0)
		var forward := 1.0 if (legs == 1) == (side > 0.0) else -1.0
		match legs:
			1, 2:
				foot.x = forward * 5.0
			3:
				# The right knee on the ground, the left foot planted ahead.
				if side > 0.0:
					foot = Vector3(-11.0, side * 11.0, 1.0)
					knee = Vector3(5.0, side * 11.5, 2.0)
				else:
					foot = Vector3(11.0, side * 13.0, 0.0)
					knee = Vector3(11.0, side * 13.0, 12.0)
			4:
				foot = Vector3(-1.0, side * 14.0, 0.0)
				knee = Vector3(9.0, side * 14.0, 9.0)
			5:
				foot = Vector3(-1.0, side * 11.0, 5.0)
				knee = Vector3(8.0, side * 12.0, 12.0)
			6:
				foot = Vector3(1.0, side * 16.0, 0.0)
				knee = Vector3(6.0, side * 15.0, 8.0)
		if legs != 3 and legs != 4 and legs != 5 and legs != 6:
			knee = (hip + foot) * 0.5 + Vector3(2.0, 0.0, 0.0)
		rig.cone(hip, knee, 6.5, 6.0)
		rig.cone(knee, foot + Vector3(0.0, 0.0, 3.0), 6.0, 5.0)
		rig.block(foot + Vector3(2.5, 0.0, 3.0), Vector3(7.5, 5.5, 3.8))


## The walking legs: each foot `motion` puts it (forward, lifted), the knee where the two
## bones meet, bent forward.
static func _walk_legs(rig: Rig, pelvis: Vector3, motion: Array) -> void:
	for side in [-1.0, 1.0]:
		var hip := pelvis + Vector3(0.0, side * 10.0, -3.0)
		var forward: float = motion[0] if side > 0.0 else motion[2]
		var lift: float = motion[1] if side > 0.0 else motion[3]
		var foot := Vector3(forward, side * 12.0, lift)
		var ankle := foot + Vector3(0.0, 0.0, 3.0)
		var reach := ankle - hip
		var length := reach.length()
		var knee := (hip + ankle) * 0.5
		if length < THIGH + SHIN:
			var along := reach / maxf(length, 0.001)
			var bend := Vector3(-along.z, 0.0, along.x).normalized()
			if bend.x < 0.0:
				bend = -bend
			knee += bend * sqrt(THIGH * THIGH - length * length * 0.25)
		rig.cone(hip, knee, 6.5, 6.0)
		rig.cone(knee, ankle, 6.0, 5.0)
		rig.block(foot + Vector3(2.5, 0.0, 3.0), Vector3(7.5, 5.5, 3.8))


## The arms: [elbow, fist] of the right arm (y > 0) and of the left one, by `arms`; arms 18
## swing by `swing` (the right one forward, the left one back). A `breath` lifts the fists.
static func _arms(rig: Rig, arms: int, up: Callable, held: bool, swing := 0.0, breath := 0.0) -> void:
	var down_r := [Vector3(2.0, 27.0, 34.0), Vector3(5.0, 28.0, 20.0 + breath * 0.6)]
	var swung := func(s: float) -> Array:
		return [Vector3(2.0 + s * 3.5, 27.0, 34.0), Vector3(5.0 + s * 10.0, 28.0 - absf(s), 20.0 + absf(s) * 4.0)]
	var sets := {
		0: [down_r, down_r],
		1: [[Vector3(5.0, 27.0, 34.0), Vector3(9.0, 28.0, 21.0)], [Vector3(-1.0, 27.0, 34.0), Vector3(-2.0, 28.0, 21.0)]],
		2: [[Vector3(-1.0, 27.0, 34.0), Vector3(-2.0, 28.0, 21.0)], [Vector3(5.0, 27.0, 34.0), Vector3(9.0, 28.0, 21.0)]],
		3: [[Vector3(2.0, 22.0, 62.0), Vector3(5.0, 11.0, 77.0)], [Vector3(2.0, 22.0, 62.0), Vector3(5.0, 11.0, 77.0)]],
		4: [[Vector3(13.0, 24.0, 26.0), Vector3(25.0, 14.0, 6.0)], [Vector3(13.0, 24.0, 26.0), Vector3(25.0, 14.0, 6.0)]],
		5: [[Vector3(13.0, 25.0, 25.0), Vector3(24.0, 15.0, 5.0)], [Vector3(12.0, 23.0, 27.0), Vector3(25.0, 13.0, 7.0)]],
		6: [[Vector3(8.0, 26.0, 26.0), Vector3(14.0, 22.0, 13.0)], [Vector3(7.0, 26.0, 28.0), Vector3(13.0, 22.0, 15.0)]],
		7: [[Vector3(13.0, 25.0, 20.0), Vector3(23.0, 22.0, 4.0)], [Vector3(7.0, 26.0, 28.0), Vector3(13.0, 22.0, 15.0)]],
		8: [[Vector3(-10.0, 27.0, 44.0), Vector3(-21.0, 26.0, 50.0)], [Vector3(6.0, 26.0, 34.0), Vector3(12.0, 24.0, 24.0)]],
		9: [[Vector3(12.0, 26.0, 24.0), Vector3(27.0, 16.0, 7.0)], [Vector3(-6.0, 27.0, 36.0), Vector3(-14.0, 30.0, 30.0)]],
		10: [[Vector3(-4.0, 25.0, 62.0), Vector3(-11.0, 18.0, 74.0)], [Vector3(10.0, 25.0, 38.0), Vector3(18.0, 22.0, 32.0)]],
		11: [[Vector3(-4.0, 30.0, 44.0), Vector3(-6.0, 37.0, 53.0)], [Vector3(-4.0, 30.0, 44.0), Vector3(-6.0, 37.0, 53.0)]],
		12: [[Vector3(15.0, 23.0, 48.0), Vector3(28.0, 17.0, 44.0)], [Vector3(-4.0, 27.0, 36.0), Vector3(-10.0, 29.0, 26.0)]],
		13: [[Vector3(14.0, 25.0, 40.0), Vector3(25.0, 18.0, 38.0)], [Vector3(14.0, 25.0, 40.0), Vector3(25.0, 18.0, 38.0)]],
		15: [[Vector3(-8.0, 26.0, 28.0), Vector3(-15.0, 26.0, 17.0)], [Vector3(-8.0, 26.0, 28.0), Vector3(-15.0, 26.0, 17.0)]],
		16: [[Vector3(0.0, 29.0, 53.0), Vector3(3.0, 33.0, 66.0)], [Vector3(0.0, 29.0, 53.0), Vector3(3.0, 33.0, 66.0)]],
		17: [[Vector3(7.0, 28.0, 21.0), Vector3(11.0, 30.0, 4.0)], [Vector3(7.0, 28.0, 21.0), Vector3(11.0, 30.0, 4.0)]],
		18: [swung.call(swing), swung.call(-swing)],
	}
	var pair: Array = sets.get(arms, sets[0])
	for side in [1.0, -1.0]:
		var joints: Array = pair[0] if side > 0.0 else pair[1]
		var flip := Vector3(1.0, side, 1.0)
		var shoulder: Vector3 = up.call(Vector3(0.0, side * 23.0, 46.0))
		var elbow: Vector3 = (joints[0] as Vector3) * flip
		var fist: Vector3 = (joints[1] as Vector3) * flip
		# Raised joints lean with the body; fists on the ground stay where they are put.
		if elbow.z > 30.0:
			elbow = up.call(elbow)
		if fist.z > 12.0:
			fist = up.call(fist)
		rig.cone(shoulder, elbow, 6.0, 5.0)
		rig.cone(elbow, fist, 5.0, 5.5)
		_fist(rig, fist, side, (fist - elbow).normalized())
		if held and side > 0.0:
			rig.ellipsoid(fist + Vector3(0.0, -4.0, 7.0), Vector3(6.5, 6.5, 6.0))


## A fist at `at`, its forearm along `along`: a block, a row of four knuckles on its striking
## face (between the forearm and forward), a thumb on its inner side.
static func _fist(rig: Rig, at: Vector3, side: float, along: Vector3) -> void:
	var face := (along + Vector3(0.9, 0.0, 0.0)).normalized()
	var across := Vector3(0.0, 0.0, 1.0).cross(face)
	if across.length() < 0.2:
		across = Vector3(0.0, 1.0, 0.0)
	across = across.normalized()
	var third := face.cross(across).normalized()
	var turn := Basis(face, across, third)
	rig.ellipsoid(at, Vector3(7.0, 7.0, 7.0), Kind.ROCK, turn, 0.78)
	for o: float in [-3.9, -1.3, 1.3, 3.9]:
		rig.block(at + face * 5.0 + across * o + third * 1.8, Vector3(2.4, 1.6, 2.6), turn)
	rig.block(at + face * 2.5 - across * side * 5.8 - third * 1.5, Vector3(3.2, 2.2, 2.4), turn)


## A turn about the forward axis (`roll`, the right side down) and then the right one (`tip`,
## the front down).
static func _turn(roll: float, tip: float) -> Basis:
	return Basis.from_euler(Vector3(roll, tip, 0.0))


## The body falls apart into a pile (`heap` 1; 0 standing): every part sinks toward the
## ground and spreads out, the big ones on top of the small.
static func _fall_apart(rig: Rig, heap: float) -> void:
	for i in rig.centers.size():
		var c := rig.centers[i]
		var radius_z := rig.axes[i].z.length()
		var pile := Vector3(c.x * 0.8 + _jitter(i, 1.0) * 6.0, c.y * 1.25 + _jitter(i, 2.0) * 5.0,
			radius_z * 0.85 + c.z * 0.16)
		rig.centers[i] = c.lerp(pile, heap)
	for i in rig.from.size():
		var a := rig.from[i]
		var b := rig.to[i]
		rig.from[i] = a.lerp(Vector3(a.x * 0.8, a.y * 1.3, rig.radius_from[i] + a.z * 0.12), heap)
		rig.to[i] = b.lerp(Vector3(b.x * 0.8 + _jitter(i, 3.0) * 4.0, b.y * 1.3, rig.radius_to[i] + b.z * 0.12), heap)


# --- drawing ----------------------------------------------------------------------

static func _render(look: Look, rig: Rig, turn: Basis, size: Vector2i, pivot: Vector2, scale := SCALE) -> Array:
	var count := size.x * size.y
	var depth := PackedFloat32Array()
	depth.resize(count)
	depth.fill(-INF)
	var ids := PackedInt32Array()
	ids.resize(count)
	var kinds := PackedInt32Array()
	kinds.resize(count)
	var lights := PackedFloat32Array()
	lights.resize(count)
	var ups := PackedFloat32Array()
	ups.resize(count)
	var heights := PackedFloat32Array()
	heights.resize(count)
	## The side of the crack wave (boulders) or the stone of the stack (limbs); a crack runs
	## between neighbours of one part that differ; -1: none.
	var cells := PackedInt32Array()
	cells.resize(count)
	cells.fill(-1)
	var cores := PackedByteArray()
	cores.resize(count)
	var light := LIGHT.normalized()
	var half := (light + Vector3(0.0, 0.0, 1.0)).normalized()
	var s := sin(ELEVATION)
	var c := cos(ELEVATION)
	var view := Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, s, c), Vector3(0.0, -c, s)) * turn * Basis.from_scale(Vector3.ONE * scale)
	var back := view.inverse()
	var to_model := (Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, s, c), Vector3(0.0, -c, s)) * turn).inverse()
	for i in rig.ids.size():
		var center := view * rig.centers[i]
		var m := view * rig.axes[i]
		var inv := m.inverse()
		var along := inv * Vector3(0.0, 0.0, 1.0)
		var qa := along.dot(along)
		var reach := maxf(m.x.length(), maxf(m.y.length(), m.z.length()))
		var lo := (Vector2(center.x, center.y) - Vector2.ONE * reach + pivot).floor()
		var hi := (Vector2(center.x, center.y) + Vector2.ONE * reach + pivot).ceil()
		var id := rig.ids[i]
		var kind := rig.kinds[i]
		var square := rig.squares[i]
		var trf := inv.transposed()
		var chest := kind == Kind.CHEST
		for y in range(maxi(0, int(lo.y)), mini(size.y, int(hi.y) + 1)):
			for x in range(maxi(0, int(lo.x)), mini(size.x, int(hi.x) + 1)):
				var at := Vector3(x + 0.5 - pivot.x, y + 0.5 - pivot.y, 0.0) - center
				var u0 := inv * at
				var qb := 2.0 * u0.dot(along)
				var qc := u0.dot(u0) - 1.0
				var disc := qb * qb - 4.0 * qa * qc
				if disc < 0.0:
					continue
				var root := sqrt(disc)
				var t := (-qb + root) / (2.0 * qa)
				# A block: the ray leaves it where it leaves the ellipsoid or the box, the nearer.
				var face := -1
				if square < 1.0:
					var enter := (-qb - root) / (2.0 * qa)
					var miss := false
					for ax in 3:
						if absf(along[ax]) < 0.000001:
							if absf(u0[ax]) > square:
								miss = true
								break
							continue
						var t1 := (-square - u0[ax]) / along[ax]
						var t2 := (square - u0[ax]) / along[ax]
						enter = maxf(enter, minf(t1, t2))
						if maxf(t1, t2) < t:
							t = maxf(t1, t2)
							face = ax
					if miss or enter > t:
						continue
				var z := center.z + t
				var k := y * size.x + x
				if z <= depth[k]:
					continue
				var u := u0 + along * t
				var surface := u
				if face >= 0:
					surface = Vector3.ZERO
					surface[face] = signf(u[face])
				var normal := (trf * surface).normalized()
				depth[k] = z
				ids[k] = id
				kinds[k] = kind
				var lit := normal.dot(light)
				lights[k] = lit + (0.5 if pow(maxf(normal.dot(half), 0.0), 16.0) > 0.5 else 0.0)
				ups[k] = (to_model * normal).normalized().z
				var model := back * Vector3(x + 0.5 - pivot.x, y + 0.5 - pivot.y, z)
				heights[k] = clampf(model.z / HEIGHT, 0.0, 1.0)
				# Thin cracks over the boulder, glowing like the seams.
				var w := u * (BLOCK_CRACKS if square < 1.0 else 1.0)
				var wave := sin(w.x * 5.3 + w.y * 3.1 + id * 1.7) * 0.6 + sin(w.y * 4.7 - w.z * 5.9 + id * 2.3) * 0.4
				cells[k] = 1 if wave > 0.0 else 0
				# The chest's split, where the core shows in the second phase.
				var core := 0
				if chest:
					var local := rig.axes[i].inverse() * (back * Vector3(x + 0.5 - pivot.x, y + 0.5 - pivot.y, z) - rig.centers[i])
					if local.x > 0.45 and absf(local.y) < 0.24 and local.z > -0.55 and local.z < 0.6:
						core = 2 if absf(local.y) < 0.07 + 0.05 * sin(local.z * 9.0) else 1
				cores[k] = core
	for i in rig.cone_ids.size():
		var a3 := view * rig.from[i]
		var b3 := view * rig.to[i]
		var a := Vector2(a3.x, a3.y)
		var b := Vector2(b3.x, b3.y)
		var ra := rig.radius_from[i] * scale
		var rb := rig.radius_to[i] * scale
		var reach := maxf(ra, rb)
		var lo := (a.min(b) - Vector2.ONE * reach + pivot).floor()
		var hi := (a.max(b) + Vector2.ONE * reach + pivot).ceil()
		var axis := b - a
		var axis_length := axis.length_squared()
		var id := rig.cone_ids[i]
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
				ids[k] = id
				kinds[k] = Kind.ROCK
				var normal := Vector3(off.x, off.y, rise) / maxf(r, 0.001)
				lights[k] = normal.dot(light) + (0.5 if pow(maxf(normal.dot(half), 0.0), 14.0) > 0.5 else 0.0)
				ups[k] = (to_model * normal).normalized().z
				var model := back * Vector3(at.x, at.y, z)
				heights[k] = clampf(model.z / HEIGHT, 0.0, 1.0)
				# Bands of seams round the limb, as if built of stacked stones.
				cells[k] = int(t * 3.0 + 0.15)
				cores[k] = 0
	return _colour(look, size, depth, ids, kinds, lights, ups, heights, cells, cores)


static func _colour(look: Look, size: Vector2i, depth: PackedFloat32Array, ids: PackedInt32Array,
		_kinds: PackedInt32Array, lights: PackedFloat32Array, ups: PackedFloat32Array,
		heights: PackedFloat32Array, cells: PackedInt32Array, cores: PackedByteArray) -> Array:
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var seams := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			var k := y * size.x + x
			var id := ids[k]
			var line := false
			var seam := false
			var crack := false
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n := Vector2i(x, y) + step
				if n.x < 0 or n.y < 0 or n.x >= size.x or n.y >= size.y:
					continue
				var j := n.y * size.x + n.x
				if ids[j] == 0:
					continue
				var step_up := depth[j] - depth[k]
				if id == 0 or step_up > SEAM_DEPTH:
					line = true
					break
				if ids[j] != id and (step_up > EDGE_DEPTH or (ids[j] < id and absf(step_up) <= EDGE_DEPTH)):
					seam = true
				elif ids[j] == id and cells[j] >= 0 and cells[k] > cells[j]:
					crack = true
			if line:
				image.set_pixel(x, y, look.outline)
				seams.set_pixel(x, y, Color(0.0, heights[k] if id != 0 else 0.0, 0.0, 1.0))
				continue
			if id == 0:
				continue
			var lit := lights[k]
			var color: Color
			if ups[k] > 0.8 and lit > 0.35:
				color = look.rock[3]
			elif lit > 0.8:
				color = look.rock[2]
			elif lit > 0.1:
				color = look.rock[1]
			else:
				color = look.rock[0]
			var glow := 0.0
			if seam:
				color = look.rock[0].darkened(0.3)
				glow = 1.0
			elif crack:
				color = look.rock[0]
				glow = 0.7
			var core := 0.0
			if cores[k] > 0:
				core = 1.0
				if cores[k] == 2:
					color = look.rock[0].darkened(0.4)
					glow = maxf(glow, 0.9)
			image.set_pixel(x, y, color)
			seams.set_pixel(x, y, Color(glow, heights[k], core, 1.0))
	return [image, seams]
