class_name NelvarOldPuffballLook
extends RefCounted
## The look of an old puffball of Тайник's chain (NelvarOldPuffballs), on the map's pixel grid:
## a puffball's head on a short tapering foot, a mouth on top, but grey and old, its skin
## cracked into patches and creased low down, bigger than the forest's own
## (NelvarPuffballLook): told from them at a glance. A rooted one stands with white threads
## running from its foot out into the moss; a loose one lies on its side, its mouth to one
## side, the torn pale end of its foot to the other; burst, a crumpled grey skin. Pure pixel
## work.

const STEP := NelvarPixelArt.PIXEL
const OLD: Array[Color] = [Color8(102, 98, 90), Color8(140, 136, 124), Color8(176, 172, 158), Color8(208, 204, 190)]
const FOOT: Array[Color] = [Color8(84, 78, 68), Color8(116, 108, 94), Color8(146, 138, 120)]
const CRACK := Color8(78, 74, 68)
const SKIN: Array[Color] = [Color8(70, 66, 60), Color8(98, 94, 86), Color8(126, 122, 112)]
const THREAD := Color8(236, 236, 226)
const THREAD_DIM := Color8(186, 190, 176)
const TORN := Color8(222, 214, 186)
const HOLLOW_DARK := Color8(30, 26, 24)
const OUTLINE := Color8(40, 40, 38)

enum State { ROOTED, LOOSE, BURST }


static func paint(origin: Vector2, radius: float, seed: int, state: int) -> NelvarSpriteArt:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var r := radius / STEP
	var bounds := Rect2(-r * 2.2 - 4.0, -r * 2.3 - 5.0, r * 4.4 + 8.0, r * 3.0 + 8.0)
	var canvas := NelvarSpriteCanvas.new(origin, bounds)
	if state == State.ROOTED:
		_threads(canvas, rng, r)
	canvas.shadow(Vector2(-1.0, 0.5), Vector2(r * 1.15, r * 0.32 + 0.5))
	if state == State.BURST:
		_skin(canvas, rng, r)
		return NelvarSpriteArt.from_canvas(canvas)
	var loose := state == State.LOOSE
	var side := -1.0 if (seed & 1) == 0 else 1.0
	# The foot: a short tapering stalk under the head (on its side for a loose one).
	if loose:
		var stalk := NelvarSpriteCanvas.make_blob(rng, Vector2(-side * r * 0.95, -r * 0.42), Vector2(r * 0.42, r * 0.34), -0.25, 0.1, 2.0, 0.05)
		canvas.blob(stalk, FOOT)
	else:
		var stalk := NelvarSpriteCanvas.make_blob(rng, Vector2(0.0, -r * 0.32), Vector2(r * 0.58, r * 0.34), -0.25, 0.1, 2.0, 0.05)
		canvas.blob(stalk, FOOT)
	var axes := Vector2(r * 0.98, r * 0.8) if loose else Vector2(r, r * 0.86)
	var center := Vector2(side * r * 0.15, -axes.y * 0.98) if loose else Vector2(0.0, -r * 1.08)
	var head := NelvarSpriteCanvas.make_blob(rng, center, axes, 0.0, 0.1, 2.0, 0.05)
	canvas.blob(head, OLD)
	_cracks(canvas, rng, center, axes)
	_creases(canvas, center, axes, loose)
	canvas.outline_silhouette(OUTLINE, 0.45)
	if loose:
		# The mouth to one side, the torn end of the foot to the other.
		var mouth := center + Vector2(side * (axes.x - 1.5), -axes.y * 0.25)
		for y in range(-1, 1):
			canvas.put_at(mouth + Vector2(0.0, y), HOLLOW_DARK, 0.1)
		canvas.put_at(mouth + Vector2(-side, -1.0), OLD[0], 0.2)
		var end := Vector2(-side * (r * 1.3), -r * 0.42)
		for y in range(-2, 2):
			canvas.put_at(end + Vector2(0.0, y), TORN if y % 2 == 0 else THREAD_DIM, 0.6)
			canvas.put_at(end + Vector2(side, y), THREAD_DIM, 0.6)
	else:
		var top := Vector2(0.0, center.y - axes.y + 1.0)
		canvas.put_at(top, HOLLOW_DARK, 0.1)
		canvas.put_at(top + Vector2(1.0, 0.0), HOLLOW_DARK, 0.1)
		canvas.put_at(top + Vector2(-1.0, 0.0), OLD[0], 0.2)
		canvas.put_at(top + Vector2(2.0, 0.0), OLD[0], 0.2)
	return NelvarSpriteArt.from_canvas(canvas)


