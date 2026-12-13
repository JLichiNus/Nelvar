class_name NelvarMosquitoThorn
extends Area2D
## A thorn the Mosquito shoots (NelvarMosquito, SHOOT_AIM), then the spike it may grow
## into. The node is its shadow on the ground; the needle flies a little above it. On the
## Enemies layer like the Snowball's icicle.
##
## - Flying, it goes low and straight to where the aim locked and a little past it. It
##   hurts a player on the ground and breaks; a player in flight it passes by. Trunks and
##   big rocks break it, brinks do not. The LMB shot breaks it; the RMB wave turns it
##   (deflect): it flies the wave's way faster and hurts the first enemy it meets.
## - At the end of its way, not over land (NelvarGround.is_walkable), it drops into the
##   clouds. Over land it sticks in and sprouts after `sprout_delay` into a spike, but only
##   once no one stands on the spot (it waits up to `sprout_wait`, then crumbles): a spike
##   never shuts anyone in.
## - The spike: a StaticBody2D on NelvarObstacle.LOW_OBSTACLE_LAYER (walkers, enemies and
##   shots stop at it, the flying player passes over), and this area round it. A player on
##   foot touching it is hurt (invulnerability keeps it from repeating), an enemy on the
##   ground once per spike. Any attack of the player breaks it; it withers after
##   `spike_life`. At most `max_spikes` stand at once (the "mosquito_spikes" group): the
##   oldest withers first.

const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_PLAYER_ATTACKS := 4
const LAYER_ENEMIES := 8
const TEXEL := NelvarPixelArt.FIGURE_TEXEL
## How high over its shadow it flies.
const HEIGHT := 12.0
const RADIUS := 5.0
## The area reaches this much past the spike's solid body.
const TOUCH_MARGIN := 5.0
const GROW_TIME := 0.15
const WITHER_TIME := 0.5
## Ground enemies this near (beyond the spike) keep it from sprouting.
const ENEMY_CLEARANCE := 12.0

enum Phase { FLYING, PLANTED, SPIKE, WITHER, GONE }

var speed := 420.0
var damage := 8.0
var deflected_damage := 15.0
var deflected_speed_scale := 1.8
var spike_radius := 12.0
var spike_life := 6.0
var spike_player_damage := 5.0
var spike_enemy_damage := 10.0
var sprout_delay := 0.3
var sprout_wait := 1.5
var max_spikes := 6
var ground: NelvarGround
var direction := Vector2.RIGHT
var thorn_color := Color("2a2530")
var tip_color := Color("efe8d8")
var outline_color := Color(0.93, 0.9, 0.84, 0.85)
var crack_color := Color(0.1, 0.08, 0.06, 0.6)
var wind_color := Color("9fd3ea")
var shadow_color := Color(0.0, 0.0, 0.0, 0.25)
var sprout_stream: AudioStream

var phase := Phase.FLYING
var _from := Vector2.ZERO
var _max_distance := 300.0
var _travelled := 0.0
var _deflected := false
## Seconds in this phase.
var _age := 0.0
## The physics frame it sprouted on (0: never; the oldest spike withers first).
var _sprouted_frame := 0
var _hit_enemies := {}
var _circle: CircleShape2D
var _solid: StaticBody2D
var _dust: NelvarRunnerDust
## The needles of the spike: [x offset, height, lean] in texels.
var _needles: Array[Vector3] = []


## Its numbers and colours from the Mosquito that shoots it.
func setup(mosquito: NelvarMosquito) -> void:
	speed = mosquito.thorn_speed
	damage = mosquito.thorn_damage
	deflected_damage = mosquito.thorn_deflected_damage
	spike_radius = mosquito.spike_radius
	spike_life = mosquito.spike_life
	spike_player_damage = mosquito.spike_damage
	spike_enemy_damage = mosquito.spike_enemy_damage
	max_spikes = mosquito.max_spikes
	ground = mosquito.ground
	thorn_color = mosquito.thorn_color
	tip_color = mosquito.thorn_tip
	outline_color = mosquito.spike_outline
	shadow_color = mosquito.shadow_color
	sprout_stream = mosquito.sprout_stream


