class_name NelvarSkyJellyArt
extends RefCounted
## The Sky Jelly's pixel art (NelvarSkyJelly): its dome in every pose, painted once a look and
## kept for every jelly; warm() paints them on a worker thread, a pose it has not got to yet
## is painted when it is asked for. The dome is round, so a pose has no directions: only its pulse and
## its state (Pose). Images are NelvarSkyJelly.CANVAS texels, the rim's middle at PIVOT.
##
## A dome is a flattened half-ellipsoid over its rim (an ellipse seen from a little above),
## a fringe of scallops under the rim: pale pink flesh, half see-through (FLESH_ALPHA), lit
## from the upper left, a thick dark pink outline so it reads over the clouds, dark folds of
## its mouth lobes showing through under it. Besides the body a pose has:
## - the pearl sheen (SHEEN_FRAMES images): a band of light over the top that runs across the
##   dome frame by frame, white, tinted between pearl_a and pearl_b by the jelly;
## - the cracks of phase 2 (its own image over the body).
## The gas bubbles are not painted: the jelly draws them where bubble_points() puts them.

const Pose := NelvarSkyJelly.Pose
const CANVAS := NelvarSkyJelly.CANVAS
const PIVOT := NelvarSkyJelly.PIVOT
const SHEEN_FRAMES := 6
const FLESH_ALPHA := 0.75
const LIGHT := Vector3(-0.5, -0.7, 0.55)

## Per pose: half-width, height of the dome over the rim, the rim's half-depth, the fringe's
## length (texels), how far the rim sits under PIVOT (a squeezed dome sags).
const SHAPES := {
	Pose.PULSE_0: [45.0, 40.0, 9.0, 7.0, 0.0],
	Pose.PULSE_1: [46.0, 38.0, 9.5, 6.0, 0.0],
	Pose.PULSE_2: [47.0, 35.0, 10.0, 5.0, 1.0],
	Pose.PULSE_3: [45.5, 39.0, 9.0, 7.0, 0.0],
	Pose.SQUEEZE_0: [41.0, 44.0, 8.0, 9.0, -1.0],
	Pose.SQUEEZE_1: [38.0, 47.0, 7.5, 10.0, -2.0],
	Pose.SPENT: [46.0, 26.0, 10.0, 4.0, 2.0],
	Pose.LOW: [49.0, 18.0, 12.0, 3.0, 4.0],
	Pose.SWELL_0: [47.0, 28.0, 10.5, 4.0, 2.0],
	Pose.SWELL_1: [46.0, 35.0, 9.5, 6.0, 1.0],
	Pose.DEATH_0: [48.0, 22.0, 11.0, 4.0, 3.0],
	Pose.DEATH_1: [50.0, 14.0, 12.0, 3.0, 5.0],
	Pose.DEATH_2: [51.0, 8.0, 13.0, 2.0, 7.0],
	Pose.DEATH_3: [51.0, 3.0, 13.0, 1.0, 9.0],
}
## Where the four bubbles sit on the dome: across (-1..1 of the half-width there) and up
## (0 the rim, 1 the top).
const BUBBLES: Array[Vector2] = [Vector2(-0.6, 0.3), Vector2(0.0, 0.34), Vector2(0.6, 0.3),
	Vector2(0.0, 0.74)]

## [body, crack, sheen 0..SHEEN_FRAMES-1] a look and pose (warm() fills it on a thread), and
## their textures.
static var _images := {}
static var _textures := {}
static var _mutex := Mutex.new()
static var _warm_task := -1
static var _stop := false


## The colours a jelly is painted in, from its exports.
class Look:
	var outline := Color.BLACK
	var flesh := PackedColorArray()
	var fold := Color.BLACK
	var crack := Color.WHITE
	var key := ""


static func look_of(j: NelvarSkyJelly) -> Look:
	var look := Look.new()
	look.outline = j.outline_color
	look.flesh = PackedColorArray([j.flesh_shade, j.flesh_color, j.flesh_light])
	look.fold = j.fold_color
	look.crack = j.pearl_a.lightened(0.4)
	look.key = "jelly|%s" % [[look.outline, look.flesh, look.fold, look.crack]]
	return look


