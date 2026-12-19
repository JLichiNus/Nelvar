class_name NelvarGrassNest
extends NelvarNestLook
## The Runners' nest on the islands (NelvarNest.look): a clump of the islands' meadow grass
## grown tall, taller than the Wanderer, pale flowers on a few stems; in its parted front a
## round bowl woven of pale dry grass and lined with white down, and in it the speckled
## eggs in the Runner's own lavender, an orange feather of a crest caught on the rim. The
## wind of the islands pulls tufts of down off it; now and then an egg rocks and a beak
## pokes out of a crack. Wounded, blades snap and hang and the eggs crack; broken, the grass
## is trampled flat round a torn bowl of shells and scattered down.

## The clump's half width, the tallest blade and the bowl's half axes (art px).
const HALF := 17
const TALL := 28
const BOWL := Vector2(8.0, 3.5)
const BOWL_Y := -2.0
## The islands' meadow (NelvarTreePainter.MEADOW) and their tufts (NelvarTerrainPainter).
const MEADOW := NelvarTreePainter.MEADOW
const TUFT_STEM := Color("5e9c6c")
const TUFT_TIP := Color("c4e8b0")
const TUFT_TIP_BRIGHT := Color("def2c8")
const OUTLINE := Color("3c5c58")
const DEEP := Color("4a8460")
const BLOSSOMS := NelvarPropPainter.BLOSSOMS
## Dry grass, the islands' dirt grown pale, and the down.
const STRAW: Array[Color] = [Color("8c7c76"), Color("a8988e"), Color("c4b6a8"), Color("e2d8c8")]
const STRAW_OUTLINE := Color("5c5060")
const DOWN := Color("f8f6ff")
const DOWN_SHADE := Color("dcd6f0")
## The eggs, the Runner's own colours.
const EGG := Color("dcd6f0")
const EGG_SHADE := Color("a99ccc")
const EGG_LIGHT := Color("f8f6ff")
const EGG_OUTLINE := Color("3b2a4f")
const SPECK := Color("8c7fb4")
const CREST := Color("f08a3c")
const CREST_DARK := Color("a8481e")

## The eggs' middles (art px), for the live part.
var _eggs: Array[Vector2] = []


## What it covers on screen, from its origin (world units): the nest is hit there.
static func drawn() -> Rect2:
	return Rect2(-(HALF + 2) * STEP, -(TALL + 2) * STEP, (HALF * 2 + 5) * STEP, (TALL + 7) * STEP)


func _build(rng: RandomNumberGenerator) -> void:
	_eggs.clear()
	ellipse(Vector2(-2.0, 2.0), Vector2(HALF + 2, 4.0), NelvarPixelArt.SHADOW, NelvarPixelArt.SHADOW)
	# The blades round the bowl: tall at the back, short at the sides, parted in front;
	# broken ones hang halfway, trampled ones lie flat. Back to front, so the near ones
	# stand over the far.
	var blades: Array[Array] = []
	for i in 52:
		var x := rng.randi_range(-HALF, HALF)
		var y := rng.randi_range(-4, 3)
		var across := absf(x) / float(HALF)
		var height := lerpf(TALL, TALL * 0.4, across) * rng.randf_range(0.65, 1.0)
		if y > -1 and absf(x) < BOWL.x + 3.0:
			continue
		if y > 0:
			height *= 0.55
		var flower := rng.randf() < 0.18 and height > TALL * 0.5
		blades.append([Vector2(x, y), height, rng.randf_range(-0.3, 0.3), rng.randf() < lost * 0.7, flower])
	blades.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector2).y < (b[0] as Vector2).y)
	for blade in blades:
		if (blade[0] as Vector2).y <= BOWL_Y:
			_blade(blade, rng)
	_bowl(rng)
	for blade in blades:
		if (blade[0] as Vector2).y > BOWL_Y:
			_blade(blade, rng)


## A blade from its foot up, leaning, two cells wide at the foot, lit from the right and
## lighter toward its tip as the islands' tufts are; `snapped` bends it over, a broken
## nest lays it flat.
func _blade(blade: Array, rng: RandomNumberGenerator) -> void:
	var foot: Vector2 = blade[0]
	var height: float = blade[1]
	var lean: float = blade[2]
	var snapped: bool = blade[3]
	var flower: bool = blade[4]
	if broken:
		# Flat on the ground, pointing out from the middle.
		var out := signf(foot.x) if foot.x != 0.0 else 1.0
		for k in roundi(height * 0.4):
			var at := foot + Vector2(out * k, 0.0)
			cell(at, (DEEP if k % 2 == 0 else TUFT_STEM) if k % 4 != 3 else STRAW[1])
		return
	var top := roundi(height * (0.5 if snapped else 1.0))
	var at := foot
	for k in top:
		at = foot + Vector2(roundf(lean * k * k / maxf(height, 1.0)), -k)
		var up := k / maxf(height, 1.0)
		# The far blades in the clump's shade, the near ones in the sun.
		var level := -0.08 + up * 0.55 + foot.y * 0.04
		cell(at, NelvarPixelArt.ramp(MEADOW, level, Vector2i(at)))
		if k < top * 0.6:
			# The shaded left side, darker down at the foot.
			cell(at + Vector2(-1.0, 0.0), OUTLINE if k < 2 else (DEEP if k < top * 0.3 else TUFT_STEM))
	if snapped:
		# The broken top hangs down beside it, drying.
		var side := 1.0 if lean >= 0.0 else -1.0
		for k in roundi(height * 0.3):
			cell(at + Vector2(side * (1 + k / 2), k), STRAW[2] if k % 2 != 0 else STRAW[1])
	elif flower:
		var petal: Color = BLOSSOMS[rng.randi_range(0, BLOSSOMS.size() - 1)]
		for offset: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
			cell(at + Vector2(0.0, -1.0) + offset, petal)
		cell(at + Vector2(0.0, -1.0), Color("f6e6a0"))
	else:
		cell(at, TUFT_TIP_BRIGHT if rng.randf() < 0.5 else TUFT_TIP)


