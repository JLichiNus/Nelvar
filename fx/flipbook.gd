class_name NelvarFlipbook
extends Sprite2D
## Одноразовый эффект из листа кадров: проигрывает строку листа за `duration` секунд и
## освобождается. Пиксели листа — тексели мира (TEXEL), как у игрока и атак: спрайт не
## масштабируется сверх этого и не вращается.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL

var duration := 0.4
var _age := 0.0


## Plays row `row` of `sheet` (`frames` columns, `rows` rows) once at `at` in `parent`.
## `on_ground`: lies right before the map's actors (under everyone), else drawn at `z`.
## `foot`: the sheet's row of pixels that sits on `at` (-1: the frame's centre).
static func play(parent: Node, sheet: Texture2D, frames: int, at: Vector2, time: float, rows := 1, row := 0,
		on_ground := false, z := 10, foot := -1.0) -> NelvarFlipbook:
	var book := NelvarFlipbook.new()
	book.texture = sheet
	book.hframes = frames
	book.vframes = rows
	book.frame_coords = Vector2i(0, row)
	book.duration = time
	book.scale = Vector2.ONE * TEXEL
	if foot >= 0.0:
		book.offset = Vector2(0.0, sheet.get_height() / float(rows) / 2.0 - foot)
	if on_ground:
		NelvarDevourerHits.lay_on_ground(parent, book)
	else:
		book.z_index = z
		parent.add_child(book)
	book.global_position = at
	return book


func _process(delta: float) -> void:
	_age += delta
	var column := int(_age / duration * hframes)
	if column >= hframes:
		queue_free()
		return
	frame_coords = Vector2i(column, frame_coords.y)
