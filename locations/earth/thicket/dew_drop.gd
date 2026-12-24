class_name NelvarDewDrop
extends Node2D
## The Источник of the giant forest's Тайник (NelvarSpring.look, GDD §3.9): a big drop of dew
## in the middle of the room inside the trunk, as tall as the Wanderer, round and sagging
## under its own weight; the day from the hole shines in it (that is the cold glint seen in the
## hollow from outside). One wades into it to heal. While it heals, rings run over it; it
## shrinks as it gives (set_level()); spent, a wet dark stain is left.

const STEP := NelvarEarthData.PIXEL
const WATER: Array[Color] = [Color8(40, 84, 104), Color8(70, 130, 150), Color8(120, 182, 196), Color8(190, 228, 236)]
const RIM := Color8(28, 52, 64)
const SHINE := Color8(246, 252, 255)
const WET := Color(0.1, 0.14, 0.16, 0.55)
## Its half width and height at the full (world units).
const AXES := Vector2(54.0, 52.0)
const SHADOW := Color(0.04, 0.06, 0.05, 0.45)
## How high up (of its height) it is widest: a drop sags under its own weight.
const BELLY := 0.3

var _level := 1.0
var _healing := false
var _spent := false
var _time := 0.0


func set_level(left: float) -> void:
	_level = clampf(left, 0.0, 1.0)
	queue_redraw()


func set_healing(on: bool) -> void:
	_healing = on
	queue_redraw()


func set_spent() -> void:
	_spent = true
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if _healing or int(_time * 3.0) != int((_time - delta) * 3.0):
		queue_redraw()


func _draw() -> void:
	var cell := Vector2.ONE * STEP
	var axes := AXES / STEP
	if _spent:
		for y in range(-int(axes.y * 0.35), int(axes.y * 0.35) + 1):
			for x in range(-int(axes.x), int(axes.x) + 1):
				if (Vector2(x, y) / Vector2(axes.x, axes.y * 0.35)).length() < 1.0:
					draw_rect(Rect2(Vector2(x, y) * STEP, cell), WET)
		return
	# Smaller and flatter as it gives.
	var size := lerpf(0.45, 1.0, sqrt(_level))
	var half := axes.x * size
	var height := axes.y * size * lerpf(0.55, 1.0, _level)
	var ripple := fposmod(_time * 1.6, 1.0) if _healing else -1.0
	# Its shadow on the floor, a little wider than its foot.
	for y in range(-1, 3):
		for x in range(-int(half * 1.15), int(half * 1.15) + 1):
			if (Vector2(x + 0.5, y - 0.5) / Vector2(half * 1.15, 2.2)).length() < 1.0:
				draw_rect(Rect2(Vector2(x, y) * STEP, cell), SHADOW)
	# Its foot on the floor at y = 0; widest BELLY up, round above, tucked in below.
	for y in range(-int(ceil(height)), 1):
		var t := -(y + 0.5) / height
		var bulge := (t - BELLY) / (1.0 - BELLY) if t > BELLY else (BELLY - t) / BELLY * 0.55
		var row := half * sqrt(maxf(0.0, 1.0 - bulge * bulge))
		for x in range(-int(ceil(row)), int(ceil(row))):
			var u := (x + 0.5) / half
			var edge := absf(x + 0.5) > row - 1.0 or y == -int(ceil(height))
			# Round: lit from the hole up on the left, the light gathered low on the right
			# where it comes through.
			var n := Vector2(u, -bulge if t > BELLY else bulge)
			var depth := sqrt(maxf(0.0, 1.0 - n.length_squared()))
			var level := 0.15 + depth * 0.35 - n.x * 0.15 - n.y * 0.1
			if t < BELLY + 0.1 and u > -0.1:
				level += 0.35 * (1.0 - absf(u - 0.35))
			var color: Color = RIM if edge else WATER[clampi(int(level * 4.0), 0, 3)]
			if ripple >= 0.0 and not edge:
				var r := Vector2(u, (t - BELLY) * 1.4).length()
				if absf(r - ripple) < 0.07:
					color = WATER[3]
			draw_rect(Rect2(Vector2(x, y) * STEP, cell), color)
	# The day's glint, up on the left.
	var glint := Vector2(-half * 0.4, -height * 0.72).round()
	draw_rect(Rect2(glint * STEP, cell * Vector2(2.0, 1.0)), SHINE)
	draw_rect(Rect2((glint + Vector2(0.0, 1.0)) * STEP, cell), SHINE)
	if int(_time * 3.0) % 5 == 0:
		draw_rect(Rect2((glint + Vector2(-1.0, -1.0)) * STEP, cell), WATER[3])
