class_name NelvarRhinoClod
extends Node2D
## A pebble or an acorn the Rhino Beetle tosses (NelvarRhinoBeetle, DIG → TOSS). While the
## beetle digs, where it will fall shows on the floor: a dark shadow and a pale dashed ring
## (the ring shows in the crowns' shade), following the player (aim()) until it is locked
## (lock(): the ring goes solid). Tossed (launch()), it flies over in an arc, its shadow
## growing; where it lands the player on the ground within its blow loses `damage`, enemies
## `enemy_damage`, puffballs nearby burst. A pebble breaks up; an acorn lies down again (the
## map's NelvarFalling), to be tossed once more. It lives on its own once tossed: the beetle
## may die meanwhile.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const SHADE := Color(0.05, 0.04, 0.02, 0.45)
const DASH_PERIOD := 15.0
const DASH_ON := 9.0
const PEBBLE := Color(0.46, 0.43, 0.38)
const PEBBLE_LIGHT := Color(0.66, 0.62, 0.55)
const PEBBLE_DARK := Color(0.22, 0.2, 0.18)

## The blow's radius (the ring), and its harm.
var radius := 28.0
var damage := 12.0
var enemy_damage := 20.0
var acorn := false
var ring_color := Color(1.0, 0.94, 0.78, 0.9)
var lock_color := Color.WHITE
var dark := Color(0.08, 0.05, 0.02, 0.75)
var thud: AudioStream
## The map's (null in a test): puffballs burst, the acorn lies down again and is drawn.
var puffballs: NelvarPuffballs
var falling: NelvarFalling
## The beetle that tossed it: never hurt by its own clods.
var thrower: Node2D

var target := Vector2.ZERO
var _locked := false
var _flying := false
var _from := Vector2.ZERO
var _time := 0.8
var _height := 140.0
var _age := 0.0
var _landed := false
var _above: Node2D


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	z_index = -1
	_above = Node2D.new()
	_above.z_index = 40
	_above.z_as_relative = false
	_above.draw.connect(_draw_above)
	add_child(_above)
	set_process(false)


## Where it will fall (while the beetle digs and aims).
func aim(point: Vector2) -> void:
	if _locked:
		return
	target = point
	queue_redraw()


func lock() -> void:
	_locked = true
	queue_redraw()


func is_locked() -> bool:
	return _locked


func is_flying() -> bool:
	return _flying


## Tossed from `from`, landing `time` seconds later over an arc `height` high.
func launch(from: Vector2, time: float, height: float) -> void:
	_locked = true
	_flying = true
	_from = from
	_time = maxf(time, 0.05)
	_height = height
	_age = 0.0
	set_process(true)


func _process(delta: float) -> void:
	_age += delta
	if not _landed and _age >= _time:
		_land()
	queue_redraw()
	_above.queue_redraw()
	if _landed:
		queue_free()


func _land() -> void:
	_landed = true
	var player := get_tree().get_first_node_in_group(&"player") as NelvarPlayer
	if player != null and not player.is_dead() and not player.is_airborne() and not player.is_falling() \
			and player.global_position.distance_to(target) < radius + NelvarPlayer.BODY_RADIUS:
		player.take_damage(damage, target)
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if enemy != thrower and enemy.global_position.distance_to(target) < radius + 10.0:
			enemy.take_damage(enemy_damage, target)
	if puffballs != null:
		puffballs.burst_near(target, radius)
	var world := get_parent()
	if acorn:
		if falling != null:
			falling.lay_acorn(target)
		NelvarPixelBurst.spawn(world, target, Color(0.42, 0.34, 0.24), 10, Vector2(50.0, 150.0), 0.7, 80.0, 300.0)
	else:
		NelvarPixelBurst.spawn(world, target, PEBBLE, 8, Vector2(40.0, 130.0), 0.6, 90.0, 320.0)
		NelvarPixelBurst.spawn(world, target, Color(0.42, 0.34, 0.24), 6, Vector2(30.0, 90.0), 0.5, 80.0, 300.0)
	NelvarOneShotSound.play(world, thud, target, -2.0 if acorn else -4.0, randf_range(0.92, 1.08), 0.02)


## The shadow and the ring on the floor.
func _draw() -> void:
	if _landed:
		return
	var grow := clampf(_age / _time, 0.0, 1.0) if _flying else 0.3
	var shadow := Vector2(radius, radius * 0.6) * lerpf(0.35, 1.0, grow)
	_ellipse(target, shadow, Color(SHADE, SHADE.a + (0.2 if _flying and _time - _age < 0.2 else 0.0)))
	var tint := lock_color if _locked else ring_color
	var count := maxi(12, ceili(TAU * radius / TEXEL))
	var cells: Array[Vector2] = []
	for i in count:
		var s := TAU * radius * i / count
		if _locked or fmod(s, DASH_PERIOD) < DASH_ON:
			cells.append(target + Vector2.from_angle(TAU * i / count) * radius)
	for at in cells:
		draw_rect(Rect2(((at / TEXEL).floor() + Vector2(0, 1)) * TEXEL, Vector2(TEXEL, TEXEL)), dark)
	for at in cells:
		draw_rect(Rect2((at / TEXEL).floor() * TEXEL, Vector2(TEXEL, TEXEL)), tint)


## The thing itself in the air, over everything.
func _draw_above() -> void:
	if not _flying or _landed:
		return
	var t := clampf(_age / _time, 0.0, 1.0)
	var at := _from.lerp(target, t) + Vector2(0.0, -_height * 4.0 * t * (1.0 - t))
	at = (at / TEXEL).round() * TEXEL
	if acorn and falling != null and falling.acorn_art() != null:
		var art := falling.acorn_art()
		_above.draw_texture_rect(art.texture, Rect2(at + art.local_rect.position, art.local_rect.size), false)
		return
	var size := 3.0 if radius < 40.0 else 4.0
	_above.draw_rect(Rect2(at - Vector2(size, size - 1.0) * TEXEL * 0.5 - Vector2(TEXEL, 0.0), Vector2(size + 2.0, size) * TEXEL), PEBBLE_DARK)
	_above.draw_rect(Rect2(at - Vector2(size, size) * TEXEL * 0.5, Vector2(size, size) * TEXEL), PEBBLE)
	_above.draw_rect(Rect2(at - Vector2(size, size) * TEXEL * 0.5, Vector2(TEXEL, TEXEL)), PEBBLE_LIGHT)


func _ellipse(center: Vector2, axes: Vector2, tint: Color) -> void:
	var points := PackedVector2Array()
	for i in 18:
		points.append(center + Vector2.from_angle(TAU * i / 18.0) * axes)
	draw_colored_polygon(points, tint)
