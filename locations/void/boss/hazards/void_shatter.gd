class_name NelvarVoidShatter
extends NelvarVoidHazard
## Light tearing the floor apart: jagged cracks race out from a point, the Void
## breathing up between them, sparks at their tips; then they fade. Purely visual.

var radius := 700.0
var cracks := 14
var grow_time := 0.35
var life := 1.8
var color := PALE
var _paths: Array[PackedVector2Array] = []

func _setup() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(global_position) ^ int(radius)
	for i in cracks:
		var angle := TAU * i / cracks + rng.randf_range(-0.2, 0.2)
		var length := radius * rng.randf_range(0.55, 1.0)
		var path := PackedVector2Array([Vector2.ZERO])
		var point := Vector2.ZERO
		var heading := angle
		while point.length() < length:
			heading = angle + rng.randf_range(-0.5, 0.5)
			point += Vector2.from_angle(heading) * rng.randf_range(24.0, 48.0)
			path.append(point)
			# Now and then a crack forks.
			if rng.randf() < 0.12 and _paths.size() < cracks * 3:
				var fork := PackedVector2Array([point])
				var tip := point
				for k in rng.randi_range(2, 5):
					tip += Vector2.from_angle(heading + rng.randf_range(0.5, 1.1) * (1.0 if rng.randf() < 0.5 else -1.0)) \
						* rng.randf_range(18.0, 36.0)
					fork.append(tip)
				_paths.append(fork)
		_paths.push_front(path)
	NelvarVoidFx.flash_light(self, Vector2.ZERO, VIOLET, 2.4, radius * 1.2, life * 0.6)

func _step(_delta: float) -> void:
	if age >= life:
		queue_free()

func _shown(path: PackedVector2Array) -> PackedVector2Array:
	var k := clampf(age / grow_time, 0.0, 1.0)
	k = 1.0 - pow(1.0 - k, 3.0)
	var count := maxi(2, int(ceilf(path.size() * k)))
	return path.slice(0, mini(count, path.size()))

func _draw() -> void:
	var fade := 1.0 - clampf((age - grow_time) / (life - grow_time), 0.0, 1.0)
	var dark := VOID
	dark.a = 0.85 * fade
	for path in _paths:
		var shown := _shown(path)
		if shown.size() >= 2:
			draw_polyline(shown, dark, 12.0)

func _draw_glow() -> void:
	var fade := 1.0 - clampf((age - grow_time) / (life - grow_time), 0.0, 1.0)
	if fade <= 0.0:
		return
	var flicker := 0.85 + 0.15 * sin(age * 40.0)
	var haze := VIOLET
	haze.a = 0.35 * fade
	var core := color
	core.a = fade * flicker
	for i in _paths.size():
		var shown := _shown(_paths[i])
		if shown.size() < 2:
			continue
		_glow.draw_polyline(shown, haze, 9.0)
		_glow.draw_polyline(shown, core, 3.0 if i < cracks else 2.0)
		if age < grow_time + 0.1:
			dot(shown[shown.size() - 1], 9.0, PALE, true)
	var heart := PALE
	heart.a = fade
	_glow.draw_circle(Vector2.ZERO, 18.0 + 40.0 * (1.0 - fade), Color(VIOLET, 0.4 * fade))
	_glow.draw_circle(Vector2.ZERO, 10.0 * fade + 4.0, heart)
