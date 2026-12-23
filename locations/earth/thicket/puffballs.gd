class_name NelvarPuffballs
extends Node
## The puffballs of the giant forest. A puffball bursts from the player's shot or wind wave,
## from a falling acorn, and when the player walks into it; it shrivels, a jet of spores
## shoots from its top and a cloud rises round it (CLOUD_RADIUS): it swells for SWELL
## seconds, then thins out over LINGER. Inside, the player (not in flight) loses
## PLAYER_DAMAGE every NelvarSporeClouds.TICK seconds, enemies ENEMY_DAMAGE; the wind wave
## drives it, the shot blows a hole in it (NelvarSporeClouds: the Mushroom's clouds are the
## same). The skin lies for REGROW seconds, then swells back in SWELL_BACK. A cloud never
## bursts another puffball.

signal burst(puffball: NelvarThicketData.Puffball)
## A falling acorn struck the ground (burst_near()): Тайник's old puffballs burst from it too.
signal shaken(point: Vector2, reach: float)

const STEP := NelvarEarthData.PIXEL
const CLOUD_RADIUS := Vector2(120.0, 170.0)
const SWELL := 0.6
const LINGER := 5.0
const PLAYER_DAMAGE := 3.0
const ENEMY_DAMAGE := 8.0
const REGROW := 20.0
const SWELL_BACK := 3.0
## Walking into one bursts it (faster than this, towards it).
const BUMP_SPEED := 40.0
const POP := preload("res://assets/audio/sfx/puffball_pop.tres")


## One puffball on screen: its collision (low or solid by its size) while whole.
class Ball extends StaticBody2D:
	var spec: NelvarThicketData.Puffball
	var whole: NelvarSpriteArt
	var skin: NelvarSpriteArt
	var hit: Hit
	var layer := 0
	var show_collision := false

	func _draw() -> void:
		var art := whole if spec.whole() else skin
		if spec.regrow > 0.0 and spec.regrow < SWELL_BACK and int(spec.regrow * 6.0) % 2 == 0:
			art = whole
		if art != null and art.texture != null:
			draw_texture_rect(art.texture, art.local_rect, false)
		if show_collision and spec.whole():
			draw_arc(Vector2.ZERO, spec.radius, 0.0, TAU, 24, NelvarObstacle.DEBUG_COLOR, 2.0)


## What the player's shot and wind wave hit.
class Hit extends Area2D:
	var ball: Ball
	var owner_balls: NelvarPuffballs

	func take_damage(_amount: float, _from: Vector2 = Vector2.INF) -> void:
		owner_balls.burst_ball(ball)


var data: NelvarThicketData
var player: NelvarPlayer
## The map's clouds of spores (the puffballs' and the Mushrooms').
var spore_clouds: NelvarSporeClouds
var balls: Array[Ball] = []
## Bursts so far.
var bursts := 0

var _rng := RandomNumberGenerator.new()


## `arts`: [whole, burst] per puffball in data.puffballs order.
func setup(thicket: NelvarThicketData, arts: Array, the_player: NelvarPlayer, parent: Node, clouds: NelvarSporeClouds) -> void:
	data = thicket
	player = the_player
	spore_clouds = clouds
	_rng.seed = ("%d:spores" % thicket.world_seed).hash()
	for i in data.puffballs.size():
		var spec := data.puffballs[i]
		var ball := Ball.new()
		ball.name = "Puffball_%d" % spec.id
		ball.spec = spec
		ball.position = spec.center
		ball.whole = arts[i][0]
		ball.skin = arts[i][1]
		ball.whole.bake()
		ball.skin.bake()
		ball.layer = NelvarObstacle.WORLD_LAYER if spec.solid() else NelvarObstacle.LOW_OBSTACLE_LAYER
		ball.collision_layer = ball.layer
		ball.collision_mask = 0
		var shape := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = spec.radius
		shape.shape = circle
		ball.add_child(shape)
		ball.hit = Hit.new()
		ball.hit.name = "Hit"
		ball.hit.ball = ball
		ball.hit.owner_balls = self
		ball.hit.collision_layer = 8
		ball.hit.collision_mask = 0
		ball.hit.monitoring = false
		var hit_shape := CollisionShape2D.new()
		var hit_circle := CircleShape2D.new()
		hit_circle.radius = spec.radius + 12.0
		hit_shape.shape = hit_circle
		ball.hit.add_child(hit_shape)
		ball.add_child(ball.hit)
		parent.add_child(ball)
		balls.append(ball)


## Bursts the whole puffballs within `reach` of the point (a falling acorn).
func burst_near(point: Vector2, reach: float) -> void:
	shaken.emit(point, reach)
	for ball in balls:
		if ball.spec.whole() and point.distance_to(ball.spec.center) < reach + ball.spec.radius:
			burst_ball(ball)


func burst_ball(ball: Ball) -> void:
	var spec := ball.spec
	if not spec.whole():
		return
	spec.regrow = REGROW + SWELL_BACK
	bursts += 1
	NelvarOneShotSound.play(ball, POP, spec.center, -3.0)
	ball.set_deferred("collision_layer", 0)
	ball.hit.set_deferred("collision_layer", 0)
	ball.queue_redraw()
	if spore_clouds != null:
		# The jet from the top, then the cloud swelling round it.
		spore_clouds.add(spec.center + Vector2(0.0, -spec.radius * 0.6), _rng.randf_range(CLOUD_RADIUS.x, CLOUD_RADIUS.y),
			LINGER, PLAYER_DAMAGE, ENEMY_DAMAGE, SWELL)
		spore_clouds.jet(spec.center + Vector2(0.0, -spec.radius * 1.8))
	burst.emit(spec)


func step(delta: float) -> void:
	_bump()
	for ball in balls:
		var spec := ball.spec
		if spec.regrow <= 0.0:
			continue
		var was := spec.regrow
		spec.regrow = maxf(0.0, spec.regrow - delta)
		if spec.regrow < SWELL_BACK or spec.regrow == 0.0:
			ball.queue_redraw()
		if spec.regrow == 0.0 and was > 0.0:
			ball.set_deferred("collision_layer", ball.layer)
			ball.hit.set_deferred("collision_layer", 8)


## The player walking into a puffball bursts it.
func _bump() -> void:
	if not is_instance_valid(player) or player.is_airborne() or player.is_falling():
		return
	var speed := player.velocity.length()
	if speed < BUMP_SPEED:
		return
	for ball in balls:
		var spec := ball.spec
		if not spec.whole():
			continue
		var offset := spec.center - player.global_position
		if offset.length() < spec.radius + NelvarPlayer.BODY_RADIUS + 4.0 and player.velocity.dot(offset) > 0.0:
			burst_ball(ball)


func set_debug(shown: bool) -> void:
	for ball in balls:
		ball.show_collision = shown
		ball.queue_redraw()
