class_name NelvarGrassNest
extends NelvarNestLook
## The Runners' nest on the islands (NelvarNest.look): a clump of tall grass, taller than the
## Wanderer, and in its middle a bowl woven of dry blades with pale speckled eggs, an orange
## feather of a crest caught in it. Now and then an egg rocks and a beak pokes out of a crack.
## Wounded, the blades are broken down and the eggs crack; broken, the grass is trampled flat
## round a torn bowl of shells.

## The clump's half width, the tallest blade and the bowl's half axes (art px).
const HALF := 18
const TALL := 30
const BOWL := Vector2(8.0, 4.0)
const GRASS := [Color("3f6a2c"), Color("5d8a3a"), Color("7fae4a"), Color("a9cf6a")]
const GRASS_OUTLINE := Color("26401d")
const STRAW := Color("c9b779")
const STRAW_DARK := Color("8c7a48")
const STRAW_LIGHT := Color("e6d9a2")
## The eggs, the Runner's own colours.
const EGG := Color("dcd6f0")
const EGG_SHADE := Color("a99ccc")
const EGG_LIGHT := Color("f8f6ff")
const EGG_OUTLINE := Color("3b2a4f")
const SPECK := Color("8c7fb4")
const CREST := Color("f08a3c")
const CREST_DARK := Color("a8481e")
const SHADOW := Color(0.08, 0.12, 0.05, 0.35)

## The eggs' middles (art px), for the live part.
var _eggs: Array[Vector2] = []


## What it covers on screen, from its origin (world units): the nest is hit there.
static func drawn() -> Rect2:
	return Rect2(-(HALF + 1) * STEP, -(TALL + 1) * STEP, (HALF * 2 + 3) * STEP, (TALL + 6) * STEP)


func _build(rng: RandomNumberGenerator) -> void:
	_eggs.clear()
	ellipse(Vector2(0.0, 2.0), Vector2(HALF + 1, 4.0), SHADOW, SHADOW)
	# The blades behind and beside the bowl: tall at the back, short in front; broken ones
	# bend over halfway, trampled ones lie flat.
	var blades: Array[Array] = []
	for i in 46:
		var x := rng.randi_range(-HALF, HALF)
		var y := rng.randi_range(-3, 3)
		var across := absf(x) / float(HALF)
		var height := lerpf(TALL, TALL * 0.45, across) * rng.randf_range(0.7, 1.0)
		if y > 0 and absi(x) < BOWL.x + 2:
			height *= 0.35
		blades.append([Vector2(x, y), height, rng.randf_range(-0.35, 0.35), rng.randf() < lost * 0.8])
	blades.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector2).y < (b[0] as Vector2).y)
	for blade in blades:
		if (blade[0] as Vector2).y <= 0:
			_blade(blade, rng)
	_bowl(rng)
	for blade in blades:
		if (blade[0] as Vector2).y > 0:
			_blade(blade, rng)


## A blade from its foot up, leaning; `snapped` bends it over (a broken nest lays it flat).
func _blade(blade: Array, rng: RandomNumberGenerator) -> void:
	var foot: Vector2 = blade[0]
	var height: float = blade[1]
	var lean: float = blade[2]
	var snapped: bool = blade[3]
	if broken:
		# Flat on the ground, pointing out from the middle.
		var out := signf(foot.x) if foot.x != 0.0 else 1.0
		for k in roundi(height * 0.4):
			cell(foot + Vector2(out * k, 0.0), GRASS[1] if k % 3 != 0 else STRAW_DARK)
		return
	var shade := rng.randi_range(0, 3)
	var top := height * (0.5 if snapped else 1.0)
	for k in roundi(top):
		var at := foot + Vector2(roundf(lean * k * k / maxf(height, 1.0)), -k)
		var level := clampi(shade + (1 if k > top * 0.6 else 0) - (1 if k < 3 else 0), 0, 3)
		cell(at, GRASS[level])
		if k == 0:
			cell(at + Vector2(1.0, 0.0), GRASS_OUTLINE)
	if snapped:
		# The broken top hangs down beside it, drying.
		var bend := foot + Vector2(roundf(lean * top * top / maxf(height, 1.0)), -roundf(top))
		var side := 1.0 if lean >= 0.0 else -1.0
		for k in roundi(height * 0.3):
			cell(bend + Vector2(side * (1 + k / 2), k), STRAW if k % 2 != 0 else STRAW_DARK)


## The woven bowl and the eggs in it.
func _bowl(rng: RandomNumberGenerator) -> void:
	var middle := Vector2(0.0, -1.0)
	for y in range(-ceili(BOWL.y), ceili(BOWL.y) + 2):
		for x in range(-ceili(BOWL.x), ceili(BOWL.x) + 1):
			var d := Vector2(x / BOWL.x, y / BOWL.y).length()
			if d > 1.0:
				continue
			var color := STRAW if (x + y * 2) % 3 != 0 else STRAW_DARK
			if d > 0.75:
				color = STRAW_LIGHT if y < 0 and (x + y) % 2 == 0 else STRAW_DARK
			elif broken and rng.randf() < 0.3:
				continue
			cell(middle + Vector2(x, y), color)
	# The crest's feather caught on the rim.
	for k in 4:
		cell(middle + Vector2(BOWL.x - 1.0 + k, -BOWL.y + 1.0 - k * 0.5).round(), CREST if k % 2 != 0 else CREST_DARK)
	var count := 3 + (_seed % 2)
	for i in count:
		var at := middle + Vector2(-4.0 + i * 3.0 + rng.randi_range(-1, 0), rng.randi_range(-2, -1))
		_eggs.append(at)
		_egg(at, rng, broken or lost >= 0.5 and i % 2 == 0)


func _egg(at: Vector2, rng: RandomNumberGenerator, cracked: bool) -> void:
	for y in range(-2, 2):
		for x in range(-1, 2):
			if absi(x) == 1 and (y == -2 or y == 1):
				continue
			var color := EGG_LIGHT if x < 0 and y < 0 else (EGG_SHADE if x > 0 or y > 0 else EGG)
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
