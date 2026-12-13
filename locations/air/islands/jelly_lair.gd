class_name NelvarJellyLair
extends Node2D
## The Sky Jelly's lair on its island (NelvarWorldData.JellyLair): the furrows its trailing
## tentacles leave on the grass — pale curved lines a texel or two wide, 60–200 long. A dozen
## or more old ones lie in the clearing and round the bushes from the start; the jelly adds new
## ones as it drags its tentacles (trace()) and lashes (line()). They fade over FADE seconds,
## at most MAX at once (the oldest go). With its shadow and its hum, the player finds the lair
## by them. Drawn on the terrain's texel grid, over the grass and under everything standing.

const STEP := 4.0
const FADE := 40.0
const MAX := 60
const COLOR := Color(0.86, 0.95, 0.8, 0.85)
const DARK := Color(0.42, 0.62, 0.44, 0.35)
## A traced furrow ends past this length and a new one begins.
const TRACE_LENGTH := Vector2(60.0, 200.0)

## [points, age, length, limit], oldest first.
var _furrows: Array[Array] = []
## Tracing: the key of whoever traces -> its furrow.
var _tracing := {}
var _rng := RandomNumberGenerator.new()
var _redraw_left := 0.0


## The lair's old furrows: in the clearing and round the bushes near it.
func setup(lair: NelvarWorldData.JellyLair, bushes: PackedVector2Array = PackedVector2Array()) -> void:
	z_index = -1
	_rng.seed = lair.appearance_seed
	_furrows.clear()
	var count := _rng.randi_range(12, 18)
	for i in count:
		var at := lair.clearing + Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * lair.radius * 0.9
		if not bushes.is_empty() and i % 3 == 2:
			at = bushes[_rng.randi_range(0, bushes.size() - 1)] + Vector2.from_angle(_rng.randf() * TAU) * 50.0
		var way := Vector2.from_angle(_rng.randf() * TAU)
		var length := _rng.randf_range(TRACE_LENGTH.x, TRACE_LENGTH.y)
		var points := PackedVector2Array([at])
		var d := 0.0
		while d < length:
			way = way.rotated(_rng.randf_range(-0.35, 0.35))
			at += way * 12.0
			d += 12.0
			points.append(at)
		_furrows.append([points, _rng.randf_range(0.0, FADE * 0.6), length, length])
	queue_redraw()


## How many furrows are still seen.
func furrow_count() -> int:
	return _furrows.size()


## `key`'s tentacle drags over the point: its furrow goes on there (a new one once it is long
## enough).
func trace(key: int, point: Vector2) -> void:
	var furrow: Variant = _tracing.get(key)
	if furrow == null or not _furrows.has(furrow) or furrow[2] >= furrow[3]:
		furrow = _add(PackedVector2Array([point]), _rng.randf_range(TRACE_LENGTH.x, TRACE_LENGTH.y))
		_tracing[key] = furrow
		return
	var points: PackedVector2Array = furrow[0]
	furrow[2] += points[points.size() - 1].distance_to(point)
	points.append(point)
	furrow[0] = points
	furrow[1] = 0.0


## `key`'s tentacle is lifted: its furrow ends.
func lift(key: int) -> void:
	_tracing.erase(key)


## A straight furrow from `from` to `to` (a lash).
func line(from: Vector2, to: Vector2) -> void:
	_add(PackedVector2Array([from, to]), from.distance_to(to))


func _add(points: PackedVector2Array, limit: float) -> Array:
	while _furrows.size() >= MAX:
		_furrows.pop_front()
	var furrow: Array = [points, 0.0, 0.0, limit]
	_furrows.append(furrow)
	queue_redraw()
	return furrow


func _process(delta: float) -> void:
	var gone := false
	for furrow in _furrows:
		furrow[1] += delta
		gone = gone or furrow[1] >= FADE
	if gone:
		_furrows = _furrows.filter(func(f: Array) -> bool: return f[1] < FADE)
	_redraw_left -= delta
	if _redraw_left <= 0.0:
		_redraw_left = 0.25
		queue_redraw()


func _draw() -> void:
	for furrow in _furrows:
		var fade := 1.0 - clampf(furrow[1] / FADE, 0.0, 1.0)
		var points: PackedVector2Array = furrow[0]
		var light := Color(COLOR, COLOR.a * fade)
		var dark := Color(DARK, DARK.a * fade)
		for i in points.size() - 1:
			var a := points[i]
			var b := points[i + 1]
			var length := a.distance_to(b)
			var d := 0.0
			while d <= length:
				var cell := ((a.lerp(b, d / maxf(length, 0.01))) / STEP).floor() * STEP
				draw_rect(Rect2(cell + Vector2(0.0, STEP), Vector2(STEP, STEP)), dark)
				draw_rect(Rect2(cell, Vector2(STEP, STEP)), light)
				d += STEP
