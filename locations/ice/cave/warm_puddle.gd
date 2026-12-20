class_name NelvarWarmPuddle
extends Node2D
## Источник's look in the ice cave (NelvarSpring.look, GDD §3.9): a warm puddle welling up
## through the floor of Тайник's grotto — teal water with a gold gleam, a rim of wet dark
## stone where no frost holds, bubbles coming up and steam rising off it. The water sinks
## as the spring gives (set_level()); while it heals the gleam brightens and it bubbles
## more (set_healing()); spent, only a wet stain is left. Its origin is the puddle's middle
## on the floor; it lies under the actors.

const STEP := NelvarIceData.PIXEL
const RIM := Color8(40, 50, 64)
const WET := Color8(58, 70, 86)
const DEEP := Color8(38, 118, 122)
const SHALLOW := Color8(92, 178, 164)
const GLEAM := Color8(250, 214, 140)
const LIGHT := Color8(196, 240, 226)
const STEAM := Color(0.92, 0.95, 0.97)
## Steam wisps and bubbles at a time.
const WISPS := 6
const BUBBLES := 4

## The puddle is this much as tall as it is wide (the spring heals over the same oval:
## NelvarSpring.squash).
const SQUASH := 0.6
## The puddle's half axes, art pixels (from the spring's radius: setup()).
var half := Vector2i(12, 7)
var level := 1.0
var healing := false
var spent := false

## [cell, edge noise] of the puddle's area, built once.
var _cells: Array[Array] = []
var _time := 0.0
var _rng := RandomNumberGenerator.new()
## Per wisp: [x art px, y art px, age, life]; per bubble: [x, y, age, life].
var _wisps: Array[Array] = []
var _bubbles: Array[Array] = []


func setup(radius: float, appearance_seed: int) -> void:
	_rng.seed = appearance_seed
	half = Vector2i(roundi(radius / STEP) + 2, roundi((radius / STEP + 2.0) * SQUASH))
	_cells.clear()
	var salt := _rng.randi() & 0xffff
	for y in range(-half.y - 1, half.y + 2):
		for x in range(-half.x - 1, half.x + 2):
			var angle := atan2(float(y) / half.y, float(x) / half.x)
			var edge := 1.0 + 0.12 * (NelvarPixelArt.value_noise(cos(angle) * 2.0 + 3.0, sin(angle) * 2.0 + 3.0, salt) - 0.5)
			var d := Vector2(float(x) / half.x, float(y) / half.y).length() / edge
			if d <= 1.08:
				_cells.append([Vector2i(x, y), d])
	for i in WISPS:
		_wisps.append(_new_wisp(true))
	for i in BUBBLES:
		_bubbles.append(_new_bubble(true))
	queue_redraw()


func set_level(left: float) -> void:
	level = clampf(left, 0.0, 1.0)


func set_healing(on: bool) -> void:
	healing = on


func set_spent() -> void:
	spent = true
	level = 0.0
	queue_redraw()


func _new_wisp(fresh: bool) -> Array:
	var reach := 0.4 + 0.5 * level
	return [_rng.randf_range(-half.x, half.x) * reach, _rng.randf_range(-half.y, half.y) * reach * 0.6,
		_rng.randf_range(0.0, 2.0) if fresh else 0.0, _rng.randf_range(1.4, 2.4)]


func _new_bubble(fresh: bool) -> Array:
	var reach := 0.3 + 0.5 * level
	return [roundf(_rng.randf_range(-half.x, half.x) * reach), roundf(_rng.randf_range(-half.y, half.y) * reach),
		_rng.randf_range(0.0, 0.8) if fresh else 0.0, _rng.randf_range(0.35, 0.8)]


func _process(delta: float) -> void:
	if spent:
		return
	_time += delta
	var speed := 1.6 if healing else 1.0
	for i in _wisps.size():
		_wisps[i][2] += delta
		if _wisps[i][2] >= _wisps[i][3]:
			_wisps[i] = _new_wisp(false)
	for i in _bubbles.size():
		_bubbles[i][2] += delta * speed
		if _bubbles[i][2] >= _bubbles[i][3]:
			_bubbles[i] = _new_bubble(false)
	queue_redraw()


func _draw() -> void:
	var cell := Vector2(STEP, STEP)
	# The water's reach shrinks as the spring gives; round it lies the wet stone.
	var water := 0.0 if spent else 0.45 + 0.55 * level
	var gleam := 0.35 + 0.2 * sin(_time * 1.7) + (0.3 if healing else 0.0)
	for entry in _cells:
		var at: Vector2i = entry[0]
		var d: float = entry[1]
		var color := RIM if d > 0.92 else WET
		if d <= water * 0.92:
			var depth := d / maxf(water * 0.92, 0.01)
			color = DEEP.lerp(SHALLOW, smoothstep(0.3, 1.0, depth))
			# The gold gleam: a ring of warm light on the water.
			var ring := 1.0 - absf(depth - 0.55) / 0.25
			if ring > 0.0:
				color = color.lerp(GLEAM, clampf(ring, 0.0, 1.0) * gleam * 0.5)
			# A glint up to the left, where the light falls.
			if at.y == -roundi(half.y * 0.4 * water) and at.x < 0 and at.x > -roundi(half.x * 0.6 * water):
				color = LIGHT
		elif spent and d < 0.8:
			color = WET.darkened(0.1)
		draw_rect(Rect2(Vector2(at) * STEP - cell * 0.5, cell), color)
	if spent:
		return
	for bubble in _bubbles:
		var share: float = bubble[2] / bubble[3]
		var at := Vector2(bubble[0], bubble[1]) * STEP
		if Vector2(bubble[0] / half.x, bubble[1] / half.y).length() > water * 0.85:
			continue
		var color := LIGHT if share < 0.8 else Color(1.0, 1.0, 1.0, 0.9)
		draw_rect(Rect2(at - cell * 0.5, cell), color)
		if share > 0.5 and share < 0.8:
			draw_rect(Rect2(at - cell * 0.5 + Vector2(STEP, 0.0), cell), Color(LIGHT, 0.6))
	for wisp in _wisps:
		var age: float = wisp[2]
		var life: float = wisp[3]
		var share := age / life
		var rise := age * 9.0
		var drift := sin(age * 2.0 + float(wisp[0])) * 1.2
		var alpha := 0.45 * sin(share * PI) * (0.5 + 0.5 * level)
		for k in 3:
			var at := Vector2(roundf(float(wisp[0]) + drift + k * 0.4), roundf(float(wisp[1]) - rise - k)) * STEP
			draw_rect(Rect2(at - cell * 0.5, cell), Color(STEAM, alpha * (1.0 - k * 0.25)))
