class_name NelvarSkyBowl
extends Node2D
## Источник of the islands' Тайник (NelvarSpring.look, GDD §3.9): rain water in a wide bowl of
## the islands' lavender stone, on the upper island over the clouds. The water holds the
## open sky, pale and bright, a cloud drifting in it. While it heals, rings run over it and
## light glints; as it gives, the water sinks in the bowl, leaving a wet ring; spent, the
## bowl is dry but for a dark stain. The origin is the middle of the bowl, on the ground.

const STEP := NelvarPixelArt.PIXEL
## The bowl's half axes and the water's when full (art px); the water sinks by up to LOW.
const BOWL := Vector2(17.0, 7.5)
const WATER := Vector2(13.5, 4.8)
const LOW := 0.55
const STONE := NelvarPropPainter.STONE
const OUTLINE := NelvarPropPainter.STONE_OUTLINE
const MOSS := NelvarPropPainter.MOSS
const SKY: Array[Color] = [Color("7c98c8"), Color("9cb8e2"), Color("bcd4f2"), Color("e0ecfc")]
const CLOUD := Color("f6f9fe")
const WET := Color("5c627c")
const SHADOW := NelvarPixelArt.SHADOW

var _level := 1.0
var _healing := false
var _spent := false
var _time := 0.0
var _seed := 0


func setup(appearance_seed: int) -> void:
	_seed = appearance_seed


func set_level(left: float) -> void:
	_level = clampf(left, 0.0, 1.0)


func set_healing(on: bool) -> void:
	_healing = on


func set_spent() -> void:
	_spent = true
	_level = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _px(at: Vector2, color: Color) -> void:
	draw_rect(Rect2(at * STEP - Vector2.ONE * STEP * 0.5, Vector2(STEP, STEP)), color)


func _draw() -> void:
	var share := 1.0 - LOW * (1.0 - _level)
	var water := WATER * share
	var water_at := Vector2(0.0, (WATER.y - water.y) * 0.5)
	for y in range(-ceili(BOWL.y) - 1, ceili(BOWL.y) + 3):
		for x in range(-ceili(BOWL.x) - 1, ceili(BOWL.x) + 2):
			var at := Vector2(x, y)
			var local := at / BOWL
			var shade := ((at - Vector2(-1.0, 2.5)) / (BOWL + Vector2(1.0, 1.0))).length()
			if local.length() > 1.0:
				if shade <= 1.0 and y > 0:
					_px(at, SHADOW)
				continue
			var cell := Vector2i(x, y)
			var color: Color
			var inner := (at / (WATER + Vector2(1.5, 1.0))).length()
			if local.length() > 0.9:
				color = OUTLINE
			elif inner > 1.0:
				# The rim: lit on the near side and to the right, moss on its shaded far side.
				var level := 0.45 + 0.25 * local.x + 0.25 * local.y
				color = NelvarPixelArt.ramp(STONE, level, cell)
				if local.y < -0.4 and local.x < 0.2 and NelvarPixelArt.hash01(x, y, _seed) < 0.45:
					color = NelvarPixelArt.ramp(MOSS, 0.4 + 0.3 * NelvarPixelArt.hash01(y, x, _seed), cell)
			else:
				var in_water := ((at - water_at) / water).length() <= 1.0 and not _spent
				if in_water:
					var w := (at - water_at) / water
					color = NelvarPixelArt.ramp(SKY, 0.5 - w.y * 0.35 + w.x * 0.15, cell)
				elif ((at - Vector2.ZERO) / WATER).length() <= 1.0 and (_level < 1.0 or _spent):
					color = WET if not _spent else NelvarPixelArt.ramp(STONE, 0.2, cell)
				else:
					color = NelvarPixelArt.ramp(STONE, 0.22 + 0.2 * (local.y + 1.0), cell)
			_px(at, color)
	if _spent:
		return
	# A cloud drifting over the water, and the sun's glint.
	var drift := fmod(_time * 0.6, water.x * 2.0) - water.x
	for offset: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(2, 0), Vector2(-1, 0), Vector2(0, -1), Vector2(1, -1)]:
		var at := water_at + Vector2(roundf(drift), -1.0) + offset
		if ((at - water_at) / water).length_squared() < 0.8:
			_px(at, CLOUD)
	var glint := water_at + Vector2(roundf(water.x * 0.45), roundf(-water.y * 0.3))
	if int(_time * 2.0) % 3 != 0:
		_px(glint, CLOUD)
	if not _healing:
		return
	# Rings running out over the water while it heals.
	for k in 2:
		var grow := fmod(_time * 0.9 + k * 0.5, 1.0)
		var axes := water * grow
		for i in 20:
			var at := water_at + Vector2.from_angle(TAU * i / 20.0) * axes
			_px(at.round(), Color(CLOUD, 0.8 * (1.0 - grow)))
