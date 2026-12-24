class_name NelvarSkyShadow
extends Node2D
## The shadow of the islands' upper island (GDD §3.9) on the hub of Тайник, straight under the
## island hanging over it: a broad soft blot of the island's shape, drifting a little as the
## sun's light shifts, on the ground (over the islands' art, under everything on it). A sign
## that there is something over the hub. Baked once (it is thousands of texels); only the drift moves.

const STEP := NelvarPixelArt.PIXEL
const AXES := Vector2(64.0, 26.0)
const SHADE := Color(0.24, 0.3, 0.46, 0.2)

var _time := 0.0
var _texture: ImageTexture
var _corner := Vector2.ZERO
var _drift := Vector2.ZERO


func setup(appearance_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = appearance_seed
	_bake(Vector2(rng.randf() * TAU, rng.randf() * TAU))


func _ready() -> void:
	# Over the islands' art (NelvarWorldView is at -10), under what lies flat on them (-1).
	z_index = -5


func _process(delta: float) -> void:
	_time += delta
	var drift := Vector2(sin(_time * 0.15) * 4.0, cos(_time * 0.11) * 1.5).round()
	if drift != _drift:
		_drift = drift
		queue_redraw()


func _draw() -> void:
	if _texture != null:
		draw_texture_rect(_texture, Rect2((_corner + _drift) * STEP, _texture.get_size() * STEP), false)


func _bake(phase: Vector2) -> void:
	var reach := Vector2i(ceili(AXES.x * 1.14) + 1, ceili(AXES.y * 1.14) + 1)
	_corner = -Vector2(reach)
	var image := Image.create(reach.x * 2 + 1, reach.y * 2 + 1, false, Image.FORMAT_RGBA8)
	for y in range(-reach.y, reach.y + 1):
		for x in range(-reach.x, reach.x + 1):
			var at := Vector2(x, y)
			var angle := at.angle()
			var lobe := 1.0 + 0.09 * sin(angle * 3.0 + phase.x) + 0.05 * sin(angle * 7.0 + phase.y)
			var out := (at / (AXES * lobe)).length()
			if out > 1.0:
				continue
			# Darker toward the middle, a soft edge dithered away.
			var alpha := SHADE.a * clampf((1.0 - out) * 2.5, 0.25, 1.0)
			if out > 0.82 and NelvarPixelArt.bayer(Vector2i(x, y)) < 8:
				continue
			image.set_pixel(x + reach.x, y + reach.y, Color(SHADE, alpha))
	_texture = ImageTexture.create_from_image(image)
