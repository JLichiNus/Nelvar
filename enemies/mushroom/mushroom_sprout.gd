class_name NelvarMushroomSprout
extends Node2D
## A spore the Mushroom shoots (NelvarMushroom, AIM → a volley), then the little toadstool
## it grows into. From the shot on, where it will fall shows on the floor: a pale dashed ring
## the size of its cloud (it shows in the crowns' shade). It flies over in an arc for
## `flight_time`, out of reach of anything; down, it grows out of the ground in `grow_time`
## and pops `fuse` seconds after it fell. For the last `warn` of them it swells and quivers, the ring goes
## solid and flashes just before it pops into a small cloud of spores (NelvarSporeClouds:
## the puffballs' clouds, the wave drives it, it hurts enemies too). A spot is left that fades.
##
## It pops at once when hit (the shot or the wave: its Hit on the Enemies layer), when the
## player walks into it on foot or an enemy on the ground steps on it. A cloud does not pop
## it, nor a flight over it. It lives on its own: the Mushroom may die meanwhile.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const PIXEL := NelvarPixelArt.PIXEL
const DASH_PERIOD := 15.0
const DASH_ON := 9.0
const SHADE := Color(0.05, 0.04, 0.02, 0.45)
const SPOT := Color(0.16, 0.13, 0.06, 0.55)
const SPOT_TIME := 2.0
## The player walking into it pops it: faster than this, towards it.
const BUMP_SPEED := 40.0
## Its Hit (what the shot and the wave find), on the Enemies layer.
const HIT_RADIUS := 16.0
const ENEMIES_LAYER := 8

enum Phase { FLYING, GROWING, WAITING, SPOT }

## What the shot and the wave hit: pops it.
class Hit extends Area2D:
	var sprout: NelvarMushroomSprout

	func take_damage(_amount: float, _from: Vector2 = Vector2.INF) -> void:
		sprout.pop()


var flight_time := 0.8
var arc_height := 90.0
var grow_time := 0.3
## Seconds from its fall to its pop, set before launch() (the Mushroom draws it from its range).
var fuse := 2.5
var warn := 0.6
## The cloud it pops into.
var cloud_radius := 56.0
var cloud_swell := 0.3
var cloud_linger := 1.5
var player_damage := 4.0
var enemy_damage := 8.0
## Feet this close to it (beyond the body) pop it.
var step_reach := 10.0
var spore_clouds: NelvarSporeClouds
var swell_stream: AudioStream
var pop_stream: AudioStream
var ring_color := Color(1.0, 0.94, 0.78, 0.9)
var lock_color := Color.WHITE
var dark := Color(0.08, 0.05, 0.02, 0.75)

var phase := Phase.FLYING
var _from := Vector2.ZERO
## Seconds in this phase.
var _age := 0.0
## Seconds since it fell.
var _down := 0.0
var _hissed := false
var _hit: Hit
var _ring: Node2D
var _above: Node2D


func _ready() -> void:
	_ring = Node2D.new()
	_ring.z_index = -1
	_ring.draw.connect(_draw_ring)
	add_child(_ring)
	_above = Node2D.new()
	_above.z_index = 40
	_above.z_as_relative = false
	_above.draw.connect(_draw_above)
	add_child(_above)
	_hit = Hit.new()
	_hit.name = "Hit"
	_hit.sprout = self
	_hit.collision_layer = 0
	_hit.collision_mask = 0
	_hit.monitoring = false
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = HIT_RADIUS
	shape.shape = circle
	_hit.add_child(shape)
	add_child(_hit)


## Shot from `from` (world) to fall where it stands (its position, on the pixel grid).
func launch(from: Vector2) -> void:
	_from = from
	_age = 0.0
	phase = Phase.FLYING


## Down and not popped yet: the Mushroom counts these.
func is_live() -> bool:
	return phase != Phase.SPOT


## On the ground (growing or waiting), not popped.
func is_planted() -> bool:
	return phase == Phase.GROWING or phase == Phase.WAITING


## Seconds left till it pops on its own (INF in flight, 0 once popped).
func time_left() -> float:
	match phase:
		Phase.FLYING:
			return INF
		Phase.GROWING, Phase.WAITING:
			return maxf(fuse - _down, 0.0)
	return 0.0


## Its cloud now (a hit, a step); nothing in flight or once popped.
func pop() -> void:
	if not is_planted():
		return
	phase = Phase.SPOT
	_age = 0.0
	_hit.set_deferred("collision_layer", 0)
	if spore_clouds != null:
		spore_clouds.add(global_position + Vector2(0.0, -PIXEL), cloud_radius, cloud_linger, player_damage,
			enemy_damage, cloud_swell)
		spore_clouds.jet(global_position + Vector2(0.0, -PIXEL * 3.0), 3, 0.5)
	NelvarOneShotSound.play(get_parent(), pop_stream, global_position, -4.0, randf_range(0.94, 1.08), 0.02)
	_redraw()


func _physics_process(delta: float) -> void:
	_age += delta
	if is_planted():
		_down += delta
	match phase:
		Phase.FLYING:
			if _age >= flight_time:
				_land()
		Phase.GROWING, Phase.WAITING:
			if phase == Phase.GROWING and _age >= grow_time:
				phase = Phase.WAITING
				_age = 0.0
			if not _hissed and _swelling():
				_hissed = true
				NelvarOneShotSound.play(get_parent(), swell_stream, global_position, -8.0, randf_range(0.95, 1.05), 0.0)
			if _down >= fuse:
				pop()
			else:
				_step_on()
		Phase.SPOT:
			if _age >= SPOT_TIME:
				queue_free()
	_redraw()


