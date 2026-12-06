class_name NelvarCloudRayWake
extends Node2D
## What the Cloud Ray stirs in the sea of clouds (NelvarCloudRay's $Wake): under them, a
## faint dark diamond of its body and two or three light arcs ahead of it as it swims; a
## ring of puffs where it comes up (the clouds part) or goes down (they close); before its
## pass a strip of puffs along the shore, a bright run going down it from start to end.
## World positions (top_level) at z -11, under the islands (z -10), which hide what is
## under them; the sea itself is a canvas layer below everything. After release() it frees
## itself once the last ring is gone.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
## Z under the islands' World node.
const Z := -11

var cloud := Color.WHITE
var shade := Color("ccd6ee")
var dark := Color(0.16, 0.25, 0.48, 0.16)
## The strip before the pass: its dark edge and its running crest.
var line := Color("5b78a8")
var accent := Color("4cc8ff")

var _at := Vector2.INF
var _heading := Vector2.LEFT
var _speed := 0.0
var _moving := false
var _age := 0.0
## Rings: pos, age, life, from, to (radii), scale.
var _rings: Array[Dictionary] = []
var _stripe := PackedVector2Array()
var _stripe_age := 0.0
var _stripe_life := 0.0
var _released := false


func setup(ray: NelvarCloudRay) -> void:
	cloud = ray.cloud_color
	shade = ray.cloud_shade
	dark = ray.wake_dark
	line = ray.outline_color
	accent = ray.glow_rim


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	z_as_relative = false
	z_index = Z


## Each frame: the ray at `at` heading `heading` at `speed`; `moving` under the clouds.
func follow(at: Vector2, heading: Vector2, speed: float, moving: bool) -> void:
	_at = at
	_heading = heading
	_speed = speed
	_moving = moving
	queue_redraw()


## A ring of puffs at `at` over `time`: spreading (the clouds part) or drawn in (they close).
func ring(at: Vector2, time: float, opening: bool, size_scale: float = 1.0) -> void:
	var near := 10.0 * size_scale
	var far := 46.0 * size_scale
	_rings.append({"pos": at, "age": 0.0, "life": maxf(time, 0.1),
		"from": near if opening else far, "to": far if opening else near, "scale": size_scale})
	queue_redraw()


## The warning strip along `path` for `time`.
func stripe(path: PackedVector2Array, time: float) -> void:
	_stripe = path
	_stripe_age = 0.0
	_stripe_life = maxf(time, 0.1)
	queue_redraw()


func clear_stripe() -> void:
	_stripe = PackedVector2Array()
	queue_redraw()


## The strip is showing (tests).
func has_stripe() -> bool:
	return not _stripe.is_empty()


func release() -> void:
	_released = true
	_moving = false
	_at = Vector2.INF
	_stripe = PackedVector2Array()
	if _rings.is_empty():
		queue_free()


func _process(delta: float) -> void:
	_age += delta
	var alive := 0
	for item in _rings:
		item.age += delta
		if item.age < item.life:
			_rings[alive] = item
			alive += 1
	_rings.resize(alive)
	if not _stripe.is_empty():
		_stripe_age += delta
		if _stripe_age >= _stripe_life + 0.25:
			_stripe = PackedVector2Array()
	if _released and _rings.is_empty():
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if _moving and _at != Vector2.INF:
		_draw_under()
	for item in _rings:
		_draw_ring(item)
	if not _stripe.is_empty():
		_draw_stripe()


# The body's dark diamond under the clouds and the bow of light arcs it pushes ahead.
func _draw_under() -> void:
	var forward := _heading
	var side := forward.orthogonal()
	for y in range(-5, 6):
		for x in range(-9, 10):
			var local := Vector2(x, y) * TEXEL
			if absf(local.x) / 27.0 + absf(local.y) / 14.0 > 1.0:
				continue
			_cell(_at + (side * local.x + forward * local.y) * Vector2(1.0, 0.72), dark)
	var strength := clampf(_speed / 200.0, 0.3, 1.0)
	for k in 3:
		var radius := 16.0 + k * 9.0
		var center := _at + forward * (14.0 - k * 6.0)
		var a := (0.5 - k * 0.13) * strength
		var wobble := sin(_age * 6.0 + k) * 0.08
		for i in 7:
			var turn := (i - 3) * 0.24 + wobble
			var at := center + forward.rotated(turn) * radius * Vector2(1.0, 0.7)
			_cell(at + Vector2(0.0, TEXEL), Color(dark, minf(dark.a * 3.0 * a, 1.0)))
			_cell(at, Color(shade, a))


