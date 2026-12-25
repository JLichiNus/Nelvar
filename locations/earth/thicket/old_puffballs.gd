class_name NelvarOldPuffballs
extends Node
## The old puffballs of the giant forest's Тайник (NelvarThicketData.Cache.puffs, GDD §3.9):
## grey, wrinkled, bigger than the forest's own. A popped one lets out a cloud of spores like
## a puffball's (it hurts as one: NelvarSporeClouds), and CHAIN_DELAY later its cloud pops
## every whole old puffball within `reach` of its middle; so a chain runs over the ground.
## A cloud that comes within `reach` of the bud says so (reached_bud): the bud grows. Only an
## old one's cloud pops an old one; the forest's own clouds pop nothing.
##
## A rooted one (white threads into the moss) is solid; any attack of the Wanderer's (a blow,
## a shot, a wave), a falling acorn or a cloud of the chain pops it. A loose one (on its side)
## is not: an attack knocks it away from the Wanderer (about ROLL_REACH), walking into it rolls
## it on; only a cloud or an acorn pops it. Rolling, trunks, solid things, the other old ones
## and the bud stop it; into the water it sinks and SINK_BACK later grows again where it lay
## at first. A popped one lies as a skin REGROW seconds and swells back where it burst; one
## grown back (or risen after sinking) is proof against the chain's clouds SPORE_PROOF seconds,
## so the clouds of its neighbours, popped later, do not keep popping it as it grows.
##
## Each is an area on the Enemies layer (the Wanderer's shots and waves are areas: they do not
## notice static bodies); a rooted one has a body as well.

signal popped(index: int)
## A cloud of the chain came over the bud.
signal reached_bud

const STEP := NelvarEarthData.PIXEL
const CHAIN_DELAY := 0.4
const REGROW := 8.0
const SWELL_BACK := 1.0
const SPORE_PROOF := 3.0
const SINK_TIME := 0.6
const SINK_BACK := 3.0
## The first speed of a knock and the speed it loses a second: about ROLL_REACH in all.
const SPEED := 300.0
const DRAG := 720.0
const ROLL_REACH := SPEED * SPEED / (2.0 * DRAG)
const PUSH_LEAD := 1.12
const HIT_GAP := 0.2
const CLOUD_RADIUS := Vector2(130.0, 160.0)
const LINGER := 5.0
const PLAYER_DAMAGE := NelvarPuffballs.PLAYER_DAMAGE
const ENEMY_DAMAGE := NelvarPuffballs.ENEMY_DAMAGE
## The bud stops a rolling one this far from its middle (and its body's share).
const BUD_ROOM := 40.0
const DUST := Color(0.62, 0.6, 0.54)
const POP := preload("res://assets/audio/sfx/puffball_pop.tres")

enum State { WHOLE, ROLL, BURST, SINK, GONE }


## One old puffball on screen: what the attacks hit.
class Ball extends Area2D:
	var index := 0
	var spec: NelvarThicketData.OldPuff
	var balls: NelvarOldPuffballs
	var whole: NelvarSpriteArt
	var skin: NelvarSpriteArt
	## A rooted one's collision while whole.
	var body: StaticBody2D
	var state := State.WHOLE
	var velocity := Vector2.ZERO
	## Seconds until it stands whole again (burst), or till it sinks / grows back (sink, gone).
	var timer := 0.0
	var gap := 0.0
	## Seconds left that the chain's clouds do not pop it (just grown back).
	var proof := 0.0
	var show_collision := false

	func take_damage(_amount: float, _from: Vector2 = Vector2.INF) -> void:
		balls.struck(self)

	func is_whole() -> bool:
		return state == State.WHOLE or state == State.ROLL

	func _draw() -> void:
		var art := skin if state == State.BURST else whole
		if state == State.BURST and timer < SWELL_BACK and int(timer * 8.0) % 2 == 0:
			art = whole
		if state == State.GONE or art == null or art.texture == null:
			return
		var color := Color(1.0, 1.0, 1.0, clampf(timer / SINK_TIME, 0.0, 1.0)) if state == State.SINK else Color.WHITE
		draw_texture_rect(art.texture, art.local_rect, false, color)
		if show_collision and is_whole():
			draw_arc(Vector2.ZERO, spec.radius, 0.0, TAU, 24, NelvarObstacle.DEBUG_COLOR if spec.loose else Color.WHITE, 2.0)


var data: NelvarThicketData
var cache: NelvarThicketData.Cache
var player: NelvarPlayer
var spore_clouds: NelvarSporeClouds
var balls: Array[Ball] = []
## How near (centres) a cloud of the chain pops the next, and the bud.
var reach := 155.0
## A preview's (NelvarVisit.preview): nothing moves nor pops until release().
var held := false
## Pops so far (tests).
var bursts := 0

## The chain's clouds (NelvarSporeClouds.Cloud) still alive.
var _clouds: Array = []
var _rng := RandomNumberGenerator.new()
var _parent: Node


