class_name NelvarJellyTentacle
extends NelvarEnemy
## A tentacle torn off the Sky Jelly's cracked dome (NelvarSkyJelly, phase 2): a pink rope ~40
## art pixels long that crawls on the grass in waves after the player and keeps keep_range off
## them. Now and then it rears its end (RISE: a strip on the ground toward the player,
## NelvarJellyLashMark, locking before the blow) and lashes along it (LASH): the player on the
## ground on the strip is hurt, and the enemies on foot.
##
## It is part of the mini-boss: its health grows with the map's number like an enemy's, but
## the spawner does not count it (head_count() 0) and its death is no kill. It walks: the
## brinks stop it, a push carries it over (knockback_scale) and it falls into the sky (fall()).
## A push breaks off its rearing; compression holds it. Touching it is safe.

enum State { CRAWL, RISE, LASH, REST }

@export_category("Tentacle")
@export var base_health: float = 90.0
@export var health_growth: float = 0.35
@export var crawl_speed: float = 120.0
@export var keep_range := Vector2(100.0, 140.0)
@export var lash_range: float = 170.0
@export var lash_cooldown := Vector2(1.6, 2.4)
@export var rise_time: float = 0.6
@export var lash_lock: float = 0.2
@export var lash_length: float = 140.0
@export var lash_width: float = 30.0
@export var lash_damage: float = 10.0
@export var lash_enemy_damage: float = 10.0
@export var rest_time: float = 0.5
@export var length: float = 120.0
## A push faster than this carries it past the brinks.
@export var fling_speed: float = 150.0

@export_category("Visual")
@export var flesh_color := Color8(236, 170, 200)
@export var tip_color := Color8(255, 214, 232)
@export var outline_color := Color8(110, 50, 86)
@export var shadow_color := Color(0.06, 0.1, 0.16, 0.3)
@export var mark_color := Color(1.0, 0.8, 0.92, 0.9)
@export var mark_lock_color := Color(1.0, 1.0, 1.0, 1.0)
@export var mark_dark := Color(0.2, 0.04, 0.12, 0.75)

@export_category("Sound")
@export var crawl_stream: AudioStream
@export var lash_stream: AudioStream

## The map's number in the run (its health grows with it), from 1; 0: 1.
var location_number := 0

var _state := State.CRAWL
var _state_time := 0.0
var _state_length := 0.0
var _move := Vector2.ZERO
var _facing := Vector2.RIGHT
var _cooldown_left := 1.0
var _anim_time := 0.0
var _crawl_left := 0.0
var _way := Vector2.RIGHT
var _mark: NelvarJellyLashMark
var _body: Body

@onready var shadow_sprite: Sprite2D = $Shadow/Sprite


## Its body: a rope from its tail to its head, crawling in waves, its head reared to lash.
class Body extends Node2D:
	var length := 120.0
	var facing := Vector2.RIGHT
	var time := 0.0
	var rise := 0.0
	var lie := Vector2.INF
	var flesh := Color.PINK
	var tip := Color.WHITE
	var outline := Color.BLACK
	const TEXEL := NelvarPixelArt.FIGURE_TEXEL

	func points() -> PackedVector2Array:
		var out := PackedVector2Array()
		var steps := int(length / TEXEL)
		var across := facing.orthogonal()
		for i in steps + 1:
			var t := float(i) / steps
			var at := facing * (t - 0.4) * length + across * sin(t * TAU * 1.5 - time * 8.0) * 6.0 * (1.0 - rise)
			at.y -= t * t * rise * 60.0
			if lie.is_finite():
				at = lie * t
			out.append(at)
		return out

	func _draw() -> void:
		var pts := points()
		var n := pts.size()
		for pass_ in 2:
			for i in n:
				var t := float(i) / maxf(n - 1, 1)
				var thick := 1 if t > 0.75 else 2
				if pass_ == 0:
					thick += 2
				var cell := (pts[i] / TEXEL).floor() * TEXEL - Vector2.ONE * floorf(thick * 0.5) * TEXEL
				draw_rect(Rect2(cell, Vector2.ONE * TEXEL * thick), outline if pass_ == 0 else flesh.lerp(tip, t))


func _ready() -> void:
	var number := maxi(location_number, 1)
	max_health = base_health * (1.0 + health_growth * (number - 1))
	super()
	_facing = Vector2.from_angle(randf() * TAU)
	_cooldown_left = randf_range(lash_cooldown.x, lash_cooldown.y) * 0.6
	shadow_sprite.texture = NelvarEnemyArt.texture("tentacle_shadow|%s" % shadow_color,
		NelvarEnemyArt.shadow.bind(Vector2(14.0, 5.0), shadow_color))
	shadow_sprite.scale = Vector2.ONE * NelvarPixelArt.FIGURE_TEXEL
	_body = Body.new()
	_body.length = length
	_body.flesh = flesh_color
	_body.tip = tip_color
	_body.outline = outline_color
	visual.add_child(_body)
	_mark = NelvarJellyLashMark.new()
	_mark.setup(self)
	_mark.width = lash_width
	add_child(_mark)
	_enter(State.CRAWL)


## Not one of the spawner's.
func head_count() -> int:
	return 0


func state() -> State:
	return _state