func _init() -> void:
	collision_layer = LAYER_ENEMIES
	collision_mask = LAYER_WORLD | LAYER_PLAYER
	monitoring = true
	monitorable = true
	var shape := CollisionShape2D.new()
	_circle = CircleShape2D.new()
	_circle.radius = RADIUS
	shape.shape = _circle
	add_child(shape)


func _ready() -> void:
	_dust = NelvarRunnerDust.new()
	add_child(_dust)
	body_entered.connect(_on_body_entered)
	# A fan of needles, the middle ones the tallest.
	for base in [-3.0, -1.0, 1.0, 3.0]:
		var tall := 7.0 - absf(base) * 0.6 + randf_range(-0.6, 0.6)
		_needles.append(Vector3(base, tall, base * 0.15 + randf_range(-0.08, 0.08)))


## From `from` along `way` for `distance`, then into the ground.
func launch(from: Vector2, way: Vector2, distance: float) -> void:
	global_position = from
	_from = from
	_max_distance = distance
	if way.length_squared() > 0.0001:
		direction = way.normalized()


func is_deflected() -> bool:
	return _deflected


## A spike stands (grown, not withering).
func is_spike() -> bool:
	return phase == Phase.SPIKE


func _physics_process(delta: float) -> void:
	_age += delta
	match phase:
		Phase.FLYING:
			var step := direction * speed * delta
			global_position += step
			_travelled += step.length()
			if _travelled >= _max_distance:
				_land()
			elif not _deflected:
				_check_player_hit()
		Phase.PLANTED:
			if _age >= sprout_delay and _spot_clear():
				_sprout()
			elif _age >= sprout_delay + sprout_wait:
				_crumble()
		Phase.SPIKE:
			if _age >= spike_life:
				_wither()
			else:
				_touch()
		Phase.WITHER:
			if _age >= WITHER_TIME:
				_finish()
	queue_redraw()


func _check_player_hit() -> void:
	for body in get_overlapping_bodies():
		var player := body as NelvarPlayer
		if player == null or player.is_dead() or player.is_flight_protected() or player.is_falling():
			continue
		player.take_damage(damage, _from)
		_shatter()
		return


## The LMB shot breaks it, flying or grown.
func take_damage(_amount: float, _from_point: Vector2 = Vector2.INF) -> void:
	if phase == Phase.FLYING:
		if not _deflected:
			_shatter()
	elif phase == Phase.PLANTED or phase == Phase.SPIKE:
		_crumble()


## The RMB wave turns it back in flight; a spike it breaks.
func deflect(wave_direction: Vector2, _style := &"wind") -> void:
	if phase == Phase.PLANTED or phase == Phase.SPIKE:
		_crumble()
		return
	if phase != Phase.FLYING or _deflected:
		return
	_deflected = true
	direction = wave_direction.normalized()
	speed *= deflected_speed_scale
	_travelled = 0.0
	_max_distance = maxf(_max_distance, 420.0)
	# Called from a physics signal: layers only deferred.
	set_deferred("collision_layer", LAYER_PLAYER_ATTACKS)
	set_deferred("collision_mask", LAYER_WORLD | LAYER_ENEMIES)


func _on_body_entered(body: Node) -> void:
	if phase != Phase.FLYING:
		return
	var other := body as CollisionObject2D
	if other == null:
		return
	if other.collision_layer & LAYER_ENEMIES != 0:
		if _deflected and body.has_method("take_damage"):
			body.call("take_damage", deflected_damage, global_position - direction * 12.0)
			_shatter()
		return
	if other.collision_layer & LAYER_WORLD != 0 and other.collision_layer & NelvarGround.EDGE_LAYER == 0:
		_shatter()


