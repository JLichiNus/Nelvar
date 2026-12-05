class_name NelvarChargeMark
extends Node2D
## Where a Snowball clump will charge (NelvarSnowball): while it winds up, a dashed strip
## the clump's width grows on the floor from it along its way, as long as the charge will
## run, with a chevron at its end; every line has a dark twin under it, so it shows on the
## pale ice. It turns light when the aim locks and flashes as the clump goes. World
## positions (top_level), z -1 under everything that stands; pixels on the world grid.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const DASH_PERIOD := 15.0
const DASH_ON := 9.0
const FILL_ALPHA := 0.12
const STRIKE_TIME := 0.2

var width := 52.0
var color := Color(0.85, 0.95, 1.0, 0.9)
var lock_color := Color.WHITE
var dark := Color(0.02, 0.1, 0.2, 0.7)

var _shown := false
var _striking := 0.0
var _from := Vector2.ZERO
var _way := Vector2.RIGHT
var _length := 0.0
var _progress := 0.0
var _locked := false


func setup(snowball: NelvarSnowball) -> void:
	width = snowball.clump_radius * 2.0
	color = snowball.mark_color
	lock_color = snowball.mark_lock_color
	dark = snowball.mark_dark


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	z_index = -1
	set_process(false)


## The strip from `from` along `way`, `length` long, `progress` of the way through the
## windup; light once `locked`.
func show_arrow(from: Vector2, way: Vector2, length: float, progress: float, locked: bool) -> void:
	_shown = true
	_striking = 0.0
	_from = from
	_way = way.normalized()
	_length = length
	_progress = clampf(progress, 0.0, 1.0)
	_locked = locked
	queue_redraw()


## The charge starts: a light flash of the strip, then it goes.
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
	if not _shown or _length <= 1.0:
		return
	var striking := _striking > 0.0
	var tint := lock_color if striking or _locked else color
	var strength := _striking / STRIKE_TIME if striking else lerpf(0.45, 1.0, _progress)
	tint.a *= strength
	var reach := _length * (1.0 if striking or _locked else minf(1.0, 0.3 + _progress * 1.2))
	var half := width * 0.5
	var side := _way.orthogonal()
	var start := _from + _way * half * 0.6
	var end := _from + _way * reach
	draw_colored_polygon(PackedVector2Array([start + side * half, end + side * half,
		end - side * half, start - side * half]), Color(tint, FILL_ALPHA * (2.0 if striking else _progress)))
	var cells: Array[Vector2] = []
	for k in [-1.0, 1.0]:
		var d := half * 0.6
		while d <= reach:
			if fmod(d, DASH_PERIOD) < DASH_ON:
				cells.append(_from + _way * d + side * half * k)
			d += TEXEL
	# The chevron at the end.
	if reach > half:
		for i in 6:
			for k in [-1.0, 1.0]:
				cells.append(end - _way * i * TEXEL + side * k * i * TEXEL * 1.4)
	for at in cells:
		_cell(at + Vector2(0.0, TEXEL), Color(dark, dark.a * strength))
	for at in cells:
		_cell(at, tint)


func _cell(at: Vector2, tint: Color) -> void:
	draw_rect(Rect2((at / TEXEL).floor() * TEXEL, Vector2(TEXEL, TEXEL)), tint)
