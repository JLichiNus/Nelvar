class_name NelvarIceCrust
extends NelvarNestLook
## The Iciclers' nest in the ice cave (NelvarNest.look): a наледь under the dark ceiling, a
## lumpy mound of ice grown up from what drips off it, bristling with icicles that point
## up, and deep in the ice the dark eyes of Iciclers not yet grown. Drips fall onto it out
## of the dark above, now and then an eye blinks. Wounded, the icicles snap off and lie
## round it; broken, the mound is shattered into flat shards.

## The mound's half width, its height and how far its foot comes toward the viewer (art px).
const HALF := 20
const HEIGHT := 9
const FOOT := 6
## The tallest icicle (art px over the mound's top).
const SPIKE := 16
## Ice, the Icicler's own colours.
const ICE := [Color("1d6a8c"), Color("2f8fb4"), Color("6fd2ea"), Color("dcfbff")]
const OUTLINE := Color("0e3346")
const EYE := Color("0b1a26")
const EYE_GLINT := Color("dcfbff")
const DRIP := Color(0.86, 0.97, 1.0, 0.9)

## Each icicle: [foot (art px), height].
var _spikes: Array[Array] = []
## The eyes in the ice (art px).
var _eyes: Array[Vector2] = []


## What it covers on screen, from its origin (world units): the nest is hit there.
static func drawn() -> Rect2:
	return Rect2(-(HALF + 1) * STEP, -(HEIGHT + SPIKE + 2) * STEP, (HALF * 2 + 3) * STEP, (HEIGHT + SPIKE + FOOT + 4) * STEP)


func _build(rng: RandomNumberGenerator) -> void:
	_spikes.clear()
	_eyes.clear()
	var height := HEIGHT * (0.35 if broken else 1.0)
	var tops := {}
	for x in range(-HALF, HALF + 1):
		var across := float(x) / (HALF + 0.5)
		var curve := sqrt(maxf(1.0 - across * across, 0.0))
		# Lumpy: drips froze in rolls.
		var top := -roundi(height * curve + sin(x * 0.9 + float(_seed % 11)) * 1.2)
		var foot := roundi(FOOT * curve)
		tops[x] = top
		for y in range(top, foot + 1):
			var up := float(-y) / maxf(height, 1.0)
			var light := clampi(roundi(1.5 - across * 1.2 + up * 1.0 + (1.0 if (x * 5 + y * 3) % 9 == 0 else 0.0)), 0, 3)
			var color: Color = ICE[light]
			if y == top or absi(x) == HALF or y == foot:
				color = OUTLINE
			elif broken and rng.randf() < 0.25:
				color = OUTLINE
			cell(Vector2(x, y), color)
	if broken:
		for i in 26:
			var angle := rng.randf() * TAU
			var spread := rng.randf_range(1.05, 1.6)
			var at := Vector2(cos(angle) * HALF * spread, sin(angle) * (FOOT + 2) * spread).round()
			cell(at, ICE[rng.randi_range(1, 3)])
			cell(at + Vector2(1.0, 0.0), OUTLINE)
		return
	# The eyes, deep in the lower ice.
	for i in 3:
		var x := -HALF / 2 + i * HALF / 2 + rng.randi_range(-2, 2)
		var top: int = tops[x]
		_eyes.append(Vector2(x, roundi(lerpf(top, FOOT, 0.55))))
		cell(_eyes[i], EYE)
		cell(_eyes[i] + Vector2(1.0, 0.0), EYE)
	# The icicles, snapped as it is wounded (their tips lie at the foot).
	var count := 9
	for i in count:
		var x := roundi(lerpf(-HALF + 3, HALF - 3, (i + rng.randf_range(-0.3, 0.3)) / (count - 1)))
		var top: int = tops[x]
		var across := absf(float(x)) / HALF
		var tall := roundi(SPIKE * (1.0 - across * 0.6) * rng.randf_range(0.5, 1.0))
		if rng.randf() < lost * 0.9:
			tall = maxi(1, tall / 3)
			var lie := Vector2(rng.randi_range(-HALF, HALF), rng.randi_range(FOOT - 1, FOOT + 2))
			for k in 3:
				cell(lie + Vector2(k, 0.0), ICE[2 if k < 2 else 3])
		_spikes.append([Vector2(x, top), tall])
		_spike(Vector2(x, top), tall)


## An icicle up from `foot`, two cells wide at the base, its tip one.
func _spike(foot: Vector2, tall: int) -> void:
	for k in tall:
		var wide := k < tall * 0.6
		cell(foot + Vector2(0.0, -k), ICE[3] if k > tall * 0.7 else ICE[2])
		cell(foot + Vector2(-1.0, -k), OUTLINE if not wide else ICE[3])
		if wide:
			cell(foot + Vector2(1.0, -k), ICE[1])
			cell(foot + Vector2(2.0, -k), OUTLINE)
		else:
			cell(foot + Vector2(1.0, -k), OUTLINE)
	cell(foot + Vector2(0.0, -tall), OUTLINE)


func _draw_live() -> void:
	if broken:
		return
	# Drips out of the dark onto the icicles' tips, one after another.
	for k in 3:
		var beat := fmod(time * 0.7 + k * 0.37, 1.0)
		if _spikes.is_empty():
			break
		var spike: Array = _spikes[(int(time * 0.7 + k * 0.37) * 3 + k * 4) % _spikes.size()]
		var tip: Vector2 = (spike[0] as Vector2) + Vector2(0.0, -float(spike[1]) - 1.0)
		var fall := roundf(lerpf(-28.0, 0.0, beat))
		live_cell(tip + Vector2(0.0, fall), DRIP)
	# An eye glints, and now and then one blinks shut.
	for i in _eyes.size():
		var phase := int(time * 2.0 + i * 3) % 9
		if phase == 0:
			live_cell(_eyes[i], ICE[1])
			live_cell(_eyes[i] + Vector2(1.0, 0.0), ICE[1])
		elif phase < 4:
			live_cell(_eyes[i], EYE_GLINT)