## The end of its way: into the clouds, or into the ground to sprout.
func _land() -> void:
	if _deflected or (ground != null and not ground.is_walkable(global_position)):
		_drop()
		return
	phase = Phase.PLANTED
	_age = 0.0
	set_deferred("collision_layer", LAYER_ENEMIES)
	set_deferred("collision_mask", LAYER_PLAYER | LAYER_ENEMIES)
	for i in 3:
		_dust.emit(global_position + Vector2(randf_range(-3, 3), 0.0),
			Vector2(randf_range(-30, 30), randf_range(-40, -10)), Color(crack_color, 0.5), 0.35, 1)


## No player on foot and no enemy on the ground where the spike would stand.
func _spot_clear() -> bool:
	var at := global_position
	var player := get_tree().get_first_node_in_group(&"player") as NelvarPlayer
	if player != null and not player.is_dead() and not player.is_airborne() \
			and player.global_position.distance_to(at) < spike_radius + NelvarPlayer.BODY_RADIUS:
		return false
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if is_instance_valid(enemy) and enemy.global_position.distance_to(at) < spike_radius + ENEMY_CLEARANCE:
			return false
	return true


func _sprout() -> void:
	phase = Phase.SPIKE
	_age = 0.0
	_sprouted_frame = Engine.get_physics_frames()
	_circle.radius = spike_radius + TOUCH_MARGIN
	_solid = StaticBody2D.new()
	_solid.collision_layer = NelvarObstacle.LOW_OBSTACLE_LAYER
	_solid.collision_mask = 0
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = spike_radius
	shape.shape = circle
	_solid.add_child(shape)
	add_child(_solid)
	add_to_group(&"mosquito_spikes")
	NelvarOneShotSound.play(get_parent(), sprout_stream, global_position, -6.0, randf_range(0.95, 1.08), 0.0)
	for i in 5:
		var out := Vector2.from_angle(randf() * TAU)
		_dust.emit(global_position + out * 4.0, out * randf_range(30.0, 70.0) + Vector2(0.0, -30.0),
			Color(crack_color, 0.6), randf_range(0.3, 0.5), 1, -60.0)
	_trim_spikes()


## Past max_spikes the oldest withers.
func _trim_spikes() -> void:
	var standing: Array[NelvarMosquitoThorn] = []
	for node in get_tree().get_nodes_in_group(&"mosquito_spikes"):
		var spike := node as NelvarMosquitoThorn
		if spike != null and spike.is_spike():
			standing.append(spike)
	standing.sort_custom(func(a: NelvarMosquitoThorn, b: NelvarMosquitoThorn) -> bool:
		return a._sprouted_frame < b._sprouted_frame)
	for i in maxi(standing.size() - max_spikes, 0):
		standing[i]._wither()


func _touch() -> void:
	for body in get_overlapping_bodies():
		var player := body as NelvarPlayer
		if player != null:
			if not player.is_dead() and not player.is_airborne() and not player.is_flight_protected() \
					and not player.is_falling():
				player.take_damage(spike_player_damage, global_position)
			continue
		var enemy := body as NelvarEnemy
		if enemy == null or enemy.is_dead() or enemy.is_airborne() or _hit_enemies.has(enemy.get_instance_id()):
			continue
		_hit_enemies[enemy.get_instance_id()] = true
		enemy.take_damage(spike_enemy_damage, global_position)


## Flying, into splinters where it is.
func _shatter() -> void:
	if phase == Phase.GONE:
		return
	_burst(5)
	NelvarOneShotSound.play(get_parent(), sprout_stream, global_position, -10.0, randf_range(1.5, 1.7), 0.0)
	_finish()


## Planted or grown, broken: it falls apart.
func _crumble() -> void:
	if phase == Phase.GONE or phase == Phase.WITHER:
		return
	_burst(7)
	NelvarOneShotSound.play(get_parent(), sprout_stream, global_position, -8.0, randf_range(1.3, 1.45), 0.0)
	_finish()


