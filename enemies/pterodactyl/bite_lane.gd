class_name NelvarPterodactylLane
extends Node2D
## Where the Pterodactyl's pass will go (NelvarPterodactyl): while it comes down, a dashed
## lane grows on the ground from under it through the player, as wide as its body, with
## chevrons along it pointing the way; it turns light when the aim locks and is wiped
## away behind it as it flies the pass. Every line has a dark twin under it, so it shows
## on the shore's orange glow. World positions (top_level), z -1 under everything that
## stands; pixels on the world grid.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const DASH_PERIOD := 15.0
const DASH_ON := 9.0
const FILL_ALPHA := 0.16
const CHEVRON_GAP := 60.0

var half_width := 18.0
var color := Color(1.0, 0.72, 0.42, 0.95)
var lock_color := Color(1.0, 0.97, 0.86, 1.0)
var dark := Color(0.1, 0.03, 0.05, 0.75)

var _shown := false
var _from := Vector2.ZERO
var _dir := Vector2.RIGHT
var _length := 0.0
var _progress := 0.0
var _locked := false
## The share of the lane already flown (wiped).
var _gone := 0.0
var _age := 0.0


func setup(pterodactyl: NelvarPterodactyl) -> void:
	half_width = pterodactyl.lane_width * 0.5
	color = pterodactyl.mark_color
	lock_color = pterodactyl.mark_lock_color
	dark = pterodactyl.mark_dark


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	z_index = -1
	set_process(false)


func show_lane(from: Vector2, dir: Vector2, length: float, progress: float, locked: bool) -> void:
	if not _shown:
		_age = 0.0
	_shown = true
	_from = from
	_dir = dir
	_length = length
	_progress = clampf(progress, 0.0, 1.0)
	_locked = locked
	_gone = 0.0
	set_process(true)


## The pass is flying it: the part behind it goes.
func fade(flown: float) -> void:
	if _shown:
		_gone = clampf(flown, 0.0, 1.0)


func clear() -> void:
	if not _shown:
		return
	_shown = false
	set_process(false)
	queue_redraw()


func is_shown() -> bool:
	return _shown


func _process(delta: float) -> void:
	_age += delta
	queue_redraw()


func _draw() -> void:
	if not _shown:
		return
	var tint := lock_color if _locked else color
	tint.a *= lerpf(0.5, 1.0, _progress)
	var side := _dir.orthogonal()
	# It grows out from under the Pterodactyl over the first half of the descent.
	var reach := _length * minf(1.0, 0.25 + _progress * 1.5)
	var start := _length * _gone
	if start >= reach:
		return
	var a := _from + _dir * start
	var b := _from + _dir * reach
	draw_colored_polygon(PackedVector2Array([a + side * half_width, b + side * half_width,
		b - side * half_width, a - side * half_width]), Color(tint, FILL_ALPHA * _progress))
	var cells: Array[Vector2] = []
	var march := fmod(_age * 50.0, DASH_PERIOD)
	for k in [-1.0, 1.0]:
		var d := start
		while d <= reach:
			if fmod(d - march + DASH_PERIOD * 100.0, DASH_PERIOD) < DASH_ON:
				cells.append(_from + _dir * d + side * half_width * k)
			d += TEXEL
	# Chevrons down the middle, marching the way it will fly.
	var c := fmod(_age * 90.0, CHEVRON_GAP) + start
	while c < reach:
		for i in 4:
			var back := float(i) * TEXEL
			cells.append(_from + _dir * (c - back) + side * back)
			cells.append(_from + _dir * (c - back) - side * back)
		c += CHEVRON_GAP
	for at in cells:
		_cell(at + Vector2(0.0, TEXEL), dark)
	for at in cells:
		_cell(at, tint)


func _cell(at: Vector2, tint: Color) -> void:
	draw_rect(Rect2((at / TEXEL).floor() * TEXEL, Vector2(TEXEL, TEXEL)), tint)
