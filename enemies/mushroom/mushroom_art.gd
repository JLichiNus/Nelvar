class_name NelvarMushroomArt
extends RefCounted
## The Mushroom's art (NelvarMushroom). The Mushroom itself is painted by NelvarPuffballLook
## (its poses are a puffball's ball squashed, swollen, banded); here are its sprouts — a
## little pale-capped toadstool coming out of the ground (three frames of growing, full,
## swollen before it pops) — and the spore in flight. All on the map's pixel grid
## (NelvarPixelArt.PIXEL): one image pixel is one art pixel. Kept once per look
## (NelvarEnemyArt.texture).

const PIXEL := NelvarPixelArt.PIXEL
## Growing frames, then FULL and SWOLLEN.
const GROW_FRAMES := 3
const FULL := 3
const SWOLLEN := 4
## The canvas of a sprout, art pixels; its foot is at FOOT.
const SPROUT_SIZE := Vector2i(11, 12)
const FOOT := Vector2i(5, 11)
const CAP: Array[Color] = [Color8(150, 140, 110), Color8(196, 186, 156), Color8(226, 220, 196), Color8(246, 242, 228)]
const STEM: Array[Color] = [Color8(124, 102, 72), Color8(176, 160, 128), Color8(214, 204, 178)]
const EDGE := Color8(70, 54, 36)
const GILLS := Color8(110, 88, 60)
const JET := NelvarSporeClouds.JET


## The sprout's look `frame` (0..GROW_FRAMES-1 growing, FULL, SWOLLEN).
static func sprout(frame: int) -> ImageTexture:
	return NelvarEnemyArt.texture("mushroom_sprout|%d" % frame, paint_sprout.bind(frame))


## The spore in flight: a clot of 3×3 pixels with a dark rim.
static func spore() -> ImageTexture:
	return NelvarEnemyArt.texture("mushroom_spore", paint_spore)


static func paint_sprout(frame: int) -> Image:
	var image := Image.create(SPROUT_SIZE.x, SPROUT_SIZE.y, false, Image.FORMAT_RGBA8)
	var grown := 1.0 if frame >= FULL else float(frame + 1) / GROW_FRAMES
	var swollen := frame == SWOLLEN
	var stem := maxi(1, roundi(4.0 * grown))
	var cap_half := (4 if swollen else 3) if grown >= 1.0 else maxi(1, roundi(3.0 * grown))
	var cap_height := (4 if swollen else 3) if grown >= 1.0 else maxi(1, roundi(3.0 * grown))
	var foot := FOOT
	# The stem, lit from the right.
	for y in stem:
		for x in range(-1, 2):
			image.set_pixel(foot.x + x, foot.y - y, STEM[x + 1])
	# The cap: a dome over the stem, its rim darker, gills under it.
	var base := foot.y - stem
	for y in cap_height:
		var half := cap_half if y < 2 else cap_half - (y - 1)
		for x in range(-half, half + 1):
			var level := 0.5 + x * 0.12 + y * 0.12
			var color := CAP[clampi(int(level * CAP.size()), 0, CAP.size() - 1)]
			if swollen:
				color = color.lerp(JET[3], 0.35)
			image.set_pixel(foot.x + x, base - y, color)
	for x in range(-cap_half, cap_half + 1):
		image.set_pixel(foot.x + x, base, GILLS if absi(x) < cap_half else EDGE)
	if swollen:
		# Warts of spores ready to burst.
		image.set_pixel(foot.x - 1, base - 2, JET[1])
		image.set_pixel(foot.x + 2, base - 1, JET[1])
		image.set_pixel(foot.x, base - 3, JET[2])
	_outline(image)
	return image


static func paint_spore() -> Image:
	var image := Image.create(5, 5, false, Image.FORMAT_RGBA8)
	for y in 3:
		for x in 3:
			image.set_pixel(x + 1, y + 1, JET[2] if x + y < 2 else JET[1])
	image.set_pixel(3, 1, JET[3])
	_outline(image)
	return image


## A dark rim round everything painted.
static func _outline(image: Image) -> void:
	var source := image.duplicate() as Image
	for y in image.get_height():
		for x in image.get_width():
			if source.get_pixel(x, y).a > 0.0:
				continue
			for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var at := Vector2i(x, y) + offset
				if at.x >= 0 and at.y >= 0 and at.x < image.get_width() and at.y < image.get_height() \
						and source.get_pixelv(at).a > 0.0:
					image.set_pixel(x, y, EDGE)
					break
