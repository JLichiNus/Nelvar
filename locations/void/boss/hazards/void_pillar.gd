class_name NelvarVoidPillar
extends NelvarVoidHazard
## The Only One forming: a pillar of cold light from the sigil, the Void streaming
## into it from all around. Purely visual.

var life := 2.6
var height := 900.0
var _light: PointLight2D

func _setup() -> void:
	_light = NelvarVoidFx.make_light(VIOLET, 0.0, 520.0)
	add_child(_light)
	var inflow := NelvarVoidFx.spark_emitter(PALE)
	inflow.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
	inflow.emission_sphere_radius = 560.0
	inflow.amount = 120
	inflow.lifetime = 1.1
	inflow.gravity = Vector2.ZERO
	inflow.radial_accel_min = -1100.0
	inflow.radial_accel_max = -900.0
	inflow.tangential_accel_min = 150.0
	inflow.tangential_accel_max = 260.0
	add_child(inflow)
	inflow.emitting = true
	_stop_later(inflow, life - 0.9)
	var rising := NelvarVoidFx.spark_emitter(VIOLET)
	rising.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	rising.emission_rect_extents = Vector2(40.0, 6.0)
	rising.amount = 50
	rising.lifetime = 1.2
	rising.direction = Vector2(0.0, -1.0)
	rising.spread = 6.0
	rising.gravity = Vector2.ZERO
	rising.initial_velocity_min = 300.0
	rising.initial_velocity_max = 700.0
	add_child(rising)
	rising.emitting = true
	_stop_later(rising, life - 0.4)

func _step(_delta: float) -> void:
	var k := age / life
	NelvarVoidFx.set_energy(_light, 2.2 * sin(clampf(k, 0.0, 1.0) * PI))
	if age >= life + 1.2:
		queue_free()

func _draw_glow() -> void:
	var k := clampf(age / life, 0.0, 1.0)
	var strength := sin(k * PI)
	if strength <= 0.01:
		return
	# Layers of the beam, widest and faintest outside.
	for layer in 3:
		var width := (70.0 - layer * 22.0) * (0.6 + 0.4 * strength) * (1.0 + 0.08 * sin(age * 20.0 + layer))
		var color := VIOLET.lerp(PALE, layer / 2.0)
		color.a = strength * (0.18 + layer * 0.22)
		_glow.draw_rect(Rect2(-width * 0.5, -height, width, height), color)
	var base := PALE
	base.a = strength * 0.6
	_glow.draw_circle(Vector2.ZERO, 30.0 + 30.0 * strength, base)
