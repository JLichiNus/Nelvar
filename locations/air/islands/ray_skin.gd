class_name NelvarRaySkin
extends Node2D
## Линька's look on the islands (NelvarShed.look): the cast skin of a cloud ray, many times the
## Wanderer's size, lying flat on the grass with its wings spread, draped over a few lavender
## stones that lift it here and there; its head to the south, toward the circle, its tail
## trailing north. Pale and half see-through, seen from afar by its outline on the grass. The
## origin is the middle of its front edge; it lies north of it, on the ground (under everything
## standing). Shed (set_spent()), it is torn: a rent across one wing, pieces blown away, the
## rest grey and dull.

const STEP := 4.0
## Left half and the middle column (the right half mirrors it), north (the tail) to south
## (the head): o outline, b skin, l light, d shade, s the ray's pale spots, e an eye hole,
## . nothing.
const HALF := [
	"................o",
	"................o",
	"...............ob",
	"...............ob",
	"..............obl",
	".............obbl",
	"...........oobbbl",
	".........oobbsbbl",
	".......oobbbbbbbl",
	".....oobbbbbsbbbl",
	"...oobbsbbbbbbbbl",
	".oobbbbbbbbbbbbbl",
	"oobbbbbbsbbbbbbbl",
	".oddbbbbbbbbbbdbl",
	"...ooddbbbbbbbdbl",
	".....oodddbbbbbbl",
	".......oodbbbbbbl",
	".........odbbbbbb",
	"........oeeobbbbb",
	".......obbooobbbb",
	".......obd.ooobbb",
	".......ooo...oooo",
]
const COLORS := {
	"o": Color(0.45, 0.5, 0.66, 0.92),
	"b": Color(0.86, 0.89, 0.96, 0.78),
	"l": Color(0.97, 0.98, 1.0, 0.85),
	"d": Color(0.7, 0.75, 0.88, 0.82),
	"s": Color(0.76, 0.8, 0.93, 0.8),
	"e": Color(0.38, 0.42, 0.58, 0.9),
}
## The sun is upper right (as on the props): the left half is this much darker.
const LEFT_SHADE := 0.9
## Over a stone the skin is lifted and lit.
const LIFTED := 0.08
const SHADOW := Color(0.16, 0.26, 0.2, 0.22)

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


func _build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	_cells.clear()
	var rows := HALF.size()
	var middle: int = (HALF[0] as String).length() - 1
	# The stones under it, as ellipses of cells (x, y, half width, half height): one under
	# each wing, now and then a third under the tail.
	var stones: Array[Vector4] = []
	for side: float in [-1.0, 1.0]:
		stones.append(Vector4(side * rng.randf_range(10.0, 13.0), rng.randf_range(12.0, 14.5),
			rng.randf_range(3.0, 4.0), rng.randf_range(2.0, 2.6)))
	if rng.randf() < 0.6:
		stones.append(Vector4(rng.randf_range(-3.0, 3.0), rng.randf_range(3.0, 5.0), 2.4, 1.7))
	# A crumpled wing tip: the skin lies there folded back a cell or two.
	var fold := -1 if rng.randf() < 0.5 else 1
	var fold_cut := rng.randi_range(1, 3)
	# Shed: the rent from one wing toward the spine, and the pieces gone.
	var tear_side := -1 if rng.randf() < 0.5 else 1
	var tear_from := Vector2(tear_side * middle * 0.8, rng.randf_range(10.0, 13.0))
	var tear_to := Vector2(tear_side * rng.randf_range(0.0, 2.0), rng.randf_range(15.0, 18.0))
	var skin := {}
	for y in rows:
		var row: String = HALF[y]
		for x in range(-middle, middle + 1):
			var symbol := row[middle - absi(x)]
			if symbol == ".":
				continue
			if signi(x) == fold and absi(x) > middle - fold_cut and y >= 11 and y <= 13:
				continue
			skin[Vector2i(x, y)] = symbol
	# The shadow first: the sun is upper right, so it falls a cell to the lower left.
	var shade := {}
	for cell: Vector2i in skin:
		var under := cell + Vector2i(-1, 1)
		if not skin.has(under) and not shade.has(under):
			shade[under] = true
			_add(under, SHADOW, rows)
	# The stones, seen through the skin and where they peek out from under it.
	for stone in stones:
		for y in range(floori(stone.y - stone.w), ceili(stone.y + stone.w) + 1):
			for x in range(floori(stone.x - stone.z), ceili(stone.x + stone.z) + 1):
				var d := Vector2((x - stone.x) / stone.z, (y - stone.y) / stone.w).length()
				if d > 1.0:
					continue
				var level := 4 if y < stone.y - stone.w * 0.3 else (2 if y < stone.y + stone.w * 0.4 else 1)
				var color: Color = NelvarPropPainter.STONE[level - 1 if x < stone.x else level]
				if d > 0.78 and (y > stone.y or x < stone.x):
					color = NelvarPropPainter.STONE_OUTLINE
				_add(Vector2i(x, y), color, rows)
	for cell: Vector2i in skin:
		var symbol: String = skin[cell]
		var color: Color = COLORS[symbol]
		if cell.x < 0:
			color = Color(color.r * LEFT_SHADE, color.g * LEFT_SHADE, color.b * LEFT_SHADE, color.a)
		for stone in stones:
			var d := Vector2((cell.x - stone.x) / (stone.z + 0.5), (cell.y - stone.y) / (stone.w + 0.5)).length()
			if d < 1.0 and symbol != "o":
				# Draped over the stone: its top lit, its lower side in shade.
				var lift := LIFTED * 2.0 if cell.y < stone.y else -LIFTED * 1.5
				color = Color(color.r + lift, color.g + lift, color.b + lift * 0.6, minf(1.0, color.a + 0.08))
		# A little unevenness, so it is a thing that lived and not a stamp.
		var tone := rng.randf_range(-0.035, 0.035)
		color = Color(color.r + tone, color.g + tone, color.b + tone * 0.5, color.a)
		if _spent:
			var on_tear := Geometry2D.get_closest_point_to_segment(Vector2(cell), tear_from, tear_to) \
				.distance_to(Vector2(cell)) < 1.2
			var edge := symbol == "o" or absi(cell.x) > middle * 0.6
			if on_tear or rng.randf() < (0.25 if edge else 0.08):
				continue
			var grey := (color.r + color.g + color.b) / 3.0
			color = Color(lerpf(color.r, grey, 0.5) * 0.84, lerpf(color.g, grey, 0.5) * 0.82,
				lerpf(color.b, grey, 0.5) * 0.78, minf(1.0, color.a * 1.05))
		_add(cell, color, rows)
	queue_redraw()


func _add(cell: Vector2i, color: Color, rows: int) -> void:
	_cells.append([Vector2(cell.x * STEP - STEP * 0.5, (cell.y - rows) * STEP), color])


func _draw() -> void:
	for cell in _cells:
		draw_rect(Rect2(cell[0], Vector2(STEP, STEP)), cell[1])
