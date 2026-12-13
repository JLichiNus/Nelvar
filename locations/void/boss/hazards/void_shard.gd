class_name NelvarVoidShard
extends NelvarVoidHazard
## A shard follows two logarithmic spirals, with a bright pause at its turning point.

const COUNT := 18
const INNER := 110.0
const OUTER := 990.0
const HIT_RADIUS := 18.0
const WARNING := 0.85
const LAUNCH_SPACING := 1.55
## Alternating spokes launch a little later to leave room at the inner edge.
const SPOKE_STAGGER := 0.18
const OUT_TIME := 2.0
const HOLD := 0.65
const BACK_TIME := 2.1
const FLIGHT_TIME := OUT_TIME + HOLD + BACK_TIME
const OUT_CURL := 230.0 * OUT_TIME / (OUTER - INNER)
const BACK_CURL := 120.0 * BACK_TIME / (OUTER - INNER)
const LIFT := Vector2(0.0, -14.0)

var heading := 0.0
var telegraph := WARNING
var _origin := Vector2.ZERO

## At equal radii, the following launch meets the first ring on its return.
static func crossing_offset(launch_spacing: float) -> float:
	var progress := (FLIGHT_TIME - launch_spacing) / (OUT_TIME + BACK_TIME)
	var radius := lerpf(INNER, OUTER, progress)
	return _return_angle(radius) - _out_angle(radius)

static func _out_angle(radius: float) -> float:
	return OUT_CURL * log(radius / INNER)

static func _return_angle(radius: float) -> float:
	return _out_angle(OUTER) + BACK_CURL * log(radius / OUTER)

func _init() -> void:
	super()
	z_as_relative = false
	z_index = 6

func _setup() -> void:
	_origin = position
	position = _origin + _point_at(0.0)

## Ground position relative to the launch centre at a time after the warning.
func _point_at(flight: float) -> Vector2:
	if flight < OUT_TIME + HOLD:
		var out_radius := lerpf(INNER, OUTER, clampf(flight / OUT_TIME, 0.0, 1.0))
		return Vector2.from_angle(heading + _out_angle(out_radius)) * out_radius
	var radius := lerpf(OUTER, INNER, clampf((flight - OUT_TIME - HOLD) / BACK_TIME, 0.0, 1.0))
	return Vector2.from_angle(heading + _return_angle(radius)) * radius

func _step(_delta: float) -> void:
	var flight := age - telegraph
	if flight < 0.0:
		return
	if flight >= FLIGHT_TIME:
		queue_free()
		return
	position = _origin + _point_at(flight)
	# A touch that does no harm (flight, invulnerability) lets the shard fly on through.
	if player_point().distance_squared_to(global_position) < HIT_RADIUS * HIT_RADIUS and hurt():
		sound(&"shard_hit", Vector2.ZERO, 0.0, randf_range(0.93, 1.07))
		NelvarVoidFx.burst(get_parent(), global_position + LIFT, 8, PALE, 145.0, 0.32)
		queue_free()

func _draw() -> void:
	var shown := clampf(age / telegraph, 0.0, 1.0)
	dot(Vector2.ZERO, 12.0, Color(VOID, shown * 0.8))
	dot(LIFT, 15.0, Color(VOID, shown * 0.95))

func _draw_glow() -> void:
	var flight := age - telegraph
	var waiting := flight < 0.0
	var turning := flight >= OUT_TIME and flight < OUT_TIME + HOLD
	var here := _point_at(flight)
	if flight > 0.0:
		# A long curved tail: it shows which way the spiral bends.
		var trail := PackedVector2Array()
		var tint := PALE if flight >= OUT_TIME + HOLD else VIOLET
		var colors := PackedColorArray()
		var samples := 22
		for i in range(samples, -1, -1):
			var point := _point_at(maxf(flight - i * 0.03, 0.0)) - here
			trail.append(point + LIFT)
			colors.append(Color(VIOLET, 0.42 * (1.0 - float(i) / samples)))
			if i > 0 and i % 2 == 0 and point.length_squared() > 9.0:
				dot(point + LIFT, 6.0 if i < 6 else 3.0, Color(tint, 0.7 * (1.0 - float(i) / samples)), true)
		_glow.draw_polyline_colors(trail, colors, 7.0)
		var bright := colors.duplicate()
		for i in bright.size():
			bright[i] = Color(PALE, bright[i].a * 0.9)
		_glow.draw_polyline_colors(trail, bright, 2.0)
	if waiting or turning:
		# A dotted piece of the next curve points away from the charged shard.
		var charge := age / telegraph if waiting else (flight - OUT_TIME) / HOLD
		var next_leg := 0.0 if waiting else OUT_TIME + HOLD
		var tint := VIOLET.lerp(PALE, charge)
		for i in range(1, 9):
			var point := _point_at(next_leg + i * 0.025) - here
			var pulse := 0.5 + 0.5 * sin(age * 26.0 - i * 0.8)
			dot(point + LIFT, 6.0 if i % 4 == 0 else 3.0, Color(tint, 0.3 + 0.58 * pulse), true)
		_glow.draw_arc(LIFT, 19.0 - 8.0 * charge, 0.0, TAU, 14, Color(tint, 0.45 + 0.4 * charge), 3.0)
	var halo := Color(VIOLET, 0.2 if waiting else 0.44)
	_glow.draw_circle(LIFT, 12.0, halo)
	var spin := age * 10.0
	for i in 4:
		dot(LIFT + Vector2.from_angle(spin + i * PI * 0.5) * 7.0, 3.0, VIOLET, true)
	dot(LIFT, 6.0, VIOLET if waiting else PALE, true)
	dot(LIFT + Vector2(-3.0, -3.0), 3.0, PALE, true)
