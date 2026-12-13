class_name NelvarAshTrail
extends Node2D
## Горящий след Рывка сквозь пепел (Shift, GDD §2.3.3): языки пламени остаются на земле
## по пути Пожирателя, LIFETIME секунд пляшут (ash_flame.png из
## tools/gen_devourer_attacks.py, у каждого своя фаза) и гаснут в дым. Каждые TICK секунд
## жгут врагов, стоящих в огне, — без душ за удар (GDD §2.3.2).
##
## Лежит на земле (NelvarDevourerHits.lay_on_ground); все языки рисует один _draw.

const SHEET := preload("res://attacks/soul_devourer/ash_dash/ash_flame.png")
## Выжженная земля под языком: остаётся и после него, тает SCORCH_FADE секунд.
const CHAR := preload("res://attacks/soul_devourer/ash_dash/char_spot.png")
const SCORCH_FADE := 1.5
const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const FRAMES := 8
const FPS := 12.0
const LIFETIME := 2.0
## Последние секунды язык гаснет: мигает и сыплет дымом.
const DYING := 0.45
const TICK := 0.5
## Языки ставятся через столько world-единиц пути.
const SPACING := 26.0
## Радиус огня у одного языка.
const BURN_RADIUS := 22.0

var devourer: NelvarSoulDevourer
var damage := 0.0
# Язык: [позиция на земле, возраст, фаза]
var _tongues: Array = []
var _last := Vector2.INF
var _tick := 0.0
var _released := false
var _smoke: NelvarCinders
var _sparks: NelvarCinders


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	_smoke = NelvarCinders.spawn(get_parent(), NelvarCinders.ASH, 14)
	_smoke.gravity = Vector2(0.0, -35.0)
	_smoke.drag = 2.2
	_sparks = NelvarCinders.spawn(get_parent(), NelvarCinders.FIRE)


## The Devourer is at `at`: a tongue every SPACING along its way.
func trace(at: Vector2) -> void:
	if _last.is_finite():
		var gap := _last.distance_to(at)
		if gap < SPACING:
			return
		var steps := int(gap / SPACING)
		for i in range(1, steps + 1):
			_add(_last.lerp(at, float(i) / steps))
	else:
		_add(at)
	_last = at


func _add(at: Vector2) -> void:
	var jitter := Vector2(randf_range(-6.0, 6.0), randf_range(-4.0, 4.0))
	_tongues.append([at + jitter, 0.0, randf()])
	_sparks.burst(at, 3, Vector2(40.0, 120.0), Vector2(0.2, 0.45), Vector2.UP, 0.8)


## The dash is over: the trail burns out on its own and frees itself.
func release() -> void:
	_released = true


func _process(delta: float) -> void:
	var i := 0
	while i < _tongues.size():
		var tongue: Array = _tongues[i]
		tongue[1] += delta
		if tongue[1] >= LIFETIME + SCORCH_FADE:
			_tongues.remove_at(i)
			continue
		if tongue[1] >= LIFETIME:
			if tongue[1] - delta < LIFETIME:
				_smoke.burst(tongue[0] + Vector2(0.0, -10.0), 3, Vector2(10.0, 40.0), Vector2(0.5, 0.9), Vector2.UP, 0.6, 0.5)
			i += 1
			continue
		if tongue[1] > LIFETIME - DYING and randf() < delta * 8.0:
			_smoke.emit(tongue[0] + Vector2(randf_range(-6.0, 6.0), -14.0),
				Vector2(randf_range(-8.0, 8.0), randf_range(-40.0, -20.0)), randf_range(0.4, 0.8), 2)
		elif randf() < delta * 2.5:
			_sparks.emit(tongue[0] + Vector2(randf_range(-6.0, 6.0), -20.0),
				Vector2(randf_range(-20.0, 20.0), randf_range(-90.0, -50.0)), randf_range(0.25, 0.5))
		i += 1
	_tick += delta
	if _tick >= TICK:
		_tick -= TICK
		_burn()
	if _released and _tongues.is_empty():
		_smoke.release()
		_sparks.release()
		queue_free()
		return
	queue_redraw()


# Каждый, кто стоит хоть в одном языке, горит раз за тик.
func _burn() -> void:
	if _tongues.is_empty() or damage <= 0.0:
		return
	var burnt: Array[Node] = []
	var world := get_world_2d()
	for tongue: Array in _tongues:
		if tongue[1] >= LIFETIME:
			continue
		for target in NelvarDevourerHits.in_ellipse(world, tongue[0], Vector2(BURN_RADIUS, BURN_RADIUS * 0.7)):
			if burnt.has(target) or not NelvarDevourerHits.is_enemy(target) \
					or NelvarDevourerHits.is_overhead(target):
				continue
			burnt.append(target)
			NelvarDevourerHits.strike(devourer, target, damage, false)


func _draw() -> void:
	var frame_w := SHEET.get_width() / FRAMES
	var frame_h := SHEET.get_height()
	var char_size := Vector2(CHAR.get_size()) * TEXEL
	for tongue: Array in _tongues:
		var fade := clampf((LIFETIME + SCORCH_FADE - tongue[1]) / SCORCH_FADE, 0.0, 1.0)
		var spot := ((tongue[0] as Vector2) / TEXEL).floor() * TEXEL - char_size * 0.5
		draw_texture_rect(CHAR, Rect2(spot, char_size), false, Color(1.0, 1.0, 1.0, 0.85 * fade))
	for tongue: Array in _tongues:
		if tongue[1] >= LIFETIME:
			continue
		var age: float = tongue[1]
		# Гаснущий язык мигает.
		if age > LIFETIME - DYING and int(age * 14.0) % 2 == 1:
			continue
		var frame := int(age * FPS + tongue[2] * FRAMES) % FRAMES
		# Основание языка — нижний край кадра (2 текселя над ним), на сетке текселей.
		var foot := ((tongue[0] as Vector2) / TEXEL).floor() * TEXEL
		var rect := Rect2(foot - Vector2(frame_w * 0.5, frame_h - 2.0) * TEXEL, Vector2(frame_w, frame_h) * TEXEL)
		draw_texture_rect_region(SHEET, rect, Rect2(frame * frame_w, 0, frame_w, frame_h))
