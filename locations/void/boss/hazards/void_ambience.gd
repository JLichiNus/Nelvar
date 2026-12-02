class_name NelvarVoidAmbience
extends NelvarVoidHazard
## The arena breathing while the Only One lives: motes of the Void rising from the
## floor and pale embers drifting towards the boss, more of both with each phase.
## Purely visual; it outlives nothing (the boss clears every hazard when it dies).

var radius := 1000.0
var level := 0
var _rising: CPUParticles2D
var _embers: CPUParticles2D
const RISING: Array[int] = [60, 90, 130, 180]
const EMBERS: Array[int] = [20, 40, 70, 110]

func _init() -> void:
	super()
	z_index = 2

func _setup() -> void:
	_rising = NelvarVoidFx.spark_emitter(VIOLET)
	_rising.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_rising.emission_sphere_radius = radius
	_rising.lifetime = 3.5
	_rising.direction = Vector2(0.0, -1.0)
	_rising.spread = 12.0
	_rising.gravity = Vector2(0.0, -20.0)
	_rising.initial_velocity_min = 20.0
	_rising.initial_velocity_max = 70.0
	_rising.scale_amount_max = NelvarVoidFx.SPARK_SIZE
	add_child(_rising)
	_embers = NelvarVoidFx.spark_emitter(PALE)
	_embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
	_embers.emission_sphere_radius = radius * 0.8
	_embers.lifetime = 2.6
	_embers.gravity = Vector2.ZERO
	_embers.radial_accel_min = -140.0
	_embers.radial_accel_max = -80.0
	_embers.tangential_accel_min = 30.0
	_embers.tangential_accel_max = 70.0
	_embers.scale_amount_max = NelvarVoidFx.SPARK_SIZE
	add_child(_embers)
	set_level(level)

func set_level(value: int) -> void:
	level = clampi(value, 0, 3)
	if _rising == null:
		return
	_rising.amount = RISING[level]
	_embers.amount = EMBERS[level]
	_rising.emitting = true
	_embers.emitting = true

func _draw_glow() -> void:
	# A slow ring of dim light sweeping out across the arena floor, like a pulse.
	var period := 3.2 - level * 0.5
	var k := fmod(age, period) / period
	var ring := VIOLET
	ring.a = 0.16 * (1.0 - k) * (0.6 + 0.2 * level)
	_glow.draw_arc(Vector2.ZERO, radius * k, 0.0, TAU, 96, ring, 3.0 + 6.0 * (1.0 - k))
