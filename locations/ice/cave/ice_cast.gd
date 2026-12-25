class_name NelvarFrozenHide
extends Node2D
## Линька's look in the ice cave (NelvarShed.look): the cast hide of something big, spread
## flat head up with its legs splayed, frozen into an ice flow that bulges from the foot of a
## south face, split down its back where the one who wore it came out. Pale against the blue
## ice, so its outline reads from afar even in the dusk. Its origin is the flow's front on
## the floor (sorted among the actors there, before the face); it is drawn up the face from
## it. Shed (set_spent()), the ice is broken open: the front of the flow burst, the hide torn
## out of it and fallen in a heap at its foot, cracks through the rest, all of it dull.

const STEP := NelvarIceData.PIXEL
## The flow's half width and height, art pixels.
const HALF := 19
const TALL := 28
const FLOW := NelvarCavePainter.FLOW
const FLOW_OUTLINE := NelvarCavePainter.FLOW_OUTLINE
const HIDE := Color8(158, 126, 98)
const HIDE_SHADE := Color8(118, 90, 70)
const HIDE_PALE := Color8(196, 170, 138)
const HIDE_OUTLINE := Color8(62, 46, 42)
const SEAM := Color8(44, 32, 32)
const HOLLOW := Color8(30, 46, 74)
const SHADOW := Color(0.08, 0.12, 0.2, 0.35)
## The light comes from the upper left: the right half is this much darker.
const RIGHT_SHADE := 0.9

## [cell position, colour], in the order drawn.
var _cells: Array[Array] = []
var _spent := false
var _seed := 0


func setup(appearance_seed: int) -> void:
	_seed = appearance_seed
	_build()


func set_spent() -> void:
	_spent = true
	_build()


## What the hide covers at a cell (art pixels, y up negative): "" nothing, "b" the hide,
## "s" the split down its back, "e" an eye hole, "l" a leg or the tail (left when it tears
## out).
static func _hide_at(x: float, y: float) -> String:
	var ax := absf(x)
	if ax <= 1.0 and absf(y + 23.0) <= 0.5 and ax >= 0.5:
		return "e"
	if _in_ellipse(ax, y, Vector2(0.0, -22.5), Vector2(3.4, 2.9)) or _in_ellipse(ax, y, Vector2(0.0, -19.5), Vector2(2.6, 2.2)):
		return "b"
	# The ears.
	if (ax >= 1.5 and ax <= 2.5 and y >= -26.0 and y < -24.5) or (ax >= 2.5 and ax <= 3.5 and y >= -27.0 and y < -25.5):
		return "b"
	if _in_ellipse(ax, y, Vector2(0.0, -13.5), Vector2(5.2, 7.6)):
		return "s" if ax < 0.5 and y > -19.0 and y < -7.0 else "b"
	if _near_segment(Vector2(ax, y), Vector2(3.5, -17.5), Vector2(11.5, -21.5), 1.6) \
			or _near_segment(Vector2(ax, y), Vector2(3.5, -9.0), Vector2(12.0, -4.5), 1.8) \
			or _near_segment(Vector2(x, y), Vector2(0.0, -6.5), Vector2(1.0, -1.5), 1.1):
		return "l"
	# Claws.
	if (ax >= 12.5 and ax < 13.5 and (y >= -23.0 and y < -22.0 or y >= -21.0 and y < -20.0)) \
			or (ax >= 13.0 and ax < 14.0 and (y >= -5.5 and y < -4.5 or y >= -4.0 and y < -3.0)):
		return "c"
	return ""


static func _in_ellipse(ax: float, y: float, center: Vector2, axes: Vector2) -> bool:
	return pow((ax - center.x) / axes.x, 2.0) + pow((y - center.y) / axes.y, 2.0) < 1.0


static func _near_segment(point: Vector2, a: Vector2, b: Vector2, radius: float) -> bool:
	return point.distance_to(Geometry2D.get_closest_point_to_segment(point, a, b)) < radius


