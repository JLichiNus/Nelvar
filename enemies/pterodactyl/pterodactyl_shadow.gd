class_name NelvarPterodactylShadow
extends Node2D
## The Pterodactyl's shadow on the ground (its $Shadow, at its origin): a wing-shaped
## silhouette that shrinks and pales the higher the body is, with a thin light rim so it
## shows on dark rock. Its wings lie across the way the body looks, on the ground plane the
## art is drawn over (NelvarPterodactylArt: squashed down the screen). In the stoop it
## grows and darkens toward the dive, and the dashed ring of the grab shows round it, light
## once the point is locked; every line of the ring has a dark twin under it, so it shows
## on the shore's orange glow. Drawn in texels of the figures' grid, z -1 under everything
## that stands.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const DASH_PERIOD := 15.0
const DASH_ON := 9.0
## The silhouette's half-span (wings open) at the ground and at this height and above.
const SPAN_LOW := 60.0
const SPAN_HIGH := 44.0
const HIGH := 100.0

var color := Color(0.05, 0.02, 0.04, 0.34)
var rim := Color(1.0, 0.86, 0.66, 0.14)
var ring_color := Color(1.0, 0.72, 0.42, 0.95)
var lock_color := Color(1.0, 0.97, 0.86, 1.0)
var dark := Color(0.1, 0.03, 0.05, 0.75)
var ring_radius := 30.0

var _height := 0.0
var _span := 1.0
var _stoop := 0.0
var _ring := false
var _locked := false
var _progress := 0.0
var _heading := 0.0
var _age := 0.0


func setup(pterodactyl: NelvarPterodactyl) -> void:
	color = pterodactyl.shadow_color
	rim = pterodactyl.shadow_rim
	ring_color = pterodactyl.mark_color
	lock_color = pterodactyl.mark_lock_color
	dark = pterodactyl.mark_dark
	ring_radius = pterodactyl.grab_radius
	z_index = -1


## Every frame: the body `height` over it, the wings' `span` (1 open, less folded), how
## far into the stoop (0..1), the ring, and the way the body looks
## (NelvarPterodactylArt.heading_of).
func show_shadow(height: float, span: float, stoop: float, ring: bool, locked: bool, progress: float,
		heading := -PI * 0.5) -> void:
	_heading = heading
	_height = height
	_span = span
	_stoop = stoop
	_ring = ring
	_locked = locked
	_progress = progress
	queue_redraw()


func _process(delta: float) -> void:
	_age += delta


func _draw() -> void:
	var high := clampf(_height / HIGH, 0.0, 1.0)
	var half := lerpf(SPAN_LOW, SPAN_HIGH, high) * _span * (1.0 + 0.3 * _stoop)
	var tall := maxf(half * (0.26 if _span > 0.7 else 0.42), TEXEL * 2.0)
	var tint := color
	tint.a = lerpf(color.a, color.a * 0.8, high) + 0.25 * _stoop
	var squash := sin(NelvarPterodactylArt.ELEVATION)
	var reach := maxf(half, tall / squash)
	var cells := ceili(reach / TEXEL) + 1
	var rows := ceili(reach * squash / TEXEL) + 1
	var inside := {}
	for y in range(-rows, rows + 1):
		for x in range(-cells, cells + 1):
			if _covers(Vector2(x, y) * TEXEL, half, tall, squash):
				inside[Vector2i(x, y)] = true
	var around := {}
	for key: Vector2i in inside:
		draw_rect(Rect2(Vector2(key) * TEXEL - Vector2.ONE * TEXEL * 0.5, Vector2(TEXEL, TEXEL)), tint)
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if not inside.has(key + step):
				around[key + step] = true
	# The light rim just outside it.
	for key: Vector2i in around:
		draw_rect(Rect2(Vector2(key) * TEXEL - Vector2.ONE * TEXEL * 0.5, Vector2(TEXEL, TEXEL)), rim)
	if _ring:
		_draw_ring()


# A lens with its tips drawn out (the wings) when open, an ellipse when folded; `half`
# across the way it looks, `tall` along it (as seen when it looks up the screen).
func _covers(point: Vector2, half: float, tall: float, squash: float) -> bool:
	var local := Vector2(point.x, point.y / squash).rotated(-_heading)
	var n := Vector2(local.y / half, local.x * squash / tall)
	if n.length_squared() > 1.0:
		return false
	if _span <= 0.7:
		return true
	return absf(n.y) <= 0.3 + 0.7 * (1.0 - absf(n.x))


func _draw_ring() -> void:
	var tint := lock_color if _locked else ring_color
	tint.a *= lerpf(0.55, 1.0, _progress)
	draw_circle(Vector2.ZERO, ring_radius, Color(tint, 0.12 + 0.12 * _progress))
	var march := fmod(_age * 40.0, DASH_PERIOD)
	var steps := maxi(16, ceili(TAU * ring_radius / TEXEL))
	var cells: Array[Vector2] = []
	for i in steps:
		if fmod(TAU * ring_radius * i / steps + march, DASH_PERIOD) < DASH_ON:
			cells.append(Vector2.from_angle(TAU * i / steps) * ring_radius)
	for at in cells:
		_cell(at + Vector2(0.0, TEXEL), dark)
	for at in cells:
		_cell(at, tint)


func _cell(at: Vector2, tint: Color) -> void:
	draw_rect(Rect2((at / TEXEL).floor() * TEXEL, Vector2(TEXEL, TEXEL)), tint)
