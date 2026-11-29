class_name NelvarVoidSectors
extends NelvarVoidHazard
## Collapse: six turning wedges with a warned reversal on the third wave.

const REVERSE_LEAD := 0.65
const REVERSE_BLEND := 0.3
## When the warning ticks, as shares of the telegraph: closer and closer.
const TICKS: Array[float] = [0.0, 0.42, 0.68, 0.84, 0.94]

var count := 6
var arc := deg_to_rad(42.0)
var start := 0.0
var turn := 0.26
var cycles := 4
var telegraph := 1.15
var fire_time := 0.3
## Actual clearance between the wedges where the angular gaps narrow.
var min_gap := 36.0
var core_radius := 38.0
var outer := NelvarVoidData.ARENA_REACH
var _fired := -1

func duration() -> float:
	return cycles * (telegraph + fire_time)

func rotation_at(time: float) -> float:
	# Integrate the speed through the reversal so the wedges never jump.
	var elapsed := time - 2.0 * (telegraph + fire_time) - REVERSE_LEAD
	var blend := clampf(elapsed / REVERSE_BLEND, 0.0, 1.0)
	var reversed := 0.5 * REVERSE_BLEND * blend * blend + maxf(elapsed - REVERSE_BLEND, 0.0)
	return start + turn * (time - 2.0 * reversed)

func _half_arc(radius: float) -> float:
	var half_step := PI / count
	return clampf(half_step - asin(minf(min_gap * 0.5 / maxf(radius, 1.0), 1.0)), 0.0, arc * 0.5)

func _sounds(delta: float) -> void:
	var period := telegraph + fire_time
	var cycle := int(age / period)
	for i in TICKS.size():
		if passed(cycle * period + TICKS[i] * telegraph, delta):
			sound(&"collapse_tick", Vector2.ZERO, 0.0, 1.0 + 0.05 * i)
	# The reversal sound rises for REVERSE_LEAD and turns with the wedges.
	if passed(2.0 * period, delta):
		sound(&"collapse_reverse")

func _step(delta: float) -> void:
	if age >= duration():
		queue_free()
		return
	_sounds(delta)
	var period := telegraph + fire_time
	if fmod(age, period) < telegraph:
		return
	var cycle := int(age / period)
	var rotation := rotation_at(age)
	if _fired != cycle:
		_fired = cycle
		_tear(rotation)
	var offset := player_point() - global_position
	var distance := offset.length()
	if distance > outer:
		return
	var step := TAU / count
	var angle := wrapf(offset.angle() - rotation, -step * 0.5, step * 0.5)
	if distance <= core_radius or absf(angle) < _half_arc(distance):
		hurt()

func _tear(rotation: float) -> void:
	var knee := minf(outer, min_gap * 0.5 / sin(PI / count - arc * 0.5))
	for i in count:
		var center := rotation + TAU * i / count
		for side: float in [-1.0, 1.0]:
			var axis := Vector2.from_angle(center + arc * 0.5 * side)
			var sparks := sparks_along(axis * knee, axis * minf(outer, 900.0), 14, PALE, 180.0, 0.42)
			sparks.finished.connect(sparks.queue_free)
	NelvarVoidFx.flash_light(self, Vector2.ZERO, VIOLET, 1.4, 760.0, 0.45)
	NelvarVoidFx.shock(self, global_position, 0.42)
	sound(&"collapse_strike")

func _shape(center: float) -> PackedVector2Array:
	var shape := PackedVector2Array()
	var half := _half_arc(outer)
	for i in 17:
		shape.append(Vector2.from_angle(center + half * (i / 8.0 - 1.0)) * outer)
	# The straight inner edges leave parallel-sided corridors next to the boss.
	var knee := min_gap * 0.5 / sin(PI / count - arc * 0.5)
	if knee < outer:
		shape.append(Vector2.from_angle(center + arc * 0.5) * knee)
	shape.append(Vector2.from_angle(center) * (min_gap * 0.5 / sin(PI / count)))
	if knee < outer:
		shape.append(Vector2.from_angle(center - arc * 0.5) * knee)
	return shape

func _draw() -> void:
	var firing := fmod(age, telegraph + fire_time) >= telegraph
	var local := fmod(age, telegraph + fire_time)
	var fill := Color(VOID, 0.7 if firing else 0.14 + 0.24 * local / telegraph)
	var rotation := rotation_at(age)
	for i in count:
		draw_colored_polygon(_shape(rotation + TAU * i / count), fill)
	draw_circle(Vector2.ZERO, core_radius, fill)

func _draw_glow() -> void:
	var period := telegraph + fire_time
	var local := fmod(age, period)
	var firing := local >= telegraph
	var charge := local / telegraph if not firing else 1.0 - (local - telegraph) / fire_time
	var reversing := age >= 2.0 * period and age < 2.0 * period + REVERSE_LEAD + REVERSE_BLEND
	var direction := signf(turn) if age < 2.0 * period else -signf(turn)
	var rotation := rotation_at(age)
	var edge := Color(PALE if firing else VIOLET, 0.4 + 0.6 * charge)
	var fill := Color(DEEP, 0.13 + 0.15 * charge if firing else 0.04 + 0.08 * charge)
	_glow.draw_circle(Vector2.ZERO, core_radius, fill)
	_glow.draw_arc(Vector2.ZERO, core_radius, 0.0, TAU, 32, edge, 3.0)
	for i in count:
		var center := rotation + TAU * i / count
		var shape := _shape(center)
		_glow.draw_colored_polygon(shape, fill)
		shape.append(shape[0])
		_glow.draw_polyline(shape, edge, 3.0)
		for side: float in [-1.0, 1.0]:
			for j in 5:
				var along := core_radius + fposmod(age * (330.0 + 260.0 * charge)
					+ i * 97.0 + j * 211.0, outer - core_radius)
				var axis := Vector2.from_angle(center + side * _half_arc(along))
				dot(axis * along, 6.0 if j == 0 else 3.0, Color(PALE, 0.3 + 0.55 * charge), true)
		_draw_lane(center + PI / count, direction, reversing)

func _draw_lane(center: float, direction: float, reversing: bool) -> void:
	var axis := Vector2.from_angle(center)
	# The way through: a soft pale band down the middle of the lane.
	_glow.draw_line(axis * (core_radius + 12.0), axis * outer, Color(VIOLET, 0.1), 15.0)
	_glow.draw_line(axis * (core_radius + 12.0), axis * outer, Color(PALE, 0.28), 3.0)
	for distance: float in [84.0, 160.0, 290.0, 455.0, 685.0, 925.0]:
		if distance >= outer:
			break
		var along := direction * (fposmod(age * 2.4 + distance * 0.005, 1.0) - 0.5)
		var angle := center + along * minf(PI / count - _half_arc(distance), 0.48)
		var normal := Vector2.from_angle(angle)
		var point := normal * distance
		var tangent := normal.orthogonal() * direction
		var color := Color(PALE, 1.0 if reversing else 0.7)
		if reversing:
			dot(point - tangent * 13.0, 12.0, Color(VIOLET, 0.8), true)
		_glow.draw_polyline(PackedVector2Array([point - tangent * 8.0 - normal * 9.0,
			point + tangent * 4.0, point - tangent * 8.0 + normal * 9.0]), color, 3.0)
