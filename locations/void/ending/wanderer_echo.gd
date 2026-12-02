class_name NelvarWandererEcho
extends Node2D
## The Wanderer's contours lagging behind its body, as the Only One's do
## (NelvarTheOneBody._draw_ghosts): each sprite's outline drawn where it was a moment ago,
## now and then sticking in place a little longer, jittering a pixel aside. Shown at the end
## of the run (NelvarVoidEnding) as the Void fills the body; `strength` brings it in.

const HISTORY_TIME := 0.9
const TEXEL := 3.0
const PALE := NelvarVoidFx.PALE

## The sprites whose contours lag (the player's vortex and torso).
var sources: Array[AnimatedSprite2D] = []
## 0 = none, 1 = as the Only One's last form.
var strength := 0.0
## How far behind its sprite a contour lags, seconds.
var delay := 0.2

var _time := 0.0
var _times := PackedFloat64Array()
## Per recorded time, per source: [texture, transform, offset].
var _frames: Array = []
var _stutter := 0.0
var _next_stutter := 1.2

## Outline textures made from the sprites' frames, by frame texture.
static var _outlines := {}


func _ready() -> void:
	top_level = true
	z_index = 1


func _process(delta: float) -> void:
	_time += delta
	var parts: Array = []
	for sprite in sources:
		if not is_instance_valid(sprite):
			continue
		var texture := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
		if texture == null:
			continue
		var offset := sprite.offset - (texture.get_size() * 0.5 if sprite.centered else Vector2.ZERO)
		parts.append([texture, sprite.global_transform, offset])
	_times.append(_time)
	_frames.append(parts)
	while _times.size() > 2 and _time - _times[0] > HISTORY_TIME:
		_times.remove_at(0)
		_frames.pop_front()
	_stutter = maxf(0.0, _stutter - delta)
	_next_stutter -= delta
	if _next_stutter <= 0.0:
		_stutter = randf_range(0.25, 0.45)
		_next_stutter = randf_range(0.7, 1.8)
	queue_redraw()


func _draw() -> void:
	if strength <= 0.01 or _times.is_empty():
		return
	var then: Array = _frames[_index_at(_time - delay - _stutter)]
	var now: Array = _frames[-1]
	for i in then.size():
		var part: Array = then[i]
		var xform: Transform2D = part[1]
		var drift := 0.0
		if i < now.size():
			drift = xform.origin.distance_to((now[i][1] as Transform2D).origin)
		# Now and then a contour slips a pixel aside.
		var jitter := NelvarPixelArt.hash01(i, int(_time * 10.0), 0xEC0)
		if jitter < 0.3:
			xform.origin.x += (-1.0 if jitter < 0.15 else 1.0) * TEXEL
		var shade := PALE
		shade.a = strength * clampf(0.14 + drift * 0.04, 0.0, 0.45)
		draw_set_transform_matrix(xform)
		draw_texture(outline(part[0]), part[2], shade)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## The newest record at or before `time` (the oldest one if none is that old).
func _index_at(time: float) -> int:
	for i in range(_times.size() - 1, -1, -1):
		if _times[i] <= time:
			return i
	return 0


## `texture`'s outline: its opaque pixels that touch a transparent one (or its edge), white.
static func outline(texture: Texture2D) -> Texture2D:
	if _outlines.has(texture):
		return _outlines[texture]
	var image := texture.get_image()
	if image.is_compressed():
		image.decompress()
	var size := image.get_size()
	var result := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			if image.get_pixel(x, y).a < 0.5:
				continue
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var at := Vector2i(x, y) + step
				if at.x < 0 or at.y < 0 or at.x >= size.x or at.y >= size.y or image.get_pixelv(at).a < 0.5:
					result.set_pixel(x, y, Color.WHITE)
					break
	var made := ImageTexture.create_from_image(result)
	_outlines[texture] = made
	return made
