class_name NelvarStoneHusk
extends Node2D
## Линька's look on the volcano (NelvarShed.look): the empty stone husk of something that
## once grew a crust of basalt and came out of it, taller than the Wanderer, split open at
## the top, ringed by its seams, half sunk in a drift of cooled grey ash. Deep in the hollow
## an ember still glows. Lit from the upper right as the volcano's rocks are (NelvarFirePainter),
## seen from afar by its outline. Its origin is its foot in the ash (sorted among the actors);
## it is drawn up from it. Shed (set_spent()), it is broken: the lips of the split fallen,
## pieces gone, the ember out, the rest dull.

const STEP := NelvarFireData.PIXEL
## Left half and the middle column (the right half mirrors it), top to bottom:
## o outline, l lit edge, b basalt, d shade, s seam, h the hollow, g ember in it, . nothing.
## The drift of ash round its foot is laid by _ash().
const HALF := [
	"..........oo.",
	".........olo.",
	"........olbo.",
	"......oolbboh",
	".....olbbbbdh",
	"....olbbbbbdh",
	"...olbbbbbbdh",
	"...olbbbbbbdg",
	"..olbbbbbbbdg",
	"..olbbbbbbbdg",
	"..olbbbbbbbdh",
	".olbbbbbbbbdh",
	".olbbbbbbbbbd",
	".olbbbbbbbbbs",
	".osbbbbbbbbbb",
	"olsssbbbbbbbb",
	"olbbbssssbbbb",
	"olbbbbbbbssss",
	"olbbbbbbbbbbb",
	"olbbbbbbbbbbb",
	"osbbbbbbbbbbb",
	"odsssbbbbbbbb",
	"odbbbssssbbbb",
	".odbbbbbbssss",
	"..oddbbbbbbbb",
	"...oodddddddd",
]
const COLORS := {
	"o": NelvarFirePainter.BASALT_OUTLINE,
	"l": NelvarFirePainter.BASALT[4],
	"b": NelvarFirePainter.BASALT[3],
	"d": NelvarFirePainter.BASALT[2],
	"s": NelvarFirePainter.BASALT_CRACK,
	"h": NelvarFirePainter.CHARCOAL,
	"g": NelvarFirePainter.EMBER,
}
## The light comes from the upper right: the left half is this much darker.
const LEFT_SHADE := 0.8
## The drift of ash: half width and half height in cells, its middle this many cells above
## the foot; it hides the lowest rows of the husk.
const ASH_AXES := Vector2(17.0, 4.0)
const ASH_RISE := 2.0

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
	_ash(rng, false)
	var rows := HALF.size()
	var middle: int = (HALF[0] as String).length() - 1
	# Spent: where each column now breaks off (a jagged rim), the hollow open in the middle.
	var cut := {}
	for x in range(-middle, middle + 1):
		cut[x] = 9 + rng.randi_range(0, 4) - (2 if absi(x) <= 2 else 0)
	for y in rows:
		var row: String = HALF[y]
		for x in range(-middle, middle + 1):
			var symbol := row[middle - absi(x)]
			if symbol == ".":
				continue
			var color: Color = COLORS[symbol]
			if symbol == "g":
				# The ember is hottest in the middle of the slit.
				color = NelvarFirePainter.HOT if y == 8 else color
			elif symbol in ["l", "b"] and (y == 0 or _open_above(x, y, middle)) and rng.randf() < 0.7:
				# Ash settled on what faces up.
				color = NelvarFirePainter.ASH[rng.randi_range(1, 3)]
			elif symbol == "b" and rng.randf() < 0.08:
				color = NelvarFirePainter.ASH[0]
			if x < 0 and symbol != "g":
				color = Color(color.r * LEFT_SHADE, color.g * LEFT_SHADE, color.b * LEFT_SHADE, color.a)
			# A little unevenness, so it is a thing that lived and not a stamp.
			var tone := rng.randf_range(-0.025, 0.025)
			color = Color(color.r + tone, color.g + tone, color.b + tone, color.a)
			if _spent:
				# Broken: the top fallen in, pieces gone, the ember out.
				var edge: int = cut[x]
				if y < edge or y > edge and rng.randf() < 0.1:
					continue
				if symbol == "g" or symbol == "h" or absi(x) <= 3 and y < edge + 4 and y > edge:
					color = NelvarFirePainter.CHARCOAL
				elif y == edge or _open_above(x, y, middle):
					color = NelvarFirePainter.BASALT_OUTLINE
				else:
					color = Color(color.r * 0.85, color.g * 0.85, color.b * 0.85, color.a)
			_cells.append([Vector2(x * STEP - STEP * 0.5, (y - rows) * STEP), color])
	_ash(rng, true)
	if _spent:
		# The fallen pieces of the top, in the ash round it.
		for k in rng.randi_range(5, 7):
			var at := Vector2(rng.randi_range(-14, 14), rng.randi_range(-3, 0))
			if absf(at.x) < 4.0:
				at.x += 8.0 * signf(at.x + 0.5)
			var color: Color = NelvarFirePainter.BASALT[rng.randi_range(2, 3)]
			_cells.append([at * STEP - Vector2(STEP * 0.5, 0.0), color])
			_cells.append([(at + Vector2(1, 0)) * STEP - Vector2(STEP * 0.5, 0.0), color.darkened(0.3)])
			_cells.append([(at + Vector2(0, 1)) * STEP - Vector2(STEP * 0.5, 0.0), NelvarFirePainter.BASALT_OUTLINE])
	queue_redraw()


## True when the cell above (x, y) of the husk is empty.
func _open_above(x: int, y: int, middle: int) -> bool:
	if y == 0:
		return true
	return (HALF[y - 1] as String)[middle - absi(x)] == "."


## The drift of ash round the foot: its back half behind the husk, its front half over it.
func _ash(rng: RandomNumberGenerator, front: bool) -> void:
	var top := -int(ceilf(ASH_RISE + ASH_AXES.y))
	for y in range(top, 1):
		if (y >= -ASH_RISE) != front:
			continue
		for x in range(-int(ASH_AXES.x), int(ASH_AXES.x) + 1):
			var at := Vector2(x / ASH_AXES.x, (y + ASH_RISE) / ASH_AXES.y)
			if at.length_squared() + rng.randf_range(-0.12, 0.12) > 1.0:
				continue
			# Lighter where it faces up and to the light.
			var shade := clampi(roundi(2.0 - at.y * 1.2 + x / ASH_AXES.x * 0.6 + rng.randf_range(-0.6, 0.6)), 0, 3)
			_cells.append([Vector2(x * STEP - STEP * 0.5, y * STEP), NelvarFirePainter.ASH[shade]])


func _draw() -> void:
	for cell in _cells:
		draw_rect(Rect2(cell[0], Vector2(STEP, STEP)), cell[1])
