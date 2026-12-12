extends Node2D
## A Snowball's line in a band's volley (NelvarSnowball, late maps): a thin dashed line on
## the floor from it to the player, every dash with a dark twin under it so it shows on the
## pale ice. It follows the player till the aim locks, then turns light and holds; it goes
## when the icicle flies or the windup is broken off. The lines of a volley leave gaps
## between them to stand in. World positions (top_level), z -1; pixels on the world grid.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
## World units of one dash and its gap, and of the dash alone.
const DASH_PERIOD := 18.0
const DASH_ON := 11.0

var color := Color(0.85, 0.95, 1.0, 0.9)
var lock_color := Color.WHITE
var dark := Color(0.02, 0.1, 0.2, 0.7)

var _shown := false
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _locked := false


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	z_index = -1


## The line from `from` to `to`; light once `locked`.
func show_line(from: Vector2, to: Vector2, locked: bool) -> void:
	_shown = true
	_from = from
	_to = to
	_locked = locked
	queue_redraw()


func clear() -> void:
	if not _shown:
		return
	_shown = false
	queue_redraw()


func is_shown() -> bool:
	return _shown


func _draw() -> void:
	if not _shown:
		return
	var length := _from.distance_to(_to)
	if length < TEXEL:
		return
	var way := (_to - _from) / length
	var tint := lock_color if _locked else color
	var cells: Array[Vector2] = []
	var at := 0.0
	while at < length:
		if fmod(at, DASH_PERIOD) < DASH_ON:
			var cell := ((_from + way * at) / TEXEL).floor() * TEXEL
			if cells.is_empty() or cells.back() != cell:
				cells.append(cell)
		at += TEXEL * 0.5
	# The dark twins first, so none covers a light pixel of the line.
	for cell in cells:
		draw_rect(Rect2(cell + Vector2(0.0, TEXEL), Vector2.ONE * TEXEL), dark)
	for cell in cells:
		draw_rect(Rect2(cell, Vector2.ONE * TEXEL), tint)
