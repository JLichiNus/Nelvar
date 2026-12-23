class_name NelvarMagmaClutch
extends NelvarNestLook
## The Fire Sharks' nest on the volcano (NelvarNest.look): their clutch in the lava by the
## shore, a heap of round eggs of black slag half sunk in it, light glowing through the seams
## of their shells, and the lava round it always bubbling. Wounded, the eggs split one by one
## and their seams open bright; broken, the shells lie open and dull, sinking.

## The clutch's half axes (art px) and how far round it the lava bubbles.
const HALF := Vector2(15.0, 8.0)
const BUBBLING := Vector2(19.0, 11.0)
## Shells, the Fire Shark's own colours.
const SHELL := [Color("120c0a"), Color("2a1d18"), Color("4a332a")]
const OUTLINE := Color("0d0806")
const SEAM := Color("ff8a2a")
const SEAM_HOT := Color("ffd36b")
const SPLIT := Color("fff1c4")
const DULL := Color("3a2420")
const CRUST := Color(0.16, 0.08, 0.05, 0.85)
const BUBBLE := Color("ffe9a8")
const BUBBLE_RIM := Color("8a2c10")

## Each egg: [middle (art px), radius (art px)], the higher first.
var _eggs: Array[Array] = []
## Each bubble: [cell, phase].
var _bubbles: Array[Array] = []


## What it covers on screen, from its origin (world units): the nest is hit there.
static func drawn() -> Rect2:
	return Rect2(-(HALF.x + 2.0) * STEP, -(HALF.y + 4.0) * STEP, (HALF.x * 2.0 + 5.0) * STEP, (HALF.y * 2.0 + 7.0) * STEP)


func _build(rng: RandomNumberGenerator) -> void:
	_eggs.clear()
	_bubbles.clear()
	# A crust of cooling slag round the clutch.
	for y in range(-ceili(HALF.y), ceili(HALF.y) + 1):
		for x in range(-ceili(HALF.x), ceili(HALF.x) + 1):
			var d := Vector2(x / HALF.x, y / HALF.y).length()
			if d <= 1.0 and rng.randf() < 1.15 - d:
				cell(Vector2(x, y), CRUST)
	var tries := 0
	while _eggs.size() < 7 and tries < 200:
		tries += 1
		var radius := rng.randi_range(4, 5)
		var at := Vector2(rng.randi_range(-int(HALF.x) + radius, int(HALF.x) - radius),
			rng.randi_range(-int(HALF.y) + 1, int(HALF.y) - radius))
		if _eggs.any(func(egg: Array) -> bool: return at.distance_to(egg[0]) < (radius + int(egg[1])) * 0.85):
			continue
		_eggs.append([at, radius])
	_eggs.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector2).y < (b[0] as Vector2).y)
	var split := _eggs.size() if broken else floori(lost * _eggs.size())
	for i in _eggs.size():
		_egg(_eggs[i][0], _eggs[i][1], i < split, rng)
	for i in 9:
		var angle := rng.randf() * TAU
		var out := rng.randf_range(0.75, 1.0)
		_bubbles.append([Vector2(cos(angle) * BUBBLING.x * out, sin(angle) * BUBBLING.y * out).round(), rng.randf() * TAU])


## An egg half sunk: a dome of slag over the lava, lit from the upper left, light glowing
## through the cracks of its shell; split, its top is gone and its hollow shines (or lies
## dull once the clutch is broken).
func _egg(middle: Vector2, radius: int, split: bool, rng: RandomNumberGenerator) -> void:
	var tall := radius * 1.2
	var lid := -roundi(tall * 0.35)
	for y in range(-ceili(tall), 1):
		for x in range(-radius, radius + 1):
			var d := Vector2(x / float(radius), y / tall).length()
			if d > 1.0:
				continue
			var lit := clampf(0.5 - x / float(radius) * 0.5 - y / tall * 0.4, 0.0, 1.0)
			var color: Color = SHELL[clampi(roundi(lit * 2.0), 0, 2)]
			var edge := Vector2((absf(x) + 1.0) / radius, y / tall).length() > 1.0 \
				or Vector2(x / float(radius), (y - 1.0) / tall).length() > 1.0 or y == 0
			if edge:
				color = OUTLINE
			if split and y < lid:
				continue
			if split and y == lid and not edge:
				color = DULL if broken else SPLIT
			cell(middle + Vector2(x, y), color)
	if split:
		if not broken:
			cell(middle + Vector2(0.0, lid + 1), SEAM_HOT)
		return
	# Two jagged cracks down the shell, glowing.
	for crack in 2:
		var at := Vector2(rng.randi_range(-radius + 2, radius - 2), -roundi(tall) + 2)
		for k in roundi(tall) - 2:
			cell(middle + at, SEAM if k > 0 else SEAM_HOT)
			at += Vector2(rng.randi_range(-1, 1), 1.0)
			if absf(at.x) > radius - 2:
				break


func _draw_live() -> void:
	if broken:
		return
	# The lava bubbles: each swells, pops and comes back after a while.
	for i in _bubbles.size():
		var at: Vector2 = _bubbles[i][0]
		var beat := fmod(time * 0.9 + float(_bubbles[i][1]), TAU) / TAU
		if beat > 0.45:
			continue
		if beat < 0.3:
			live_cell(at, BUBBLE)
			if beat > 0.15:
				live_cell(at + Vector2(1.0, 0.0), BUBBLE)
				live_cell(at + Vector2(0.0, 1.0), BUBBLE_RIM)
				live_cell(at + Vector2(1.0, 1.0), BUBBLE_RIM)
		else:
			# Popped: a ring of spatter.
			for side: Vector2 in [Vector2(-1, 0), Vector2(2, 0), Vector2(0, -1), Vector2(1, 1)]:
				live_cell(at + side, BUBBLE_RIM)
	# The seams pulse: one egg at a time glows hot.
	var hot := int(time * 1.5) % maxi(_eggs.size(), 1)
	var split := floori(lost * _eggs.size())
	if hot >= split and hot < _eggs.size():
		var middle: Vector2 = _eggs[hot][0]
		var radius: int = _eggs[hot][1]
		live_cell(middle + Vector2(-1.0, -radius), SEAM_HOT)
		live_cell(middle + Vector2(-1.0, -radius + 1), SEAM_HOT)
