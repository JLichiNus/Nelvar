class_name NelvarGiantBoulder
extends NelvarEnemy
## A boulder the Fire Giant tore off its shoulders and threw (NelvarFireGiant). A piece of
## the giant, but an enemy of its own, so every attack finds it: no reward, no bar, touching
## it is safe.
##
## 1. AIM: in the giant's hand; only its circle shows on the floor (NelvarLandingMark),
##    following the player (`chase`, `lead` seconds ahead, apart from its `partner`).
## 2. FLY: up in an arc to the circle, which locks lock_time before it lands; whoever is in
##    it then is hurt. Into the lava it sinks, the giant unhurt.
## 3. REST: it lies hot, an obstacle (World and Enemies layers); a push rolls it. Broken by
##    damage, or pushed into the lava (fall() within PUSH_MEMORY of a push), the giant loses
##    a piece of itself (NelvarFireGiant.boulder_lost). Not pulled back within the giant's
##    boulder_crumble, it cools and crumbles (lost, the giant unhurt).
## 4. THREAD → ROLL: the giant pulls it back (pull()): a thread of magma glows from it to the
##    giant, then it rolls along it hurting whoever is in the way, once each, and sits on
##    the giant's shoulder again (NelvarFireGiant.boulder_home).

const RADIUS := 30.0
## A fall this soon after a push counts as pushed in (the giant is hurt).
const PUSH_MEMORY := 1.5
const LAYERS := NelvarObstacle.WORLD_LAYER | NelvarEnemyHurtbox.LAYER

enum State { AIM, FLY, REST, THREAD, ROLL, GONE }

var giant: NelvarFireGiant
## The giant's slot it came off.
var slot := -1

var _state := State.AIM
var _time := 0.0
var _chase: Node2D
var _lead := 0.0
var _partner: NelvarGiantBoulder
var _target := Vector2.ZERO
var _from := Vector2.ZERO
var _flight := 0.9
var _arc := 160.0
var _height := 0.0
var _rest_time := 0.0
var _pushed_time := 100.0
var _struck := {}
var _hit_player := false
var _spin := 0.0
var _hot := true
var _mark: NelvarLandingMark
var _thread: NelvarWaveMark

@onready var body: Sprite2D = $Visual/Body
@onready var shadow_sprite: Sprite2D = $Shadow/Sprite


func _ready() -> void:
	super()
	collision_layer = 0
	(collision_shape.shape as CircleShape2D).radius = RADIUS
	body.scale = Vector2.ONE * _pixel_size()
	shadow_sprite.texture = NelvarEnemyArt.texture("boulder_shadow",
		NelvarEnemyArt.shadow.bind(Vector2(11.0, 5.0), Color(0.0, 0.0, 0.0, 0.32)))
	shadow_sprite.scale = Vector2.ONE * _pixel_size()
	_mark = NelvarLandingMark.new()
	_mark.radius = _giant_value(&"throw_radius", 60.0)
	_thread = NelvarWaveMark.new()
	_thread.thread = true
	_thread.width = 60.0
	if is_instance_valid(giant):
		_mark.setup(giant)
		_thread.setup(giant)
		_thread.glow = Color(giant.seam_hot, 0.95)
	add_child(_mark)
	add_child(_thread)
	_paint(true)
	visual.visible = false
	shadow.visible = false


func _physics_process(delta: float) -> void:
	if is_dead() or _state == State.GONE:
		return
	if not is_instance_valid(giant) or giant.is_dead():
		crumble()
		return
	_time += delta
	_pushed_time += delta
	match _state:
		State.AIM:
			_follow(delta, false)
			global_position = giant.global_position
		State.FLY:
			_update_flight(delta)
		State.REST:
			_update_rest(delta)
		State.THREAD:
			_thread.aim(global_position, giant.global_position - global_position,
				global_position.distance_to(giant.global_position), _time / maxf(giant.boulder_thread, 0.01), false)
			if _time >= giant.boulder_thread:
				_roll_back()
		State.ROLL:
			_update_roll(delta)
	_show()


# --- what it is ------------------------------------------------------------------------

func state() -> State:
	return _state


func is_aiming() -> bool:
	return _state == State.AIM


func is_resting() -> bool:
	return _state == State.REST


## How long it has lain.
func resting_for() -> float:
	return _rest_time if _state == State.REST else 0.0


func landing_point() -> Vector2:
	return _target


func mark() -> NelvarLandingMark:
	return _mark


## In the giant's hand, in the air or rolling back: the ground's hazards do not reach it.
func is_airborne() -> bool:
	return _state == State.AIM or _state == State.FLY or _state == State.ROLL or _state == State.THREAD


## Not to be hit until it lies.
func is_hidden() -> bool:
	return _state == State.AIM or _state == State.FLY


func head_count() -> int:
	return 0


func can_be_snared() -> bool:
	return false


# --- the throw ---------------------------------------------------------------------------

