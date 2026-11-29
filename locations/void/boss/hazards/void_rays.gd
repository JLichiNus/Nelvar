class_name NelvarVoidRays
extends NelvarVoidHazard
## Beams of cold light fanning out from a point and turning slowly: the Only One
## coming apart, or tearing itself into its next shape. Purely visual.

var count := 9
var length := 1400.0
var life := 2.4
var spin := 0.25
var _angles: Array[float] = []
var _widths: Array[float] = []

func _init() -> void:
	super()
	z_as_relative = false
	z_index = 7

func _setup() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(global_position)
	for i in count:
		_angles.append(TAU * i / count + rng.randf_range(-0.25, 0.25))
		_widths.append(rng.randf_range(0.03, 0.09))

func _step(_delta: float) -> void:
	if age >= life:
		queue_free()

func _draw_glow() -> void:
	var k := clampf(age / life, 0.0, 1.0)
	var strength := sin(k * PI)
	if strength <= 0.01:
		return
	for i in count:
		var angle := _angles[i] + age * spin * (1.0 if i % 2 == 0 else -0.6)
		var half := _widths[i] * (0.5 + strength)
		var reach := length * (0.3 + 0.7 * minf(k * 3.0, 1.0))
		for layer in 3:
			var w := half * (1.0 - layer * 0.3)
			var color := VIOLET.lerp(PALE, layer / 2.0)
			color.a = strength * (0.1 + layer * 0.08) * (0.8 + 0.2 * sin(age * 13.0 + i))
			_glow.draw_colored_polygon(PackedVector2Array([Vector2.ZERO,
				Vector2.from_angle(angle - w) * reach, Vector2.from_angle(angle + w) * reach]), color)
	_glow.draw_circle(Vector2.ZERO, 10.0 + 18.0 * strength, Color(PALE, 0.4 * strength))
