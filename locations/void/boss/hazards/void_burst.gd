class_name NelvarVoidBurst
extends NelvarVoidHazard
## A flash where something burst: light, sparks, a ring tearing outward, a shockwave.

var radius := 100.0
var life := 0.5
var color := PALE
## How hard it shakes the screen (0 = not at all).
var power := 0.6
var _rays: Array[PackedVector2Array] = []

func _setup() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(global_position) ^ int(radius)
	for i in 9:
		var ray := PackedVector2Array([Vector2.ZERO])
		var angle := TAU * i / 9.0 + rng.randf_range(-0.2, 0.2)
		var point := Vector2.ZERO
		for step in 5:
			point += Vector2.from_angle(angle + rng.randf_range(-0.45, 0.45)) * radius * 0.22
			ray.append(point)
		_rays.append(ray)
	NelvarVoidFx.flash_light(self, Vector2.ZERO, VIOLET, 1.8, radius * 1.8, life * 1.4)
	NelvarVoidFx.burst(self, Vector2.ZERO, clampi(int(radius / 5.0), 12, 60), color, radius * 2.2, 0.7)
	NelvarVoidFx.burst(self, Vector2.ZERO, clampi(int(radius / 9.0), 6, 30), Color(0.05, 0.02, 0.1),
		radius * 1.5, 0.9, 0.0, false)
	if power > 0.0:
		NelvarVoidFx.shock(self, global_position, power)

func _step(_delta: float) -> void:
	if age >= life + 0.9:
		queue_free()

func _draw() -> void:
	var k := clampf(age / life, 0.0, 1.0)
	if k >= 1.0:
		return
	var fill := VOID
	fill.a = 0.6 * (1.0 - k)
	draw_circle(Vector2.ZERO, radius * (0.3 + 0.7 * k), fill)

func _draw_glow() -> void:
	var k := clampf(age / life, 0.0, 1.0)
	if k >= 1.0:
		return
	var ring := color
	ring.a = 1.0 - k
	_glow.draw_arc(Vector2.ZERO, radius * (0.45 + 0.55 * k), 0.0, TAU, 72, ring, maxf(1.0, 10.0 * (1.0 - k)))
	var inner := VIOLET
	inner.a = 0.5 * (1.0 - k)
	_glow.draw_arc(Vector2.ZERO, radius * (0.2 + 0.4 * k), 0.0, TAU, 48, inner, 4.0)
	var echo := VIOLET
	echo.a = 0.35 * (1.0 - k) * (1.0 - k)
	_glow.draw_arc(Vector2.ZERO, radius * (0.6 + 0.9 * k), 0.0, TAU, 72, echo, 18.0 * (1.0 - k) + 2.0)
	var crack := PALE
	crack.a = 0.9 * (1.0 - k)
	for ray in _rays:
		var shown := ray.slice(0, 1 + int(clampf(k * 3.0, 0.0, 1.0) * (ray.size() - 1)))
		if shown.size() >= 2:
			_glow.draw_polyline(shown, crack, 3.0)