## In the giant's hand: its circle under `chase` (`lead` seconds ahead), apart from `partner`.
func prepare(chase: Node2D, lead: float, partner: NelvarGiantBoulder) -> void:
	_state = State.AIM
	_time = 0.0
	_chase = chase
	_lead = lead
	_partner = partner
	_target = _goal() if is_instance_valid(chase) else global_position
	_mark.ringed = true
	_mark.aim(_target, 0.0, false)


## Thrown from `from`: it lands on its circle `flight` seconds later.
func launch(from: Vector2, flight: float, arc: float) -> void:
	_state = State.FLY
	_time = 0.0
	_from = from
	_flight = maxf(flight, 0.1)
	_arc = arc
	global_position = from
	visual.visible = true
	shadow.visible = true


## Where its circle wants to be: under the player, `lead` seconds ahead, apart from its partner.
func _goal() -> Vector2:
	var goal := _chase.global_position
	var player := _chase as NelvarPlayer
	if player != null and _lead > 0.0:
		goal += player.velocity * _lead
	if is_instance_valid(_partner):
		var apart := _giant_value(&"throw_apart", 140.0)
		var off := goal - _partner.landing_point()
		if off.length() < apart:
			var way := off.normalized() if off.length() > 1.0 else _partner.landing_point().direction_to(giant.global_position).orthogonal()
			goal = _partner.landing_point() + way * apart
	return goal


func _follow(delta: float, locked: bool) -> void:
	if not locked and is_instance_valid(_chase):
		_target = _target.move_toward(_goal(), _giant_value(&"throw_follow", 260.0) * delta)
	var whole := giant.throw_windup + giant.throw_flight
	var gone := _time if _state == State.AIM else giant.throw_windup + _time
	_mark.aim(_target, gone / maxf(whole, 0.01), locked)


func _update_flight(delta: float) -> void:
	var locked := _flight - _time <= giant.throw_lock_time
	_follow(delta, locked)
	var t := clampf(_time / _flight, 0.0, 1.0)
	global_position = _from.lerp(_target, t)
	_height = _arc * sin(PI * t) + 150.0 * (1.0 - t) * (1.0 - t)
	_spin += delta * 6.0
	if t >= 1.0:
		_land()


## Down: whoever is in the circle is hurt; into the lava it sinks, the giant unhurt.
func _land() -> void:
	global_position = _target
	_height = 0.0
	_mark.strike()
	NelvarOneShotSound.play(get_parent(), giant.boulder_land_stream, global_position, 0.0, 1.0, 0.0)
	giant.call(&"_quake", 5.0, 0.25)
	var player := _player_node()
	if player != null and not player.is_airborne() and not player.is_falling() \
			and player.global_position.distance_to(global_position) < _mark.radius + NelvarPlayer.BODY_RADIUS:
		player.take_damage(giant.throw_damage, global_position)
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if enemy == giant or enemy is NelvarGiantBoulder:
			continue
		if enemy.global_position.distance_to(global_position) < _mark.radius + 12.0:
			enemy.take_damage(giant.throw_enemy_damage, global_position)
	if ground != null and not ground.is_walkable(global_position):
		_sink(false)
		return
	_state = State.REST
	_rest_time = 0.0
	collision_layer = LAYERS
	_dust(14, 100.0)


# --- lying -------------------------------------------------------------------------------

func _update_rest(delta: float) -> void:
	_rest_time += delta
	if _rest_time >= giant.boulder_crumble:
		crumble()
		return
	if _hot and _rest_time >= giant.boulder_crumble * 0.7:
		_paint(false)
	if _hold_left > 0.0:
		_count_hold(delta)
	var before := global_position
	velocity = _knockback_velocity
	move_and_slide()
	_settle_knockback(delta, 0.6)
	_spin += before.distance_to(global_position) / RADIUS * signf(velocity.x + 0.01)
	if randf() < delta * 4.0 and _hot:
		_spark()


## A push rolls it (and is remembered: into the lava it then hurts the giant).
func apply_knockback(force: Vector2) -> void:
	if _state != State.REST:
		return
	_pushed_time = 0.0
	super(force)


## Into the lava (the map found it there): pushed in, the giant loses it as a piece of itself.
func fall() -> void:
	if is_dead() or _state == State.GONE:
		return
	_sink(_pushed_time < PUSH_MEMORY)


## The giant pulls it back: a thread of magma, then it rolls home.
func pull() -> void:
	if _state != State.REST:
		return
	_state = State.THREAD
	_time = 0.0
	NelvarOneShotSound.play(get_parent(), giant.boulder_hum_stream, global_position, -2.0, 1.0, 0.0)


func _roll_back() -> void:
	_state = State.ROLL
	_time = 0.0
	_struck.clear()
	_hit_player = false
	collision_layer = NelvarEnemyHurtbox.LAYER
	_thread.clear()
	_paint(true)
	NelvarOneShotSound.play(get_parent(), giant.boulder_roll_stream, global_position, 0.0, 1.0, 0.0)


