extends Area2D
## The Butterfly's gust from afar (NelvarButterfly, late maps): an arc of wind that runs
## along the ground slower than a walk, in the wings' tones, the whole way in sight. It
## carries a player on the ground it meets off away from the Butterfly (NelvarPlayer.shove,
## ~60) and is spent; a player in the air passes over it. It dies out at the end of its
## way, over the sky, or against a trunk or a rock.
##
## On the Enemies layer, like a Whistler's bubble: an LMB shot breaks it (take_damage), the
## RMB wave turns it back (deflect): in the player's wind colours it runs on faster and
## pushes the enemies it meets instead.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const LAYER_ENEMIES := 8
## Seconds it takes to fade once spent.
const FADE_TIME := 0.18

var direction := Vector2.RIGHT
var speed := 150.0
var max_distance := 330.0
## Half its width across the way it goes, and its depth along it (how near counts as met).
var half_width := 46.0
var depth := 14.0
## The shove a player it meets gets: a push dying down over push_time (≈ push·time/2 far).
var push := 300.0
var push_time := 0.4
## Turned back by a wave: how hard it pushes an enemy, how much faster it runs.
var enemy_push := 320.0
var deflected_speed_scale := 1.6
var ground: NelvarGround
var color := Color(0.66, 0.58, 1.0, 0.9)
var dark_color := Color(0.13, 0.08, 0.34, 0.6)
var wind_color := Color(0.8, 0.93, 1.0, 0.95)

var _travelled := 0.0
var _age := 0.0
var _deflected := false
## 1 while it runs; falls to 0 once spent, then it is freed.
var _fade := 1.0
var _spent := false
var _pushed := {}
var _shape: CollisionShape2D


func _ready() -> void:
	z_index = -1
	collision_layer = LAYER_ENEMIES
	collision_mask = 0
	monitoring = false
	_shape = CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(depth * 2.0, half_width * 2.0)
	_shape.shape = rect
	_shape.rotation = direction.angle()
	add_child(_shape)


## Sent from `origin` (on the ground) along `way`.
func launch(origin: Vector2, way: Vector2) -> void:
	global_position = origin
	if way.length_squared() > 0.0001:
		direction = way.normalized()
	if _shape != null:
		_shape.rotation = direction.angle()


func is_deflected() -> bool:
	return _deflected


func is_spent() -> bool:
	return _spent


func _physics_process(delta: float) -> void:
	_age += delta
	if _spent:
		_fade -= delta / FADE_TIME
		queue_redraw()
		if _fade <= 0.0:
			queue_free()
		return
	var step := direction * speed * delta
	global_position += step
	_travelled += step.length()
	if _travelled >= max_distance or _blocked():
		_spend()
		return
	if _deflected:
		_push_enemies()
	else:
		_meet_player()
	queue_redraw()


## Over the sky or into a trunk or a rock it dies out.
func _blocked() -> bool:
	if ground != null and ground.fall_at(global_position) != NelvarGround.NO_DROP:
		return true
	var query := PhysicsPointQueryParameters2D.new()
	query.position = global_position
	query.collision_mask = 1
	for hit in get_world_2d().direct_space_state.intersect_point(query, 4):
		var body := hit.get("collider") as CollisionObject2D
		if body != null and body.collision_layer & NelvarGround.EDGE_LAYER == 0:
			return true
	return false


func _meets(point: Vector2, radius: float) -> bool:
	var to := point - global_position
	return absf(to.dot(direction)) <= depth + radius \
		and absf(to.dot(direction.orthogonal())) <= half_width + radius * 0.5


func _meet_player() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as NelvarPlayer
	if player == null or player.is_dead() or player.is_airborne():
		return
	if not _meets(player.global_position, NelvarPlayer.BODY_RADIUS):
		return
	player.shove(direction * push, push_time)
	_spend()


func _push_enemies() -> void:
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as NelvarEnemy
		if enemy == null or enemy.is_dead() or enemy.is_airborne() or _pushed.has(enemy):
			continue
		if _meets(enemy.global_position, 12.0):
			_pushed[enemy] = true
			enemy.apply_knockback(direction * enemy_push)


## An LMB shot (or any blow) breaks it.
func take_damage(_amount: float, _from: Vector2 = Vector2.INF) -> void:
	if not _deflected:
		_spend()


## The RMB wave (or a swipe): it turns the way the blow goes, faster, against the enemies.
func deflect(wave_direction: Vector2, _style := &"wind") -> void:
	if _spent or _deflected:
		return
	_deflected = true
	direction = wave_direction.normalized()
	speed *= deflected_speed_scale
	_travelled = 0.0
	set_deferred("collision_layer", 0)
	if _shape != null:
		_shape.rotation = direction.angle()
	queue_redraw()


func _spend() -> void:
	if _spent:
		return
	_spent = true
	set_deferred("collision_layer", 0)


# A curved band of wind, bowed forward, dashes running along it; a dark twin under each
# pixel so it shows on pale grass.
func _draw() -> void:
	var tint := wind_color if _deflected else color
	tint.a *= _fade * clampf(_age / 0.15, 0.3, 1.0)
	var shade := Color(dark_color, dark_color.a * tint.a / maxf(color.a, 0.01))
	var side := direction.orthogonal()
	var steps := ceili(half_width * 2.0 / TEXEL)
	var march := _age * 60.0
	for row in 2:
		for i in steps + 1:
			var t := -1.0 + 2.0 * i / steps
			# Bowed: the middle runs ahead of the ends.
			var at := side * t * half_width + direction * (1.0 - t * t) * 10.0 - direction * row * TEXEL * 2.0
			if row == 1 and fmod(i * TEXEL + march, 18.0) > 9.0:
				continue
			_cell(at + Vector2(0.0, TEXEL), shade)
			_cell(at, tint)


func _cell(at: Vector2, tint: Color) -> void:
	var cell := ((global_position + at) / TEXEL).floor() * TEXEL - global_position
	draw_rect(Rect2(cell, Vector2(TEXEL, TEXEL)), tint)
