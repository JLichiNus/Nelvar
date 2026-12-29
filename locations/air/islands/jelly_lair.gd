class_name NelvarJellyLair
extends Node2D
## The Sky Jelly's lair on its island (NelvarWorldData.JellyLair): the furrows its trailing
## tentacles leave on the grass — pale curved lines a texel or two wide, 60–200 long. A dozen
## or more old ones lie in the clearing and round the bushes from the start; the jelly adds new
## ones as it drags its tentacles (trace()) and lashes (line()). They fade over FADE seconds,
## at most MAX at once (the oldest go). With its shadow and its hum, the player finds the lair
## by them. Drawn on the terrain's texel grid, over the grass and under everything standing.
##
## Each furrow is a node of its own (Furrow), drawn again only when it grows; its fading is its
## modulate. Drawing all of them anew at every step of the fading was a hitch four times a second.

const STEP := 4.0
const FADE := 40.0
const MAX := 60
const COLOR := Color(0.86, 0.95, 0.8, 0.85)
const DARK := Color(0.42, 0.62, 0.44, 0.35)
## A traced furrow ends past this length and a new one begins.
const TRACE_LENGTH := Vector2(60.0, 200.0)

## How often the furrows fade a step and a growing one is drawn on, seconds.
const REDRAW := 0.25
## A tip all but still goes over the same texel at every step, for minutes: past this many points
## within a texel of each other the furrow takes no more till the tip moves on.
const STILL := 32

## Oldest first, as they lie over each other.
var _furrows: Array[Furrow] = []
## Tracing: the key of whoever traces -> its furrow.
var _tracing := {}
var _rng := RandomNumberGenerator.new()
var _redraw_left := 0.0


## The lair's old furrows: in the clearing and round the bushes near it.
func setup(lair: NelvarWorldData.JellyLair, bushes: PackedVector2Array = PackedVector2Array()) -> void:
	# A child of NelvarWorldView (-10): over its own art, under what lies flat on the ground (-1).
	z_index = 1
	_rng.seed = lair.appearance_seed
	for furrow in _furrows:
		furrow.queue_free()
	_furrows.clear()
	_tracing.clear()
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
		var age := _rng.randf_range(0.0, FADE * 0.6)
		_put(points, age, length, length)


## How many furrows are still seen.
func furrow_count() -> int:
	return _furrows.size()


## `key`'s tentacle drags over the point: its furrow goes on there (a new one once it is long
## enough).
func trace(key: int, point: Vector2) -> void:
	var furrow: Furrow = _tracing.get(key)
	if furrow == null or furrow.length >= furrow.limit:
		_tracing[key] = _put(PackedVector2Array([point]), 0.0, 0.0,
			_rng.randf_range(TRACE_LENGTH.x, TRACE_LENGTH.y))
		return
	furrow.go_on(point)


## `key`'s tentacle is lifted: its furrow ends.
func lift(key: int) -> void:
	_tracing.erase(key)


## A straight furrow from `from` to `to` (a lash).
func line(from: Vector2, to: Vector2) -> void:
	_put(PackedVector2Array([from, to]), 0.0, 0.0, from.distance_to(to))


## A new furrow over the others; past MAX the oldest goes.
func _put(points: PackedVector2Array, age: float, length: float, limit: float) -> Furrow:
	while _furrows.size() >= MAX:
		_drop(_furrows.pop_front())
	var furrow := Furrow.new()
	furrow.points = points
	furrow.age = age
	furrow.length = length
	furrow.limit = limit
	furrow.fade()
	_furrows.append(furrow)
	add_child(furrow)
	return furrow


## `furrow`, out of _furrows already, goes; whoever traces it begins a new one.
func _drop(furrow: Furrow) -> void:
	var key: Variant = _tracing.find_key(furrow)
	if key != null:
		_tracing.erase(key)
	furrow.queue_free()


func _process(delta: float) -> void:
	_redraw_left -= delta
	var step := _redraw_left <= 0.0
	if step:
		_redraw_left = REDRAW
	for i in range(_furrows.size() - 1, -1, -1):
		var furrow := _furrows[i]
		furrow.age += delta
		if furrow.age >= FADE:
			_furrows.remove_at(i)
			_drop(furrow)
		elif step:
			furrow.fade()


## One furrow, drawn at full strength (`fade()` is its modulate).
class Furrow:
	extends Node2D

	var points := PackedVector2Array()
	var age := 0.0
	var length := 0.0
	## Its length when a traced one ends.
	var limit := 0.0
	## Till the points added since it was last drawn are drawn too; below 0: none were.
	var _draw_in := -1.0
	## The tip as last traced; where it has stayed about, and for how many points.
	var _tip := Vector2.INF
	var _spot := Vector2.INF
	var _stay := 0

	func _ready() -> void:
		set_process(false)

	func fade() -> void:
		self_modulate.a = 1.0 - clampf(age / FADE, 0.0, 1.0)

	## Traced on to `point`: fresh again. Each growing furrow draws in its own time, not all at once.
	func go_on(point: Vector2) -> void:
		length += (_tip if _tip.is_finite() else points[points.size() - 1]).distance_to(point)
		_tip = point
		age = 0.0
		if _spot.is_finite() and _spot.distance_to(point) < STEP:
			_stay += 1
			if _stay > STILL:
				return
		else:
			_spot = point
			_stay = 0
		points.append(point)
		if _draw_in < 0.0:
			_draw_in = REDRAW
			set_process(true)

	func _process(delta: float) -> void:
		_draw_in -= delta
		if _draw_in < 0.0:
			set_process(false)
			queue_redraw()

	func _draw() -> void:
		for i in points.size() - 1:
			var a := points[i]
			var b := points[i + 1]
			var span := a.distance_to(b)
			var d := 0.0
			while d <= span:
				var cell := ((a.lerp(b, d / maxf(span, 0.01))) / STEP).floor() * STEP
				draw_rect(Rect2(cell + Vector2(0.0, STEP), Vector2(STEP, STEP)), DARK)
				draw_rect(Rect2(cell, Vector2(STEP, STEP)), COLOR)
				d += STEP
