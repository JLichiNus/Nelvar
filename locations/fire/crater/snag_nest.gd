class_name NelvarSnagNest
extends NelvarNestLook
## The Pterodactyls' nest on the volcano (NelvarNest.look): a charred snag, its top broken
## off, embers still glinting in the cracks of the bark, and on the broken top a heap of
## burnt twigs and bones with big bone-coloured eggs in it. Now and then an egg rocks and
## ash sifts down. Wounded, twigs and bones fall off the heap to the foot; broken, the snag
## has snapped in two and the heap lies at its foot with the shells smashed.

## The trunk's half width and height, the heap's half axes (art px).
const TRUNK := 3
const HEIGHT := 30
const HEAP := Vector2(12.0, 5.0)
const BARK := [Color("120c0b"), Color("231917"), Color("3a2b26"), Color("54413a")]
const OUTLINE := Color("0a0606")
const EMBER := Color("ff8a2a")
const EMBER_HOT := Color("ffd36b")
const TWIG := Color("2c201c")
const TWIG_LIGHT := Color("5a463c")
## The eggs and the bones, the Pterodactyl's own colours.
const EGG := Color("e8dcc2")
const EGG_SHADE := Color("b0a088")
const EGG_OUTLINE := Color("1c1220")
const ASH := Color(0.42, 0.38, 0.4, 0.85)
const SHADOW := Color(0.05, 0.02, 0.04, 0.4)

## Cracks in the bark that glint, and the eggs' middles (art px), for the live part.
var _embers: Array[Vector2] = []
var _eggs: Array[Vector2] = []


## What it covers on screen, from its origin (world units): the nest is hit there.
static func drawn() -> Rect2:
	return Rect2(-(HEAP.x + 2.0) * STEP, -(HEIGHT + HEAP.y * 2.0 + 4.0) * STEP, (HEAP.x * 2.0 + 5.0) * STEP,
		(HEIGHT + HEAP.y * 2.0 + 8.0) * STEP)


func _build(rng: RandomNumberGenerator) -> void:
	_embers.clear()
	_eggs.clear()
	ellipse(Vector2(0.0, 1.0), Vector2(TRUNK + 6.0, 3.0), SHADOW, SHADOW)
	var height := HEIGHT if not broken else HEIGHT / 2
	# The roots splay at the foot.
	for side: int in [-1, 1]:
		for k in 4:
			cell(Vector2(side * (TRUNK + k), -1 + k / 2), BARK[1] if k < 3 else OUTLINE)
	for y in range(-height, 1):
		var wobble := roundi(sin(float(y) * 0.35 + float(_seed % 7)) * 0.8)
		for x in range(-TRUNK, TRUNK + 1):
			var level := clampi(2 - (x + TRUNK) * 3 / (TRUNK * 2 + 1) + (1 if x < 0 else 0), 0, 3)
			var color: Color = BARK[level]
			if absi(x) == TRUNK:
				color = OUTLINE
			cell(Vector2(x + wobble, y), color)
		if rng.randf() < 0.18:
			var at := Vector2(rng.randi_range(-TRUNK + 1, TRUNK - 1) + wobble, y)
			cell(at, OUTLINE)
			if rng.randf() < 0.6:
				_embers.append(at)
	# The jagged break at the top.
	for x in range(-TRUNK, TRUNK + 1):
		for k in rng.randi_range(0, 3):
			cell(Vector2(x, -height - 1 - k), BARK[2] if k == 0 else BARK[3])
	if broken:
		# The top half lies beside it, and the heap scattered round the foot.
		for k in HEIGHT / 2:
			for t in range(-TRUNK + 1, TRUNK):
				cell(Vector2(TRUNK + 3 + k, -1 + t), BARK[1 + absi(t) % 2])
		_heap(Vector2(-6.0, 0.0), Vector2(HEAP.x, 2.0), rng, true)
		return
	_heap(Vector2(0.0, -height - 2), HEAP, rng, false)
	# What the wound has knocked down lies at the foot.
	for i in roundi(lost * 14.0):
		var at := Vector2(rng.randi_range(-int(HEAP.x), int(HEAP.x)), rng.randi_range(-1, 2))
		cell(at, TWIG_LIGHT if i % 3 != 0 else EGG_SHADE)
		cell(at + Vector2(1.0, 0.0), TWIG)


## The heap of twigs and bones round `middle`, the eggs in it (smashed when `smashed`).
func _heap(middle: Vector2, axes: Vector2, rng: RandomNumberGenerator, smashed: bool) -> void:
	var thin := 1.0 - lost * 0.45
	for i in roundi(60 * thin):
		var at := middle + Vector2(rng.randf_range(-axes.x, axes.x), rng.randf_range(-axes.y, axes.y * 0.6)).round()
		var length := rng.randi_range(2, 5)
		var lean := 1 if rng.randf() < 0.5 else -1
		var bone := rng.randf() < 0.12
		for k in length:
			var color := EGG_SHADE if bone else (TWIG_LIGHT if at.y < middle.y - 1.0 else TWIG)
			cell(at + Vector2(k * lean, -(k / 2)), color)
	# The heap's underside, sagging round the trunk.
	for x in range(-roundi(axes.x) + 1, roundi(axes.x)):
		var sag := roundf(axes.y * 0.6 * (1.0 - absf(x) / axes.x)) + 1.0
		cell(middle + Vector2(x, sag), OUTLINE)
		cell(middle + Vector2(x, sag - 1.0), TWIG)
	var count := 2 + (_seed % 2)
	for i in count:
		var at := middle + Vector2(-5.0 + i * 5.0, -axes.y + 1.0 + (i % 2))
		_eggs.append(at)
		_egg(at, smashed or lost >= 0.5 and i == 0)


func _egg(at: Vector2, cracked: bool) -> void:
	for y in range(-3, 2):
		for x in range(-2, 3):
			if absi(x) == 2 and (y <= -2 or y == 1):
				continue
			if cracked and y <= -2:
				continue
			var color := EGG if x <= 0 and y < 0 else EGG_SHADE
			if absi(x) == 2 or y == 1:
				color = EGG_OUTLINE
			cell(at + Vector2(x, y), color)
	if cracked:
		cell(at + Vector2(-1.0, -1.0), EGG_OUTLINE)
		cell(at + Vector2(1.0, -2.0), EGG_OUTLINE)


func _draw_live() -> void:
	if broken:
		return
	for i in _embers.size():
		var glow := sin(time * 1.1 + i * 1.7)
		if glow > 0.3:
			live_cell(_embers[i], EMBER_HOT if glow > 0.85 else EMBER)
	if _eggs.is_empty():
		return
	# One egg at a time rocks; ash sifts down off the heap.
	var turn := int(time / 3.0) % _eggs.size()
	var beat := fmod(time, 3.0)
	if beat < 1.0:
		var at := _eggs[turn]
		var rock := 1.0 if int(beat * 8.0) % 2 == 0 else -1.0
		live_cell(at + Vector2(rock, -3.0), EGG)
		var fall := beat * 18.0
		live_cell(Vector2(HEAP.x - 2.0, -HEIGHT + fall).round(), ASH)
		live_cell(Vector2(-HEAP.x + 3.0, -HEIGHT + fall * 0.8 + 2.0).round(), ASH)
