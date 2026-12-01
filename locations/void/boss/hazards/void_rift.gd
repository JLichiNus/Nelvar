class_name NelvarVoidRift
extends NelvarVoidHazard
## A crack across the floor. After `telegraph` the Void tears it open as a wave
## running from its start to its end (`wave_speed`); each stretch stays open and
## hurts for `hold` seconds, then closes in the same order.

var direction := Vector2.RIGHT
var length := 900.0
var width := 44.0
var telegraph := 0.8
var wave_speed := 1300.0
var hold := 2.4
var close_time := 0.3
var _edge: PackedVector2Array
var _along: PackedFloat32Array
var _opened := false
var _seed := 0
## The glow's scatter: one generator, reseeded on every draw.
var _draw_rng := RandomNumberGenerator.new()
var _head: PointLight2D
var _head_sparks: CPUParticles2D
var _hum: AudioStreamPlayer2D

func _setup() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(global_position) ^ hash(direction)
	_seed = rng.randi()
	var side := direction.orthogonal()
	var along := 0.0
	while along <= length:
		_edge.append(direction * along + side * rng.randf_range(-7.0, 7.0))
		_along.append(along)
		along += 24.0
	# Dust trickling up out of the crack while it waits.
	var dust := sparks_along(Vector2.ZERO, direction * length, int(length / 40.0), VIOLET, 30.0, 0.8, false)
	_stop_later(dust, telegraph)
	sound(&"rift_crack", direction * minf(length * 0.3, 200.0), 0.0, randf_range(0.94, 1.06))

## How far the opening has run, and how far the closing.
func _front() -> float:
	return (age - telegraph) * wave_speed

func _tail() -> float:
	return (age - telegraph - hold) * wave_speed

## 0..1, how open the crack is at `along` from its start.
func open_at(along: float) -> float:
	var since := (_front() - along) / wave_speed
	if since < 0.0:
		return 0.0
	var opening := clampf(since / 0.08, 0.0, 1.0)
	var closing := 1.0 - clampf((_tail() - along) / wave_speed / close_time, 0.0, 1.0)
	return minf(opening, closing)

func _step(_delta: float) -> void:
	if age >= telegraph + hold + length / wave_speed + close_time + 0.9:
		queue_free()
		return
	if age >= telegraph and not _opened:
		_opened = true
		_erupt()
	if _opened:
		_move_head()
		var open := maxf(open_at(0.0), maxf(open_at(length * 0.5), open_at(length)))
		NelvarBossSound.set_level(_hum, open)
	var local := player_point() - global_position
	var along := clampf(local.dot(direction), 0.0, length)
	if local.distance_to(direction * along) < width * 0.5 + 6.0 and open_at(along) > 0.5:
		hurt()

## Opening: a head of light and sparks tears along the crack.
func _erupt() -> void:
	_head = NelvarVoidFx.make_light(PALE, 2.0, 230.0)
	add_child(_head)
	_head_sparks = NelvarVoidFx.spark_emitter(PALE)
	_head_sparks.amount = 60
	_head_sparks.lifetime = 0.6
	_head_sparks.direction = Vector2(0.0, -1.0)
	_head_sparks.spread = 70.0
	_head_sparks.gravity = Vector2(0.0, 420.0)
	_head_sparks.initial_velocity_min = 90.0
	_head_sparks.initial_velocity_max = 300.0
	_head_sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_head_sparks.emission_sphere_radius = width * 0.5
	add_child(_head_sparks)
	_head_sparks.emitting = true
	sparks_along(Vector2.ZERO, direction * length, int(length / 14.0), DEEP, 180.0, 0.8)
	var embers := sparks_along(Vector2.ZERO, direction * length, int(length / 12.0), VIOLET, 90.0, 1.0, false)
	embers.gravity = Vector2(0.0, -40.0)
	embers.initial_velocity_min = 20.0
	_stop_later(embers, hold + length / wave_speed * 0.5)
	NelvarVoidFx.shock(self, global_position, 0.35)
	# The opening sound rides on the head of light as it tears along.
	NelvarBossSound.play(&"rift_open", _head, global_position)
	_hum = NelvarBossSound.hold(&"rift_hum", self, direction * length * 0.5, randf_range(0.95, 1.05))

