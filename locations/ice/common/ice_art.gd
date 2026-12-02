class_name NelvarIceArt
extends NelvarSpriteArt
## One baked sprite of an ice map around its ground origin (painted on a worker
## thread). Ice glints: a few pixels twinkle now and then.

## Where the ice glints (blocks, icicles, frozen crowns), art pixels from the origin.
var sparkles := PackedVector2Array()


static func of(canvas: NelvarSpriteCanvas) -> NelvarIceArt:
	var art := NelvarIceArt.new()
	art.local_rect = canvas.local_rect()
	art.image = canvas.image
	return art
