class_name NelvarVoidSqueeze
extends NelvarVoidHazard
## Squeeze: an accelerating wall of the Void with a slowly sweeping way out.

const GAP_DRIFT := 0.14

var start_radius := NelvarVoidData.ARENA_REACH
var band := 120.0
var gap := 0.0
## Width in world units at the outer lip of the ring.
var gap_width := 224.0
var duration := 6.8
var warn := 1.0
var collapse_radius := 165.0
var collapse_damage := 30.0
var _gap_light: PointLight2D
var _heart_light: PointLight2D
var _beacon: AudioStreamPlayer2D
## The final sound draws breath for this long before the collapse.
const FINAL_LEAD := 0.5

func _setup() -> void:
	_gap_light = NelvarVoidFx.make_light(PALE, 0.0, 185.0)
	add_child(_gap_light)
	sound(&"squeeze_start")
	# 6.8 s, rising with the ring; stretched if the squeeze is set longer.
	sound(&"squeeze_rise", Vector2.ZERO, 0.0, clampf(6.8 / duration, 0.8, 1.25))
	_beacon = NelvarBossSound.hold(&"squeeze_beacon", self)
	_heart_light = NelvarVoidFx.make_light(VIOLET, 0.0, collapse_radius * 1.7)
	add_child(_heart_light)

func _closing(time: float) -> float:
	return clampf((time - warn) / (duration - warn), 0.0, 1.0)

func radius_at(time: float) -> float:
	var k := _closing(time)
	return start_radius * (1.0 - k * (0.42 + 0.58 * k))

func gap_at(time: float) -> float:
	# Most of the extra turn comes late, when the lip is small enough to follow.
	var k := _closing(time)
	return gap + GAP_DRIFT * time + 0.12 * (duration - warn) * pow(k, 5.0)

func _half_gap(radius: float) -> float:
	return minf(gap_width * 0.5 / (radius + band), PI)

func _heart_charge() -> float:
	return clampf(1.0 - (duration - age) / 1.1, 0.0, 1.0)

func _step(delta: float) -> void:
	var offset := player_point() - global_position
	var distance := offset.length()
	var r := radius_at(age)
	var center := gap_at(age)
	_gap_light.position = Vector2.from_angle(center) * (r + band * 0.5)
	NelvarVoidFx.set_energy(_gap_light, (1.0 + 0.25 * sin(age * 8.0)) * clampf(age / warn, 0.0, 1.0))
	NelvarVoidFx.set_energy(_heart_light, _heart_charge() * 1.6)
	# The way out calls from the gap, fading as the heart takes over.
	if is_instance_valid(_beacon):
		_beacon.position = _gap_light.position
		NelvarBossSound.set_level(_beacon, clampf(age / warn, 0.0, 1.0) * clampf((duration - age) / 0.6, 0.0, 1.0))
	if passed(duration - FINAL_LEAD, delta):
		sound(&"squeeze_final")
	if age >= duration:
		if distance < collapse_radius:
			damage = collapse_damage
			hurt()
		var burst := NelvarVoidBurst.new()
		burst.radius = collapse_radius
		burst.power = 0.85
		burst.position = position
		get_parent().add_child(burst)
		NelvarVoidFx.flash(self, PALE, 0.25, 0.4)
		queue_free()
		return
	if age - delta < warn and age >= warn:
		NelvarVoidFx.shock(self, global_position, 0.32)
	if age >= warn and distance >= r and distance <= r + band \
			and absf(angle_difference(offset.angle(), center)) > _half_gap(r):
		hurt()

func _draw() -> void:
	var r := radius_at(age)
	var center := gap_at(age)
	var half := _half_gap(r)
	var shown := clampf(age / warn, 0.0, 1.0)
	draw_arc(Vector2.ZERO, r + band * 0.5, center + half, center + TAU - half, 128,
		Color(VOID, 0.85 * shown), band)
	var charge := _heart_charge()
	if charge > 0.0:
		draw_circle(Vector2.ZERO, collapse_radius, Color(VOID, charge * 0.55))

