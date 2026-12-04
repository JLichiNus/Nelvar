class_name NelvarHopperGust
extends Area2D
## A little gust an air hopper's landing raised (NelvarGustLanding). An Area2D on the
## Enemies layer (8), not in the "enemies" group, like the Whistler's bubble: compression
## and the spawner leave it alone.
##
## - It wanders slowly for `life` seconds, turning back at the brink of an island
##   (ground.is_walkable), and blows itself out in FADE_TIME.
## - A player on foot it touches is hurt (invulnerability keeps it from repeating); in
##   flight it does not reach them. It never pushes the player: on Air the pusher is the
##   Butterfly.
## - An LMB shot passes through and is turned 25..40° to a random side, once per gust
##   (bend_shot(), asked by NelvarWindProjectile).
## - The RMB wave blows it along (apply_knockback): while it goes faster than
##   hurt_speed, every enemy it runs into takes enemy_damage and is thrown along, once
##   per push.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const APPEAR_TIME := 0.3
const FADE_TIME := 0.4
const DARK := Color("2f6f9e")
const BASE := Color("74bdec")
const LIGHT := Color("bfe6ff")
const WHITE := Color("f6fcff")
## The funnel, in texels: its height, its width at the foot and at the top.
const HEIGHT := 28.0
const FOOT := 2.5
const TOP := 13.0
## The dust skirt round its foot, in texels.
const SKIRT := 15.0

@export var life: float = 3.5
@export var speed: float = 40.0
## How fast its way may bend while it wanders, radians per second.
@export var turn_rate: float = 1.6
@export var player_damage: float = 6.0
@export var enemy_damage: float = 10.0
@export var enemy_push: float = 300.0
@export var push_friction: float = 600.0
@export var hurt_speed: float = 150.0
@export var bend_min_degrees: float = 25.0
@export var bend_max_degrees: float = 40.0

## The map's ground (from the hopper); null — open ground everywhere.
var ground: NelvarGround
var _age := 0.0
var _heading := 0.0
var _turn := 0.0
var _push := Vector2.ZERO
## Enemies hurt by this push, shots bent by this gust (instance ids).
var _pushed_hit := {}
var _bent := {}
var _fade_left := -1.0


func _ready() -> void:
	_heading = randf() * TAU


## Off: blowing itself out (no harm done any more).
func is_fading() -> bool:
	return _fade_left >= 0.0


func apply_knockback(force: Vector2) -> void:
	if is_fading():
		return
	_push = force
	_pushed_hit.clear()


## An LMB shot passes through: it turns to one side, once per gust.
func bend_shot(shot: Node) -> void:
	var id := shot.get_instance_id()
	if _bent.has(id) or is_fading() or not shot.has_method("turn"):
		return
	_bent[id] = true
	var angle := deg_to_rad(randf_range(bend_min_degrees, bend_max_degrees))
	shot.call("turn", angle if randf() < 0.5 else -angle)


func _physics_process(delta: float) -> void:
	_age += delta
	if is_fading():
		_fade_left -= delta
		if _fade_left <= 0.0:
			queue_free()
		return
	if _age >= life:
		_fade_left = FADE_TIME
		return
	_turn = lerpf(_turn, randf_range(-turn_rate, turn_rate), clampf(delta * 2.0, 0.0, 1.0))
	_heading += _turn * delta
	var motion := Vector2.from_angle(_heading) * speed + _push
	var next := global_position + motion * delta
	if ground != null and not ground.is_walkable(next):
		if _push.length() > hurt_speed:
			# Blown off the island: it scatters over the clouds.
			global_position = next
			_fade_left = FADE_TIME
			return
		_heading += PI
		_push = Vector2.ZERO
	else:
		global_position = next
	var pushed := _push.length() > hurt_speed
	_push = _push.move_toward(Vector2.ZERO, push_friction * delta)
	for body in get_overlapping_bodies():
		if body.is_in_group(&"player"):
			_touch_player(body)
		elif pushed and body.is_in_group(&"enemies") and body.has_method("take_damage"):
			_hit_enemy(body)


func _touch_player(body: Node) -> void:
	if body.has_method("is_flight_protected") and body.call("is_flight_protected"):
		return
	if body.has_method("take_damage"):
		body.call("take_damage", player_damage, global_position)


func _hit_enemy(body: Node) -> void:
	var id := body.get_instance_id()
	if _pushed_hit.has(id):
		return
	_pushed_hit[id] = true
	body.call("take_damage", enemy_damage)
	if body.has_method("apply_knockback"):
		body.call("apply_knockback", _push.normalized() * enemy_push)


func _process(_delta: float) -> void:
	queue_redraw()


func _cell(x: float, y: float, tint: Color) -> void:
	draw_rect(Rect2(Vector2(floorf(x), floorf(y)) * TEXEL, Vector2.ONE * TEXEL), tint)


## Half width of the funnel `h` texels up (0..HEIGHT): narrow at the foot, flaring up top.
func _funnel_radius(h: float) -> float:
	return FOOT + pow(h / HEIGHT, 1.7) * (TOP - FOOT)


## How far the funnel leans aside `h` texels up: the top sways, the foot stays.
func _sway(h: float) -> float:
	var t := h / HEIGHT
	return sin(_age * 1.9 + t * 2.4) * t * t * 3.5


