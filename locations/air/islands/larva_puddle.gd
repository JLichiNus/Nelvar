class_name NelvarLarvaPuddle
extends NelvarNestLook
## The Mosquitoes' nest on the islands (NelvarNest.look): rainwater standing in a hollow of
## mossy stones, dark and still, full of their larvae. The larvae wriggle up to the skin of
## the water and down again, a few grown ones hover over it. Wounded, stones of the rim are
## knocked out and the water runs low and muddy; broken, it is a cracked bed of mud in a
## ring of scattered stones.

## The pool's half axes (art px) and how high the rim's stones stand.
const HALF := Vector2(19.0, 9.0)
const RIM := 2
const STONE := [Color("4a4f57"), Color("6d737c"), Color("959ba3"), Color("b9bec4")]
const MOSS := Color("6f8f3a")
const MOSS_DARK := Color("4b6a2a")
const OUTLINE := Color("23262c")
const WATER := Color("1f3a44")
const WATER_DEEP := Color("142830")
const SHINE := Color("8fc4cf")
const MUD := Color("4a3a2a")
const MUD_DARK := Color("2e241a")
## A larva, and a grown one over the water (the Mosquito's own colours).
const LARVA := Color("0d1418")
const LARVA_LIGHT := Color("5c5868")
const GNAT := Color("34313d")
const GNAT_WING := Color(0.86, 0.95, 1.0, 0.7)

## [cell, phase] of each larva, in the water.
var _larvae: Array[Array] = []


## What it covers on screen, from its origin (world units): the nest is hit there.
static func drawn() -> Rect2:
	return Rect2(-(HALF.x + 2.0) * STEP, -(HALF.y + RIM + 2.0) * STEP, (HALF.x * 2.0 + 5.0) * STEP,
		(HALF.y * 2.0 + RIM + 4.0) * STEP)


func _build(rng: RandomNumberGenerator) -> void:
	_larvae.clear()
	# The water, lower as the nest is wounded; mud when broken.
	var water := HALF - Vector2(1.5, 1.0)
	for y in range(-ceili(water.y), ceili(water.y) + 1):
		for x in range(-ceili(water.x), ceili(water.x) + 1):
			var d := Vector2(x / water.x, y / water.y).length()
			if d > 1.0:
				continue
			var color := WATER_DEEP if d < 0.55 else WATER
			if broken:
				color = MUD_DARK if (x * 3 + y * 7 + rng.randi_range(0, 9)) % 11 == 0 else MUD
			elif d > 1.0 - lost * 0.6:
				# The water draws back from the rim.
				color = MUD
			cell(Vector2(x, y), color)
	if not broken:
		# The sky in the water, upper left.
		for k in 5:
			cell(Vector2(-water.x * 0.45 + k, -water.y * 0.45 + (k % 2)), SHINE)
		for i in 7:
			var at := Vector2(rng.randf_range(-water.x, water.x) * 0.75, rng.randf_range(-water.y, water.y) * 0.65).round()
			_larvae.append([at, rng.randf() * TAU])
	# The stones of the rim, the back ones higher; knocked out by the wound.
	var count := 26
	for i in count:
		var angle := TAU * (i + rng.randf_range(-0.25, 0.25)) / count
		var out := 1.0 if not broken else rng.randf_range(1.1, 1.7)
		if not broken and rng.randf() < lost * 0.4:
			out = rng.randf_range(1.25, 1.5)
		var at := Vector2(cos(angle) * (HALF.x + 0.5) * out, sin(angle) * (HALF.y + 0.5) * out).round()
		var size := rng.randi_range(1, 2)
		var tall := 0 if broken else (RIM if sin(angle) < -0.2 else 1)
		_stone(at, size, tall, rng)


## A stone `size` wide each way from `at`, `tall` cells up from it, lit from the upper left.
func _stone(at: Vector2, size: int, tall: int, rng: RandomNumberGenerator) -> void:
	for y in range(-size - tall, size + 1):
		for x in range(-size, size + 1):
			var edge := absi(x) == size or y == -size - tall or y == size
			var light := clampi(2 - x + (1 if y < -tall else 0), 0, 3)
			var color: Color = OUTLINE if edge else STONE[light]
			if not edge and y == -size - tall + 1 and rng.randf() < 0.5:
				color = MOSS if x <= 0 else MOSS_DARK
			cell(at + Vector2(x, y), color)


func _draw_live() -> void:
	if broken:
		return
	for i in _larvae.size():
		var at: Vector2 = _larvae[i][0]
		var phase: float = _larvae[i][1]
		var wave := sin(time * 1.3 + phase)
		# Down in the dark water most of the time; up at the skin, wriggling.
		if wave < -0.2:
			continue
		var flick := int(time * 6.0 + i) % 2 == 0
		var color := LARVA if wave < 0.6 else LARVA_LIGHT
		live_cell(at, color)
		live_cell(at + Vector2(1.0, 0.0), color)
		# The tail flicks up and down.
		live_cell(at + Vector2(2.0, -1.0 if flick else 1.0), color)
	# Grown ones hovering low over the water, each on its own little loop.
	for k in 2 + int(lost * 3.0):
		var loop := time * (1.7 + k * 0.4) + k * 2.1
		var at := Vector2(roundf(sin(loop) * HALF.x * 0.6), roundf(-HALF.y - 3.0 - 2.0 * cos(loop * 1.3) - k))
		live_cell(at, GNAT)
		if int(time * 10.0 + k) % 2 == 0:
			live_cell(at + Vector2(-1.0, -1.0), GNAT_WING)
			live_cell(at + Vector2(1.0, -1.0), GNAT_WING)
