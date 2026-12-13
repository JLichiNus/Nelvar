class_name NelvarJellyOrb
extends Area2D
## A gas bubble the Sky Jelly lets go of (NelvarSkyJelly): a warm yellow sphere with a white
## glint and a glow, dropping from the dome to float_height over its shadow, that then flies
## after the player and turns after them (turn_rate) until something kills it: it has no end
## of its own. On the Enemies layer, so every attack of the player's hits it (take_damage);
## a push carries it off. It bursts on a player not protected by flight and hurts them. Its
## jelly's death bursts it.
##
## global_position is its shadow on the ground; the sphere is height() over it, and so is the
## collider (a shot aimed at the sphere lands).

signal burst

const LAYER_ENEMIES := 8

var speed := 130.0
var turn_rate := 2.2
var damage := 12.0
var health := 15.0
var radius := 12.0
var float_height := 22.0
var drop_rate := 170.0
var lit := Color8(255, 230, 150)
var glow := Color(1.0, 0.93, 0.68, 0.35)
var outline := Color8(110, 50, 86)
var shadow_color := Color(0.06, 0.1, 0.16, 0.32)
var texel := 3.0
var pop_stream: AudioStream

var _player: Node2D
var _way := Vector2.DOWN
var _push := Vector2.ZERO
var _height := 0.0
var _age := 0.0
var _flash := 0.0
var _burst := false
var _shape: CollisionShape2D


## Let go `start_height` over `at` (its shadow), flying first along `way`, after `player`.
func launch(at: Vector2, start_height: float, way: Vector2, player: Node2D) -> void:
	global_position = at
	_height = start_height
	_way = way.normalized() if way.length_squared() > 0.0001 else Vector2.DOWN
	_player = player


func _ready() -> void:
	collision_layer = LAYER_ENEMIES
	collision_mask = 0
	monitoring = false
	z_index = 1
	_shape = CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = radius
	_shape.shape = circle
	add_child(_shape)
	_place_shape()


func height() -> float:
	return _height


func is_burst() -> bool:
	return _burst


func _physics_process(delta: float) -> void:
	if _burst:
		return
	_age += delta
	_flash = maxf(_flash - delta, 0.0)
	_height = move_toward(_height, float_height, drop_rate * delta)
	if is_instance_valid(_player) and not _player_dead():
		var want := (_player.global_position - global_position).angle()
		_way = Vector2.from_angle(rotate_toward(_way.angle(), want, turn_rate * delta))
	global_position += (_way * speed + _push) * delta
	_push = _push.move_toward(Vector2.ZERO, 600.0 * delta)
	_place_shape()
	_check_player()
	queue_redraw()


func _player_dead() -> bool:
	return _player.has_method(&"is_dead") and bool(_player.call(&"is_dead"))


## Down at its float height, it bursts on a player within reach and not flying.
func _check_player() -> void:
	if not is_instance_valid(_player) or _player_dead() or _height > float_height + 8.0:
		return
	if _player.has_method(&"is_flight_protected") and bool(_player.call(&"is_flight_protected")):
		return
	if _player.global_position.distance_to(global_position) > radius + NelvarPlayer.BODY_RADIUS:
		return
	if _player.has_method(&"take_damage"):
		_player.call(&"take_damage", damage, global_position)
	pop()


func take_damage(amount: float, _from: Vector2 = Vector2.INF) -> void:
	if _burst or amount <= 0.0:
		return
	health -= amount
	_flash = 0.1
	if health <= 0.0:
		pop()


func apply_knockback(force: Vector2) -> void:
	_push += force * 0.5


## It bursts: a spray of yellow pixels and a pop.
func pop() -> void:
	if _burst:
		return
	_burst = true
	set_deferred("monitorable", false)
	var parent := get_parent()
	var at := global_position + Vector2(0.0, -_height)
	if parent != null:
		NelvarPixelBurst.spawn(parent, at, lit, 10, Vector2(60.0, 160.0), 0.5, 180.0, 200.0)
		NelvarOneShotSound.play(parent, pop_stream, global_position, -2.0, randf_range(0.95, 1.1), 0.0)
	burst.emit()
	queue_free()


func _place_shape() -> void:
	if _shape != null:
		_shape.position = Vector2(0.0, -_height)


func _draw() -> void:
	var grow := clampf(_age / 0.15, 0.0, 1.0)
	var r := radius / texel * lerpf(0.4, 1.0, grow)
	_disc(Vector2.ZERO, Vector2(r * 0.8, r * 0.3), shadow_color)
	var at := (Vector2(0.0, -_height) / texel).round() * texel
	var swell := 1.0 + 0.12 * sin(_age * 8.0)
	_disc(at, Vector2.ONE * (r + 2.0) * swell, glow)
	_disc(at, Vector2.ONE * (r + 1.0), outline)
	_disc(at, Vector2.ONE * r, Color.WHITE if _flash > 0.0 else lit)
	var glint := at + Vector2(-1.0, -1.0) * floorf(r * 0.5) * texel
	draw_rect(Rect2(glint, Vector2(texel, texel)), Color.WHITE)
	draw_rect(Rect2(glint + Vector2(texel, 0.0), Vector2(texel, texel)), Color(1.0, 1.0, 1.0, 0.7))


func _disc(at: Vector2, radii: Vector2, color: Color) -> void:
	var nx := ceili(radii.x)
	var ny := ceili(radii.y)
	for y in range(-ny, ny + 1):
		for x in range(-nx, nx + 1):
			if Vector2(x / maxf(radii.x, 0.01), y / maxf(radii.y, 0.01)).length_squared() <= 1.0:
				draw_rect(Rect2(at + Vector2(x - 0.5, y - 0.5) * texel, Vector2(texel, texel)), color)