## The old skin cracked into patches over the top of the head (thin dark lines between cells).
static func _cracks(canvas: NelvarSpriteCanvas, rng: RandomNumberGenerator, center: Vector2, axes: Vector2) -> void:
	var cells: Array[Vector2] = []
	for i in 9:
		cells.append(center + Vector2(rng.randf_range(-0.85, 0.85) * axes.x, rng.randf_range(-0.95, 0.2) * axes.y))
	for y in canvas.size.y:
		for x in canvas.size.x:
			if not canvas.is_body(x, y):
				continue
			var at := canvas.center_of(x, y)
			var v := (at.y - center.y) / axes.y
			if v > 0.3 or ((at - center) / axes).length() > 0.92:
				continue
			var best := INF
			var second := INF
			for cell in cells:
				var d := at.distance_to(cell)
				if d < best:
					second = best
					best = d
				elif d < second:
					second = d
			if second - best < 0.8:
				canvas.image.set_pixel(x, y, CRACK if canvas.levels[y * canvas.size.x + x] < 0.7 else OLD[1])


## Soft creases round the lower head, where the old ball sags.
static func _creases(canvas: NelvarSpriteCanvas, center: Vector2, axes: Vector2, loose: bool) -> void:
	for row: float in [0.45, 0.68]:
		for k in range(-int(axes.x * 0.8), int(axes.x * 0.8)):
			var at := center + Vector2(k, axes.y * row + sin(k * 0.7) * 0.8)
			if loose:
				at = center + Vector2(axes.x * (row - 0.1) + sin(k * 0.7) * 0.8, k * 0.8)
			var p := canvas.pixel(at)
			if canvas.is_body(p.x, p.y) and (k & 3) != 0:
				canvas.image.set_pixel(p.x, p.y, OLD[0])


## White threads from the foot out into the moss, broken here and there.
static func _threads(canvas: NelvarSpriteCanvas, rng: RandomNumberGenerator, r: float) -> void:
	for i in rng.randi_range(9, 12):
		var angle := lerpf(-0.25, PI + 0.25, (i + rng.randf()) / 12.0)
		var way := Vector2(cos(angle), sin(angle) * 0.4)
		var at := way * r * 0.5
		var length := int(r * rng.randf_range(0.8, 1.5))
		for k in length:
			at += way + Vector2(rng.randf_range(-0.35, 0.35), rng.randf_range(-0.2, 0.2))
			if rng.randf() < 0.08:
				continue
			canvas.put_at(at, THREAD if k < length * 0.65 else THREAD_DIM, 1.0)
	# Flat on the ground: no body to outline.
	var none := PackedByteArray()
	none.resize(canvas.body.size())
	canvas.body = none


## The burst skin: crumpled grey, a dark hole in the middle.
static func _skin(canvas: NelvarSpriteCanvas, rng: RandomNumberGenerator, r: float) -> void:
	var skin := NelvarSpriteCanvas.make_blob(rng, Vector2(0.0, -r * 0.35), Vector2(r * 1.0, r * 0.42), -0.1, 0.4, 2.0, 0.28)
	canvas.blob(skin, SKIN)
	for y in range(-int(r * 0.25) - 1, 1):
		for x in range(-int(r * 0.32), int(r * 0.32) + 1):
			if Vector2(x / (r * 0.32), y / (r * 0.2)).length() < 1.0:
				canvas.put_at(Vector2(x, y - r * 0.55), HOLLOW_DARK, 0.1)
	canvas.outline_silhouette(OUTLINE, 0.45)
