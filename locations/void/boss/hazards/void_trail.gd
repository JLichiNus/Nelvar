class_name NelvarVoidTrail
extends NelvarVoidHazard
## A tear in space left behind a dash. It hurts at once; after `charge` seconds it
## widens and throws a wave of the Void out to both sides (as far as `wave_reach`),
## then stays open until `life` runs out. The reach of the wave is drawn faintly
## while it charges, brighter the closer it is.

var from := Vector2.ZERO
var to := Vector2.ZERO
var width := 30.0
## Total life; at least `charge` plus the wave's flight.
var life := 2.0
## Seconds until it bursts sideways.
var charge := 1.0
var wave_reach := 150.0
var wave_speed := 480.0
## The tear is this much wider once it has burst.
var widen := 1.45
var _erupted := false
var _wave_hit := false
var _jag := PackedFloat32Array()
var _lights: Array[PointLight2D] = []
var _seed := 0
## The glow's scatter: one generator, reseeded on every draw.
var _draw_rng := RandomNumberGenerator.new()
var _crackle: AudioStreamPlayer2D

func _setup() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(from) ^ hash(to)
	_seed = rng.randi()
	var length := from.distance_to(to)
	sound(&"trail_charge", from.lerp(to, 0.5), 0.0, charge_pitch())
	for i in int(length / 12.0) + 2:
		_jag.append(rng.randf_range(-1.0, 1.0))
	var sparks := sparks_along(from, to, int(length / 8.0), VIOLET, 60.0, 0.9, false)
	_stop_later(sparks, maxf(life - 0.4, 0.1))
	for i in 2:
		var light := NelvarVoidFx.make_light(VIOLET, 0.0, minf(length * 0.45, 260.0) + 60.0)
		light.position = from.lerp(to, 0.25 + 0.5 * i)
		add_child(light)
		_lights.append(light)

func _fade() -> float:
	return clampf((life - age) / 0.35, 0.0, 1.0)

## The charge sound is 1 s long; a shorter charge plays it faster.
func charge_pitch() -> float:
	return clampf(1.0 / maxf(charge, 0.1), 0.8, 1.5)

func _charge_k() -> float:
	return clampf(age / charge, 0.0, 1.0)

func _half() -> float:
	var opened := clampf((age - charge) / 0.12, 0.0, 1.0) if _erupted else 0.0
	return width * 0.5 * lerpf(1.0, widen, opened) * (0.4 + 0.6 * _fade())

## How far the side wave has gone from the axis (or -1 before / after it).
func _front() -> float:
	if not _erupted:
		return -1.0
	var front := width * 0.5 * widen + (age - charge) * wave_speed
	return front if front <= width * 0.5 * widen + wave_reach else -1.0

## The two ragged edges of the tear, tapering to its ends.
func _lips() -> Array[PackedVector2Array]:
	var direction := from.direction_to(to)
	var side := direction.orthogonal()
	var length := from.distance_to(to)
	var half := _half()
	var speed := 11.0 + 20.0 * _charge_k()
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	var count := _jag.size()
	for i in count:
		var t := float(i) / float(count - 1)
		var taper := sqrt(sin(t * PI))
		var wobble := sin(t * 31.0 + age * speed) * 2.0
		var point := from + direction * length * t
		top.append(point + side * maxf(half * taper + _jag[i] * 3.0 + wobble, 1.5))
		bottom.append(point - side * maxf(half * taper + _jag[(i + 3) % count] * 3.0 - wobble, 1.5))
	return [top, bottom]

func _step(_delta: float) -> void:
	if age >= life:
		queue_free()
		return
	var k := _charge_k()
	for light in _lights:
		NelvarVoidFx.set_energy(light, (0.25 + 0.9 * k * k) * _fade() if not _erupted \
			else maxf(0.35, 2.2 - (age - charge) * 4.0) * _fade())
	if not _erupted and age >= charge:
		_erupted = true
		_erupt()
	if _erupted:
		NelvarBossSound.set_level(_crackle, _fade() * minf((age - charge) / 0.15, 1.0))
	var point := player_point()
	if point == Vector2.INF:
		return
	var closest := Geometry2D.get_closest_point_to_segment(point, from, to)
	var distance := point.distance_to(closest)
	if age > 0.05 and _fade() > 0.3 and distance < _half() + 8.0:
		hurt()
		return
	# The wave only runs out from the sides, not past the ends of the tear.
	var front := _front()
	var length := from.distance_to(to)
	var along := (point - from).dot(from.direction_to(to))
	if front > 0.0 and not _wave_hit and along > -10.0 and along < length + 10.0 \
			and absf(distance - front) < 16.0:
		_wave_hit = true
		hurt()

