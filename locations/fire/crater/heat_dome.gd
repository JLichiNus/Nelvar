class_name NelvarHeatDome
extends Node2D
## The dome of heat over Тайник's islet in the volcano's middle (GDD §3.9): shimmering air in
## the shape of a low dome, a ring of glowing haze where it meets the rock, bands of heat
## rising through it and smoke curling off its top. While it stands no one gets in (the map
## holds the Wanderer out: NelvarCraterMain._hold_off_dome()); when the sleeping geyser wakes
## it falls (fall()): it fades and the last of its heat goes up as smoke.

const STEP := NelvarFireData.PIXEL
## How tall it stands for how wide it is (the dome is flattened); points round its outline.
const RISE := 1.17
const POINTS := 120
const FILL := Color(0.96, 0.86, 0.74, 0.2)
const FOOT := Color(1.0, 0.95, 0.78)
const EDGE := Color(1.0, 0.93, 0.82)
const BAND := Color(1.0, 0.95, 0.85)
const SMOKE_GAP := Vector2(0.25, 0.6)

var radius := 224.0
## The map's smoke (null in a bare scene).
var smoke: NelvarSmoke
var up := true

var _time := 0.0
var _smoke := 0.0


func _ready() -> void:
	z_index = 2


## The geyser woke: it fades and its heat goes up as smoke.
func fall() -> void:
	if not up:
		return
	up = false
	if smoke != null:
		for i in 10:
			smoke.puff(global_position + Vector2.from_angle(TAU * i / 10.0) * radius * Vector2(0.9, 0.5)
				+ Vector2.UP * radius * 0.4, 3)
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 1.4)
	tween.tween_callback(hide)


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if up and smoke != null:
		_smoke -= delta
		if _smoke <= 0.0:
			_smoke = randf_range(SMOKE_GAP.x, SMOKE_GAP.y)
			var t := randf_range(0.25, 0.75) * PI
			smoke.puff(global_position + Vector2(cos(t) * radius, -sin(t) * radius * RISE) * 0.92, 1)
	queue_redraw()


## A point of its outline seen from the south: the upper half an ellipse RISE tall, the lower
## half its foot on the rock.
func _outline(t: float) -> Vector2:
	if t < PI:
		return Vector2(cos(t) * radius, -sin(t) * radius * RISE)
	return Vector2(cos(t) * radius, -sin(t) * radius)


func _snap(point: Vector2) -> Vector2:
	return (point / STEP).floor() * STEP


func _draw() -> void:
	var shape := PackedVector2Array()
	for i in POINTS:
		shape.append(_outline(TAU * i / POINTS))
	draw_colored_polygon(shape, FILL)
	var cell := Vector2(STEP, STEP)
	# The outline shimmers: each pixel of it fades in and out on its own.
	var count := int(TAU * radius * 1.1 / STEP)
	for i in count:
		var t := TAU * i / count
		var alpha := 0.35 + 0.35 * (0.5 + 0.5 * sin(_time * 3.0 + t * 13.0))
		draw_rect(Rect2(_snap(_outline(t)), cell), Color(FOOT if t >= PI else EDGE, alpha))
		# A second, fainter line inside it: the dome has a thickness of wavering air.
		if i % 2 == 0:
			var inner := _outline(t) * 0.94
			draw_rect(Rect2(_snap(inner), cell), Color(EDGE, alpha * 0.4))
	# Bands of heat rising through it, narrowing as they near the top.
	for k in 3:
		var height := fposmod(_time * 0.12 + k / 3.0, 1.0)
		var half := sqrt(maxf(1.0 - height * height, 0.0)) * radius
		var y := -height * radius * RISE
		var alpha := 0.38 * sin(PI * height)
		var cells := int(half * 2.0 / STEP)
		for i in cells:
			var x := -half + i * STEP
			var wave := sin(x * 0.05 + _time * 2.0 + k) * 3.0
			if int(i + k) % 3 != 0:
				draw_rect(Rect2(_snap(Vector2(x, y + wave)), cell), Color(BAND, alpha))
