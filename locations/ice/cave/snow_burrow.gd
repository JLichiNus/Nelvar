class_name NelvarSnowBurrow
extends NelvarNestLook
## The Snowballs' nest in the ice cave (NelvarNest.look): a drift of snow heaped high under a
## hole in the roof, its side dug through with round dark burrows. Now and then a Snowball's
## face looks out of one, coal eyes blinking, and goes back in. Wounded, the drift slumps and
## its burrows cave in; broken, it is a low ring of scattered snow round a trodden pit.

## The drift's half width, its height and how far its foot comes toward the viewer (art px).
const HALF := 24
const HEIGHT := 16
const FOOT := 7
## Snow, the Snowball's own colours.
const SNOW := [Color("7f9cbd"), Color("9ab7d6"), Color("c4d8ea"), Color("e2eef8"), Color("ffffff")]
const OUTLINE := Color("2a3550")
const BURROW := Color("1b2236")
const BURROW_DEEP := Color("0d1220")
const COAL := Color("1a1a22")
const TWIG := Color("5a3a24")

## The burrows' middles (art px), for the faces.
var _burrows: Array[Vector2i] = []


## What it covers on screen, from its origin (world units): the nest is hit there.
static func drawn() -> Rect2:
	return Rect2(-(HALF + 1) * STEP, -(HEIGHT + 3) * STEP, (HALF * 2 + 3) * STEP, (HEIGHT + FOOT + 5) * STEP)


func _build(rng: RandomNumberGenerator) -> void:
	_burrows.clear()
	var height := HEIGHT * (0.2 if broken else 1.0 - 0.45 * lost)
	var tops := {}
	for x in range(-HALF, HALF + 1):
		var across := float(x) / (HALF + 0.5)
		var curve := sqrt(maxf(1.0 - across * across, 0.0))
		# A drift: rounded, steeper on the side the wind came from (left).
		var shape := pow(maxf(1.0 - absf(across + 0.15), 0.0), 0.6 if across < -0.15 else 0.9)
		var top := -roundi(height * shape + rng.randf_range(-0.4, 0.4))
		var foot := roundi(FOOT * curve)
		tops[x] = top
		for y in range(top, foot + 1):
			var up := float(-y) / maxf(height, 1.0)
			var light := clampi(roundi(3.0 - across * 1.4 + up * 1.0 - float(y) / FOOT * 0.8), 0, 4)
			var color: Color = SNOW[light]
			if y == top or absi(x) == HALF or y == foot:
				color = OUTLINE if y != top or light < 3 else SNOW[2]
			elif broken and absi(x) < HALF * 0.5 and y < foot - 1 and y > top + 1:
				color = SNOW[0] if (x + y) % 3 != 0 else SNOW[1]
			cell(Vector2(x, y), color)
	if broken:
		for i in 50:
			var angle := rng.randf() * TAU
			var spread := rng.randf_range(1.0, 1.7)
			cell(Vector2(cos(angle) * (HALF + 1) * spread, sin(angle) * (FOOT + 2) * spread).round(), SNOW[rng.randi_range(2, 4)])
		return
	# Glints on the snow.
	for i in 18:
		var x := rng.randi_range(-HALF + 3, HALF - 3)
		var top: int = tops[x]
		cell(Vector2(x, rng.randi_range(top + 1, maxi(top + 1, FOOT - 2))), SNOW[4] if x < 0 else SNOW[2])
	# The burrows, arched, at the foot of the drift; fewer as it slumps. A twig sticks out of the top.
	for i in 3 - roundi(lost * 1.5):
		var x := rng.randi_range(-HALF + 7, HALF - 7)
		var top: int = tops[x]
		var y := clampi(FOOT - 2 + rng.randi_range(-1, 1), top + 6, FOOT)
		if _burrows.any(func(other: Vector2i) -> bool: return absi(other.x - x) < 10):
			continue
		_burrows.append(Vector2i(x, y))
		for dy in range(-5, 1):
			for dx in range(-3, 4):
				var arch := Vector2(dx / 3.5, (dy + 1.0) / 5.0).length()
				if dy < -1 and arch > 1.0:
					continue
				var rim := dy < -1 and arch > 0.75 or absi(dx) == 3
				cell(Vector2(x + dx, y + dy), OUTLINE if rim else (BURROW_DEEP if dy > -3 else BURROW))
		# A lip of snow dug out before it.
		for dx in range(-3, 4):
			cell(Vector2(x + dx, y + 1), SNOW[4] if dx < 1 else SNOW[3])
	var peak_x := roundi(-HALF * 0.15)
	var peak: int = tops[peak_x]
	for k in 5:
		cell(Vector2(peak_x + 1 + k / 2, peak - k), TWIG)


## A Snowball's face in some of the burrows at a time, its coal eyes blinking.
func _draw_live() -> void:
	if broken:
		return
	for i in _burrows.size():
		var wave := sin(time * 0.6 + i * 2.1)
		if wave < 0.5:
			continue
		var at := Vector2(_burrows[i]) + Vector2(0.0, -2.0)
		var rise := 0.0 if wave < 0.75 else -1.0
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				live_cell(at + Vector2(dx, dy + rise), SNOW[4] if dx < 1 and dy < 1 else SNOW[2])
		var blink := int(time * 3.0 + i) % 7 == 0
		if not blink:
			live_cell(at + Vector2(-1.0, rise), COAL)
			live_cell(at + Vector2(1.0, rise), COAL)
