class_name NelvarSharkLungeMark
extends Node2D
## Where the Fire Shark's bite will land (NelvarShark): while the lava boils, a dashed
## strip grows on the ground from the lava's edge toward the victim, as wide as the
## shark's body, with the circle of the bite at its end; it turns light when the aim
## locks. Every line has a dark twin under it, so it shows on the shore's orange glow.
## World positions (top_level), z -1 under everything that stands; pixels on the world grid.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const DASH_PERIOD := 15.0
const DASH_ON := 9.0
const FILL_ALPHA := 0.18

var half_width := 20.0
var bite_radius := 34.0
var color := Color(1.0, 0.62, 0.25, 0.95)
var lock_color := Color(1.0, 0.95, 0.78, 1.0)
var dark := Color(0.12, 0.04, 0.02, 0.7)

var _shown := false
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _progress := 0.0
var _locked := false
var _age := 0.0


func setup(shark: NelvarShark) -> void:
	half_width = shark.lunge_width * 0.5
	bite_radius = shark.bite_radius
	color = shark.mark_color
	lock_color = shark.mark_lock_color
	dark = shark.mark_dark


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	z_index = -1
	set_process(false)


## The strip from the lava's edge `from` to the bite at `to`, `progress` of the way through
## the boil.
func show_strip(from: Vector2, to: Vector2, progress: float, locked: bool) -> void:
	if not _shown:
		_age = 0.0
	_shown = true
	_from = from
	_to = to
	_progress = clampf(progress, 0.0, 1.0)
	_locked = locked
	set_process(true)


func clear() -> void:
	if not _shown:
		return
	_shown = false
	set_process(false)
	queue_redraw()


func is_shown() -> bool:
	return _shown


## The strip's ends (tests).
func strip() -> Array[Vector2]:
	return [_from, _to]


func _process(delta: float) -> void:
	_age += delta
	queue_redraw()


func _draw() -> void:
	if not _shown:
		return
	var tint := lock_color if _locked else color
	tint.a *= lerpf(0.5, 1.0, _progress)
	var axis := _to - _from
	var length := axis.length()
	var way := axis / length if length > 0.01 else Vector2.RIGHT
	var side := way.orthogonal()
	# It grows out of the lava over the first half of the boil.
	var reach := length * minf(1.0, 0.3 + _progress * 1.4)
	var end := _from + way * reach
	var fill := PackedVector2Array([_from + side * half_width, end + side * half_width,
		end - side * half_width, _from - side * half_width])
	draw_colored_polygon(fill, Color(tint, FILL_ALPHA * _progress))
	var cells: Array[Vector2] = []
	var march := fmod(_age * 40.0, DASH_PERIOD)
	for k in [-1.0, 1.0]:
		var d := 0.0
		while d <= reach - bite_radius * 0.6:
			if fmod(d + march, DASH_PERIOD) < DASH_ON:
				cells.append(_from + way * d + side * half_width * k)
			d += TEXEL
	if reach >= length - 0.5:
		var steps := maxi(16, ceili(TAU * bite_radius / TEXEL))
		for i in steps:
			if fmod(TAU * bite_radius * i / steps + march, DASH_PERIOD) < DASH_ON:
				cells.append(_to + Vector2.from_angle(TAU * i / steps) * bite_radius)
		draw_circle(_to, bite_radius, Color(tint, FILL_ALPHA * 1.4 * _progress))
	for at in cells:
		_cell(at + Vector2(0.0, TEXEL), dark)
	for at in cells:
		_cell(at, tint)


func _cell(at: Vector2, tint: Color) -> void:
	draw_rect(Rect2((at / TEXEL).floor() * TEXEL, Vector2(TEXEL, TEXEL)), tint)
