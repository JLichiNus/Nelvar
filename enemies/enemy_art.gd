class_name NelvarEnemyArt
extends RefCounted
## What the enemies' art shares (NelvarHopper, NelvarRunner, NelvarWhistler and the
## whistler's bubbles): one texture per look, painted once and kept for every enemy with
## the same look, and the round shadow under them.

static var _textures := {}
## Painted ahead on a thread (NelvarArtWarmer): key -> Image, null once it is a texture.
## Under _mutex; the rest is the main thread's alone.
static var _ahead := {}
static var _mutex := Mutex.new()
## looks_of() is asking an enemy for its looks: texture() only writes them down here.
static var _listing := false
static var _listed: Array = []


## The texture painted by `painter` (-> Image) for `key`: the owner's name, what it is and
## everything its look depends on (sizes, colours), so a tuned enemy gets its own.
static func texture(key: String, painter: Callable) -> ImageTexture:
	if _textures.has(key):
		return _textures[key]
	if _listing:
		_listed.append([key, painter])
		return null
	_mutex.lock()
	var image: Image = _ahead.get(key)
	_ahead[key] = null
	_mutex.unlock()
	if image == null:
		var since := Time.get_ticks_usec()
		image = painter.call()
		NelvarFrameSpans.spent(&"enemy look painted on the spot", since)
		NelvarFrameSpans.note("painted on the spot: " + key.left(80))
	_textures[key] = ImageTexture.create_from_image(image)
	return _textures[key]


## `colors` as a part of a look's key: exact, and many times quicker than printed as text.
static func palette_key(colors: PackedColorArray) -> String:
	return colors.to_byte_array().hex_encode()


## The looks `enemy` may take that are not painted yet, [key, painter] each
## (NelvarEnemy.ask_looks()). It need not be in the tree.
static func looks_of(enemy: NelvarEnemy) -> Array:
	_listed = []
	_listing = true
	enemy.ask_looks()
	_listing = false
	var looks := _listed
	_listed = []
	return looks


## Paints a look of looks_of() for texture() to find; on any thread.
static func paint_ahead(look: Array) -> void:
	_mutex.lock()
	var known := _ahead.has(look[0])
	_mutex.unlock()
	if known:
		return
	var image: Image = (look[1] as Callable).call()
	_mutex.lock()
	if not _ahead.has(look[0]):
		_ahead[look[0]] = image
	_mutex.unlock()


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