func _burst(count: int) -> void:
	var at := global_position + Vector2(0.0, -HEIGHT * (1.0 if phase == Phase.FLYING else 0.5))
	for i in count:
		var out := Vector2.from_angle(randf() * TAU)
		_dust.emit(at + out * 2.0, out * randf_range(40.0, 100.0) + Vector2(0.0, -20.0),
			thorn_color if i % 2 == 0 else tip_color, randf_range(0.25, 0.45), 1, -80.0)


func _wither() -> void:
	if phase != Phase.SPIKE:
		return
	phase = Phase.WITHER
	_age = 0.0
	remove_from_group(&"mosquito_spikes")
	_off()


## At the end of its way over the sky (or turned back): it falls and is gone.
func _drop() -> void:
	phase = Phase.WITHER
	_age = 0.0
	_off()


func _off() -> void:
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	if _solid != null:
		_solid.queue_free()
		_solid = null


func _finish() -> void:
	phase = Phase.GONE
	_off()
	if _dust.get_parent() == self and get_parent() != null:
		remove_child(_dust)
		get_parent().add_child(_dust)
		_dust.release()
	queue_free()


# --- look -------------------------------------------------------------------------

func _draw() -> void:
	match phase:
		Phase.FLYING:
			_draw_flying()
		Phase.PLANTED:
			_draw_stuck(1.0)
		Phase.SPIKE:
			_draw_spike(minf(_age / GROW_TIME, 1.0), 1.0)
		Phase.WITHER:
			var fade := 1.0 - _age / WITHER_TIME
			if _sprouted_frame > 0:
				_draw_spike(fade, fade)
			else:
				_draw_falling(fade)


func _draw_flying() -> void:
	var tint := wind_color if _deflected else thorn_color
	for k in range(-2, 3):
		_cell(direction * k * TEXEL, shadow_color)
	for k in range(-2, 3):
		var color := tip_color if k == 2 else tint
		_cell(direction * k * TEXEL + Vector2(0.0, -HEIGHT), color)


func _draw_falling(fade: float) -> void:
	var drop := HEIGHT * fade
	for k in range(-2, 3):
		var color := tip_color if k == 2 else thorn_color
		_cell(direction * k * TEXEL + Vector2(0.0, -drop), Color(color, color.a * fade))


# Stuck in the ground at a slant, waiting to sprout.
func _draw_stuck(alpha: float) -> void:
	var lean := Vector2(-direction.x, -1.0).normalized()
	for k in 3:
		var color := tip_color if k == 2 else thorn_color
		_cell(lean * k * TEXEL, Color(color, color.a * alpha))
	_cell(Vector2(TEXEL, TEXEL * 0.5), Color(crack_color, crack_color.a * alpha))
	_cell(Vector2(-TEXEL, TEXEL * 0.5), Color(crack_color, crack_color.a * alpha))


# A fan of dark needles with pale tips, a pale rim at their sides, a crack in the ground at
# their foot.
func _draw_spike(grown: float, alpha: float) -> void:
	for k in range(-3, 4):
		var crack := Vector2(k * TEXEL, (1 if absi(k) % 2 == 0 else 0) * TEXEL)
		_cell(crack, Color(crack_color, crack_color.a * alpha))
	var taken := {}
	var tips: Array[Vector2i] = []
	for needle in _needles:
		var height := roundi(needle.y * grown)
		for h in height:
			var at := Vector2i(roundi(needle.x + needle.z * h), -h - 1)
			taken[at] = true
			if h == height - 1:
				tips.append(at)
	for at: Vector2i in taken:
		for side in [Vector2i.LEFT, Vector2i.RIGHT]:
			if not taken.has(at + side):
				_cell(Vector2(at + side) * TEXEL, Color(outline_color, outline_color.a * alpha * 0.8))
	for at: Vector2i in taken:
		_cell(Vector2(at) * TEXEL, Color(tip_color if tips.has(at) else thorn_color, alpha))


func _cell(at: Vector2, tint: Color) -> void:
	var world := global_position + at
	var cell := (world / TEXEL).floor() * TEXEL - global_position
	draw_rect(Rect2(cell, Vector2(TEXEL, TEXEL)), tint)
