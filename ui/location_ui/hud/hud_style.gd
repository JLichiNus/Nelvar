class_name NelvarHudStyle
extends RefCounted
## The one look of the HUD's widgets, so they read as one set with the intolerance meter:
## whole art pixels (the UI is drawn at 3x), square corners, a dark edge one art pixel round
## every box, a white frame along its inside, dark glass in it; text in the bitmap font at
## 2x or 3x only (other sizes blur its pixels), edged dark one font pixel on four sides.

const ART_PIXEL := 3.0
## Round every box and every line of text, so they read over snow and clouds.
const EDGE := Color(0.02, 0.03, 0.05, 0.88)
const TEXT_EDGE := Color(0.03, 0.04, 0.06, 0.75)
const FRAME := Color.WHITE
const BACK := Color(0.05, 0.06, 0.08, 0.8)
## A gauge's caption over it («Адаптация», «Отторжение»).
const CAPTION := Color(0.86, 0.84, 0.9)
## The bitmap font (11 px) at 3x: numbers and titles; at 2x: captions and lists.
const BIG := 33
const SMALL := 22
## The bitmap font's own pixel height: a size over it is the text's pixel scale.
const FONT_HEIGHT := 11


## A box: the dark edge one art pixel outside `rect`, the glass, the frame one art pixel
## inside it.
static func draw_box(item: CanvasItem, rect: Rect2, frame := FRAME, back := BACK) -> void:
	draw_edge(item, rect)
	item.draw_rect(rect, back)
	item.draw_rect(rect.grow(-ART_PIXEL / 2.0), frame, false, ART_PIXEL)


## Only the dark edge one art pixel outside `rect` (for a box whose inside is drawn
## by a shader).
static func draw_edge(item: CanvasItem, rect: Rect2) -> void:
	item.draw_rect(rect.grow(ART_PIXEL / 2.0), EDGE, false, ART_PIXEL)


## A line of text with its baseline at `origin`, edged dark one font pixel on four sides.
## The edge steps by the font's pixel, not the art pixel: at 2x an art pixel is a font
## pixel and a half, and the edge would fill every gap inside the letters.
static func draw_text(item: CanvasItem, font: Font, origin: Vector2, text: String, font_size: int,
		color: Color, alignment := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, edge := TEXT_EDGE) -> void:
	var step := maxf(roundf(float(font_size) / FONT_HEIGHT), 1.0)
	for offset: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		item.draw_string(font, origin + offset * step, text, alignment, width, font_size, edge)
	item.draw_string(font, origin, text, alignment, width, font_size, color)