## Paints every pose on one worker thread (once a look).
static func warm(look: Look) -> void:
	if _warm_task >= 0 and not WorkerThreadPool.is_task_completed(_warm_task):
		return
	if _warm_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_warm_task)
	_stop = false
	_warm_task = WorkerThreadPool.add_task(_warm_all.bind(look), false, "Sky jelly art")


static func is_warming() -> bool:
	return _warm_task >= 0 and not WorkerThreadPool.is_task_completed(_warm_task)


static func stop_warming() -> void:
	if _warm_task < 0:
		return
	_stop = true
	WorkerThreadPool.wait_for_task_completion(_warm_task)
	_warm_task = -1


static func _warm_all(look: Look) -> void:
	for pose: int in SHAPES:
		if _stop:
			return
		_images_of(look, pose)


## [body, cracks, sheen frames...] of `pose`, painted now if warm() has not got to them.
static func _images_of(look: Look, pose: int) -> Array[Image]:
	var key := "%s|%d" % [look.key, pose]
	_mutex.lock()
	var images: Variant = _images.get(key)
	_mutex.unlock()
	if images == null:
		images = paint(look, pose)
		_mutex.lock()
		_images[key] = images
		_mutex.unlock()
	return images


static func body(look: Look, pose: int) -> ImageTexture:
	return _layers(look, pose)[0]


static func cracks(look: Look, pose: int) -> ImageTexture:
	return _layers(look, pose)[1]


static func sheen(look: Look, pose: int, frame: int) -> ImageTexture:
	return _layers(look, pose)[2 + posmod(frame, SHEEN_FRAMES)]


## The bubbles of `pose`, texels off PIVOT (y up is negative).
static func bubble_points(pose: int) -> PackedVector2Array:
	var shape: Array = SHAPES.get(pose, SHAPES[Pose.PULSE_0])
	var rx: float = shape[0]
	var ry: float = shape[1]
	var sag: float = shape[4]
	var points := PackedVector2Array()
	for at in BUBBLES:
		var half := rx * sqrt(maxf(1.0 - at.y * at.y, 0.0))
		points.append(Vector2(at.x * half * 0.92, sag - at.y * ry * 0.9))
	return points


## Where the tentacles hang from: `count` points along the front of the rim, texels off PIVOT.
static func rim_points(pose: int, count: int) -> PackedVector2Array:
	var shape: Array = SHAPES.get(pose, SHAPES[Pose.PULSE_0])
	var points := PackedVector2Array()
	for i in count:
		var a := lerpf(0.15, PI - 0.15, (i + 0.5) / count)
		points.append(Vector2(cos(a) * shape[0] * 0.82, shape[4] + sin(a) * shape[2] * 0.7))
	return points


## The dome's half-width and height over the rim in `pose`, texels.
static func size_of(pose: int) -> Vector2:
	var shape: Array = SHAPES.get(pose, SHAPES[Pose.PULSE_0])
	return Vector2(shape[0], shape[1])


static func _layers(look: Look, pose: int) -> Array:
	var key := "%s|%d" % [look.key, pose]
	if not _textures.has(key):
		var made: Array = []
		for image in _images_of(look, pose):
			made.append(ImageTexture.create_from_image(image))
		_textures[key] = made
	return _textures[key]