func _draw_glow() -> void:
	var r := radius_at(age)
	var center := gap_at(age)
	var half := _half_gap(r)
	var shown := clampf(age / warn, 0.0, 1.0)
	var closing := _closing(age)
	var begin := center + half
	var span := TAU - 2.0 * half
	var rim := Color(PALE, shown * (0.65 + 0.35 * closing))
	_glow.draw_arc(Vector2.ZERO, r + band, begin, begin + span, 128, Color(VIOLET, shown), 3.0)
	_glow.draw_arc(Vector2.ZERO, maxf(r, 1.0), begin, begin + span, 128, rim, 4.0)
	for layer in 3:
		var filament := PackedVector2Array()
		for i in 81:
			var angle := begin + span * i / 80.0
			var ripple := sin(angle * 17.0 + age * (6.0 + layer * 3.0))
			ripple *= cos(angle * 11.0 - age * 7.0 + layer * 2.0)
			var depth := 0.18 + 0.29 * layer + 0.15 * ripple
			filament.append(Vector2.from_angle(angle) * (r + band * depth))
		_glow.draw_polyline(filament, Color(VIOLET if layer == 0 else DEEP, shown * 0.55), 6.0)
	# The sparks fall inward faster with the wall, leaving short pale streaks.
	var flow := age * 0.55 + 2.8 * (duration - warn) * closing * closing
	for i in 144:
		var turn := fposmod(i * 0.618034 + age * 0.028, 1.0)
		var axis := Vector2.from_angle(begin + span * turn)
		var depth := 1.0 - fposmod(i * 0.37 + flow * (0.6 + 0.1 * (i % 5)), 1.0)
		var spark := Color(PALE if i % 4 == 0 else VIOLET, shown * sin(depth * PI))
		var point := axis * (r + band * depth)
		dot(point, 6.0 if i % 4 == 0 else 3.0, spark, true)
		if i % 4 == 0:
			dot(point + axis * (6.0 + 9.0 * closing), 3.0, Color(spark, spark.a * 0.4), true)
	_draw_gap(center, half, r, shown)
	_draw_heart(_heart_charge())

func _draw_gap(center: float, half: float, r: float, shown: float) -> void:
	var outer := r + band
	var floor_light := Color(PALE, shown * 0.17)
	_glow.draw_arc(Vector2.ZERO, r + band * 0.5, center - half, center + half, 24, floor_light, band)
	for side: float in [-1.0, 1.0]:
		var edge := Vector2.from_angle(center + side * half)
		_glow.draw_line(edge * r, edge * outer, Color(VIOLET, 0.55 * shown), 15.0)
		_glow.draw_line(edge * r, edge * outer, Color(PALE, shown), 4.0)
		for i in 5:
			var along := fposmod(age * 1.2 + i * 0.2, 1.0)
			dot(edge * (r + band * along), 6.0, Color(PALE, shown * along), true)
	for i in 4:
		var sweep := fposmod(age * 1.45 + i * 0.25, 1.0)
		var normal := Vector2.from_angle(center + half * (sweep - 0.5) * 1.4)
		var point := normal * (r + band * (0.33 + (i % 2) * 0.34))
		var side := normal.orthogonal()
		_glow.draw_polyline(PackedVector2Array([point - side * 10.0 - normal * 10.0,
			point + side * 5.0, point - side * 10.0 + normal * 10.0]),
			Color(PALE, shown * sin(sweep * PI)), 4.0)
	# The way out is readable from the centre before the rim comes into view.
	var axis := Vector2.from_angle(center)
	_glow.draw_line(axis * minf(75.0, r), axis * r, floor_light, 3.0)
	for i in 12:
		var along := 75.0 + fposmod(age * 210.0 + i * 97.0, maxf(r - 75.0, 1.0))
		if along < r:
			dot(axis * along, 6.0, Color(PALE, shown * 0.62), true)

func _draw_heart(charge: float) -> void:
	if charge <= 0.0:
		return
	_glow.draw_arc(Vector2.ZERO, collapse_radius, 0.0, TAU, 72, Color(PALE, 0.45 + 0.5 * charge), 3.0)
	var radius := collapse_radius * (1.0 - 0.87 * charge)
	_glow.draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(VIOLET, charge), 6.0)
	for i in 20:
		var angle := TAU * i / 20.0 + age * 2.5
		dot(Vector2.from_angle(angle) * radius, 6.0, Color(PALE, charge), true)