## The woven bowl, lined with down, and the eggs in it.
func _bowl(rng: RandomNumberGenerator) -> void:
	var middle := Vector2(0.0, BOWL_Y)
	var torn := func(at: Vector2) -> bool:
		return broken and (at.x > BOWL.x * 0.2 and at.y < 0.0 or rng.randf() < 0.25)
	lit_ellipse(middle + Vector2(0.0, 1.0), BOWL + Vector2(1.0, 1.0), STRAW, STRAW_OUTLINE, 0.0, 1.0, torn)
	# The weave: darker stitches across the outside.
	for x in range(-ceili(BOWL.x), ceili(BOWL.x) + 1):
		if (x + _seed) % 3 == 0 and not (broken and x > BOWL.x * 0.2):
			cell(middle + Vector2(x, 2.0 + (x % 2)), STRAW[0])
	# The inside, lined with down; pale straw where the down is torn out.
	for y in range(-ceili(BOWL.y - 1.0), ceili(BOWL.y - 1.0)):
		for x in range(-ceili(BOWL.x - 1.5), ceili(BOWL.x - 1.5) + 1):
			var local := Vector2(x / (BOWL.x - 1.5), y / (BOWL.y - 1.0))
			if local.length_squared() > 1.0:
				continue
			var color := DOWN if local.y < -0.2 or local.x > 0.3 else DOWN_SHADE
			if (broken or lost >= 0.5) and rng.randf() < 0.35:
				color = STRAW[1]
			cell(middle + Vector2(x, y - 0.5).round(), color)
	# Tufts of down sticking up over the rim.
	for i in 4:
		var at := middle + Vector2(rng.randf_range(-BOWL.x, BOWL.x), -BOWL.y + rng.randf_range(-0.5, 0.5)).round()
		cell(at, DOWN)
		cell(at + Vector2(0.0, -1.0), DOWN_SHADE)
	# The crest's feather caught on the rim.
	for k in 4:
		cell(middle + Vector2(BOWL.x - 1.0 + k, -BOWL.y + 2.0 - k * 0.5).round(), CREST if k % 2 != 0 else CREST_DARK)
	var count := 3 + (_seed % 2)
	for i in count:
		var at := middle + Vector2(-4.0 + i * 3.0 + rng.randi_range(-1, 0), rng.randi_range(-1, 0))
		if broken:
			# Empty halves of shell, some of them blown out onto the grass.
			at += Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(0.0, 6.0)).round()
		_eggs.append(at)
		_egg(at, rng, broken or lost >= 0.5 and i % 2 == 0)
	if broken:
		for i in 8:
			var at := Vector2(rng.randf_range(-HALF, HALF), rng.randf_range(-3.0, 4.0)).round()
			cell(at, DOWN)


func _egg(at: Vector2, rng: RandomNumberGenerator, cracked: bool) -> void:
	for y in range(-2, 2):
		for x in range(-1, 2):
			if absi(x) == 1 and (y == -2 or y == 1):
				continue
			var color := EGG_LIGHT if x > 0 and y < 0 else (EGG_SHADE if x < 0 or y > 0 else EGG)
			if cracked and y == -2:
				continue
			cell(at + Vector2(x, y), color)
	cell(at + Vector2(rng.randi_range(-1, 1), rng.randi_range(-1, 0)), SPECK)
	if cracked:
		cell(at + Vector2(-1.0, -1.0), EGG_OUTLINE)
		cell(at + Vector2(1.0, -1.0), EGG_OUTLINE)
	else:
		cell(at + Vector2(-2.0, 0.0), EGG_OUTLINE)
		cell(at + Vector2(2.0, 0.0), EGG_OUTLINE)


func _draw_live() -> void:
	if broken or _eggs.is_empty():
		return
	# The wind pulls tufts of down off the rim and carries them away, rising.
	for k in 2:
		var drift := fmod(time * 0.45 + k * 0.5, 1.0)
		var from := Vector2(-BOWL.x * 0.5 + k * BOWL.x, BOWL_Y - BOWL.y)
		var at := from + Vector2(roundf(drift * 26.0), roundf(-drift * 14.0 - sin(drift * 9.0 + k) * 1.5))
		live_cell(at, DOWN if drift < 0.7 else DOWN_SHADE)
	# One egg at a time rocks, and a beak comes out of its crack.
	var turn := int(time / 2.4) % _eggs.size()
	var beat := fmod(time, 2.4)
	if beat > 1.2:
		return
	var at := _eggs[turn]
	var rock := 1.0 if int(beat * 8.0) % 2 == 0 else -1.0
	live_cell(at + Vector2(rock, -2.0), EGG_LIGHT)
	if beat > 0.5:
		live_cell(at + Vector2(0.0, -3.0), CREST)
		live_cell(at + Vector2(1.0, -3.0), CREST_DARK)
