class_name NelvarTreeArt
extends RefCounted

var local_rect: Rect2
var pixel_size: int
var image: Image
var texture: ImageTexture


## The texture, on the main thread (the image is painted on a worker thread).
func bake() -> void:
	if texture == null and image != null:
		texture = ImageTexture.create_from_image(image)