## [body, cracks, sheen frames...] of `pose`.
static func paint(look: Look, pose: int) -> Array[Image]:
	var shape: Array = SHAPES[pose]
	var rx: float = shape[0]
	var ry: float = maxf(shape[1], 1.0)
	var rim: float = shape[2]
	var fringe: float = shape[3]
	var sag: float = shape[4]
	var cx := PIVOT.x
	var base := PIVOT.y + sag
	var w := CANVAS.x
	var h := CANVAS.y
	var body_image := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var crack := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var sheens: Array[Image] = []
	for f in SHEEN_FRAMES:
		sheens.append(Image.create(w, h, false, Image.FORMAT_RGBA8))
	var light := LIGHT.normalized()
	var inside := PackedByteArray()
	inside.resize(w * h)
	inside.fill(0)
	# The body: 1 the dome, 2 the fringe.
	for y in h:
		for x in w:
			var dx := (x + 0.5 - cx) / rx
			var in_rim := dx * dx + pow((y + 0.5 - base) / rim, 2.0) <= 1.0
			var in_dome := y + 0.5 <= base and dx * dx + pow((y + 0.5 - base) / ry, 2.0) <= 1.0
			if in_rim or in_dome:
				inside[y * w + x] = 1
				continue
			# The fringe: scallops hanging under the front of the rim.
			if absf(dx) < 0.97:
				var edge := base + rim * sqrt(maxf(1.0 - dx * dx, 0.0))
				var lobe := fringe * (0.55 + 0.45 * absf(sin(dx * 9.0))) * sqrt(maxf(1.0 - dx * dx, 0.0))
				if y + 0.5 > edge and y + 0.5 <= edge + lobe:
					inside[y * w + x] = 2
	for y in h:
		for x in w:
			var kind := inside[y * w + x]
			if kind == 0:
				# The outline: any clear texel touching the body.
				if _touches(inside, w, h, x, y):
					body_image.set_pixel(x, y, look.outline)
				continue
			var dx := (x + 0.5 - cx) / rx
			var dy := minf((y + 0.5 - base) / ry, 0.0)
			var nz := sqrt(maxf(1.0 - dx * dx - dy * dy, 0.0))
			var n := Vector3(dx, dy, nz + 0.25).normalized()
			var lit := n.dot(light)
			var tone := 1
			if lit > 0.62:
				tone = 2
			elif lit < 0.18:
				tone = 0
			var color := look.flesh[tone]
			color.a = FLESH_ALPHA
			if kind == 2:
				# The fringe: darker toward its tips, more see-through.
				color = look.flesh[0].lerp(look.outline, 0.15)
				color.a = FLESH_ALPHA * 0.85
			elif y + 0.5 > base - ry * 0.45 and absf(dx) < 0.55:
				# The mouth lobes through the flesh: wavy dark folds under the dome.
				var wave := sin(dx * 11.0 + (y - base) * 0.35)
				if wave > 0.72:
					color = color.lerp(look.fold, 0.55)
					color.a = 0.85
			# A pale rim line where the dome meets the rim.
			if kind == 1 and absf((y + 0.5) - (base - rim * 0.1 * sqrt(maxf(1.0 - dx * dx, 0.0)))) < 0.6 \
					and absf(dx) < 0.9:
				color = look.flesh[2]
				color.a = 0.9
			body_image.set_pixel(x, y, color)
			if kind != 1 or y + 0.5 > base:
				continue
			# The pearl sheen: a slanted band over the top, running across with the frame.
			for f in SHEEN_FRAMES:
				var run := -1.4 + 2.8 * f / SHEEN_FRAMES
				var along := dx * 0.85 - dy * 0.55
				var d := absf(along - run)
				if d < 0.16 and dy < -0.25:
					sheens[f].set_pixel(x, y, Color(1.0, 1.0, 1.0, 0.75 * (1.0 - d / 0.16)))
	# The cracks: a few branching light lines from the top down the dome.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7741
	for k in 4:
		var at := Vector2(cx + (k - 1.5) * rx * 0.32 + rng.randf_range(-3.0, 3.0), base - ry * rng.randf_range(0.65, 0.95))
		var way := Vector2(rng.randf_range(-0.5, 0.5), 1.0).normalized()
		for step in int(ry * 0.8):
			var cell := Vector2i(at.floor())
			if cell.x < 0 or cell.y < 0 or cell.x >= w or cell.y >= h or inside[cell.y * w + cell.x] != 1:
				break
			crack.set_pixelv(cell, look.crack)
			var side := cell.x + (1 if way.x > 0.0 else -1)
			if step % 5 == 4 and side >= 0 and side < w:
				crack.set_pixel(side, cell.y, Color(look.crack, 0.6))
			way = way.rotated(rng.randf_range(-0.45, 0.45))
			way.y = maxf(way.y, 0.3)
			way = way.normalized()
			at += way
	var images: Array[Image] = [body_image, crack]
	images.append_array(sheens)
	return images


static func _touches(inside: PackedByteArray, w: int, h: int, x: int, y: int) -> bool:
	# Two texels thick, so the dome does not melt into the clouds.
	for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(2, 0),
			Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1),
			Vector2i(-1, -1)]:
		var px := x + o.x
		var py := y + o.y
		if px >= 0 and py >= 0 and px < w and py < h and inside[py * w + px] != 0:
			return true
	return false