func _update_roll(delta: float) -> void:
	var to := giant.global_position - global_position
	var step := giant.boulder_roll * delta
	if to.length() <= giant.body_radius * 0.8 + step:
		var home := giant
		_state = State.GONE
		home.boulder_home(self)
		queue_free()
		return
	global_position += to.normalized() * step
	_spin += step / RADIUS * signf(to.x + 0.01)
	if randf() < delta * 20.0:
		_dust(1, 60.0)
	var player := _player_node()
	if not _hit_player and player != null and not player.is_airborne() and not player.is_falling() \
			and player.global_position.distance_to(global_position) < RADIUS + NelvarPlayer.BODY_RADIUS:
		_hit_player = true
		player.take_damage(giant.boulder_damage, global_position)
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if enemy == giant or enemy is NelvarGiantBoulder or _struck.has(enemy.get_instance_id()):
			continue
		if enemy.global_position.distance_to(global_position) < RADIUS + 12.0:
			_struck[enemy.get_instance_id()] = true
			enemy.take_damage(giant.boulder_damage, global_position)
			enemy.apply_knockback((enemy.global_position - global_position).normalized() * 300.0)


# --- its end -------------------------------------------------------------------------------

## It cools and falls apart (left too long, or its giant died): lost, the giant unhurt.
func crumble() -> void:
	if _state == State.GONE or is_dead():
		return
	_gone(false)
	_dust(18, 90.0)
	NelvarOneShotSound.play(get_parent(), _giant_stream(&"boulder_break_stream"), global_position, -6.0, 1.2, 0.0)
	_fade(0.4)


## Into the lava: it sinks in a hiss of sparks.
func _sink(pushed: bool) -> void:
	_gone(pushed)
	NelvarOneShotSound.play(get_parent(), _giant_stream(&"boulder_sink_stream"), global_position, 0.0, 1.0, 0.0)
	for i in 10:
		_spark()
	var tween := create_tween()
	tween.tween_property(visual, "position:y", visual.position.y + 30.0, 0.6)
	tween.parallel().tween_property(visual, "modulate", Color(2.0, 0.8, 0.3, 0.0), 0.6)
	tween.tween_callback(queue_free)


## Out of play: off every layer, its marks gone, the giant told.
func _gone(hurts: bool) -> void:
	_state = State.GONE
	collision_layer = 0
	_mark.clear()
	_thread.clear()
	remove_from_group(&"enemies")
	if is_instance_valid(giant):
		giant.boulder_lost(self, hurts)


func _count_kill() -> void:
	pass


## Broken by damage: it bursts apart; the giant loses a piece of itself.
func _on_death() -> void:
	_mark.clear()
	_thread.clear()
	_dust(22, 140.0)
	for i in 6:
		_spark()
	NelvarOneShotSound.play(get_parent(), _giant_stream(&"boulder_break_stream"), global_position, 0.0, 1.0, 0.0)
	var was := _state
	_state = State.GONE
	if is_instance_valid(giant) and was != State.GONE:
		giant.boulder_lost(self, true)
	_fade(0.25)


func _fade(time: float) -> void:
	var tween := create_tween()
	tween.tween_property(visual, "modulate:a", 0.0, time)
	tween.parallel().tween_property(shadow, "modulate:a", 0.0, time)
	tween.tween_callback(queue_free)


# --- look ----------------------------------------------------------------------------------

func _show() -> void:
	visual.position = Vector2(0.0, -RADIUS * 0.6 - _height).round()
	body.rotation = snappedf(_spin, PI / 4.0)
	shadow.scale = Vector2.ONE * lerpf(1.0, 0.5, clampf(_height / 200.0, 0.0, 1.0))


func _paint(hot: bool) -> void:
	_hot = hot
	if is_instance_valid(giant) and giant.look() != null:
		body.texture = NelvarFireGiantArt.boulder_texture(giant.look(), hot)


func _pixel_size() -> int:
	return giant.pixel_size if is_instance_valid(giant) else 3


func _giant_value(key: StringName, fallback: float) -> float:
	return float(giant.get(key)) if is_instance_valid(giant) else fallback


func _giant_stream(key: StringName) -> AudioStream:
	return giant.get(key) as AudioStream if is_instance_valid(giant) else null


func _player_node() -> NelvarPlayer:
	_seek_player()
	if not _player_alive():
		return null
	return _player as NelvarPlayer


func _dust(count: int, speed: float) -> void:
	if not is_instance_valid(giant):
		return
	for i in count:
		var way := Vector2.from_angle(randf() * TAU)
		giant.call(&"_rubble", global_position + way * randf_range(2.0, 16.0), 1, speed)


func _spark() -> void:
	if is_instance_valid(giant):
		giant.call(&"_sparks", global_position + Vector2(randf_range(-16.0, 16.0), -RADIUS * 0.6), 1, 70.0)