func _erupt() -> void:
	var side := from.direction_to(to).orthogonal()
	var length := from.distance_to(to)
	for flank in [-1.0, 1.0]:
		var a: Vector2 = from + side * flank * width * 0.6
		var b: Vector2 = to + side * flank * width * 0.6
		var sparks := sparks_along(a, b, int(length / 6.0), PALE, 300.0, 0.55)
		sparks.direction = (side * flank).rotated(-sparks.rotation)
		sparks.gravity = Vector2.ZERO
		sparks.spread = 12.0
		sparks.damping_min = 300.0
		sparks.damping_max = 500.0
	sparks_along(from, to, int(length / 10.0), DEEP, 200.0, 0.8)
	NelvarVoidFx.shock(self, global_position + from.lerp(to, 0.5), 0.45)
	sound(&"trail_burst", from.lerp(to, 0.5))
	_crackle = NelvarBossSound.hold(&"trail_crackle", self, from.lerp(to, 0.5), randf_range(0.92, 1.08))

func _draw() -> void:
	var fade := _fade()
	var direction := from.direction_to(to)
	var side := direction.orthogonal()
	var half := _half()
	# The tear itself: a ragged black slit, its edges trembling.
	var core := VOID
	core.a = 0.92 * fade
	var lips := _lips()
	var top: PackedVector2Array = lips[0]
	var bottom: PackedVector2Array = lips[1]
	for i in range(1, top.size()):
		quad(self, top[i - 1], top[i], bottom[i], bottom[i - 1], core)
	# The wave: the Void dragged behind each front.
	var front := _front()
	if front > 0.0:
		var gone := (front - width * 0.5 * widen) / wave_reach
		var wake := VOID
		wake.a = 0.35 * (1.0 - gone) * fade
		for flank in [-1.0, 1.0]:
			var inner: Vector2 = side * flank * half
			var outer: Vector2 = side * flank * front
			quad(self, from + inner, to + inner, to + outer, from + outer, wake)

func _draw_glow() -> void:
	var fade := _fade()
	var direction := from.direction_to(to)
	var side := direction.orthogonal()
	var length := from.distance_to(to)
	var half := _half()
	var k := _charge_k()
	# Glowing ragged lips of the tear, trembling faster as the charge nears.
	var lips := _lips()
	var haze := VIOLET
	haze.a = (0.22 + 0.25 * k) * fade
	var edge := VIOLET.lerp(PALE, k * k if not _erupted else 0.5)
	edge.a = (0.75 + 0.25 * sin(age * (10.0 + 30.0 * k))) * fade
	for lip in lips:
		_glow.draw_polyline(lip, haze, 10.0)
		_glow.draw_polyline(lip, edge, 3.0)
	# Sparks crawling along the lips.
	var crawl := PALE
	crawl.a = fade
	for i in 6:
		var t := fmod(age * (0.6 + 0.9 * k) + i / 6.0, 1.0)
		var lip: PackedVector2Array = lips[i % 2]
		dot(lip[int(t * (lip.size() - 1))], 6.0, crawl, true)
	var heart := DEEP.lerp(PALE, k * 0.5) if not _erupted else DEEP
	heart.a = (0.35 + 0.3 * k) * fade
	_glow.draw_line(from, to, heart, 2.0 + 2.0 * k)
	if not _erupted:
		# Where the wave will reach: dashed lines on both sides, and threads of light
		# reaching out from the tear towards them, growing with the charge.
		var mark := VIOLET.lerp(PALE, k * k * 0.6)
		mark.a = (0.2 + 0.6 * k * k) * (1.0 if int(age * (6.0 + 12.0 * k)) % 2 == 0 else 0.7)
		var reach := width * 0.5 * widen + wave_reach
		var step := fmod(age * 40.0, 24.0)
		while step < length - 12.0:
			for flank in [-1.0, 1.0]:
				var at: Vector2 = from + direction * step + side * flank * reach
				_glow.draw_line(at, at + direction * 12.0, mark, 3.0)
			step += 24.0
		for end in [from, to]:
			var bracket := mark
			bracket.a *= 0.6
			_glow.draw_line(end - side * reach, end + side * reach, bracket, 2.0)
		var rng := _draw_rng
		rng.seed = _seed
		var thread := PALE
		thread.a = 0.35 + 0.5 * k
		for i in int(length / 40.0):
			var at := from + direction * rng.randf() * length
			var flank := 1.0 if rng.randf() < 0.5 else -1.0
			var grown := reach * k * rng.randf_range(0.5, 1.0)
			var steps := int(grown / 9.0)
			for j in steps:
				dot(at + side * flank * (half + j * 9.0) + direction * sin(j * 1.3 + i) * 4.0, 3.0, thread, true)
		return
	# The fronts: ragged bright lines running out to both sides.
	var front := _front()
	if front <= 0.0:
		return
	var gone := (front - width * 0.5 * widen) / wave_reach
	var line := PALE.lerp(VIOLET, gone)
	line.a = (1.0 - gone * 0.7) * fade
	var glow := VIOLET
	glow.a = 0.3 * (1.0 - gone) * fade
	for flank in [-1.0, 1.0]:
		var points := PackedVector2Array()
		var along := 0.0
		while along <= length:
			var jitter := sin(along * 0.17 + age * 40.0) * 4.0 + _jag[int(along / 12.0) % _jag.size()] * 3.0
			points.append(from + direction * along + side * flank * (front + jitter))
			along += 12.0
		_glow.draw_polyline(points, glow, 12.0)
		_glow.draw_polyline(points, line, 3.0)