func _move_head() -> void:
	var front := _front()
	if front <= length:
		_head.position = direction * front
		_head_sparks.position = direction * front
		_head.energy = 2.0
		return
	# The wave reached the end: its light dies away.
	_head_sparks.emitting = false
	_head.energy = maxf(0.0, _head.energy - get_physics_process_delta_time() * 4.0)

func _draw() -> void:
	if age < telegraph:
		return
	var side := direction.orthogonal()
	# Segment by segment: each quad is convex, so it always triangulates.
	for i in range(1, _edge.size()):
		var a := open_at(_along[i - 1])
		var b := open_at(_along[i])
		if a <= 0.01 and b <= 0.01:
			continue
		var core := VOID
		core.a = 0.95 * maxf(a, b)
		quad(self, _edge[i - 1] + side * width * 0.5 * a, _edge[i] + side * width * 0.5 * b,
			_edge[i] - side * width * 0.4 * b, _edge[i - 1] - side * width * 0.4 * a, core)

func _draw_glow() -> void:
	var front := _front()
	if age < telegraph:
		# The crack runs out over the floor, brightening as it is about to open;
		# sparks crawl along it from the end it opens from.
		var grown := clampf(age / 0.25, 0.0, 1.0)
		var count := maxi(2, int(_edge.size() * grown))
		var k := age / telegraph
		var crack := VIOLET.lerp(PALE, k * k * 0.5)
		crack.a = 0.45 + 0.45 * k + (0.15 if int(age * 18.0) % 2 == 0 else 0.0)
		_glow.draw_polyline(_edge.slice(0, count), crack, 3.0)
		var crawl := PALE
		crawl.a = crack.a
		for i in 4:
			var along := fmod(age * 700.0 + i * length / 4.0, length * grown)
			dot(direction * along, 6.0, crawl, true)
		# The start glows hotter: that is where it tears from.
		var start := PALE
		start.a = 0.3 + 0.6 * k
		_glow.draw_circle(Vector2.ZERO, 6.0 + 10.0 * k, start)
		return
	var side := direction.orthogonal()
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	var rng := _draw_rng
	rng.seed = _seed + int(age * 20.0)
	for i in range(1, _edge.size()):
		var a := open_at(_along[i - 1])
		var b := open_at(_along[i])
		if a <= 0.01 and b <= 0.01:
			continue
		# Fresh stretches burn pale, older ones settle to violet.
		var fresh := clampf(1.0 - (front - _along[i]) / (wave_speed * 0.6), 0.0, 1.0)
		var rim := VIOLET.lerp(PALE, fresh)
		rim.a = maxf(a, b)
		_glow.draw_line(_edge[i - 1] + side * width * 0.5 * a, _edge[i] + side * width * 0.5 * b, rim, 3.0)
		_glow.draw_line(_edge[i - 1] - side * width * 0.4 * a, _edge[i] - side * width * 0.4 * b, rim, 3.0)
		# Energy boiling inside the open stretch.
		var boil := VIOLET.lerp(PALE, fresh * 0.6)
		for j in 3:
			var t := rng.randf()
			var open := lerpf(a, b, t)
			boil.a = rng.randf_range(0.3, 0.9) * open
			dot(_edge[i - 1].lerp(_edge[i], t) + side * rng.randf_range(-width * 0.35, width * 0.45) * open,
				3.0 if rng.randf() < 0.7 else 6.0, boil, true)
	# The head of the wave: a white-hot point with a flare across the crack.
	if front <= length:
		var head := direction * front
		var flare := PALE
		_glow.draw_circle(head, 10.0 + 3.0 * sin(age * 50.0), flare)
		flare.a = 0.45
		_glow.draw_circle(head, 24.0, flare)
		_glow.draw_line(head - side * width * 0.9, head + side * width * 0.9, PALE, 3.0)
		var tail := VIOLET
		tail.a = 0.35
		_glow.draw_line(head, head - direction * minf(front, 140.0), tail, width * 0.5)
