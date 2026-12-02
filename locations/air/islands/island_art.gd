class_name NelvarIslandArt
extends RefCounted
## Baked island artwork in a globally aligned pixel grid, independent of physics.

var world_rect: Rect2
var pixel_size: int
var surface_image: Image
var underside_image: Image
var surface_texture: ImageTexture
var underside_texture: ImageTexture


## The textures, on the main thread (the images are painted on a worker thread).
func bake() -> void:
	if surface_texture == null and surface_image != null:
		surface_texture = ImageTexture.create_from_image(surface_image)
	if underside_texture == null and underside_image != null:
		underside_texture = ImageTexture.create_from_image(underside_image)
