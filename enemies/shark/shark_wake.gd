class_name NelvarSharkWake
extends Node2D
## What the Fire Shark stirs up on the lava (NelvarShark's $Shadow): a V of ripples
## trailing the fin (dark troughs, bright crests), by which one sees where it swims;
## rings of ripples where it comes up, ambushes or splashes in, a funnel where it goes
## deep; and its shadow when it is out on the shore. World positions (top_level), so the
## trail stays where the fin was; z -1, on the lava under everything that stands. After
## release() it frees itself once the last ripple is gone.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
## A trail point is laid this often while swimming and lasts this long.
const TRAIL_GAP := 0.06
const TRAIL_LIFE := 0.9

var dark := Color(0.16, 0.05, 0.02, 0.6)
var crest := Color("ffc46b")
var shadow_color := Color(0.0, 0.0, 0.0, 0.3)

## Trail points: pos, dir (the way the fin went), age.
var _trail: Array[Dictionary] = []
## Rings: pos, age, life, from, to (radii).
var _rings: Array[Dictionary] = []
var _since_trail := 0.0
var _shadow_at := Vector2.INF
var _released := false


func setup(shark: NelvarShark) -> void:
	dark = shark.wake_dark
	crest = shark.wake_crest
	shadow_color = shark.shadow_color


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	z_index = -1


## Each frame: the fin at `at` going along `velocity`; `swimming` lays the trail; `on_land`
## puts its shadow under it.
func follow(at: Vector2, velocity: Vector2, swimming: bool, on_land: bool) -> void:
	_shadow_at = at if on_land else Vector2.INF
	_since_trail += get_process_delta_time()
	if swimming and _since_trail >= TRAIL_GAP:
		_since_trail = 0.0
		_trail.append({"pos": at, "dir": velocity.normalized(), "age": 0.0})
	queue_redraw()


## A ring of ripples at `at` over `time`: spreading out (it comes up, splashes) or drawn in
## (a funnel where it goes deep); `size_scale` its size.
func ring(at: Vector2, time: float, expanding: bool, size_scale: float = 1.0) -> void:
	var near := 8.0 * size_scale
	var far := 44.0 * size_scale
	_rings.append({"pos": at, "age": 0.0, "life": maxf(time, 0.1),
		"from": near if expanding else far, "to": far if expanding else near})
	queue_redraw()


func release() -> void:
	_released = true
	_shadow_at = Vector2.INF
	if _trail.is_empty() and _rings.is_empty():
		queue_free()


func _process(delta: float) -> void:
	var alive := 0
	for point in _trail:
		point.age += delta
		if point.age < TRAIL_LIFE:
			_trail[alive] = point
			alive += 1
	_trail.resize(alive)
	alive = 0
	for item in _rings:
		item.age += delta
		if item.age < item.life:
			_rings[alive] = item
			alive += 1
	_rings.resize(alive)
	if _released and _trail.is_empty() and _rings.is_empty():
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if _shadow_at != Vector2.INF:
		for x in range(-6, 7):
			var half := int(round(1.6 * sqrt(1.0 - pow(x / 6.5, 2.0))))
			for y in range(-half, half + 1):
				_cell(_shadow_at + Vector2(x, y) * TEXEL, shadow_color)
	# Ripples off the screen are not drawn (VIEW_SPARE is more than any of them reaches).
	var seen := NelvarViewRect.of(get_viewport(), NelvarViewRect.VIEW_SPARE)
	# The V: two lines of ripples spreading back from the fin, fading.
	for point in _trail:
		if not seen.has_point(point.pos):
			continue
		var t: float = point.age / TRAIL_LIFE
		var dir: Vector2 = point.dir
		var side := dir.orthogonal()
		var spread := 4.0 + t * 26.0
		var behind: Vector2 = point.pos - dir * (6.0 + t * 10.0)
		var a := 1.0 - t
		for k in [-1.0, 1.0]:
			# Each arm a short stroke along the V, a dark trough under a bright crest.
			var arm: Vector2 = (side * k - dir * 0.8).normalized()
			for j in 2:
				var at: Vector2 = behind + side * spread * k + arm * j * TEXEL
				_cell(at + Vector2(0.0, TEXEL), Color(dark, dark.a * a))
				_cell(at, Color(crest, crest.a * a))
	for item in _rings:
		if not seen.has_point(item.pos):
			continue
		var t: float = item.age / item.life
		var radius: float = lerpf(item.from, item.to, 1.0 - (1.0 - t) * (1.0 - t))
		var a := 1.0 - smoothstep(0.5, 1.0, t)
		var steps := maxi(10, ceili(TAU * radius / (TEXEL * 2.0)))
		for i in steps:
			if i % 3 == 2:
				continue
			# Flattened: the lava is seen at a slant.
			var at: Vector2 = item.pos + Vector2.from_angle(TAU * i / steps) * radius * Vector2(1.0, 0.55)
			_cell(at + Vector2(0.0, TEXEL), Color(dark, dark.a * a))
			_cell(at, Color(crest, crest.a * a))


func _cell(at: Vector2, tint: Color) -> void:
	draw_rect(Rect2((at / TEXEL).floor() * TEXEL, Vector2(TEXEL, TEXEL)), tint)
