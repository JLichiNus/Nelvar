class_name NelvarBubbleNest
extends Node2D
## The Whistlers' nest in the giant forest (NelvarNest.look): a cluster of straw-coloured
## sacks, half see-through, clinging low to the bark of a giant, in each a dark curled
## Whistler not yet grown. They breathe slowly, each in its own time. The origin is the foot
## of the bark (sorted among the actors there, over the trunk); the cluster is drawn up the
## bark from it. Wounded (set_wound()), the sacks burst one by one into torn husks; broken
## (set_broken()), all of them are torn and dull.

const STEP := NelvarEarthData.PIXEL
const OUTLINE := Color(0.42, 0.3, 0.1)
const SKIN := Color(0.95, 0.84, 0.52, 0.9)
const SKIN_DARK := Color(0.8, 0.66, 0.34, 0.9)
const SHINE := Color(1.0, 0.98, 0.88)
## The Whistler curled inside, seen through the skin.
const CURLED := Color(0.62, 0.48, 0.2, 0.9)
const CURLED_EYE := Color(0.2, 0.14, 0.06)
const TORN := Color(0.6, 0.48, 0.24, 0.9)
## Seconds between the breathing's steps (it is redrawn only then).
const BREATH_STEP := 0.12
## Where the sacks' middles may be (art px from the origin) and their largest radius.
const SPREAD := 14
const RISE := 34
const BIGGEST := 9

## Each sack: [centre (art px), radius (art px), phase].
var _sacks: Array[Array] = []
var _torn := 0
var _broken := false
var _time := 0.0
var _redraw_left := 0.0


## What it covers on screen, from its origin (world units): the nest is hit there.
static func drawn() -> Rect2:
	var half := (SPREAD + BIGGEST) * STEP
	return Rect2(-half, -(RISE + BIGGEST) * STEP, half * 2.0, (RISE + BIGGEST + 1) * STEP)


func setup(appearance_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = appearance_seed
	_sacks.clear()
	var count := rng.randi_range(7, 9)
	var tries := 0
	while _sacks.size() < count and tries < 300:
		tries += 1
		var radius := rng.randi_range(5, BIGGEST)
		var at := Vector2(rng.randi_range(-SPREAD, SPREAD), -rng.randi_range(radius, RISE))
		# Fewer and smaller up the bark; they touch, never overlap much.
		if at.y < -22 and radius > 6:
			continue
		var fits := true
		for sack in _sacks:
			if at.distance_to(sack[0]) < (radius + float(sack[1])) * 0.8:
				fits = false
				break
		if fits:
			_sacks.append([at, radius, rng.randf() * TAU])
	# The higher first, so a sack lower down covers the ones behind it.
	_sacks.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector2).y < (b[0] as Vector2).y)
	queue_redraw()


func set_wound(lost: float) -> void:
	var torn := floori(lost * _sacks.size())
	if torn != _torn:
		_torn = torn
		queue_redraw()


func set_broken() -> void:
	_broken = true
	_torn = _sacks.size()
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	_redraw_left -= delta
	if _redraw_left <= 0.0 and not _broken:
		_redraw_left = BREATH_STEP
		queue_redraw()


func _draw() -> void:
	# The sacks burst from the top down: the first torn are the highest.
	for i in _sacks.size():
		var sack: Array = _sacks[i]
		var center: Vector2 = sack[0]
		var radius: float = sack[1]
		if i < _torn:
			_husk(center, radius, i)
			continue
		var breath := roundf(0.6 * sin(_time * 1.6 + float(sack[2])))
		_sack(center, radius + breath)


func _cell(at: Vector2, color: Color) -> void:
	draw_rect(Rect2(at * STEP - Vector2(STEP * 0.5, STEP * 0.5), Vector2(STEP, STEP)), color)


func _sack(center: Vector2, radius: float) -> void:
	var reach := ceili(radius)
	for y in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			var d := Vector2(x, y).length()
			if d > radius:
				continue
			var color := SKIN if x - y < reach * 0.6 else SKIN_DARK
			if d > radius - 1.0:
				color = OUTLINE
			elif d < radius * 0.5 and x + y > -radius * 0.4:
				color = CURLED
			_cell(center + Vector2(x, y), color)
	# The little one's eye, and the shine on the skin.
	_cell(center + Vector2(ceilf(radius * 0.2), 0.0), CURLED_EYE)
	var shine := center + Vector2(-ceilf(radius * 0.5), -ceilf(radius * 0.5))
	_cell(shine, SHINE)
	_cell(shine + Vector2(1.0, 0.0), SHINE)
	_cell(shine + Vector2(0.0, 1.0), SHINE)


func _husk(center: Vector2, radius: float, index: int) -> void:
	var reach := ceili(radius)
	for y in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			var d := Vector2(x, y).length()
			# The lower rim of the burst skin hangs on; the top is gone.
			if d <= radius and d > radius - 1.0 and (y >= 0 or (x + y + index) % 3 == 0):
				_cell(center + Vector2(x, y), TORN.darkened(0.25 if _broken else 0.0))
