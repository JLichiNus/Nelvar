class_name NelvarSkaterClutch
extends NelvarNestLook
## The Skaters' nest in the ice cave (NelvarNest.look): seven clear eggs of ice heaped on the
## bare floor by a frozen lake, a dark larva curled in each, turning over now and then.
## Wounded, the eggs burst one by one, the top one first, and their larvae are gone; broken,
## low jagged shells stand among shards in a wet patch.

## [middle, half axes] of each egg (art px), back to front, and the order they burst in.
const EGGS := [
	[Vector2(-9.0, -9.0), Vector2(5.5, 7.0)], [Vector2(9.0, -9.0), Vector2(5.5, 7.0)],
	[Vector2(0.0, -14.0), Vector2(6.0, 8.5)],
	[Vector2(-16.0, -2.0), Vector2(5.0, 6.0)], [Vector2(16.0, -2.0), Vector2(5.0, 6.0)],
	[Vector2(-5.5, -1.0), Vector2(5.5, 6.5)], [Vector2(5.5, -1.0), Vector2(5.5, 6.5)],
]
const BURST_ORDER: Array[int] = [2, 0, 4, 5, 1, 3, 6]
## How many have burst just before it breaks.
const MOST_BURST := 5
const ICE := [Color("2a7fa8"), Color("43a8cc"), Color("6fd2ea"), Color("a6ecfa")]
const RIM_LIGHT := Color("b9f3ff")
const RIM_DARK := Color("2f8fb4")
const OUTLINE := Color("0b1024")
const HOLLOW := Color("153a5c")
const GLINT := Color("ffffff")
const LARVA := Color("2c2258")
const EYE := Color("ffe08a")
const WET := Color(0.1, 0.2, 0.36, 0.45)

## The whole eggs, for the larvae.
var _whole: Array[int] = []


## What it covers on screen, from its origin (world units): the nest is hit there.
static func drawn() -> Rect2:
	return Rect2(-22.0 * STEP, -24.0 * STEP, 45.0 * STEP, 31.0 * STEP)


func _build(rng: RandomNumberGenerator) -> void:
	_whole.clear()
	var burst := EGGS.size() if broken else roundi(lost * MOST_BURST)
	if broken:
		ellipse(Vector2(0.0, 2.0), Vector2(23.0, 6.0), WET, WET)
	for i in EGGS.size():
		var center: Vector2 = EGGS[i][0]
		var axes: Vector2 = EGGS[i][1]
		if BURST_ORDER.find(i) < burst:
			# The upper ones have nothing left to stand on once all is broken.
			if broken and center.y < -3.0:
				continue
			_shell(center, axes, rng)
		else:
			_whole.append(i)
			_egg(center, axes, rng)
	for i in burst * 5:
		var angle := rng.randf() * TAU
		var spread := rng.randf_range(0.95, 1.4)
		cell(Vector2(cos(angle) * 21.0 * spread, 2.0 + sin(angle) * 6.0 * spread).round(), ICE[rng.randi_range(1, 3)])


## A clear egg: lit from the upper left, a pale rim above and a blue one below.
func _egg(center: Vector2, axes: Vector2, rng: RandomNumberGenerator) -> void:
	for y in range(-ceili(axes.y) - 1, ceili(axes.y) + 2):
		for x in range(-ceili(axes.x) - 1, ceili(axes.x) + 2):
			var d := Vector2(x / axes.x, y / axes.y)
			var out := d.length()
			var at := center + Vector2(x, y)
			if out > 1.0:
				if Vector2(x / (axes.x + 1.0), y / (axes.y + 1.0)).length() <= 1.0:
					cell(at.round(), OUTLINE)
				continue
			var color: Color = ICE[clampi(int((0.62 - 0.3 * d.x - 0.45 * d.y) * 3.2), 0, 3)]
			if out > 0.84:
				color = RIM_LIGHT if d.y < 0.0 else RIM_DARK
			cell(at.round(), color)
	var tall := rng.randi_range(2, 3)
	for k in tall:
		cell((center + Vector2(-axes.x * 0.5, -axes.y * 0.55 + k)).round(), GLINT)


## What is left of a burst one: the lower half, its edge jagged, dark and empty inside.
func _shell(center: Vector2, axes: Vector2, rng: RandomNumberGenerator) -> void:
	for x in range(-ceili(axes.x) - 1, ceili(axes.x) + 2):
		var edge := rng.randi_range(-1, 2)
		for y in range(edge, ceili(axes.y) + 2):
			var at := (center + Vector2(x, y)).round()
			var out := Vector2(x / axes.x, y / axes.y).length()
			if out > 1.0:
				if Vector2(x / (axes.x + 1.0), y / (axes.y + 1.0)).length() <= 1.0:
					cell(at, OUTLINE)
				continue
			cell(at, RIM_LIGHT if y == edge else HOLLOW if y < edge + 3 and out < 0.8 else ICE[1] if x < 0 else ICE[0])


## A curled larva in every whole egg, turning over now and then, its eye shut in a blink.
func _draw_live() -> void:
	if broken:
		return
	for i in _whole:
		var center: Vector2 = EGGS[i][0]
		var turn := i * 1.7 + 0.5 * sin(time * 0.9 + i * 2.3) + (sin(time * 9.0) * 0.25 if sin(time * 0.7 + i * 1.9) > 0.86 else 0.0)
		for k in 9:
			var angle := turn + k * 0.55
			var at := (center + Vector2(cos(angle) * 2.3, 1.0 + sin(angle) * 2.8)).round()
			live_cell(at, LARVA)
			if k > 1 and k < 7:
				live_cell((center + Vector2(cos(angle) * 1.4, 1.0 + sin(angle) * 1.8)).round(), LARVA)
		if int(time * 3.0 + i) % 9 != 0:
			live_cell((center + Vector2(cos(turn) * 2.3, 1.0 + sin(turn) * 2.8)).round(), EYE)
