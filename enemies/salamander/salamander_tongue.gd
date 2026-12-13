class_name NelvarSalamanderTongue
extends Node2D
## The Salamander's tongue (NelvarSalamander): a line of texels from its mouth to the tip,
## two texels thick, with a dark twin under it so it shows on the lava's glow and on pale
## rock; the tip is a lit blob. Pulling it sags a little; stuck to the ground it trembles.
## World positions (top_level), z -1 like the lane under it; pixels on the world grid.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL

var color := Color(0.96, 0.7, 0.74)
var tip_color := Color(1.0, 0.95, 0.85)
var dark := Color(0.16, 0.03, 0.05, 0.85)

var _shown := false
var _from := Vector2.ZERO
var _to := Vector2.ZERO
## How far the middle hangs aside (pulling), and how hard it trembles (stuck).
var _sag := 0.0
var _tremble := 0.0
var _age := 0.0


func configure(tongue_color: Color, tongue_tip: Color, dark_color: Color) -> void:
	color = tongue_color
	tip_color = tongue_tip
	dark = dark_color


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	z_index = -1
	set_process(false)


## From the mouth `from` to the tip `to`, sagging `sag` world units, trembling `tremble`.
func show_tongue(from: Vector2, to: Vector2, sag := 0.0, tremble := 0.0) -> void:
	_shown = true
	_from = from
	_to = to
	_sag = sag
	_tremble = tremble
	set_process(true)


func clear() -> void:
	if not _shown:
		return
	_shown = false
	set_process(false)
	queue_redraw()


func is_shown() -> bool:
	return _shown


## Where the tip is (tests).
func tip() -> Vector2:
	return _to


func _process(delta: float) -> void:
	_age += delta
	queue_redraw()


func _draw() -> void:
	if not _shown:
		return
	var way := _to - _from
	var length := way.length()
	if length < 1.0:
		return
	var side := way.orthogonal() / length
	var cells: Array[Vector2] = []
	var d := 0.0
	while d <= length:
		var t := d / length
		var bend := sin(PI * t) * _sag
		if _tremble > 0.0:
			bend += sin(_age * 60.0 + t * 9.0) * _tremble * sin(PI * t)
		var at := _from + way * t + side * bend
		cells.append(at)
		cells.append(at + side * TEXEL * 0.6)
		d += TEXEL * 0.7
	for at in cells:
		_cell(at + Vector2(0.0, TEXEL), dark)
	for at in cells:
		_cell(at, color)
	for offset: Vector2 in [Vector2.ZERO, Vector2(TEXEL, 0.0), Vector2(0.0, TEXEL), Vector2(-TEXEL, 0.0), Vector2(0.0, -TEXEL)]:
		_cell(_to + offset + Vector2(0.0, TEXEL), dark)
	for offset: Vector2 in [Vector2.ZERO, Vector2(TEXEL, 0.0), Vector2(0.0, TEXEL), Vector2(-TEXEL, 0.0), Vector2(0.0, -TEXEL)]:
		_cell(_to + offset, tip_color)


func _cell(at: Vector2, tint: Color) -> void:
	draw_rect(Rect2((at / TEXEL).floor() * TEXEL, Vector2(TEXEL, TEXEL)), tint)