func lash_mark() -> NelvarJellyLashMark:
	return _mark


## Part of the mini-boss: its death is no kill.
func _count_kill() -> void:
	pass


func _enter(to: State, time: float = 0.0) -> void:
	_state = to
	_state_time = time
	_state_length = time


func _progress() -> float:
	return clampf(1.0 - _state_time / maxf(_state_length, 0.001), 0.0, 1.0)


func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_seek_player()
	_cooldown_left -= delta
	if _hold_left > 0.0:
		_move = Vector2.ZERO
		_count_hold(delta)
	else:
		_state_time -= delta
		match _state:
			State.CRAWL:
				_update_crawl(delta)
			State.RISE:
				_move = Vector2.ZERO
				var locked := _state_time <= lash_lock
				if not locked and _player_alive():
					var want := (_player.global_position - global_position).angle()
					_way = Vector2.from_angle(rotate_toward(_way.angle(), want, 2.0 * delta))
				_mark.aim(global_position, _way, lash_length, _progress(), locked)
				if _state_time <= 0.0:
					_lash()
			State.LASH, State.REST:
				_move = Vector2.ZERO
				if _state_time <= 0.0:
					if _state == State.LASH:
						_enter(State.REST, rest_time)
					else:
						_mark.clear()
						_enter(State.CRAWL)
	# The brinks stop it, unless a push flings it over them.
	if _knockback_velocity.length() > fling_speed:
		collision_mask &= ~NelvarGround.EDGE_LAYER
	else:
		collision_mask |= NelvarGround.EDGE_LAYER
	velocity = _move + _knockback_velocity
	move_and_slide()
	_settle_knockback(delta)


func _update_crawl(delta: float) -> void:
	if not _player_alive():
		_move = _move.move_toward(Vector2.ZERO, 600.0 * delta)
		return
	var rel := _player.global_position - global_position
	var distance := rel.length()
	var want := Vector2.ZERO
	if distance > keep_range.y:
		want = rel / maxf(distance, 0.01) * crawl_speed
	elif distance < keep_range.x:
		want = -rel / maxf(distance, 0.01) * crawl_speed * 0.6
	_move = _move.move_toward(want, 600.0 * delta)
	if _move.length() > 10.0:
		_facing = _facing.slerp(_move.normalized(), minf(1.0, delta * 6.0))
	if _cooldown_left <= 0.0 and distance < lash_range:
		_way = rel.normalized() if distance > 0.01 else _facing
		_move = Vector2.ZERO
		_enter(State.RISE, rise_time)
		_mark.aim(global_position, _way, lash_length, 0.0, false)


func _lash() -> void:
	_mark.strike()
	NelvarOneShotSound.play(get_parent(), lash_stream, global_position, -3.0, randf_range(0.95, 1.1), 0.0)
	var player := _player as NelvarPlayer
	if _player_alive() and player != null and not player.is_airborne() and not player.is_falling() \
			and _mark.covers(player.global_position, NelvarPlayer.BODY_RADIUS):
		player.take_damage(lash_damage, global_position)
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if enemy != self and not enemy is NelvarJellyTentacle and not enemy is NelvarMiniBoss \
				and _mark.covers(enemy.global_position, 12.0):
			enemy.take_damage(lash_enemy_damage, global_position)
	_cooldown_left = randf_range(lash_cooldown.x, lash_cooldown.y)
	_enter(State.LASH, 0.15)


func _on_knockback() -> void:
	if _state == State.RISE:
		_mark.clear()
		_cooldown_left = randf_range(lash_cooldown.x, lash_cooldown.y)
		_enter(State.CRAWL)


func _on_hold() -> void:
	if _state == State.RISE:
		_mark.clear()
		_cooldown_left = randf_range(lash_cooldown.x, lash_cooldown.y)
		_enter(State.CRAWL)


func _on_hurt() -> void:
	_kick(Vector2(0.12, -0.12))


func _process(delta: float) -> void:
	if is_dead():
		return
	_anim_time += delta
	_spring(delta, 160.0, 10.0)
	_body.time = _anim_time
	_body.facing = _way if _state != State.CRAWL else _facing
	_body.rise = _progress() if _state == State.RISE else 0.0
	_body.lie = _way * (lash_length * 0.9) if _state == State.LASH or _state == State.REST else Vector2.INF
	_body.queue_redraw()
	visual.scale = (Vector2.ONE + _pulse) * _appear
	if _state == State.CRAWL and _move.length() > 20.0:
		_crawl_left -= delta
		if _crawl_left <= 0.0:
			_crawl_left = 0.5
			NelvarOneShotSound.play(get_parent(), crawl_stream, global_position, -14.0, randf_range(0.9, 1.1), 0.1)


func _break_off() -> void:
	_mark.clear()


## It shrivels and is gone; over the sky it drops into the clouds.
func _on_death() -> void:
	_move = Vector2.ZERO
	var tween := create_tween().set_parallel(true)
	tween.tween_property(visual, "scale", Vector2(0.3, 0.3), death_duration)
	tween.tween_property(self, "modulate:a", 0.0, death_duration)
	if ground != null and not ground.is_walkable(global_position):
		tween.tween_property(visual, "position:y", 90.0, death_duration)
	tween.chain().tween_callback(queue_free)
