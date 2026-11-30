class_name NelvarGiantSheet
extends RefCounted
## Pixels of one picture of a giant (NelvarGiantPainter) on the world's art pixel grid:
## `corner` is the world art pixel of its top-left; `owner` keeps which piece each pixel
## belongs to (-1: none). A picture of something long is cut() into Pieces.

const STEP := NelvarEarthData.PIXEL


## A piece of something long, sorted by its own lowest point (`origin`, world units).
class Piece:
	var origin := Vector2.ZERO
	var art: NelvarSpriteArt
	## Along its root or trunk, from the start (world units).
	var along := 0.0


var corner := Vector2i.ZERO
var size := Vector2i.ONE
var data := PackedByteArray()
var owner := PackedInt32Array()
var level := PackedFloat32Array()


func _init(from: Vector2i, to: Vector2i) -> void:
	corner = from
	size = (to - from + Vector2i.ONE).max(Vector2i.ONE)
	data.resize(size.x * size.y * 4)
	owner.resize(size.x * size.y)
	owner.fill(-1)
	level.resize(size.x * size.y)

func inside(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < size.x and y < size.y

func put(x: int, y: int, color: Color, alpha: int = 255, piece: int = -1, lit: float = 0.5) -> void:
	if not inside(x, y):
		return
	var i := y * size.x + x
	data[i * 4] = color.r8
	data[i * 4 + 1] = color.g8
	data[i * 4 + 2] = color.b8
	data[i * 4 + 3] = alpha
	owner[i] = piece
	level[i] = lit

func alpha(x: int, y: int) -> int:
	if not inside(x, y):
		return 0
	return data[(y * size.x + x) * 4 + 3]

func is_body(x: int, y: int) -> bool:
	return alpha(x, y) > 200

func image() -> Image:
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, data)

## Lays in the bands painted on other threads (each from band()), top to bottom.
func stack(bands: Array) -> void:
	data = PackedByteArray()
	owner = PackedInt32Array()
	level = PackedFloat32Array()
	for part: NelvarGiantSheet in bands:
		data.append_array(part.data)
		owner.append_array(part.owner)
		level.append_array(part.level)

## Dark outline on the shaded outer edge (the lit upper right stays open). is_body() is
## written out (alpha above 200; nothing outside), and the marks only change colours, not
## alphas, so they are written as they are found.
func outline(color: Color, limit: float) -> void:
	var pixels := data
	var levels := level
	var w := size.x
	var h := size.y
	var r := color.r8
	var g := color.g8
	var b := color.b8
	for y in h:
		for x in w:
			var i := y * w + x
			if pixels[i * 4 + 3] <= 200 or levels[i] >= limit:
				continue
			if x == 0 or x == w - 1 or y == 0 or y == h - 1 or pixels[i * 4 - 1] <= 200 \
					or pixels[i * 4 + 7] <= 200 or pixels[(i - w) * 4 + 3] <= 200 or pixels[(i + w) * 4 + 3] <= 200:
				pixels[i * 4] = r
				pixels[i * 4 + 1] = g
				pixels[i * 4 + 2] = b

## The pixels of each piece as their own picture.
func cut(pieces: int, origins: Array[Vector2], alongs: PackedFloat32Array) -> Array[Piece]:
	var result: Array[Piece] = []
	var from: Array[Vector2i] = []
	var to: Array[Vector2i] = []
	for k in pieces:
		from.append(Vector2i(size.x, size.y))
		to.append(Vector2i(-1, -1))
	for y in size.y:
		for x in size.x:
			var k := owner[y * size.x + x]
			if k < 0 or k >= pieces or data[(y * size.x + x) * 4 + 3] == 0:
				continue
			from[k] = from[k].min(Vector2i(x, y))
			to[k] = to[k].max(Vector2i(x, y))
	for k in pieces:
		if to[k].x < 0 or not origins[k].is_finite():
			continue
		var w := to[k].x - from[k].x + 1
		var h := to[k].y - from[k].y + 1
		var bytes := PackedByteArray()
		bytes.resize(w * h * 4)
		for y in h:
			for x in w:
				var source := (from[k].y + y) * size.x + from[k].x + x
				if owner[source] != k:
					continue
				for c in 4:
					bytes[(y * w + x) * 4 + c] = data[source * 4 + c]
		var piece := Piece.new()
		piece.origin = origins[k]
		piece.along = alongs[k]
		piece.art = NelvarSpriteArt.new()
		piece.art.image = Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, bytes)
		piece.art.local_rect = Rect2(Vector2(corner + from[k]) * STEP - piece.origin, Vector2(w, h) * STEP)
		result.append(piece)
	return result
