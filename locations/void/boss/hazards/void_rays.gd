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
		var shimmer := strength * (0.8 + 0.2 * sin(age * 13.0 + i))
		# Three beams one inside another, brighter towards the axis. Drawn side by side, each
		# strip with the light of all that overlap there: a beam fills a good part of the
		# screen, and drawn over one another they cost twice as much.
		var light := Color(0.0, 0.0, 0.0, 0.0)
		var outer := half
		for layer in 3:
			var part := VIOLET.lerp(PALE, layer / 2.0)
			var alpha := 0.1 + layer * 0.08
			light = Color(light.r + part.r * alpha, light.g + part.g * alpha, light.b + part.b * alpha,
				light.a + alpha)
			var color := Color(light.r / light.a, light.g / light.a, light.b / light.a, light.a * shimmer)
			var inner := half * (1.0 - (layer + 1) * 0.3) if layer < 2 else 0.0
			var strips := [[-outer, -inner], [inner, outer]] if inner > 0.0 else [[-outer, outer]]
			for strip: Array in strips:
				_glow.draw_primitive(PackedVector2Array([Vector2.ZERO, Vector2.from_angle(angle + strip[0]) * reach,
					Vector2.from_angle(angle + strip[1]) * reach]), PackedColorArray([color, color, color]),
					PackedVector2Array())
			outer = inner
	_glow.draw_circle(Vector2.ZERO, 10.0 + 18.0 * strength, Color(PALE, 0.4 * strength))
