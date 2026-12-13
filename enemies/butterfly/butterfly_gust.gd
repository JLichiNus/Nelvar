class_name NelvarButterflyGust
extends Node2D
## The Butterfly's fan of wind on the ground (NelvarButterfly). While it winds up, a
## dashed fan grows from under it toward the player: its two sides, its far arc and
## dashes running in along it, and it turns light when the aim locks; air streams into
## the Butterfly from behind. On the flap the fan is a gust for a moment: its lines flash
## and streaks fly out along it. Pixels on the world grid; every line has a dark twin
## under it, so it shows on the pale grass too.
##
## A child of the Butterfly under everything that stands on the ground (z_index -1, as a
## hopper's mark): the fan lies on the ground even where the player is behind it.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
## Dashes of the sides and the arc: this long out of every DASH_PERIOD.
const DASH_PERIOD := 15.0
const DASH_ON := 9.0
## The fan's faint fill, at its strongest (the windup's end).
const FILL_ALPHA := 0.16

enum Mode { NONE, AIM, GUST }

var mode := Mode.NONE
var direction := Vector2.RIGHT
var length := 190.0
## Radians either side of `direction`.
var half_angle := 0.52
var color := Color(0.62, 0.55, 1.0, 0.9)
var lock_color := Color(0.95, 0.94, 1.0, 1.0)
var dark_color := Color(0.12, 0.08, 0.3, 0.6)
var air_color := Color(0.8, 0.76, 1.0, 0.7)

## 0..1 through the windup (aim()), and whether the aim is locked.
var _progress := 0.0
var _locked := false
var _age := 0.0
var _gust_time := 0.15
## Flying streaks of air, in the Butterfly's space: pos, vel, age, life, size, ground.
var _streaks: Array[Dictionary] = []


func _ready() -> void:
	z_index = -1
	set_process(false)


## The windup's fan toward `aim`, `progress` of the way through it.
func aim(aim_dir: Vector2, progress: float, locked: bool) -> void:
	if mode != Mode.AIM:
		_age = 0.0
	mode = Mode.AIM
	direction = aim_dir
	_progress = clampf(progress, 0.0, 1.0)
	_locked = locked
	set_process(true)


## The flap: the fan flashes for `time` and streaks fly out along it.
func blow(aim_dir: Vector2, time: float) -> void:
	mode = Mode.GUST
	direction = aim_dir
	_age = 0.0
	_gust_time = maxf(time, 0.05)
	for i in 22:
		var way := aim_dir.rotated(randf_range(-half_angle, half_angle) * 0.95)
		_streaks.append({
			"pos": way * randf_range(8.0, 40.0), "vel": way * randf_range(650.0, 950.0),
			"age": 0.0, "life": randf_range(0.18, 0.28), "size": 3 + i % 2, "ground": true,
		})
	set_process(true)


## A wisp of air drawn into the Butterfly's body at `body` (its own space), from behind.
func pull_air(body: Vector2) -> void:
	var from := body + (-direction).rotated(randf_range(-1.3, 1.3)) * randf_range(45.0, 85.0)
	var speed := randf_range(170.0, 240.0)
	_streaks.append({
		"pos": from, "vel": (body - from).normalized() * speed, "age": 0.0,
		"life": from.distance_to(body) / speed, "size": 2, "ground": false,
	})
	set_process(true)


## The fan goes; the streaks in the air fly on and fade.
func clear() -> void:
	mode = Mode.NONE
	queue_redraw()


func _process(delta: float) -> void:
	_age += delta
	if mode == Mode.GUST and _age >= _gust_time:
		mode = Mode.NONE
	var alive := 0
	for streak in _streaks:
		streak.age += delta
		if streak.age >= streak.life:
			continue
		streak.pos += streak.vel * delta
		_streaks[alive] = streak
		alive += 1
	_streaks.resize(alive)
	if mode == Mode.NONE and _streaks.is_empty():
		set_process(false)
	queue_redraw()


func _draw() -> void:
	var dark: Array[Vector2] = []
	var light: Array[Vector2] = []
	var tint := color
	match mode:
		Mode.AIM:
			tint = lock_color if _locked else color
			tint.a *= lerpf(0.45, 1.0, _progress)
			var reach := length * minf(1.0, 0.25 + _progress * 1.4)
			_fill(reach, Color(color, FILL_ALPHA * _progress))
			_fan_cells(reach, light, true)
		Mode.GUST:
			tint = lock_color
			tint.a *= 1.0 - clampf(_age / _gust_time, 0.0, 1.0)
			_fill(length, Color(lock_color, FILL_ALPHA * 1.5 * tint.a))
			_fan_cells(length, light, false)
	for at in light:
		dark.append(at + Vector2(0.0, TEXEL))
	var shade := dark_color
	shade.a *= tint.a / maxf(color.a, 0.01) if mode != Mode.NONE else 1.0
	for at in dark:
		_cell(at, shade)
	for at in light:
		_cell(at, tint)
	for streak in _streaks:
		var t: float = streak.age / streak.life
		var a := air_color if not streak.ground else lock_color
		a.a *= 1.0 - smoothstep(0.55, 1.0, t)
		if not streak.ground:
			a.a *= smoothstep(0.0, 0.2, t)
		var back: Vector2 = -(streak.vel as Vector2).normalized()
		for k in streak.size:
			var at: Vector2 = streak.pos + back * k * TEXEL
			if streak.ground:
				_cell(at + Vector2(0.0, TEXEL), Color(dark_color, dark_color.a * a.a))
			_cell(at, a)


# The fan's sides and arc, dashed, out to `reach`; with `inward`, dashes running in
# toward the Butterfly along three rays inside it.
func _fan_cells(reach: float, cells: Array[Vector2], inward: bool) -> void:
	var march := fmod(_age * 40.0, DASH_PERIOD)
	for side in [-1.0, 1.0]:
		var way := direction.rotated(side * half_angle)
		var d := 14.0
		while d <= reach:
			if fmod(d + march, DASH_PERIOD) < DASH_ON:
				cells.append(way * d)
			d += TEXEL
	var steps := maxi(ceili(reach * half_angle * 2.0 / TEXEL), 1)
	for i in steps + 1:
		var arc := reach * half_angle * 2.0 * i / steps
		if fmod(arc + march, DASH_PERIOD) < DASH_ON:
			cells.append(direction.rotated(-half_angle + half_angle * 2.0 * i / steps) * reach)
	if not inward:
		return
	var run := _age * 110.0
	for k in 3:
		var way := direction.rotated((k - 1) * half_angle * 0.5)
		var d := fposmod(reach - run - k * 13.0, 42.0) + 24.0
		while d < reach - 6.0:
			for j in 2:
				cells.append(way * (d + j * TEXEL))
			d += 42.0


# The ground the fan covers, tinted faintly: where not to stand.
func _fill(reach: float, tint: Color) -> void:
	var points := PackedVector2Array([Vector2.ZERO])
	var steps := 10
	for i in steps + 1:
		points.append(direction.rotated(-half_angle + half_angle * 2.0 * i / steps) * reach)
	draw_colored_polygon(points, tint)


# One pixel on the world grid at `at` (the node's space).
func _cell(at: Vector2, tint: Color) -> void:
	var cell := ((global_position + at) / TEXEL).floor() * TEXEL - global_position
	draw_rect(Rect2(cell, Vector2(TEXEL, TEXEL)), tint)