## The chain of `thicket`'s Тайник, to stand among the actors (`parent`, put()), its clouds the
## map's.
func setup(thicket: NelvarThicketData, the_player: NelvarPlayer, parent: Node, clouds: NelvarSporeClouds,
		chain_reach: float) -> void:
	data = thicket
	cache = thicket.cache
	player = the_player
	spore_clouds = clouds
	reach = chain_reach
	_rng.seed = ("%d:old_spores" % thicket.world_seed).hash()
	_parent = parent


## Puts puffball `index` of the chain among `parent`'s nodes (setup()), in turn: each is
## painted here, a few milliseconds.
func put(index: int) -> void:
	var spec := cache.puffs[index]
	var ball := Ball.new()
	ball.name = "OldPuffball%d" % index
	ball.index = index
	ball.spec = spec
	ball.balls = self
	ball.whole = NelvarOldPuffballLook.paint(spec.start, spec.radius, spec.appearance_seed,
		NelvarOldPuffballLook.State.LOOSE if spec.loose else NelvarOldPuffballLook.State.ROOTED)
	ball.skin = NelvarOldPuffballLook.paint(spec.start, spec.radius, spec.appearance_seed, NelvarOldPuffballLook.State.BURST)
	ball.whole.bake()
	ball.skin.bake()
	ball.collision_layer = NelvarEnemyHurtbox.LAYER
	ball.collision_mask = 0
	ball.monitoring = false
	var foot := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = spec.radius + 10.0
	foot.shape = circle
	ball.add_child(foot)
	var rect := RectangleShape2D.new()
	rect.size = Vector2(spec.radius * 2.0, spec.radius * 2.0)
	var high := CollisionShape2D.new()
	high.shape = rect
	high.position = Vector2(0.0, -spec.radius)
	ball.add_child(high)
	if not spec.loose:
		ball.body = StaticBody2D.new()
		ball.body.collision_layer = NelvarObstacle.WORLD_LAYER
		ball.body.collision_mask = 0
		var shape := CollisionShape2D.new()
		var solid := CircleShape2D.new()
		solid.radius = spec.radius * 0.85
		shape.shape = solid
		ball.body.add_child(shape)
		ball.add_child(ball.body)
	ball.position = spec.start
	_parent.add_child(ball)
	balls.append(ball)


func release() -> void:
	held = false


## An attack of the Wanderer's: a rooted one pops, a loose one is knocked away from them.
func struck(ball: Ball) -> void:
	if held or not ball.is_whole() or ball.gap > 0.0:
		return
	ball.gap = HIT_GAP
	if not ball.spec.loose:
		burst(ball)
		return
	var away := Vector2.from_angle(_rng.randf() * TAU)
	if is_instance_valid(player) and player.global_position.distance_to(ball.global_position) > 1.0:
		away = player.global_position.direction_to(ball.global_position)
	push(ball, away * SPEED)


## A falling acorn (or a clod) struck the ground at `point`: what is within `strike` pops.
func shake(point: Vector2, strike: float) -> void:
	if held:
		return
	for ball in balls:
		if ball.is_whole() and point.distance_to(ball.global_position) < strike + ball.spec.radius:
			burst(ball)


func push(ball: Ball, push_velocity: Vector2) -> void:
	if not ball.is_whole():
		return
	var fresh := ball.state == State.WHOLE or ball.velocity.length() < SPEED * 0.5
	ball.state = State.ROLL
	ball.velocity = push_velocity
	if fresh and ball.is_inside_tree():
		NelvarPixelBurst.spawn(ball.get_parent(), ball.global_position, DUST, 4, Vector2(20.0, 60.0), 0.4, 80.0)


func burst(ball: Ball) -> void:
	if not ball.is_whole():
		return
	ball.state = State.BURST
	ball.velocity = Vector2.ZERO
	ball.timer = REGROW + SWELL_BACK
	bursts += 1
	ball.set_deferred("collision_layer", 0)
	if ball.body != null:
		ball.body.set_deferred("collision_layer", 0)
	ball.queue_redraw()
	if ball.is_inside_tree():
		NelvarOneShotSound.play(ball, POP, ball.global_position, -2.0, 0.78)
	if spore_clouds != null:
		var at := ball.global_position
		_clouds.append(spore_clouds.add(at, _rng.randf_range(CLOUD_RADIUS.x, CLOUD_RADIUS.y), LINGER,
			PLAYER_DAMAGE, ENEMY_DAMAGE, NelvarPuffballs.SWELL))
		spore_clouds.jet(at + Vector2(0.0, -ball.spec.radius * 1.8), 8, 1.2)
	popped.emit(ball.index)