## The last `warn` before it pops: swollen, the ring solid.
func _swelling() -> bool:
	return is_planted() and fuse - _down <= warn


func _land() -> void:
	phase = Phase.GROWING
	_age = 0.0
	_down = 0.0
	_hit.set_deferred("collision_layer", ENEMIES_LAYER)
	NelvarPixelBurst.spawn(get_parent(), global_position, Color(0.42, 0.34, 0.24), 5, Vector2(30.0, 80.0), 0.4, 80.0, 300.0)


## The player walking into it on foot, an enemy on the ground at it: it pops.
func _step_on() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as NelvarPlayer
	if player != null and not player.is_dead() and not player.is_airborne() and not player.is_falling():
		var offset := global_position - player.global_position
		if offset.length() < step_reach + NelvarPlayer.BODY_RADIUS and player.velocity.length() > BUMP_SPEED \
				and player.velocity.dot(offset) > 0.0:
			pop()
			return
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if not enemy.is_in_group(&"spore_proof") and enemy.global_position.distance_to(global_position) < step_reach + 12.0:
			pop()
			return


func _redraw() -> void:
	queue_redraw()
	_ring.queue_redraw()
	_above.queue_redraw()


## The toadstool, or the spot it left.
func _draw() -> void:
	match phase:
		Phase.FLYING:
			return
		Phase.SPOT:
			var fade := 1.0 - clampf(_age / SPOT_TIME, 0.0, 1.0)
			draw_rect(Rect2(Vector2(-2.0, -1.0) * PIXEL, Vector2(4.0, 2.0) * PIXEL), Color(SPOT, SPOT.a * fade))
			draw_rect(Rect2(Vector2(-1.0, -2.0) * PIXEL, Vector2(2.0, 1.0) * PIXEL), Color(SPOT, SPOT.a * fade * 0.7))
			return
	var frame := NelvarMushroomArt.FULL
	var shake := 0.0
	if phase == Phase.GROWING:
		frame = mini(int(_age / maxf(grow_time, 0.01) * NelvarMushroomArt.GROW_FRAMES), NelvarMushroomArt.GROW_FRAMES - 1)
	elif _swelling():
		frame = NelvarMushroomArt.SWOLLEN
		shake = 1.0 if int(_age * 24.0) % 2 == 0 else -1.0
	var texture := NelvarMushroomArt.sprout(frame)
	# The foot pixel stands just right of the origin: the art keeps to the pixel grid.
	var foot := Vector2(NelvarMushroomArt.FOOT) + Vector2(0.0, 1.0)
	var tint := Color.WHITE
	if is_planted() and fuse - _down <= 0.15:
		tint = Color(1.8, 1.8, 1.6)
	draw_texture_rect(texture, Rect2((Vector2(shake, 0.0) - foot) * PIXEL, Vector2(texture.get_size()) * PIXEL), false, tint)


## The shadow while it flies and the ring of its cloud on the floor.
func _draw_ring() -> void:
	if phase == Phase.SPOT:
		return
	var solid := _swelling()
	if phase == Phase.FLYING:
		var grow := clampf(_age / flight_time, 0.0, 1.0)
		var shadow := Vector2(10.0, 6.0) * lerpf(0.35, 1.0, grow)
		_ellipse(_ring, Vector2.ZERO, shadow, SHADE)
	var flash := is_planted() and fuse - _down <= 0.15
	var tint := lock_color if solid else ring_color
	if flash:
		tint = Color(1.0, 1.0, 0.7)
	var radius := cloud_radius
	var count := maxi(12, ceili(TAU * radius / TEXEL))
	var cells: Array[Vector2] = []
	for i in count:
		var s := TAU * radius * i / count
		if solid or fmod(s, DASH_PERIOD) < DASH_ON:
			cells.append(global_position + Vector2.from_angle(TAU * i / count) * radius)
	for at in cells:
		_ring.draw_rect(Rect2(((at / TEXEL).floor() + Vector2(0, 1)) * TEXEL - global_position, Vector2(TEXEL, TEXEL)), dark)
	for at in cells:
		_ring.draw_rect(Rect2((at / TEXEL).floor() * TEXEL - global_position, Vector2(TEXEL, TEXEL)), tint)


## The spore in the air, over everything.
func _draw_above() -> void:
	if phase != Phase.FLYING:
		return
	var t := clampf(_age / flight_time, 0.0, 1.0)
	var at := _from.lerp(global_position, t) + Vector2(0.0, -arc_height * 4.0 * t * (1.0 - t))
	at = (at / PIXEL).round() * PIXEL - global_position
	var texture := NelvarMushroomArt.spore()
	_above.draw_texture_rect(texture, Rect2(at - Vector2(texture.get_size()) * PIXEL * 0.5, Vector2(texture.get_size()) * PIXEL), false)


func _ellipse(on: CanvasItem, center: Vector2, axes: Vector2, tint: Color) -> void:
	var points := PackedVector2Array()
	for i in 18:
		points.append(center + Vector2.from_angle(TAU * i / 18.0) * axes)
	on.draw_colored_polygon(points, tint)
