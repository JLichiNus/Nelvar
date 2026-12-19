class_name NelvarRainBasin
extends NelvarNestLook
## The Mosquitoes' nest on the islands (NelvarNest.look): a low boulder of the islands' own
## lavender stone with a hollow worn in its top, where the rain stands. The water holds the
## sky, pale blue with a cloud in it, and is full of their larvae: they wriggle up to its skin
## and down again, a few grown ones hover over it. Moss on its shaded rim, the island's tufts
## at its foot. Wounded, the stone cracks, chips of its rim lie in the grass and the water
## runs low, leaving a wet ring; broken, the boulder is split in two, the hollow dry, the
## water spilt on the grass in front.

## The boulder's half axes and the hollow's (art px), the hollow's middle over the origin.
const BODY := Vector2(16.0, 10.0)
const BODY_Y := -8.0
const HOLLOW := Vector2(11.0, 3.5)
const HOLLOW_Y := -12.0
## The water's half axes when full; the wound lowers it by up to this share.
const WATER := Vector2(10.0, 2.6)
const LOW := 0.4
## NelvarPropPainter's stone and moss, so it is one of the island's rocks.
const STONE := NelvarPropPainter.STONE
const STONE_OUTLINE := NelvarPropPainter.STONE_OUTLINE
const STONE_CRACK := NelvarPropPainter.STONE_CRACK
const MOSS := NelvarPropPainter.MOSS
## The sky in the water, dark to light, and the cloud in it.
const SKY: Array[Color] = [Color("6f88b8"), Color("8ea8d6"), Color("b0c8ec"), Color("d4e4f8")]
const CLOUD := Color("f2f6fc")
const WET := Color("5c627c")
const SPILT := Color(0.24, 0.36, 0.5, 0.3)
## The island's grass tufts (NelvarTerrainPainter).
const TUFT_STEM := Color("5e9c6c")
const TUFT_TIP := Color("c4e8b0")
## A larva, and a grown one over the water (the Mosquito's own colours).
const LARVA := Color("3a3e56")
const LARVA_LIGHT := Color("6a7090")
const GNAT := Color("34313d")
const GNAT_STRIPE := Color("e8e8f0")
const GNAT_WING := Color(0.9, 0.96, 1.0, 0.75)

## [cell, phase] of each larva, in the water.
var _larvae: Array[Array] = []
## The water's middle and half axes now (art px).
var _water_at := Vector2.ZERO
var _water := Vector2.ZERO


## What it covers on screen, from its origin (world units): the nest is hit there.
static func drawn() -> Rect2:
	return Rect2(-(BODY.x + 2.0) * STEP, (BODY_Y - BODY.y - 2.0) * STEP, (BODY.x * 2.0 + 5.0) * STEP,
		(BODY.y - BODY_Y + 8.0) * STEP)


func _build(rng: RandomNumberGenerator) -> void:
	_larvae.clear()
	var body_at := Vector2(0.0, BODY_Y)
	ellipse(Vector2(-3.0, 2.0), Vector2(BODY.x + 2.0, 4.0), NelvarPixelArt.SHADOW, NelvarPixelArt.SHADOW)
	if broken:
		ellipse(Vector2(3.0, 5.0), Vector2(BODY.x * 0.8, 3.5), SPILT, SPILT)
	_tufts(rng)
	# The chips knocked off the rim lie in the grass in front.
	var chips := rng.randi_range(4, 6) if broken else int(lost * 6.0)
	for i in chips:
		var at := Vector2(rng.randf_range(-BODY.x - 4.0, BODY.x + 4.0), rng.randf_range(1.0, 5.0)).round()
		lit_ellipse(at, Vector2(1.5, 1.0), STONE, STONE_OUTLINE, -0.05)
	if broken:
		# Split down the middle, the halves pushed apart.
		lit_ellipse(body_at, BODY, STONE, STONE_OUTLINE, -0.08, 1.0,
			func(at: Vector2) -> bool: return at.x > 0.0)
		lit_ellipse(body_at + Vector2(1.0, 1.0), BODY, STONE, STONE_OUTLINE, -0.04, 1.0,
			func(at: Vector2) -> bool: return at.x <= 0.0)
		# The split's dark face, between the halves.
		for y in range(-ceili(BODY.y * 0.9), ceili(BODY.y) + 1):
			cell(body_at + Vector2(1.0, y), STONE_OUTLINE)
	else:
		lit_ellipse(body_at, BODY, STONE, STONE_OUTLINE, 0.0, 1.0,
			_chipped)
	_moss(body_at, rng)
	_hollow(rng)
	if not broken:
		_cracks(body_at, rng)


