class_name NelvarJellyLashMark
extends NelvarRhinoMark
## Where a Sky Jelly's tentacle lashes (NelvarSkyJelly, NelvarJellyTentacle): a strip on the
## ground from it toward the player, a dark twin line and dashed sides, a light core down its
## whole length (the glowing tentacle it will be). It turns after the player and locks (solid,
## white) just before the blow.

var width := 44.0
var core_color := Color(1.0, 0.86, 0.94, 0.9)

var _from := Vector2.ZERO
var _way := Vector2.RIGHT
var _length := 380.0


## The strip from `from` along `toward`, `span` long.
func aim(from: Vector2, toward: Vector2, span: float, progress: float, locked: bool) -> void:
	_shown = true
	_striking = 0.0
	_from = from
	_way = toward.normalized()
	_length = span
	_progress = clampf(progress, 0.0, 1.0)
	_locked = locked
	queue_redraw()


func way() -> Vector2:
	return _way


func start() -> Vector2:
	return _from


func length() -> float:
	return _length


## A body of `reach` at the point is on the strip.
func covers(point: Vector2, reach: float) -> bool:
	var rel := point - _from
	var along := rel.dot(_way)
	if along < -reach or along > _length + reach:
		return false
	return absf(rel.dot(_way.orthogonal())) <= width * 0.5 + reach


func _draw() -> void:
	if not _shown:
		return
	var tint := _tint()
	var side := _way.orthogonal() * width * 0.5
	var end := _from + _way * _length
	draw_colored_polygon(PackedVector2Array([_from - side, _from + side, end + side, end - side]),
		Color(tint, FILL_ALPHA * lerpf(0.5, 1.0, _progress)))
	var solid := _locked or _striking > 0.0
	var cells: Array[Vector2] = []
	_line_cells(cells, _from - side, end - side, solid)
	_line_cells(cells, _from + side, end + side, solid)
	_line_cells(cells, end - side, end + side, true)
	_draw_cells(cells, tint)
	# The core: the tentacle's glow along the middle, growing in from the jelly.
	var core: Array[Vector2] = []
	_line_cells(core, _from, _from + _way * _length * lerpf(0.3, 1.0, _progress), true)
	var glow := Color(core_color, core_color.a * tint.a / maxf(color.a, 0.01))
	for at in core:
		draw_rect(Rect2((at / TEXEL).floor() * TEXEL, Vector2(TEXEL, TEXEL)), glow)
