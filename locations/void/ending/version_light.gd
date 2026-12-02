class_name NelvarVersionLight
extends Node2D
## One of the four versions that share the Wanderer's body, seen apart from it for a moment
## at the end of the run (NelvarVoidEnding): a small light of its reality's colour, tied to
## the body by a thin thread. Whoever moves it sets its position and `anchor` (the body's
## chest, global) every frame; snap() breaks the thread.

const GRID := 3.0
## The halo's radius, in art pixels.
const HALO := 4

## Its reality's accent (NelvarMutation.version_color()).
var color := Color.WHITE
## Where the thread goes, global.
var anchor := Vector2.ZERO
## 0 = gone, 1 = full.
var brightness := 0.0
## How taut the thread is: 0 hangs loose, 1 is drawn straight and trembles.
var strain := 0.0

var _time := 0.0
var _thread := true
var _glow: Node2D
var _light: PointLight2D
var _trail: CPUParticles2D


func _ready() -> void:
	z_index = 4
	_glow = Node2D.new()
	_glow.name = "Glow"
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = add
	_glow.draw.connect(_draw_glow)
	add_child(_glow)
	_light = NelvarVoidFx.make_light(color, 0.0, 170.0)
	add_child(_light)
	_trail = NelvarVoidFx.spark_emitter(color)
	_trail.amount = 16
	_trail.lifetime = 0.7
	_trail.spread = 180.0
	_trail.gravity = Vector2(0.0, -24.0)
	_trail.initial_velocity_min = 4.0
	_trail.initial_velocity_max = 18.0
	_trail.scale_amount_min = GRID
	_trail.scale_amount_max = GRID
	_trail.emitting = false
	add_child(_trail)


## The thread breaks: sparks of its colour at both ends, a flash of its light.
func snap() -> void:
	if not _thread:
		return
	_thread = false
	var parent := get_parent()
	NelvarVoidFx.burst(parent, parent.to_local(global_position), 30, color, 280.0, 0.8)
	NelvarVoidFx.burst(parent, parent.to_local(anchor), 12, color, 140.0, 0.5)
	NelvarVoidFx.flash_light(parent, parent.to_local(global_position), color, 2.2, 300.0, 0.7)


func _process(delta: float) -> void:
	_time += delta
	_light.energy = 1.1 * brightness
	_trail.emitting = brightness > 0.3
	_glow.queue_redraw()


func _draw_glow() -> void:
	if brightness <= 0.01:
		return
	if _thread:
		_draw_thread()
	# The halo: a pixel disc, brightest and whitest in the middle.
	for y in range(-HALO, HALO + 1):
		for x in range(-HALO, HALO + 1):
			var d := Vector2(x, y).length()
			if d > HALO + 0.3:
				continue
			var shade := color
			if d < 1.2:
				shade = color.lerp(Color.WHITE, 0.65)
				shade.a = brightness
			elif d < 2.3:
				shade.a = brightness * 0.6
			else:
				shade.a = brightness * 0.22 * (1.0 - (d - 2.3) / (HALO - 1.9))
			_dot(Vector2(x, y) * GRID, shade)


## The thread to the body: a dotted pixel line that sags while loose and trembles taut.
func _draw_thread() -> void:
	var to := to_local(anchor)
	var length := to.length()
	if length < GRID * 3.0:
		return
	var across := to.orthogonal().normalized()
	var steps := int(length / GRID)
	var sag := (1.0 - strain) * minf(length * 0.12, 10.0)
	var tremble := strain * 2.5
	for i in range(2, steps):
		var k := float(i) / steps
		var point := to * k + across * (sin(k * PI) * sag * sin(_time * 2.2) \
			+ sin(k * 31.0 + _time * 40.0) * tremble * sin(k * PI))
		var shade := color
		shade.a = brightness * (0.5 + 0.3 * strain) * (0.35 + 0.65 * sin(k * PI) if strain < 0.5 else 1.0)
		# Taut, it flickers.
		if strain > 0.5 and NelvarPixelArt.hash01(i, int(_time * 24.0), 0x7E4) < 0.25 * strain:
			continue
		_dot(point, shade)


func _dot(at: Vector2, shade: Color) -> void:
	_glow.draw_rect(Rect2((at / GRID).floor() * GRID, Vector2(GRID, GRID)), shade)