## Rim cells broken off by the wound, the same ones each time (they go by the seed).
func _chipped(at: Vector2) -> bool:
	if lost <= 0.0:
		return false
	var local := Vector2(at.x / BODY.x, at.y / BODY.y)
	if local.length() < 0.82:
		return false
	var angle := fposmod(local.angle(), TAU)
	for k in int(lost * 4.0):
		var gap := fposmod(float((_seed >> (k * 4)) & 15) / 16.0 * TAU, TAU)
		if absf(angle_difference(angle, gap)) < 0.22:
			return true
	return false


## Moss on the stone's shaded upper left, round the hollow.
func _moss(body_at: Vector2, rng: RandomNumberGenerator) -> void:
	for y in range(-ceili(BODY.y), 0):
		for x in range(-ceili(BODY.x), 1):
			var local := Vector2(x / BODY.x, y / BODY.y)
			if local.length() > 0.9 or local.length() < 0.55 or rng.randf() < 0.45:
				continue
			var at := body_at + Vector2(x, y)
			var hollow := Vector2(at.x / (HOLLOW.x + 1.0), (at.y - HOLLOW_Y) / (HOLLOW.y + 1.0))
			if hollow.length() < 1.0:
				continue
			var level := 0.35 + 0.4 * (1.0 + local.x) - (0.3 if broken else 0.0)
			cell(at, NelvarPixelArt.ramp(MOSS, level, Vector2i(at)))


## The hollow in the top: its far wall in shade, the water in it (lower as it is wounded,
## a wet ring where it stood), dry and stained once broken.
func _hollow(rng: RandomNumberGenerator) -> void:
	var water_share := 1.0 - LOW * lost
	_water = WATER * Vector2(water_share, water_share)
	_water_at = Vector2(0.0, HOLLOW_Y + 0.8 + (WATER.y - _water.y) * 0.6)
	var axes := HOLLOW
	for y in range(-ceili(axes.y), ceili(axes.y) + 1):
		for x in range(-ceili(axes.x), ceili(axes.x) + 1):
			var local := Vector2(x / axes.x, y / axes.y)
			if local.length_squared() > 1.0:
				continue
			var at := Vector2(x, HOLLOW_Y + y)
			if broken and x == 0:
				continue
			var shift := Vector2(1.0, 1.0) if broken and x > 0 else Vector2.ZERO
			# The far wall is in shade, the near lip catches the light.
			var level := 0.18 + 0.22 * (local.y + 1.0) + 0.1 * local.x
			var color := NelvarPixelArt.ramp(STONE, level, Vector2i(at))
			if local.length_squared() > 0.85 and local.y < -0.3:
				color = STONE_OUTLINE
			var water := (at - _water_at) / _water
			if broken:
				# Dry, a darker stain where the water stood.
				if ((at - _water_at) / WATER).length_squared() <= 1.0:
					color = NelvarPixelArt.ramp(STONE, level - 0.08, Vector2i(at))
			elif water.length_squared() <= 1.0:
				color = NelvarPixelArt.ramp(SKY, 0.45 - water.y * 0.3 + water.x * 0.2, Vector2i(at))
			elif lost > 0.0 and ((at - _water_at) / WATER).length_squared() <= 1.0:
				color = WET
			cell(at + shift, color)
	if broken:
		return
	# A cloud in the water, upper right where the sky is, and the sun's glint.
	var cloud := _water_at + Vector2(_water.x * 0.35, -_water.y * 0.35)
	for offset: Vector2 in [Vector2(-1, 0), Vector2(0, 0), Vector2(1, 0), Vector2(2, 0), Vector2(0, -1), Vector2(1, -1)]:
		if (((cloud + offset) - _water_at) / _water).length_squared() < 0.85:
			cell(cloud + offset, CLOUD)
	for i in 6:
		var at := _water_at + Vector2(rng.randf_range(-_water.x, _water.x) * 0.7,
			rng.randf_range(-_water.y, _water.y) * 0.55).round()
		_larvae.append([at, rng.randf() * TAU])


