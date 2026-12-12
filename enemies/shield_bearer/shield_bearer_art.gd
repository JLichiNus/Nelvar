class_name NelvarShieldBearerArt
extends RefCounted
## The Shield Bearer's pixel art (NelvarShieldBearer), an ice golem: its body in
## SHIELD_DIRECTIONS directions and every NelvarShieldBearer.Pose, its block of ice in as many directions
## with cracks as it wears, its shadow, and the spikes of its trail (NelvarSpikeTrail).
## The body and the block are ray cast from a 3D model ahead of time
## (tools/shield_bearer_bake): art/body.png and art/shield.png hold an ink per texel
## (Ink, as grey ink * 16), and here they are coloured with the Bearer's exports. One
## texture per look is kept for every Bearer (NelvarEnemyArt). Images are
## NelvarShieldBearer.CANVAS texels, the body's ground point at PIVOT.
##
## The view is from the front and above: a point (x, y) on the ground and z up is drawn
## at PIVOT + (x, y * SQUASH - z).

const SQUASH := 0.5
## Crack stages of the block, 0 (whole) to STAGES - 1.
const STAGES := 4
const BODY_MAP := "res://enemies/shield_bearer/art/body.png"
const SHIELD_MAP := "res://enemies/shield_bearer/art/shield.png"

## What a texel of the maps is painted with.
enum Ink { NONE, LINE, ROCK_DARK, ROCK, ROCK_LIGHT, ROCK_SHINE, GLOW, GLOW_CORE,
	ICE_LINE, ICE_DARK, ICE, ICE_LIGHT, ICE_SHINE }

static var _maps := {}


## The body looking the way of direction `index` (0 right, then clockwise on the screen).
static func body(b: NelvarShieldBearer, index: int, pose: int) -> ImageTexture:
	return _texture(b, "body", index * 100 + pose, paint_body.bind(b, index, pose))


static func shield(b: NelvarShieldBearer, index: int, stage: int) -> ImageTexture:
	return _texture(b, "shield", index * 10 + stage, paint_shield.bind(b, index, stage))


static func shadow(b: NelvarShieldBearer) -> ImageTexture:
	return _texture(b, "shadow", 0, NelvarEnemyArt.shadow.bind(Vector2(14.0, 5.0), b.shadow_color))


## A spike of the trail, `kind` of NelvarSpikeTrail.HEIGHTS.
static func spike(t: NelvarSpikeTrail, kind: int) -> ImageTexture:
	var key := "spike_trail|%d|%s" % [kind, [t.spike_body, t.spike_shade, t.spike_shine, t.spike_outline]]
	return NelvarEnemyArt.texture(key, paint_spike.bind(t, NelvarSpikeTrail.HEIGHTS[kind]))


static func _texture(b: NelvarShieldBearer, kind: String, variant: int, painter: Callable) -> ImageTexture:
	var key := "shield_bearer|%s|%d|%s|%s" % [kind, variant, _palette(b), b.shadow_color]
	return NelvarEnemyArt.texture(key, painter)


# --- body and block ---------------------------------------------------------------

## The body from direction `index` in `pose` (NelvarShieldBearer.Pose): standing,
## breathing in, the four frames of the walk; the BARE ones have the shield arm raised with
## a knob of new ice in its fist.
static func paint_body(b: NelvarShieldBearer, index: int, pose: int) -> Image:
	return _colored(b, BODY_MAP, index, pose)


## The block of ice carried in direction `index`, with `stage` cracks.
static func paint_shield(b: NelvarShieldBearer, index: int, stage: int) -> Image:
	return _colored(b, SHIELD_MAP, index, stage)


## The colours of the inks, by Ink.
static func _palette(b: NelvarShieldBearer) -> Array[Color]:
	return [Color(0, 0, 0, 0), b.outline_color, b.body_dark, b.body_color, b.body_light,
		b.body_shine, b.eye_color, b.eye_core, b.shield_outline, b.shield_shade,
		b.shield_color, b.shield_light, b.shield_edge]


# The cell (column, row) of the map at `path`, its inks in the Bearer's colours.
static func _colored(b: NelvarShieldBearer, path: String, column: int, row: int) -> Image:
	if not _maps.has(path):
		_maps[path] = load(path) as Image
	var map: Image = _maps[path]
	var palette := _palette(b)
	var size := NelvarShieldBearer.CANVAS
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var corner := Vector2i(column * size.x, row * size.y)
	for y in size.y:
		for x in size.x:
			var texel := map.get_pixel(corner.x + x, corner.y + y)
			if texel.a > 0.5:
				image.set_pixel(x, y, palette[clampi(roundi(texel.r * 255.0 / 16.0), 0, palette.size() - 1)])
	return image


# --- spike ---------------------------------------------------------------------

## An icicle standing point up, `height` texels: outlined all round, lit on its left,
## a bright line up its middle.
static func paint_spike(t: NelvarSpikeTrail, height: int) -> Image:
	var size := Vector2i(5, height + 2)
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var mask := PackedByteArray()
	mask.resize(size.x * size.y)
	var colors: Array[Color] = []
	colors.resize(size.x * size.y)
	for y in range(1, size.y - 1):
		var up := float(size.y - 1 - y) / height
		var half := 1.5 * (1.0 - up) + 0.3
		for x in range(1, size.x - 1):
			var off := x + 0.5 - size.x * 0.5
			if absf(off) > half:
				continue
			mask[y * size.x + x] = 1
			colors[y * size.x + x] = t.spike_shine if absf(off) < 0.5 else (t.spike_body if off < 0.0 else t.spike_shade)
	_outlined(image, mask, colors, t.spike_outline)
	return image


# --- shared ---------------------------------------------------------------------

## Writes the masked colours into `image`, the mask's border pixels (and the clear
## pixels round it) in `outline`.
static func _outlined(image: Image, mask: PackedByteArray, colors: Array[Color], outline: Color) -> void:
	var size := image.get_size()
	for y in size.y:
		for x in size.x:
			var k := y * size.x + x
			if mask[k] != 0:
				image.set_pixel(x, y, colors[k])
				continue
			for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n := Vector2i(x, y) + offset
				if n.x >= 0 and n.y >= 0 and n.x < size.x and n.y < size.y and mask[n.y * size.x + n.x] != 0:
					image.set_pixel(x, y, outline)
					break
