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
const APPEAR_TIME := 0.15
const FADE_TIME := 0.3
const DARK := Color("0d6b66")
const BASE := Color("1bc4b9")
const LIGHT := Color("8ff0e6")
const WHITE := Color("f2fffd")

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


# A funnel of three turning rings, wider at the top, a few motes flying round it and a
# faint shadow at its foot; it grows in and thins out as it blows itself out.
func _draw() -> void:
	var alpha := clampf(_age / APPEAR_TIME, 0.0, 1.0)
	if is_fading():
		alpha *= _fade_left / FADE_TIME
	if alpha <= 0.0:
		return
	var spin := _age * 9.0
	for x in range(-4, 5):
		_cell(x, 0.0, Color(0.0, 0.0, 0.0, 0.14 * alpha))
	var rings := [[0.0, 2.5, DARK], [-3.0, 3.5, BASE], [-6.0, 4.5, BASE], [-9.0, 5.5, LIGHT]]
	for ring: Array in rings:
		var height: float = ring[0]
		var r: float = ring[1]
		var tint: Color = ring[2]
		var cells := ceili(r * 4.0)
		for i in cells:
			var a := TAU * i / cells + spin * (1.0 + height * -0.05)
			# The back half dimmer, a gap in each ring that turns with it.
			var front := sin(a) > 0.0
			if fposmod(a, TAU) < 1.1:
				continue
			var color := tint if front else Color(DARK, 0.8)
			_cell(cos(a) * r, height + sin(a) * r * 0.35, Color(color, color.a * alpha))
	for m in 4:
		var a := spin * 0.7 + TAU * m / 4.0
		var lift := -2.0 - fposmod(_age * 6.0 + m * 2.5, 9.0)
		_cell(cos(a) * 6.5, lift + sin(a) * 2.0, Color(WHITE, alpha * 0.9))