## A crack or two running down the stone's front, more as it is wounded.
func _cracks(body_at: Vector2, rng: RandomNumberGenerator) -> void:
	for crack in int(lost * 3.0):
		var at := body_at + Vector2(rng.randf_range(-BODY.x * 0.6, BODY.x * 0.6), BODY.y * 0.15).round()
		for k in rng.randi_range(3, 5):
			cell(at, STONE_CRACK)
			at += Vector2(rng.randi_range(-1, 1), 1.0)


## The island's grass tufts at the boulder's foot.
func _tufts(rng: RandomNumberGenerator) -> void:
	for i in 5:
		var side := -1.0 if i % 2 == 0 else 1.0
		var foot := Vector2(side * rng.randf_range(BODY.x - 5.0, BODY.x + 2.0), rng.randf_range(0.0, 3.0)).round()
		var height := rng.randi_range(3, 4)
		for k in height:
			cell(foot + Vector2(0.0, -k), TUFT_STEM)
			cell(foot + Vector2(2.0, -k * 0.7).round(), TUFT_STEM)
		cell(foot + Vector2(0.0, -height), TUFT_TIP)
		cell(foot + Vector2(2.0, roundf(-height * 0.7)), TUFT_TIP)


func _draw_live() -> void:
	if broken:
		return
	for i in _larvae.size():
		var at: Vector2 = _larvae[i][0]
		var phase: float = _larvae[i][1]
		var wave := sin(time * 1.3 + phase)
		# Down in the water most of the time; up at the skin, wriggling.
		if wave < -0.1:
			continue
		var flick := int(time * 6.0 + i) % 2 == 0
		var color := LARVA if wave > 0.55 else LARVA_LIGHT
		live_cell(at, color)
		live_cell(at + Vector2(1.0, 0.0), color)
		# The tail flicks up and down.
		live_cell(at + Vector2(2.0, -1.0 if flick else 0.0), color)
	# A ripple of light crossing the water.
	var ripple := _water_at + Vector2(roundf(fmod(time * 3.0, _water.x * 2.0) - _water.x), roundf(_water.y * 0.4))
	if ((ripple - _water_at) / _water).length_squared() < 0.8:
		live_cell(ripple, CLOUD)
		live_cell(ripple + Vector2(1.0, 0.0), SKY[3])
	# Grown ones hovering low over the water, each on its own little loop.
	for k in 2 + int(lost * 3.0):
		var loop := time * (1.7 + k * 0.4) + k * 2.1
		var at := Vector2(roundf(sin(loop) * BODY.x * 0.6),
			roundf(HOLLOW_Y - HOLLOW.y - 5.0 - 2.0 * cos(loop * 1.3) - k))
		live_cell(at, GNAT)
		live_cell(at + Vector2(-1.0, 0.0), GNAT_STRIPE)
		if int(time * 10.0 + k) % 2 == 0:
			live_cell(at + Vector2(-1.0, -1.0), GNAT_WING)
			live_cell(at + Vector2(1.0, -1.0), GNAT_WING)
