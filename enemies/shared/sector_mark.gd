class_name NelvarSectorMark
extends Node2D
## Where a close blow will land (the Shield Bearer's side bash, the Salamander's tail
## whip): while it swings, a dashed sector grows on the floor from its body toward the
## player — its two sides and its far arc, every line with a dark twin under it, so it
## shows on pale ice. On the blow it flashes light for a moment and goes. World positions
## (top_level), z -1 under everything that stands; pixels on the world grid.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const DASH_PERIOD := 12.0
const DASH_ON := 8.0
const FILL_ALPHA := 0.16
const STRIKE_TIME := 0.15

var radius := 70.0
## Radians either side of the way.
var half_angle := deg_to_rad(50.0)
var color := Color(0.75, 0.93, 1.0, 0.9)
var lock_color := Color.WHITE
var dark := Color(0.02, 0.1, 0.2, 0.7)

var _shown := false
var _striking := 0.0
var _center := Vector2.ZERO
var _way := Vector2.RIGHT
var _progress := 0.0


func configure(reach: float, half_angle_degrees: float, mark_color: Color, mark_lock_color: Color,
		mark_dark: Color) -> void:
	radius = reach
	half_angle = deg_to_rad(half_angle_degrees)
	color = mark_color
	lock_color = mark_lock_color
	dark = mark_dark


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	z_index = -1
	set_process(false)


## The sector from `center` toward `way`, `progress` of the way through the swing.
func show_sector(center: Vector2, way: Vector2, progress: float) -> void:
	_shown = true
	_striking = 0.0
	_center = center
	_way = way.normalized()
	_progress = clampf(progress, 0.0, 1.0)
	queue_redraw()


## The blow: a light flash of the sector, then it goes.
func strike() -> void:
	if not _shown:
		return
	_striking = STRIKE_TIME
	set_process(true)


func clear() -> void:
	_shown = false
	_striking = 0.0
	set_process(false)
	queue_redraw()


func is_shown() -> bool:
	return _shown


func _process(delta: float) -> void:
	_striking -= delta
	if _striking <= 0.0:
		clear()
		return
	queue_redraw()


func _draw() -> void:
	if not _shown:
		return
	var striking := _striking > 0.0
	var tint := lock_color if striking else color
	var strength := _striking / STRIKE_TIME if striking else lerpf(0.5, 1.0, _progress)
	tint.a *= strength
	var reach := radius * (1.0 if striking else minf(1.0, 0.4 + _progress * 1.2))
	var fan := PackedVector2Array([_center])
	var steps := 14
	for i in steps + 1:
		fan.append(_center + _way.rotated(lerpf(-half_angle, half_angle, float(i) / steps)) * reach)
	draw_colored_polygon(fan, Color(tint, FILL_ALPHA * (2.0 if striking else _progress)))
	var cells: Array[Vector2] = []
	for k in [-1.0, 1.0]:
		var ray := _way.rotated(half_angle * k)
		var d := 10.0
		while d <= reach:
			if fmod(d, DASH_PERIOD) < DASH_ON:
				cells.append(_center + ray * d)
			d += TEXEL
	var arc := reach * half_angle * 2.0
	var count := maxi(8, ceili(arc / TEXEL))
	for i in count + 1:
		var s := arc * i / count
		if fmod(s, DASH_PERIOD) < DASH_ON or striking:
			cells.append(_center + _way.rotated(lerpf(-half_angle, half_angle, float(i) / count)) * reach)
	for at in cells:
		_cell(at + Vector2(0.0, TEXEL), Color(dark, dark.a * strength))
	for at in cells:
		_cell(at, tint)


func _cell(at: Vector2, tint: Color) -> void:
	draw_rect(Rect2((at / TEXEL).floor() * TEXEL, Vector2(TEXEL, TEXEL)), tint)
