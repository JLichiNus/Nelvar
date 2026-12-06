class_name NelvarIciclerMark
extends Node2D
## What the Icicler shows on the floor (NelvarIcicler's $Shadow, at its origin): nothing
## while it crawls on the ceiling. Aiming, a dark shadow grows (`AIM_RADIUS`, its alpha
## with it) under a growing heap of snow, with a thin light rim; once the fall is fixed the
## dashed light ring of the impact shows round it and flares just before the fall. In the
## floor, cracks run out from it, wider before it pulls out. On foot, a small shadow. Every
## line of the ring and the cracks has a twin of the other tone, so they show on the dark
## floor. Drawn in texels of the figures' grid, z -1 under everything that stands.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const DASH_PERIOD := 15.0
const DASH_ON := 9.0
const State := NelvarIcicler.State
## The shadow while it aims: from x to y.
const AIM_RADIUS := Vector2(4.0, 18.0)
const AIM_ALPHA := Vector2(0.3, 0.6)
## The heap of snow (texels from the middle), in the order it grows.
const HEAP: Array[Vector2i] = [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1),
	Vector2i(-2, 1), Vector2i(2, 1)]
const CRACKS := 6

var shadow_color := Color(0.03, 0.05, 0.1, 0.6)
var rim := Color(0.85, 0.93, 1.0, 0.14)
var snow_color := Color("eef6ff")
var crack_color := Color("5d86a6")
var ring_color := Color(0.9, 0.97, 1.0, 0.95)
var flash_color := Color.WHITE
var dark := Color(0.04, 0.06, 0.12, 0.7)
var ring_radius := 34.0

var _state := State.CEILING
var _progress := 0.0
var _ring := false
var _flash := false
var _cracks := 0.0
var _fade := 1.0
var _age := 0.0
## The cracks' ways (angles) and bends, picked once.
var _ways := PackedFloat32Array()
var _bends := PackedFloat32Array()


func setup(icicler: NelvarIcicler) -> void:
	shadow_color = icicler.shadow_color
	snow_color = icicler.snow_color
	crack_color = icicler.crack_color
	ring_color = icicler.ring_color
	flash_color = icicler.ring_flash
	dark = icicler.ring_dark
	ring_radius = icicler.impact_radius
	z_index = -1
	for i in CRACKS:
		_ways.append(TAU * (i + randf_range(-0.3, 0.3)) / CRACKS)
		_bends.append(randf_range(-0.5, 0.5))


## Every frame: the Icicler's state, how far its aim is (0..1), the ring and its flare,
## the cracks round it (0 none, 1 stuck, up to 2 about to pull out) and how much they show.
func show_mark(state: State, progress: float, ring: bool, flash: bool, cracks: float, fade: float) -> void:
	var still := state == _state and is_equal_approx(progress, _progress) and ring == _ring \
		and flash == _flash and is_equal_approx(cracks, _cracks) and is_equal_approx(fade, _fade)
	_state = state
	_progress = progress
	_ring = ring
	_flash = flash
	_cracks = cracks
	_fade = fade
	if not still or ring:
		queue_redraw()


func _process(delta: float) -> void:
	_age += delta


func _draw() -> void:
	match _state:
		State.CEILING:
			return
		State.AIM:
			_draw_shadow(lerpf(AIM_RADIUS.x, AIM_RADIUS.y, _progress), lerpf(AIM_ALPHA.x, AIM_ALPHA.y, _progress))
			_draw_heap(_progress, 1.0)
		State.FALL:
			_draw_shadow(AIM_RADIUS.y, AIM_ALPHA.y)
			_draw_heap(1.0, 1.0)
		State.STUCK, State.RISE:
			_draw_cracks()
			_draw_shadow(12.0, 0.5)
			_draw_heap(1.0, _fade)
		_:
			_draw_shadow(9.0, 0.4)
	if _ring:
		_draw_ring()


func _draw_shadow(radius: float, alpha: float) -> void:
	var half := Vector2(radius, radius * 0.5)
	var tint := Color(shadow_color, alpha)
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


## The snow piling up from what falls from over it: two pixels at first, all at the end.
func _draw_heap(grown: float, alpha: float) -> void:
	if alpha <= 0.02:
		return
	var count := clampi(2 + int(grown * (HEAP.size() - 2) + 0.5), 2, HEAP.size())
	for i in count:
		var at := Vector2(HEAP[i]) * TEXEL + Vector2(0.0, -TEXEL)
		_cell(at + Vector2(0.0, TEXEL), Color(dark, dark.a * alpha))
	for i in count:
		_cell(Vector2(HEAP[i]) * TEXEL + Vector2(0.0, -TEXEL), Color(snow_color, alpha))


## Cracks out from where it stands in the floor: longer and quicker as it is about to pull out.
func _draw_cracks() -> void:
	if _cracks <= 0.0 or _fade <= 0.02:
		return
	var length := 12.0 + 14.0 * clampf(_cracks - 1.0, 0.0, 1.0)
	var wobble := 0.0
	if _cracks > 1.0:
		wobble = 0.15 * sin(_age * 40.0)
	var cells: Array[Vector2] = []
	for i in CRACKS:
		var way := _ways[i] + wobble
		var d := 6.0
		while d <= length:
			var bend := _bends[i] * d / length
			var at := Vector2.from_angle(way + bend) * d * Vector2(1.0, 0.55)
			cells.append(at)
			d += TEXEL
	for at in cells:
		_cell(at + Vector2(0.0, -TEXEL), Color(snow_color, 0.35 * _fade))
	for at in cells:
		_cell(at, Color(crack_color.darkened(0.35), 0.9 * _fade))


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