func _draw_ring(item: Dictionary) -> void:
	var t: float = item.age / item.life
	var radius: float = lerpf(item.from, item.to, 1.0 - (1.0 - t) * (1.0 - t))
	var a := 1.0 - smoothstep(0.45, 1.0, t)
	var steps := maxi(10, ceili(TAU * radius / (TEXEL * 2.5)))
	var big: int = 2 if float(item.scale) >= 0.8 and t < 0.5 else 1
	for i in steps:
		if i % 4 == 3:
			continue
		var at: Vector2 = item.pos + Vector2.from_angle(TAU * i / steps + t * 0.6) * radius * Vector2(1.0, 0.6)
		_puff(at, big, a)
	# The dark hole the body leaves in the clouds.
	if t < 0.6:
		var hole := Color(dark, dark.a * 2.0 * (1.0 - t / 0.6))
		for y in range(-2, 3):
			for x in range(-5, 6):
				if absf(x) / 5.5 + absf(y) / 2.5 <= 1.0:
					_cell(item.pos + Vector2(x, y) * TEXEL, hole)


# A chain of puffs along the shore, edged in the ray's dark blue so it shows on the white
# clouds, and a crest of its glow running down it from start to end.
func _draw_stripe() -> void:
	var t := clampf(_stripe_age / _stripe_life, 0.0, 1.0)
	var fade := 1.0 - smoothstep(1.0, 1.25, _stripe_age / _stripe_life)
	var grow := minf(_stripe_age * 5.0, 1.0)
	var total := 0.0
	for i in range(1, _stripe.size()):
		total += _stripe[i - 1].distance_to(_stripe[i])
	var walked := 0.0
	for i in range(1, _stripe.size()):
		var a := _stripe[i - 1]
		var b := _stripe[i]
		var span := a.distance_to(b)
		var steps := maxi(1, ceili(span / (TEXEL * 2.0)))
		for k in steps:
			var at := a.lerp(b, float(k) / steps)
			var along := (walked + span * k / steps) / maxf(total, 1.0)
			var near := 1.0 - clampf(absf(along - t) * 6.0, 0.0, 1.0)
			var bob := sin(along * 40.0 + _age * 9.0) * TEXEL * 0.6
			var alpha := (0.55 + 0.45 * near) * grow * fade
			var cell := ((at + Vector2(0.0, bob)) / TEXEL).floor() * TEXEL
			var size := 2.0 if near < 0.5 else 3.0
			draw_rect(Rect2(cell + Vector2(0.0, TEXEL * (size - 1.0)), Vector2(size, 1.0) * TEXEL), Color(line, 0.6 * alpha))
			draw_rect(Rect2(cell, Vector2(size, size - 1.0) * TEXEL), Color(accent if near > 0.3 else shade, alpha))
		walked += span


func _puff(at: Vector2, size: int, a: float) -> void:
	var cell := (at / TEXEL).floor() * TEXEL
	draw_rect(Rect2(cell + Vector2(0.0, TEXEL), Vector2(size, 1) * TEXEL), Color(dark, minf(dark.a * 4.0 * a, 1.0)))
	draw_rect(Rect2(cell, Vector2(size, size) * TEXEL), Color(cloud, a))
	if size > 1:
		draw_rect(Rect2(cell + Vector2(0.0, TEXEL * (size - 1)), Vector2(size, 1) * TEXEL), Color(shade, a))


func _cell(at: Vector2, tint: Color) -> void:
	draw_rect(Rect2((at / TEXEL).floor() * TEXEL, Vector2(TEXEL, TEXEL)), tint)
