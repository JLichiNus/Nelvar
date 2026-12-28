class_name NelvarVersionLight
extends Node2D
## The Wanderer's bond to one of the four versions of its unity (each has a body of its own,
## in its own reality: LORE §4), seen apart from it for a moment at the end of the run (NelvarVoidEnding): a small light of its reality's colour, tied to
## the body by a thin thread. Whoever moves it sets its position and `anchor` (the body's
## chest, global) every frame; snap() breaks the thread, settle() leaves it in the chest.

const GRID := 3.0
## The halo's radius, in art pixels: circling the body, and settled in its chest.
const HALO := 4
const HALO_SETTLED := 2
## The elements' colours here, by NelvarMutation.Version. Not the menu's accents
## (NelvarMutation.version_color()): those are pale, air is all but white, and as small
## lights on the dark floor the four could not be told apart. Muted all the same: pure
## colours glare in the dark.
const COLORS: Array[Color] = [
	Color(0.8, 0.84, 0.86),  # Air: white, the only one
	Color(0.48, 0.64, 0.36),  # Earth
	Color(0.8, 0.46, 0.29),  # Fire
	Color(0.38, 0.53, 0.78),  # Ice
]

## Its element's colour (COLORS).
var color := Color.WHITE
## Where the thread goes, global.
var anchor := Vector2.ZERO
## 0 = gone, 1 = full.
var brightness := 0.0
## How taut the thread is: 0 hangs loose, 1 is drawn straight and trembles.
var strain := 0.0

var _time := 0.0
var _thread := true
var _settled := false
var _glow: Node2D
var _light: PointLight2D
var _trail: CPUParticles2D

static var _flat: CanvasItemMaterial


## The material its pixels are drawn with: neither added to what is behind them nor lit
## by the lights around, either of which burns the colour out to white.
static func flat_material() -> CanvasItemMaterial:
	if _flat == null:
		_flat = CanvasItemMaterial.new()
		_flat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return _flat


## Sparks of `spark_color` bursting from `at` (NelvarVoidFx.burst()) that keep their colour.
static func sparks(parent: Node, at: Vector2, amount: int, spark_color: Color, speed: float,
		lifetime: float) -> void:
	NelvarVoidFx.burst(parent, at, amount, spark_color, speed, lifetime).material = flat_material()


func _ready() -> void:
	z_index = 4
	_glow = Node2D.new()
	_glow.name = "Glow"
	_glow.material = flat_material()
	_glow.draw.connect(_draw_glow)
	add_child(_glow)
	_light = NelvarVoidFx.make_light(color, 0.0, 170.0)
	add_child(_light)
	_trail = NelvarVoidFx.spark_emitter(color)
	_trail.material = flat_material()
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
	sparks(parent, parent.to_local(global_position), 30, color, 280.0, 0.8)
	sparks(parent, parent.to_local(anchor), 12, color, 140.0, 0.5)
	NelvarVoidFx.flash_light(parent, parent.to_local(global_position), color, 2.2, 300.0, 0.7)


## It is back in the body: a small ember in the chest, no thread, no trail.
func settle() -> void:
	_thread = false
	_settled = true


func _process(delta: float) -> void:
	_time += delta
	_light.energy = 0.6 * brightness
	_trail.emitting = brightness > 0.3 and not _settled
	_glow.queue_redraw()


func _draw_glow() -> void:
	if brightness <= 0.01:
		return
	if _thread:
		_draw_thread()
	# The halo: a pixel disc of its colour, one pale pixel in the middle.
	var halo := HALO_SETTLED if _settled else HALO
	for y in range(-halo, halo + 1):
		for x in range(-halo, halo + 1):
			var d := Vector2(x, y).length()
			if d > halo + 0.3:
				continue
			var shade := color
			if d < 0.5:
				shade = color.lerp(Color.WHITE, 0.35)
				shade.a = brightness
			elif d < 1.5:
				shade.a = brightness
			elif d < 2.3:
				shade.a = brightness * 0.7
			else:
				shade.a = brightness * 0.3 * (1.0 - (d - 2.3) / (HALO - 1.9))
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
