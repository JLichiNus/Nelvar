class_name NelvarSpiderShadow
extends Node2D
## The spider's shadow on the ground (NelvarSpider's $Shadow, at its origin): a dark ellipse
## that grows and darkens as the spider comes down its thread (radius `low_radius` at the
## crown, `high_radius` hanging low), with a thin light rim so it shows on the dark floor.
## Once the bite is aimed, the dashed light ring of the bite shows round it; it flares just
## before the bite. Every line of the ring has a dark twin under it. Drawn in texels of
## the figures' grid, z -1 under everything that stands.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const DASH_PERIOD := 15.0
const DASH_ON := 9.0

var color := Color(0.04, 0.03, 0.02, 0.6)
var rim := Color(0.9, 0.95, 0.92, 0.12)
var ring_color := Color(0.93, 0.96, 0.95, 0.95)
var flash_color := Color(1.0, 0.95, 0.8, 1.0)
var dark := Color(0.05, 0.04, 0.03, 0.7)
var ring_radius := 30.0
## The shadow's radius with the spider at the crown, and hanging low.
var low_radius := 8.0
var high_radius := 30.0
var crown_height := 520.0
var hang_height := 22.0

var _height := 520.0
var _ring := false
var _flash := false
var _age := 0.0


func setup(spider: NelvarSpider) -> void:
	color = spider.shadow_color
	ring_color = spider.ring_color
	dark = spider.ring_dark
	ring_radius = spider.bite_radius
	crown_height = spider.crown_height
	hang_height = spider.hang_height
	z_index = -1


## Every frame: the body's height over it, the ring (once aimed) and its flare.
func show_shadow(height: float, ring: bool, flash: bool) -> void:
	if is_equal_approx(height, _height) and ring == _ring and flash == _flash and not ring:
		return
	_height = height
	_ring = ring
	_flash = flash
	queue_redraw()


func _process(delta: float) -> void:
	_age += delta


## The share of the way down (0 at the crown, 1 hanging low).
func lowered() -> float:
	return clampf(inverse_lerp(crown_height, hang_height, _height), 0.0, 1.0)


func radius() -> float:
	return lerpf(low_radius, high_radius, lowered())


func _draw() -> void:
	var down := lowered()
	var half := Vector2(radius(), radius() * 0.5)
	var tint := color
	tint.a = lerpf(0.4, color.a, down)
	var cells := Vector2i((half / TEXEL).ceil()) + Vector2i.ONE
	var inside := {}
	for y in range(-cells.y, cells.y + 1):
		for x in range(-cells.x, cells.x + 1):
			var n := Vector2(x, y) * TEXEL / half.max(Vector2.ONE)
			if n.length_squared() <= 1.0:
				inside[Vector2i(x, y)] = true
	var around := {}
	for key: Vector2i in inside:
		_cell(Vector2(key) * TEXEL, tint)
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if not inside.has(key + step):
				around[key + step] = true
	for key: Vector2i in around:
		_cell(Vector2(key) * TEXEL, rim)
	if _ring:
		_draw_ring()


func _draw_ring() -> void:
	var tint := flash_color if _flash else ring_color
	draw_circle(Vector2.ZERO, ring_radius, Color(tint, 0.3 if _flash else 0.14))
	var march := fmod(_age * 40.0, DASH_PERIOD)
	var steps := maxi(16, ceili(TAU * ring_radius / TEXEL))
	var cells: Array[Vector2] = []
	for i in steps:
		if _flash or fmod(TAU * ring_radius * i / steps + march, DASH_PERIOD) < DASH_ON:
			cells.append(Vector2.from_angle(TAU * i / steps) * ring_radius)
	for at in cells:
		_cell(at + Vector2(0.0, TEXEL), dark)
	for at in cells:
		_cell(at, tint)


func _cell(at: Vector2, tint: Color) -> void:
	draw_rect(Rect2((at / TEXEL).floor() * TEXEL, Vector2(TEXEL, TEXEL)), tint)
