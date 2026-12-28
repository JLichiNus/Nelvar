class_name NelvarStoneHusk
extends Node2D
## Линька's look on the volcano (NelvarShed.look): the cast skin of a fire worm, turned to
## stone where it reared out of the ash: one ringed body, taller than the Wanderer, widening
## to the lips, its toothed maw thrown back to the sky. Kept plain: flat stone, one lit side,
## one shaded, a few spots on the skin. It is empty: a crack runs down from the lip, and one
## ember glows deep in the throat. Lit from the upper right as the volcano's rocks are
## (NelvarFirePainter). Its origin is its foot in the ash (sorted among the actors); it is
## drawn up from it. Shed (set_spent()), it is broken: the far side of the maw fallen, the
## ember out, the rest dull.
##
## Painted once into a texture; its ember is keyed for fire_molten.gdshader (NelvarFireArt).

const STEP := NelvarFireData.PIXEL
const MOLTEN_SHADER := preload("res://locations/fire/common/fire_molten.gdshader")
## The skin, top to bottom, its middle column in the middle: o outline, l lit stone, b stone,
## d shaded stone, s seam, k the hollow, r its dim red walls, e ember, h the hottest ember,
## t tooth, . nothing. The drift of ash round its foot is laid by _ash().
const SKIN: Array[String] = [
	".......ooooooooooo.......",
	".....oobbbbbbbbllloo.....",
	"...oobbbbbbtttbllllloo...",
	"..obbbbtttkktkktttllllo..",
	".obbbkkktkkktkkktkkklllo.",
	".obtkkkkkkkkkkkkkkkkktlo.",
	"obbttkkkkkkkkkkkkkkkttllo",
	"olltttkkkkkrerkkkkktttllo",
	"ollkkktkkkreherkkktkkkllo",
	"osllkktkkktrrrtkkktkkllso",
	".odlltttkktkkktkktttlllo.",
	".osdlllkktttktttkkllllso.",
	".odssllllllllllllllssslo.",
	"..oddssblllllllllbssllo..",
	"..odddbssssssssssssbllo..",
	"...odddbbbbbbbbbbbsllo...",
	"....oddddbbbbbddbblso....",
	"...odsssbbbbbbbbbssslo...",
	"...odddbsssssssssllllo...",
	"...odddbbblllllllbbllo...",
	"...odddbddbbbbbbdbbllo...",
	"....odddbbbbbbbddbllo....",
	"...odsssbbbbbbbbbssslo...",
	"...odddbsssssssssllllo...",
	"...odddbbllllllllbbllo...",
	"...odddbbbbddbbbbdbllo...",
	"...osdddbbbbbbbbbbblso...",
	"..oddsssbbbbbbbbbsssllo..",
	"..odddbbssssssssslllllo..",
	"..odddbbbllllllllbbbllo..",
	"..odddbbbbdbbbbbdbbbllo..",
]
const COLORS := {
	"o": NelvarFirePainter.BASALT_OUTLINE,
	"l": NelvarFirePainter.BASALT[4],
	"b": NelvarFirePainter.BASALT[3],
	"d": NelvarFirePainter.BASALT[2],
	"s": NelvarFirePainter.BASALT_CRACK,
	"k": NelvarFirePainter.CHARCOAL,
	"r": Color8(110, 30, 24),
	"e": NelvarFirePainter.EMBER,
	"h": NelvarFirePainter.HOT,
	"t": NelvarFirePainter.ASH[3],
}
const GLOW := "reh"
## The drift of ash: half width and half height in cells, its middle this many cells above
## the foot; it hides the lowest rows of the skin.
const ASH_AXES := Vector2(17.0, 4.0)
const ASH_RISE := 2.0
## Broken, the skin ends at about this row: its near lip and the teeth on it are left.
const BREAK_ROW := 8
## The pieces of the head that lie in the ash once it is broken.
const PIECES: Array[Array] = [
	["..ooo..", ".obllo.", "odbbblo", ".ooooo."],
	[".ooo.", "odblo", ".ooo."],
]
## The painted cells: from (-HALF_WIDTH, -SKIN rows) to a row under the foot.
const HALF_WIDTH := 20
const ROWS_BELOW := 2

var _image: Image
var _texture: ImageTexture
var _spent := false
var _seed := 0


func setup(appearance_seed: int) -> void:
	_seed = appearance_seed
	var molten := ShaderMaterial.new()
	molten.shader = MOLTEN_SHADER
	material = molten
	_build()


func set_spent() -> void:
	_spent = true
	_build()


func _build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	_image = Image.create_empty(HALF_WIDTH * 2 + 1, SKIN.size() + ROWS_BELOW, false, Image.FORMAT_RGBA8)
	_ash(rng, false)
	_skin(rng)
	_ash(rng, true)
	if _spent:
		_pieces(rng)
	_texture = ImageTexture.create_from_image(_image)
	queue_redraw()


func _skin(rng: RandomNumberGenerator) -> void:
	var middle := SKIN[0].length() / 2
	# Broken: the row each column now begins at, a rim that steps up and down by a cell, a few
	# columns at a time.
	var cut := {}
	var rim := BREAK_ROW
	for x in range(-middle, middle + 1):
		if posmod(x, 3) == 0:
			rim = clampi(rim + rng.randi_range(-1, 1), BREAK_ROW - 1, BREAK_ROW + 1)
		cut[x] = rim
	for y in SKIN.size():
		for x in range(-middle, middle + 1):
			var symbol := SKIN[y][x + middle]
			if symbol == ".":
				continue
			var color: Color = COLORS[symbol]
			if _spent:
				var edge: int = cut[x]
				if y < edge:
					continue
				if symbol in GLOW:
					color = NelvarFirePainter.CHARCOAL
				elif y == edge:
					color = NelvarFirePainter.BASALT_OUTLINE
				else:
					color = color.darkened(0.15)
			elif symbol == "e":
				color = NelvarFireArt.keyed(color, NelvarFireArt.EMBER_KEY)
			elif symbol == "h":
				color = NelvarFireArt.keyed(color, NelvarFireArt.HOT_KEY)
			_put(x, y - SKIN.size(), color)


## The drift of ash round the foot: its back half behind the skin, its front half over it.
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
			_put(x, y, NelvarFirePainter.ASH[shade])


## The fallen side of the maw: a big piece on one side of the foot, a small one on the other.
func _pieces(rng: RandomNumberGenerator) -> void:
	var side := -1 if rng.randf() < 0.5 else 1
	for piece in PIECES:
		var left := side * rng.randi_range(14, 15) - (piece[0] as String).length() / 2
		var top := 1 - piece.size() + rng.randi_range(0, 1)
		for y in piece.size():
			var row: String = piece[y]
			for x in row.length():
				if row[x] != ".":
					_put(left + x, top + y, COLORS[row[x]])
		side = -side


## Paints the cell (x, y) from the foot.
func _put(x: int, y: int, color: Color) -> void:
	var at := Vector2i(x + HALF_WIDTH, y + SKIN.size())
	if Rect2i(Vector2i.ZERO, _image.get_size()).has_point(at):
		_image.set_pixelv(at, color)


func _draw() -> void:
	if _texture == null:
		return
	var corner := Vector2(-HALF_WIDTH - 0.5, -SKIN.size()) * STEP
	draw_texture_rect(_texture, Rect2(corner, _texture.get_size() * STEP), false)