func step(delta: float) -> void:
	if held:
		return
	for cloud: NelvarSporeClouds.Cloud in _clouds.duplicate():
		if not cloud.alive():
			_clouds.erase(cloud)
			continue
		if cloud.age < CHAIN_DELAY:
			continue
		for ball in balls:
			if ball.is_whole() and ball.proof <= 0.0 and ball.global_position.distance_to(cloud.center) < reach:
				burst(ball)
		if cloud.center.distance_to(cache.bud) < reach:
			reached_bud.emit()
	for ball in balls:
		ball.gap = maxf(ball.gap - delta, 0.0)
		ball.proof = maxf(ball.proof - delta, 0.0)
		match ball.state:
			State.WHOLE:
				if ball.spec.loose:
					_walked_into(ball)
			State.ROLL:
				_walked_into(ball)
				_roll(ball, delta)
			State.BURST:
				ball.timer -= delta
				if ball.timer < SWELL_BACK:
					ball.queue_redraw()
				if ball.timer <= 0.0:
					_whole_again(ball)
					ball.proof = SPORE_PROOF
			State.SINK:
				ball.timer -= delta
				ball.queue_redraw()
				if ball.timer <= 0.0:
					ball.state = State.GONE
					ball.timer = SINK_BACK
			State.GONE:
				ball.timer -= delta
				if ball.timer <= 0.0:
					ball.position = ball.spec.start
					_whole_again(ball)
					ball.proof = SPORE_PROOF
					ball.modulate.a = 0.0
					ball.create_tween().tween_property(ball, "modulate:a", 1.0, 0.5)


func _whole_again(ball: Ball) -> void:
	ball.state = State.WHOLE
	ball.timer = 0.0
	ball.set_deferred("collision_layer", NelvarEnemyHurtbox.LAYER)
	if ball.body != null:
		ball.body.set_deferred("collision_layer", NelvarObstacle.WORLD_LAYER)
	ball.queue_redraw()


## The Wanderer walking into a loose one rolls it ahead of them.
func _walked_into(ball: Ball) -> void:
	if not is_instance_valid(player) or player.is_dead() or player.is_falling() or player.is_airborne() \
			or player.is_grabbed():
		return
	var off := ball.global_position - player.global_position
	var touch := NelvarPlayer.BODY_RADIUS + ball.spec.radius * 0.75
	if off.length() >= touch or off.length() < 0.5:
		return
	var walk := player.velocity
	if walk.length() < 10.0 or walk.dot(off) <= 0.0:
		return
	var way := off.normalized()
	var speed := maxf(ball.velocity.dot(way), walk.length() * PUSH_LEAD)
	var keep := ball.global_position
	ball.global_position = player.global_position + way * touch
	if _blocked(ball, ball.global_position):
		ball.global_position = keep
		return
	push(ball, way * speed)


func _roll(ball: Ball, delta: float) -> void:
	var speed := maxf(ball.velocity.length() - DRAG * delta, 0.0)
	ball.velocity = ball.velocity.normalized() * speed if speed > 0.0 else Vector2.ZERO
	var next := ball.global_position + ball.velocity * delta
	if speed <= 0.0 or _blocked(ball, next):
		ball.velocity = Vector2.ZERO
		ball.state = State.WHOLE
		return
	ball.global_position = next
	if data.water_at(next, data.now, ball.spec.radius * 0.3):
		ball.state = State.SINK
		ball.velocity = Vector2.ZERO
		ball.timer = SINK_TIME
		ball.set_deferred("collision_layer", 0)
		NelvarPixelBurst.spawn(ball.get_parent(), next, Color(0.6, 0.8, 0.74), 12)


## Trunks, the floor's edge, the fallen giant, solid things, a whole puffball of the forest's,
## another old one and the bud stop a rolling one.
func _blocked(ball: Ball, point: Vector2) -> bool:
	var body := ball.spec.radius * 0.6
	if data.is_blocked(point, body):
		return true
	if point.distance_to(cache.bud) < body + BUD_ROOM:
		return true
	var puffball := data.puffball_at(point, body)
	if puffball != null and puffball.whole() and puffball.solid():
		return true
	for other in balls:
		if other != ball and other.is_whole() and point.distance_to(other.global_position) < (ball.spec.radius + other.spec.radius) * 0.8:
			return true
	return false


## The console's /cache solve: every loose one on its place in the chain, whole.
func solve() -> void:
	for ball in balls:
		if ball.spec.loose:
			ball.velocity = Vector2.ZERO
			ball.global_position = ball.spec.place
			ball.modulate.a = 1.0
			ball.proof = 0.0
			_whole_again(ball)


## Where they are now: the whole ones' middles, for the chain (a popped one counts where it is).
func points() -> PackedVector2Array:
	var result := PackedVector2Array()
	for ball in balls:
		result.append(ball.global_position)
	return result


## The old ones the chain set off at the fuse would pop as they lie now.
func chain_now() -> PackedInt32Array:
	var lit := PackedInt32Array([cache.fuse()])
	return NelvarThicketData.chain_from(points(), lit, reach)


func set_debug(shown: bool) -> void:
	for ball in balls:
		ball.show_collision = shown
		ball.queue_redraw()