func _build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	_cells.clear()
	# The flow's top, column by column: a mound against the face, a little uneven.
	var tops := {}
	for x in range(-HALF, HALF + 1):
		var round_top := sqrt(maxf(0.0, 1.0 - pow(x / (HALF + 0.6), 2.0)))
		tops[x] = -int(round(4.0 + (TALL - 4.0) * round_top + rng.randf_range(-0.6, 0.6)))
	var flow := func(x: int, y: int) -> bool:
		return absi(x) <= HALF and y < 0 and y >= int(tops[x]) and not (absi(x) == HALF and y > -3)
	var streaks := {}
	for x in range(-HALF, HALF + 1):
		streaks[x] = 0.36 if rng.randf() < 0.22 else 0.2
	# Spent: the cracks run from the hollow out through the ice.
	var cracks: Array[Vector2] = []
	if _spent:
		for k in 4:
			cracks.append(Vector2.from_angle(rng.randf_range(-PI, 0.0) if k < 3 else rng.randf_range(0.2, PI - 0.2)))
	for x in range(-HALF + 1, HALF):
		_cells.append([Vector2(x * STEP - STEP * 0.5, 0.0), SHADOW])
	for y in range(-TALL - 1, 0):
		for x in range(-HALF, HALF + 1):
			var cx := float(x)
			var cy := y + 0.5
			var part := _hide_at(cx, cy)
			var in_ice: bool = flow.call(x, y)
			# Out of the ice only the tips of the ears and the claws (the ears go with the hide).
			if not in_ice and (part == "" or _spent and part != "c"):
				continue
			var broken := _spent and absi(x) <= 7 and y >= -8
			if broken:
				continue
			var color: Color
			if part != "" and _spent and (part == "b" or part == "s" or part == "e"):
				part = "hollow"
			# Spent, the rim of the burst front is an edge too.
			var edge: bool = not flow.call(x - 1, y) or not flow.call(x + 1, y) or not flow.call(x, y + 1) \
				or (_spent and ((absi(x) == 8 and y >= -9) or (y == -9 and absi(x) <= 8)))
			match part:
				"":
					if edge:
						color = FLOW_OUTLINE
					elif y == int(tops[x]):
						color = FLOW[4]
					else:
						var height := clampf(float(-y) / TALL, 0.0, 1.0)
						color = FLOW[1].lerp(FLOW[2], height).lerp(FLOW[3], streaks[x])
				"hollow":
					color = HOLLOW.lerp(FLOW[0], 0.25 if y < -18 else 0.0)
				_:
					color = _hide_color(part, cx, cy, rng)
					if in_ice:
						color = color.lerp(FLOW[3], streaks[x] * 0.7)
			if _spent and part == "":
				for way in cracks:
					var along := Vector2(cx, cy + 14.0).dot(way)
					var off := absf(Vector2(cx, cy + 14.0).cross(way))
					if along > 5.0 and off < 0.6 + rng.randf() * 0.2:
						color = FLOW_OUTLINE
			if x > 0:
				color = Color(color.r * RIGHT_SHADE, color.g * RIGHT_SHADE, color.b * RIGHT_SHADE, color.a)
			var tone := rng.randf_range(-0.03, 0.03)
			color = Color(color.r + tone, color.g + tone, color.b + tone, color.a)
			if _spent:
				color = Color(color.r * 0.86, color.g * 0.86, color.b * 0.88, color.a)
			_cells.append([Vector2(x * STEP - STEP * 0.5, y * STEP), color])
	if _spent:
		_heap(rng)
	queue_redraw()


func _hide_color(part: String, x: float, y: float, rng: RandomNumberGenerator) -> Color:
	match part:
		"e":
			return SEAM
		"s":
			return SEAM
		"c":
			return HIDE_PALE
	# Its own outline: a hide cell beside one that is not.
	for offset: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		if _hide_at(x + offset.x, y + offset.y) == "":
			return HIDE_OUTLINE
	var color := HIDE_SHADE if part == "l" or absf(x) > 3.5 else HIDE
	# Pale along the split, where the inside of the hide shows.
	if part == "b" and absf(x) <= 1.5 and y > -19.0 and y < -7.0:
		color = HIDE_PALE
	if rng.randf() < 0.12:
		color = color.darkened(0.12)
	return color


## The hide torn out lies crumpled at the flow's foot; chips of ice round it.
func _heap(rng: RandomNumberGenerator) -> void:
	for y in range(-3, 3):
		for x in range(-9, 10):
			var d := pow(x / 8.5, 2.0) + pow((y + 0.5) / 2.8, 2.0)
			if d >= 1.0 or rng.randf() < 0.08:
				continue
			var color := HIDE_OUTLINE if d > 0.72 else (HIDE_SHADE if (x + y + rng.randi_range(0, 2)) % 3 == 0 else HIDE)
			color = Color(color.r * 0.86, color.g * 0.84, color.b * 0.84, 1.0)
			if x > 0:
				color = Color(color.r * RIGHT_SHADE, color.g * RIGHT_SHADE, color.b * RIGHT_SHADE, 1.0)
			_cells.append([Vector2(x * STEP - STEP * 0.5, y * STEP), color])
	for k in 9:
		var at := Vector2i(rng.randi_range(-HALF, HALF), rng.randi_range(-2, 3))
		if absi(at.x) < 9 and at.y < 3:
			continue
		_cells.append([Vector2(at.x * STEP - STEP * 0.5, at.y * STEP), FLOW[2] if k % 2 == 0 else FLOW[3]])


func _draw() -> void:
	for cell in _cells:
		draw_rect(Rect2(cell[0], Vector2(STEP, STEP)), cell[1])
