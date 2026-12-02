class_name NelvarEnemyArt
extends RefCounted
## What the enemies' art shares (NelvarHopper, NelvarRunner, NelvarWhistler and the
## whistler's bubbles): one texture per look, painted once and kept for every enemy with
## the same look, and the round shadow under them.

static var _textures := {}


## The texture painted by `painter` (-> Image) for `key`: the owner's name, what it is and
## everything its look depends on (sizes, colours), so a tuned enemy gets its own.
static func texture(key: String, painter: Callable) -> ImageTexture:
	if not _textures.has(key):
		_textures[key] = ImageTexture.create_from_image(painter.call())
	return _textures[key]


## A flat ellipse of `radii` texels in `color`, centred in its image.
static func shadow(radii: Vector2, color: Color) -> Image:
	var half := Vector2i(radii.ceil())
	var size := half * 2 + Vector2i.ONE
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			var d := (Vector2(x, y) - Vector2(half)) / (radii + Vector2(0.5, 0.5))
			if d.length_squared() <= 1.0:
				image.set_pixel(x, y, color)
	return image
