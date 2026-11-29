class_name NelvarGiantArt
extends RefCounted
## What the painters of the giants (NelvarTrunkPainter, NelvarRootPainter,
## NelvarFallenPainter) share: the earth's style, lit from the upper right, Bayer-dithered
## palettes on the world's art pixel grid (ramp()), dark outlines on the shaded edges; the
## bark and the palettes they all use; the plan of a big picture painted in bands; the shelf
## fungi of the standing and the fallen giants. Stateless, like the painters.

const STEP := NelvarEarthData.PIXEL
const Wood = NelvarThicketData.Wood
const Part = NelvarThicketData.Part
const Sheet = preload("res://locations/earth/thicket/giant_sheet.gd")
const Piece = NelvarGiantSheet.Piece
## Alpha of the pixels that thin out while the player is behind (see giant_trunk.gdshader).
const FADES := 240
## The sun from the upper right, high: (x right, y towards the bottom of the screen, up).
const SUN := Vector3(0.46, -0.42, 0.78)

const BARK := {
	Wood.OAK: [Color8(50, 40, 36), Color8(76, 60, 48), Color8(104, 82, 62), Color8(134, 108, 80), Color8(166, 140, 106)],
	Wood.PINE: [Color8(64, 32, 26), Color8(102, 54, 36), Color8(142, 80, 48), Color8(178, 112, 66), Color8(212, 152, 96)],
	Wood.BIRCH: [Color8(96, 94, 90), Color8(150, 148, 140), Color8(196, 194, 184), Color8(228, 226, 216), Color8(246, 244, 236)],
	Wood.DEAD: [Color8(58, 54, 52), Color8(88, 82, 76), Color8(120, 112, 102), Color8(156, 148, 134), Color8(188, 180, 164)],
}
const OUTLINE := Color8(22, 18, 16)
const MOSS: Array[Color] = [Color8(44, 68, 34), Color8(66, 96, 44), Color8(98, 130, 58), Color8(136, 162, 78)]
const SOIL: Array[Color] = [Color8(46, 34, 26), Color8(70, 52, 38), Color8(98, 74, 52)]
const TINDER: Array[Color] = [Color8(84, 54, 32), Color8(128, 88, 50), Color8(180, 136, 82), Color8(222, 196, 146)]
const DARK_HOLE: Array[Color] = [Color8(8, 6, 6), Color8(18, 13, 11), Color8(30, 22, 18)]

## Rows of a big picture painted in one go on one thread: the picture is cut into bands this
## high so that several threads share one trunk.
const BAND_ROWS := 48


## A big picture painted in bands: what its rows need. The rows of each band are painted on
## their own thread (the band's own Sheet); finishing lays them in and goes on with `rng`.
class Plan:
	var rng := RandomNumberGenerator.new()
	var salt := 0
	## The world art pixels of the picture's top-left and bottom-right.
	var from := Vector2i.ZERO
	var to := Vector2i.ZERO

	## The bands' rows: (first, last), top to bottom.
	func bands() -> Array[Vector2i]:
		var result: Array[Vector2i] = []
		var rows := maxi(1, to.y - from.y + 1)
		for first in range(0, rows, BAND_ROWS):
			result.append(Vector2i(first, mini(first + BAND_ROWS, rows) - 1))
		return result

	func band(rows: Vector2i) -> Sheet:
		return Sheet.new(Vector2i(from.x, from.y + rows.x), Vector2i(to.x, from.y + rows.y))

	func sheet(painted: Array) -> Sheet:
		var whole := Sheet.new(from, to)
		whole.stack(painted)
		return whole


static func ramp(colors: Array, level: float, x: int, y: int) -> Color:
	var t := clampf(level, 0.0, 0.9999) * (colors.size() - 1)
	var index := int(t)
	if (t - index) * 16.0 > NelvarPixelArt.BAYER[(y & 3) * 4 + (x & 3)] + 0.5:
		index += 1
	return colors[mini(index, colors.size() - 1)]


## A shelf fungus on the bark: the top half of an ellipse of `axes` round `at`.
func _shelf(sheet: Sheet, at: Vector2, axes: Vector2, salt: int) -> void:
	for y in range(-int(axes.y) - 1, int(axes.y) + 2):
		for x in range(-int(axes.x) - 1, int(axes.x) + 2):
			var q := Vector2(x, y) / axes
			# The top half of an ellipse with a flat underside.
			if q.length() > 1.0 or y > 1:
				continue
			var p := Vector2i(at.floor()) + Vector2i(x, y) - sheet.corner
			if not sheet.inside(p.x, p.y):
				continue
			var level := 0.75 - q.y * 0.3 + q.x * 0.15
			var color := ramp(TINDER, level, p.x, p.y)
			if y == 1 or (y == 0 and absf(q.x) > 0.85):
				color = TINDER[0]
			elif y < 0 and absf(fmod(q.length() * 3.0, 1.0) - 0.5) < 0.12:
				color = TINDER[1]
			sheet.put(p.x, p.y, color, FADES)
