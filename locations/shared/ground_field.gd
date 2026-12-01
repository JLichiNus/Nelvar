class_name NelvarGroundField
extends RefCounted
## What a map's ground shader reads about its floor, one pixel per art pixel of the world
## grid: RGBA8 `data` of `size` from art pixel `origin` (NelvarThicketField,
## NelvarFireField, NelvarCaveField say what each channel holds). Each also keeps a coarse
## light map of its own.

const STEP := NelvarPixelArt.PIXEL

## Art pixel of the first texel.
var origin: Vector2i
var size: Vector2i
var data := PackedByteArray()


func texture() -> ImageTexture:
	return rgba_texture(size, data)


## An RGBA8 texture of `bytes` (`texel_size` texels).
static func rgba_texture(texel_size: Vector2i, bytes: PackedByteArray) -> ImageTexture:
	return ImageTexture.create_from_image(
		Image.create_from_data(texel_size.x, texel_size.y, false, Image.FORMAT_RGBA8, bytes))


## The texel of a world point (may lie outside the map).
func _pixel(point: Vector2) -> Vector2i:
	return Vector2i((point / STEP).floor()) - origin


## The texels between two world points, clipped to the map.
func _box(from_world: Vector2, to_world: Vector2) -> Rect2i:
	var from := _pixel(from_world).max(Vector2i.ZERO)
	var to := _pixel(to_world).min(size - Vector2i.ONE)
	return Rect2i(from, to - from)


## The texels within `reach` world units of `center` (a square), clipped to the map.
func _box_around(center: Vector2, reach: float) -> Rect2i:
	return _box(center - Vector2.ONE * reach, center + Vector2.ONE * reach)


## Files a box as four ints (x0, y0, x1, y1) for the rows to read flat.
static func _add_box(boxes: PackedInt32Array, box: Rect2i) -> void:
	boxes.append_array([box.position.x, box.position.y, box.end.x, box.end.y])
