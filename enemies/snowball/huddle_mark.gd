class_name NelvarHuddleMark
extends Node2D
## Where three Snowballs are about to stick into a clump (NelvarSnowBand): a dashed circle
## of the clump's size grows on the floor over the huddle, every dash with a dark twin
## under it so it shows on the pale ice, and its dashes turn. World positions (top_level),
## z -1 under everything that stands; pixels on the world grid.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const DASH_PERIOD := 12.0
const DASH_ON := 8.0
const FILL_ALPHA := 0.14

var radius := 26.0
var color := Color(0.85, 0.95, 1.0, 0.9)
var dark := Color(0.02, 0.1, 0.2, 0.7)
## 0..1 through the huddle.
var progress := 0.0:
	set(value):
		progress = clampf(value, 0.0, 1.0)
		queue_redraw()

var _center := Vector2.ZERO
var _age := 0.0


func setup(snowball: NelvarSnowball, center: Vector2) -> void:
	radius = snowball.clump_radius
	color = snowball.mark_color
	dark = snowball.mark_dark
	_center = center


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	z_index = -1


func _process(delta: float) -> void:
	_age += delta
	queue_redraw()


func _draw() -> void:
	var r := radius * lerpf(0.35, 1.0, progress)
	var tint := Color(color, color.a * lerpf(0.5, 1.0, progress))
	draw_circle(_center, r, Color(tint, FILL_ALPHA * lerpf(0.4, 1.0, progress)))
	var length := TAU * r
	var count := maxi(16, ceili(length / TEXEL))
	var turn := _age * 1.5
	var cells: Array[Vector2] = []
	for i in count:
		if fmod(length * i / count + _age * 20.0, DASH_PERIOD) >= DASH_ON:
			continue
		cells.append(_center + Vector2.from_angle(turn + TAU * i / count) * r)
	for at in cells:
		_cell(at + Vector2(0.0, TEXEL), dark)
	for at in cells:
		_cell(at, tint)


func _cell(at: Vector2, tint: Color) -> void:
	draw_rect(Rect2((at / TEXEL).floor() * TEXEL, Vector2(TEXEL, TEXEL)), tint)