# A twisting funnel: three bands of wind winding up it (the back half dim, drawn
# first), a skirt of dust swirling round its foot, bits of debris spun up along it and
# a few streaks of wind circling outside. It rises out of the ground as it appears and
# thins out as it blows itself out.
func _draw() -> void:
	var alpha := clampf(_age / APPEAR_TIME, 0.0, 1.0)
	var rise := alpha
	if is_fading():
		alpha *= _fade_left / FADE_TIME
	if alpha <= 0.0:
		return
	var spin := _age * 8.0
	var top := HEIGHT * (0.35 + 0.65 * rise)
	# Shadow.
	for y in range(-3, 4):
		var half := ceili(SKIRT * 0.8 * sqrt(1.0 - (y / 3.5) * (y / 3.5)))
		for x in range(-half, half + 1):
			_cell(x, y, Color(0.0, 0.0, 0.0, 0.12 * alpha))
	_draw_skirt(spin, alpha, false)
	var h := 0.0
	while h <= top:
		_draw_band_row(h, spin, alpha, false)
		h += 1.0
	h = 0.0
	while h <= top:
		_draw_body_row(h, alpha)
		h += 1.0
	h = 0.0
	while h <= top:
		_draw_band_row(h, spin, alpha, true)
		h += 1.0
	_draw_skirt(spin, alpha, true)
	_draw_debris(spin, alpha, top)
	_draw_streaks(spin, alpha, top)


# The funnel's misty body: a pale haze across the row, so its outline reads.
func _draw_body_row(h: float, alpha: float) -> void:
	var r := _funnel_radius(h)
	var cx := _sway(h)
	var fade := clampf((HEIGHT - h) / 6.0, 0.35, 1.0)
	var tint := Color(LIGHT, 0.3 * alpha * fade)
	for x in range(floori(cx - r), ceili(cx + r)):
		_cell(x, -h, tint)


# One row of the funnel: cells round an ellipse, only those on the three bands that wind
# up it, so the funnel looks twisted rather than ringed.
func _draw_band_row(h: float, spin: float, alpha: float, front: bool) -> void:
	var r := _funnel_radius(h)
	var cx := _sway(h)
	var cells := ceili(r * 4.0) + 4
	var turn := spin * (1.25 - 0.5 * h / HEIGHT)
	for i in cells:
		var a := TAU * i / cells + turn
		if (sin(a) > 0.0) != front:
			continue
		var band := fposmod(a / TAU * 3.0 - h * 0.09, 1.0)
		if band > 0.6:
			continue
		var tint: Color
		if not front:
			tint = Color(BASE, 0.6)
		elif band < 0.12:
			tint = WHITE
		elif band < 0.32:
			tint = LIGHT
		else:
			tint = BASE
		# The top rows fade into the air.
		var fade := clampf((HEIGHT - h) / 6.0, 0.35, 1.0)
		_cell(cx + cos(a) * r, -h + sin(a) * r * 0.3, Color(tint, tint.a * alpha * fade))


# Dust whirled round the foot: broken arcs at a few distances, turning fast; the back
# half under the funnel, the front half over it.
func _draw_skirt(spin: float, alpha: float, front: bool) -> void:
	for ring in 4:
		var r := lerpf(FOOT + 3.0, SKIRT, ring / 3.0)
		var cells := ceili(r * 3.0)
		var turn := spin * (1.6 - ring * 0.25) + ring * 1.3
		for i in cells:
			var a := TAU * i / cells + turn
			if (sin(a) > 0.0) != front:
				continue
			if fposmod(a * 2.0 + ring, TAU) > 2.6:
				continue
			var tint := LIGHT if ring < 2 else BASE
			var fade := (1.0 - ring * 0.2) * (0.55 if not front else 0.85)
			_cell(cos(a) * r, sin(a) * r * 0.32 - 0.5, Color(tint, alpha * fade))


# Bits of debris that spiral up the funnel, each with a fainter trail behind it.
func _draw_debris(spin: float, alpha: float, top: float) -> void:
	for m in 7:
		var h := fposmod(_age * 11.0 + m * 4.3, top)
		var r := _funnel_radius(h) + 1.5
		var a := spin * 1.1 + m * 2.4 + h * 0.15
		var at := Vector2(_sway(h) + cos(a) * r, -h + sin(a) * r * 0.3)
		var back := Vector2(_sway(h) + cos(a - 0.35) * r, -h + 0.8 + sin(a - 0.35) * r * 0.3)
		var fade := clampf((top - h) / 5.0, 0.0, 1.0) * alpha
		_cell(back.x, back.y, Color(LIGHT, 0.5 * fade))
		_cell(at.x, at.y, Color(WHITE if m % 2 == 0 else LIGHT, 0.95 * fade))


# Streaks of wind circling outside the funnel at a few heights.
func _draw_streaks(spin: float, alpha: float, top: float) -> void:
	for k in 3:
		var h := top * (0.3 + 0.25 * k)
		var r := _funnel_radius(h) + 4.0
		var head := spin * 0.9 + k * TAU / 3.0
		for s in 6:
			var a := head - s * 0.12
			if sin(a) < -0.2:
				continue
			_cell(_sway(h) + cos(a) * r, -h + sin(a) * r * 0.3,
				Color(WHITE, alpha * 0.8 * (1.0 - s / 6.0)))
