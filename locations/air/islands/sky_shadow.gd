class_name NelvarSkyShadow
extends Node2D
## The shadow of the islands' upper island (GDD §3.9) on the hub of Тайник, straight under the
## island hanging over it: a broad soft blot of the island's shape, drifting a little as the
## sun's light shifts, on the ground (over the islands' art, under everything on it). A sign
## that there is something over the hub.

const STEP := NelvarPixelArt.PIXEL
const AXES := Vector2(64.0, 26.0)
const SHADE := Color(0.24, 0.3, 0.46, 0.2)

var _time := 0.0
var _phase := Vector3.ZERO


func setup(appearance_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = appearance_seed
	_phase = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)


func _ready() -> void:
	# Over the islands' art (NelvarWorldView is at -10), under what lies flat on them (-1).
	z_index = -5


func _process(delta: float) -> void:
	_time += delta
	if int(_time * 4.0) != int((_time - delta) * 4.0):
		queue_redraw()


func _draw() -> void:
	var drift := Vector2(sin(_time * 0.15) * 4.0, cos(_time * 0.11) * 1.5).round()
	for y in range(-ceili(AXES.y) - 2, ceili(AXES.y) + 3):
		for x in range(-ceili(AXES.x) - 4, ceili(AXES.x) + 5):
			var at := Vector2(x, y)
			var angle := at.angle()
			var lobe := 1.0 + 0.09 * sin(angle * 3.0 + _phase.x) + 0.05 * sin(angle * 7.0 + _phase.y)
			var out := (at / (AXES * lobe)).length()
			if out > 1.0:
				continue
			# Darker toward the middle, a soft edge dithered away.
			var alpha := SHADE.a * clampf((1.0 - out) * 2.5, 0.25, 1.0)
			if out > 0.82 and NelvarPixelArt.bayer(Vector2i(x, y)) < 8:
				continue
			draw_rect(Rect2((at + drift) * STEP, Vector2(STEP, STEP)), Color(SHADE, alpha))
