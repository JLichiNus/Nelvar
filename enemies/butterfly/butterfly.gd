class_name NelvarButterfly
extends NelvarEnemy
## Бабочка: the pusher of the air islands, the only enemy there that throws the player
## off an edge. It flies low (its collider and origin are by its shadow on the ground,
## the body ~22 above), so the wave and compression find it like any ground enemy.
##
## 1. Approach. It comes round to the land side of the player: away from the nearest
##    brink (NelvarGround.nearest_drop), so its push goes toward the sky.
## 2. Windup (0.7 s). Its wings open to their full width and tremble, air streams into
##    it from behind and a fan of wind grows on the ground toward the player
##    (NelvarButterflyGust). The fan turns after the player slowly and locks just before
##    the flap: a step aside takes the player out of it.
## 3. Flap. Whoever is in the fan on the ground is hurt a little and shoved
##    (NelvarPlayer.shove) — near a brink, into the sky. Enemies in it are pushed too.
## 4. Stall (0.8 s). It hangs low and still: anything reaches it.
##
## From afar it dodges LMB shots (the "player_shots" group); close up, and while it winds
## up, flaps or stalls, it does not. A wave in the windup or the flap catches its open
## wings and sends it tumbling; compression breaks off the windup. Before it notices the
## player it flutters from bush to bush (NelvarGround.resting_spots) and sits on them.
##
## On a late map (is_late()) it also pushes from afar (far_gust_*): with the player in
## far_gust_range it opens its wings as for a flap but twice as long, and sends a slow arc of
## wind along the ground (butterfly_far_gust.gd) that carries a player it meets ~60 away
## from it. A step aside or a flight over it misses it; a shot breaks it, a wave turns it
## onto the enemies; a wave or compression in the long windup breaks it off as for a flap.
##
## The brinks do not stop it (its mask has no NelvarGround.EDGE_LAYER) and the sky does
## not take it (is_airborne()): it may cross a gap or be blown over the clouds. Still it
## keeps to the land: over it, it turns aside a little to stay there (_steer,
## NelvarLowFlight), and it hangs, circles and sits only over land.

const DUST_SCRIPT := preload("res://enemies/runner/runner_dust.gd")
const FAR_GUST_SCRIPT := preload("res://enemies/butterfly/butterfly_far_gust.gd")
## Art canvas in texels; PIVOT is the body's middle on it, at the Visual's origin.
const CANVAS := Vector2i(40, 32)
const PIVOT := Vector2(20.0, 17.0)
## Turns tried to bring the approach point back over land (a narrow cape).
const LAND_TURNS: Array[float] = [0.4, -0.4, 0.8, -0.8, 1.2, -1.2, 1.6, -1.6]

enum State { IDLE, APPROACH, WINDUP, FLAP, STALL, DODGE, TUMBLE }
enum Pose { SIT, FLY_0, FLY_1, FLY_2, FLY_3, OPEN, FLAP, STALL, TUMBLE }

@export_category("Flight")
@export var fly_speed: float = 220.0
@export var acceleration: float = 900.0
## The body's height over its shadow: flying, stalled after a flap, sitting on a bush.
@export var fly_height: float = 22.0
@export var stall_height: float = 10.0
@export var perch_height: float = 14.0
## A butterfly never flies straight: the share of its speed it weaves aside, and how often.
@export var wobble: float = 0.35
@export var wobble_rate: float = 2.4
## Other Butterflies closer than this push it aside.
@export var separation_radius: float = 70.0
## Wing frames a second in flight.
@export var flutter_rate: float = 14.0

@export_category("Approach")
## A brink is looked for this far round the player; the Butterfly hangs this far from them.
@export var edge_reach: float = 220.0
@export var hover_distance: float = 130.0
## With no brink near, it comes round to its own side by this much (radians).
@export var orbit_angle: float = 0.6
## Its approach point is asked again this often (the brink search is not for every frame).
@export var retarget_time: float = 0.2
## It winds up with the player this far and itself this near its point...
@export var strike_range := Vector2(90.0, 170.0)
@export var arrive_distance: float = 40.0
## ...or with the player in range this long (a player that keeps moving).
@export var settle_time: float = 1.0
## Further than this it gives the player up.
@export var forget_range: float = 1100.0

@export_category("Flap")
@export var first_delay := Vector2(0.5, 1.0)
@export var windup_duration: float = 0.7
## How fast the fan turns after the player (radians a second): the balance of the dodge.
@export var aim_turn_speed: float = 1.5
## The fan stops turning this long before the flap.
@export var aim_lock_time: float = 0.35
@export var gust_length: float = 190.0
@export var gust_half_angle_degrees: float = 28.0
@export var flap_time: float = 0.15
@export var flap_damage: float = 5.0
@export var flap_push: float = 650.0
@export var flap_push_time: float = 0.35
## Enemies in the fan are pushed this hard, not hurt.
@export var enemy_push: float = 300.0
@export var stall_duration: float = 0.8
@export var flap_cooldown := Vector2(2.0, 3.5)

@export_category("Gust from afar")
## On a late map, with the player this far (min, max), it sends a gust along the ground…
@export var far_gust_range := Vector2(180.0, 260.0)
## …after a windup this long…
@export var far_gust_windup: float = 1.2
## …no oftener than this (seconds, a range).
@export var far_gust_cooldown := Vector2(4.0, 6.0)
## The arc's speed (slower than a walk), its way, half its width, and its shove (push dying
## down over push_time: about push·time/2 far).
@export var far_gust_speed: float = 150.0
@export var far_gust_distance: float = 330.0
@export var far_gust_half_width: float = 46.0
@export var far_gust_push: float = 300.0
@export var far_gust_push_time: float = 0.4

@export_category("Dodge")
## It sees shots only with the shooter further than this.
@export var dodge_min_distance: float = 220.0
## A shot that will pass this close to its collider within dodge_lookahead seconds.
@export var dodge_margin: float = 16.0
@export var dodge_lookahead: float = 0.25
@export var dodge_speed: float = 450.0
@export var dodge_time: float = 0.2
@export var dodge_cooldown: float = 0.35

@export_category("Tumble")
@export var tumble_time: float = 1.0
@export var tumble_spin: float = 14.0

@export_category("Idle")
@export var notice_range: float = 520.0
## Bushes this near are where it flies next.
@export var perch_search: float = 420.0
@export var perch_time := Vector2(3.0, 6.0)
@export var idle_speed: float = 110.0

@export_category("Visual")
@export_range(1, 8, 1) var pixel_size: int = 3
@export var outline_color := Color("170f33")
@export var wing_dark := Color("2b2070")
@export var wing_shade := Color("4636b8")
@export var wing_color := Color("6a4ff0")
@export var wing_light := Color("9d8cff")
@export var spot_color := Color("ffd36b")
@export var eye_spot_color := Color("fff4d6")
@export var body_color := Color("241a38")
@export var body_light := Color("4a3a66")
@export var shadow_color := Color(0.0, 0.0, 0.0, 0.28)
## The fan and the air of the windup, in the wings' tones.
@export var fan_color := Color(0.66, 0.58, 1.0, 0.9)
@export var fan_lock_color := Color(0.96, 0.95, 1.0, 1.0)
@export var fan_dark := Color(0.13, 0.08, 0.34, 0.6)
@export var air_color := Color(0.78, 0.72, 1.0, 0.75)
@export var leaf_color := Color(0.45, 0.68, 0.35, 0.9)

@export_category("Sound")
@export var flutter_stream: AudioStream
@export var windup_stream: AudioStream
@export var flap_stream: AudioStream
@export var flutter_volume_db: float = -16.0
## A rustle of the wings now and then in flight.
@export var flutter_gap := Vector2(0.5, 0.9)

## Every Butterfly in the tree: the ones _separation() keeps apart.
static var _swarm: Array[NelvarButterfly] = []

var _state := State.IDLE
var _state_time := 0.0
var _flap_cooldown_left := 0.0
var _dodge_cooldown_left := 0.0
var _aim_dir := Vector2.RIGHT
var _move_velocity := Vector2.ZERO
var _side := 1.0
var _target := Vector2.ZERO
var _retarget_left := 0.0
var _in_range_time := 0.0
var _dodge_dir := Vector2.RIGHT
## The bush it flies to or sits on (Vector2.INF: none, it circles _home).
var _perch := Vector2.INF
var _perched := false
var _perch_left := 0.0
var _perch_stuck := 0.0
var _home := Vector2.ZERO
var _height := 22.0
var _spin := 0.0
var _spin_speed := 0.0
var _anim_time := 0.0
var _phase := 0.0
var _flutter_left := 0.0
var _sit_open_left := 0.0
var _next_sit_open := 2.0
var _pose := -1
var _gust: NelvarButterflyGust
var _dust: NelvarRunnerDust
## The windup going on is for a gust from afar (late maps), not a flap.
var _far := false
var _far_cooldown_left := 0.0

@onready var shadow_sprite: Sprite2D = $Shadow/Sprite
@onready var body: Sprite2D = $Visual/Body
@onready var windup_sound: AudioStreamPlayer2D = $WindupSound


func _ready() -> void:
	super()
	_side = 1.0 if randf() < 0.5 else -1.0
	_phase = randf() * TAU
	_height = fly_height
	_home = global_position
	_flap_cooldown_left = randf_range(first_delay.x, first_delay.y)
	_far_cooldown_left = randf_range(far_gust_cooldown.x, far_gust_cooldown.y) * 0.5
	body.scale = Vector2.ONE * pixel_size
	body.offset = Vector2(CANVAS) * 0.5 - PIVOT
	shadow_sprite.texture = NelvarButterflyArt.shadow(self)
	shadow_sprite.scale = Vector2.ONE * pixel_size
	windup_sound.stream = windup_stream
	_gust = NelvarButterflyGust.new()
	_gust.length = gust_length
	_gust.half_angle = deg_to_rad(gust_half_angle_degrees)
	_gust.color = fan_color
	_gust.lock_color = fan_lock_color
	_gust.dark_color = fan_dark
	_gust.air_color = air_color
	add_child(_gust)
	move_child(_gust, 0)
	_dust = DUST_SCRIPT.new()
	add_child(_dust)
	_seek_player()
	_set_pose(Pose.FLY_1)
	_pick_perch()


func _enter_tree() -> void:
	_swarm.append(self)


func _exit_tree() -> void:
	_swarm.erase(self)


func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_seek_player()
	if _hold_left > 0.0:
		_move_velocity = Vector2.ZERO
		if _count_hold(delta):
			_kick(Vector2(-0.1, 0.12))
	else:
		_state_time -= delta
		_flap_cooldown_left -= delta
		_far_cooldown_left -= delta
		_dodge_cooldown_left -= delta
		if _state == State.IDLE or _state == State.APPROACH:
			_try_dodge()
		match _state:
			State.IDLE:
				_update_idle(delta)
			State.APPROACH:
				_update_approach(delta)
			State.WINDUP:
				_update_windup(delta)
			State.FLAP:
				_brake(delta)
				if _state_time <= 0.0:
					_enter(State.STALL, stall_duration)
			State.STALL:
				_brake(delta)
				if _state_time <= 0.0:
					_flap_cooldown_left = randf_range(flap_cooldown.x, flap_cooldown.y)
					_enter(State.APPROACH)
			State.DODGE:
				_move_velocity = _dodge_dir * dodge_speed
				if _state_time <= 0.0:
					_move_velocity *= 0.3
					_enter(State.APPROACH)
			State.TUMBLE:
				_brake(delta)
				if _state_time <= 0.0:
					_flap_cooldown_left = maxf(_flap_cooldown_left, 0.6)
					_enter(State.APPROACH)
	velocity = _move_velocity + _knockback_velocity
	move_and_slide()
	_settle_knockback(delta)


func _process(delta: float) -> void:
	if is_dead():
		return
	_anim_time += delta
	_update_look(delta)
	_update_flutter_sound(delta)


# --- what attacks do to it (NelvarEnemy) ---------------------------------------

func _on_hurt() -> void:
	_kick(Vector2(-0.14, 0.16))
	if _state == State.IDLE:
		_wake()


# A wave catches its open wings: it tumbles away and the flap is lost.
func _on_knockback() -> void:
	if _state == State.WINDUP or _state == State.FLAP:
		_tumble()


# R compression: held still; a windup it was in is lost and the flap waits again.
func _on_hold() -> void:
	if _state == State.WINDUP or _state == State.FLAP:
		_cancel_windup()
		_flap_cooldown_left = randf_range(flap_cooldown.x, flap_cooldown.y)
		_enter(State.APPROACH)
	elif _state == State.DODGE or _state == State.TUMBLE:
		_enter(State.APPROACH)
	_move_velocity = Vector2.ZERO


## It flies: the sky past the brinks does not take it.
func is_airborne() -> bool:
	return true


## The state it is in (for tests and the console).
func state() -> State:
	return _state


## The fan of the windup or the flap: where it points.
func aim_direction() -> Vector2:
	return _aim_dir


## True when a body of `radius` at `point` is in the fan.
func in_fan(point: Vector2, radius: float) -> bool:
	var to := point - global_position
	var distance := to.length()
	if distance > gust_length + radius:
		return false
	if distance <= radius + 4.0:
		return true
	var off := absf(_aim_dir.angle_to(to))
	return off <= deg_to_rad(gust_half_angle_degrees) + asin(minf(radius / distance, 1.0))


# --- states -------------------------------------------------------------------

func _enter(state_to: State, time: float = 0.0) -> void:
	_state = state_to
	_state_time = time


func _brake(delta: float) -> void:
	_move_velocity = _move_velocity.move_toward(Vector2.ZERO, acceleration * delta)


func _update_idle(delta: float) -> void:
	if _noticed():
		_wake()
		return
	if _perched:
		_brake(delta)
		_perch_left -= delta
		if _perch_left <= 0.0:
			_perched = false
			_pick_perch()
		return
	var target := _perch
	if _perch == Vector2.INF:
		# No bushes about: it circles where it is, and looks again now and then.
		target = _home + Vector2.from_angle(_anim_time * 0.7 + _phase) * 40.0
		_perch_left -= delta
		if _perch_left <= 0.0:
			_pick_perch()
	var to := target - global_position
	if _perch != Vector2.INF and to.length() < 6.0:
		_perched = true
		_perch_left = randf_range(perch_time.x, perch_time.y)
		_move_velocity = Vector2.ZERO
		return
	_fly_toward(to, idle_speed, delta)
	# A bush it cannot get to (behind trunks): another one.
	_perch_stuck = _perch_stuck + delta if velocity.length() < idle_speed * 0.3 else 0.0
	if _perch_stuck > 1.5:
		_pick_perch()


func _noticed() -> bool:
	if not _player_alive():
		return false
	if _player.global_position.distance_squared_to(global_position) > notice_range * notice_range:
		return false
	var player := _player as NelvarPlayer
	return player == null or player.can_see(global_position)


## Up from its bush, after the player.
func _wake() -> void:
	if _perched:
		for i in 5:
			_dust.emit(global_position + Vector2(randf_range(-8, 8), -perch_height + randf_range(-4, 4)),
				Vector2(randf_range(-60, 60), randf_range(-70, -20)), leaf_color,
				randf_range(0.6, 0.9), 1, -50.0, randf_range(10.0, 18.0))
	_perched = false
	_kick(Vector2(0.1, -0.12))
	_retarget_left = 0.0
	_flap_cooldown_left = maxf(_flap_cooldown_left, randf_range(first_delay.x, first_delay.y))
	_enter(State.APPROACH)


func _pick_perch() -> void:
	_perch_stuck = 0.0
	var spots := ground.resting_spots(global_position, perch_search) if ground != null \
		else PackedVector2Array()
	var choices: Array[Vector2] = []
	for spot in spots:
		# A little in front of the bush, so it is sorted over it.
		var at := spot + Vector2(0.0, 3.0)
		if at.distance_squared_to(_perch) > 4.0:
			choices.append(at)
	if choices.is_empty():
		_perch = Vector2.INF
		# It circles over land: blown over the sky, round the last land it had.
		if ground == null or ground.is_walkable(global_position):
			_home = global_position
		_perch_left = randf_range(perch_time.x, perch_time.y)
		return
	_perch = choices.pick_random()


func _update_approach(delta: float) -> void:
	if not _player_alive() or _player.global_position.distance_squared_to(global_position) \
			> forget_range * forget_range:
		_pick_perch()
		_enter(State.IDLE)
		return
	_retarget_left -= delta
	if _retarget_left <= 0.0:
		_retarget_left = retarget_time
		_target = _approach_point()
	var to_target := _target - global_position
	var slow := clampf(to_target.length() / 60.0, 0.3, 1.0)
	_fly_toward(to_target, fly_speed * slow, delta)
	var distance := global_position.distance_to(_player.global_position)
	if _far_gust_due(distance):
		_start_windup(true)
		return
	var in_range := distance >= strike_range.x and distance <= strike_range.y
	_in_range_time = _in_range_time + delta if in_range else 0.0
	if _flap_cooldown_left <= 0.0 and in_range \
			and (to_target.length() < arrive_distance or _in_range_time > settle_time) \
			and not test_move(global_transform, (_player.global_position - global_position) * 0.9):
		_start_windup()


# Weaving toward `to` at `speed`, round trunks, apart from the other Butterflies.
func _fly_toward(to: Vector2, speed: float, delta: float) -> void:
	var wanted := Vector2.ZERO
	var distance := to.length()
	if distance > 6.0:
		var way := to / distance
		wanted = _steer(way) * speed
		wanted += way.orthogonal() * sin(_anim_time * wobble_rate + _phase) * speed * wobble
	wanted = (wanted + _separation() * fly_speed).limit_length(maxf(speed, fly_speed * 0.5))
	_move_velocity = _move_velocity.move_toward(wanted, acceleration * delta)


## Where it hangs to flap: on the land side of the player (away from the nearest brink),
## or, with no brink near, toward its own side of them. Kept over land.
func _approach_point() -> Vector2:
	var player_at := _player.global_position
	var from_player := global_position - player_at
	if from_player.length_squared() < 1.0:
		from_player = Vector2.RIGHT * _side
	var way := from_player.normalized().rotated(_side * orbit_angle)
	var drop := ground.nearest_drop(player_at, edge_reach) if ground != null else Vector2.INF
	if drop != Vector2.INF and player_at.distance_squared_to(drop) > 1.0:
		way = (player_at - drop).normalized()
	if _over_land(player_at, way):
		return player_at + way * hover_distance
	for turn in LAND_TURNS:
		var turned := way.rotated(turn * _side)
		if _over_land(player_at, turned):
			return player_at + turned * hover_distance
	return player_at + from_player.normalized() * hover_distance


func _over_land(from: Vector2, way: Vector2) -> bool:
	if ground == null:
		return true
	return ground.is_walkable(from + way * hover_distance) \
		and ground.is_walkable(from + way * hover_distance * 0.5)


func _separation() -> Vector2:
	return NelvarLowFlight.separation(self, _swarm, separation_radius)


# Round trunks, keeping to the land (NelvarLowFlight.steer).
func _steer(direction: Vector2) -> Vector2:
	return NelvarLowFlight.steer(self, ground, direction, _side)


## A gust from afar is due: a late map, the cooldowns over, the player at far_gust_range
## with nothing between.
func _far_gust_due(distance: float) -> bool:
	if not is_late() or _far_cooldown_left > 0.0 or _flap_cooldown_left > 0.0:
		return false
	if distance < far_gust_range.x or distance > far_gust_range.y:
		return false
	return not test_move(global_transform, (_player.global_position - global_position) * 0.9)


## `far`: the long windup of a gust from afar (no fan on the ground: its arc is seen instead).
func _start_windup(far: bool = false) -> void:
	_far = far
	_enter(State.WINDUP, far_gust_windup if far else windup_duration)
	_aim_dir = (_player.global_position - global_position).normalized()
	_move_velocity *= 0.3
	_kick(Vector2(0.2, -0.1))
	if windup_sound.stream != null:
		windup_sound.volume_db = -3.0
		windup_sound.play()
	if not far:
		_gust.aim(_aim_dir, 0.0, false)


func _update_windup(delta: float) -> void:
	_move_velocity = _move_velocity.move_toward(Vector2.ZERO, acceleration * 2.0 * delta)
	var locked := _state_time <= aim_lock_time
	if not locked and _player_alive():
		var wanted := (_player.global_position - global_position).angle()
		_aim_dir = Vector2.from_angle(rotate_toward(_aim_dir.angle(), wanted, aim_turn_speed * delta))
	if not _far:
		_gust.aim(_aim_dir, 1.0 - _state_time / maxf(windup_duration, 0.01), locked)
	if randf() < 0.45:
		_gust.pull_air(Vector2(0.0, -_height))
	if _state_time <= 0.0:
		if _far:
			_send_far_gust()
		else:
			_flap()


## The long windup ends: the arc runs off along the ground the way it aimed; it hangs after
## the beat as after a flap.
func _send_far_gust() -> void:
	_far = false
	_far_cooldown_left = randf_range(far_gust_cooldown.x, far_gust_cooldown.y)
	_enter(State.FLAP, flap_time)
	_kick(Vector2(-0.25, 0.2))
	_move_velocity = -_aim_dir * 70.0
	NelvarOneShotSound.play(get_parent(), flap_stream, global_position, -2.0, 0.8, 0.0)
	var parent := get_parent()
	if parent == null:
		return
	var arc: Area2D = FAR_GUST_SCRIPT.new()
	arc.speed = far_gust_speed
	arc.max_distance = far_gust_distance
	arc.half_width = far_gust_half_width
	arc.push = far_gust_push
	arc.push_time = far_gust_push_time
	arc.enemy_push = enemy_push
	arc.ground = ground
	arc.color = fan_color
	arc.dark_color = fan_dark
	parent.add_child(arc)
	arc.launch(global_position + _aim_dir * 20.0, _aim_dir)


## The flap: the fan becomes a gust; the player and enemies in it are pushed.
func _flap() -> void:
	_enter(State.FLAP, flap_time)
	_gust.blow(_aim_dir, flap_time)
	_kick(Vector2(-0.25, 0.2))
	_move_velocity = -_aim_dir * 70.0
	NelvarOneShotSound.play(get_parent(), flap_stream, global_position, -2.0, 1.0, 0.0)
	for i in 6:
		var way := _aim_dir.rotated(randf_range(-0.5, 0.5))
		_dust.emit(global_position + way * randf_range(10.0, 30.0),
			way * randf_range(120.0, 260.0), Color(0.86, 0.84, 0.95, 0.7), randf_range(0.3, 0.45), 2)
	var player := _player as NelvarPlayer
	if player != null and _player_alive() and not player.is_airborne() \
			and in_fan(player.global_position, NelvarPlayer.BODY_RADIUS):
		var way := (player.global_position - global_position).normalized()
		player.take_damage(flap_damage, global_position)
		player.shove(way * flap_push, flap_push_time)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as NelvarEnemy
		if enemy == null or enemy == self or enemy.is_dead() or enemy.is_airborne():
			continue
		if in_fan(enemy.global_position, 10.0):
			enemy.apply_knockback((enemy.global_position - global_position).normalized() * enemy_push)


func _tumble() -> void:
	_cancel_windup()
	_enter(State.TUMBLE, tumble_time)
	_move_velocity = Vector2.ZERO
	_spin_speed = tumble_spin * (1.0 if _knockback_velocity.x >= 0.0 else -1.0)
	_flap_cooldown_left = maxf(_flap_cooldown_left, tumble_time + 0.6)
	_kick(Vector2(0.25, -0.25))


func _cancel_windup() -> void:
	_far = false
	_fade_out(windup_sound, 0.08)
	_gust.clear()


# --- dodging shots ----------------------------------------------------------------

func _try_dodge() -> void:
	if _dodge_cooldown_left > 0.0 or not _player_alive():
		return
	if _player.global_position.distance_squared_to(global_position) <= dodge_min_distance * dodge_min_distance:
		return
	for node in get_tree().get_nodes_in_group(&"player_shots"):
		var shot := node as NelvarWindProjectile
		if shot == null or shot.is_queued_for_deletion():
			continue
		var side := _threat(shot, global_position)
		if is_nan(side):
			continue
		var away := shot.direction.orthogonal() * (side if absf(side) > 0.5 else _side)
		away = away.normalized()
		for way in [away, -away]:
			var end: Vector2 = global_position + way * dodge_speed * dodge_time
			if (ground == null or ground.is_walkable(end)) and not test_move(global_transform, way * 24.0) \
					and not _shot_at(end):
				_dodge(way)
				return
		_dodge(away)
		return


## How far to the side (signed) the shot will pass the collider if it is coming at a body
## at `at` within dodge_lookahead, or NAN.
func _threat(shot: NelvarWindProjectile, at: Vector2) -> float:
	var shape := _threat_shape()
	return NelvarShotThreat.side(shot, at + collision_shape.position, shape.x, shape.y, dodge_lookahead)


func _shot_at(point: Vector2) -> bool:
	var shape := _threat_shape()
	return NelvarShotThreat.any(get_tree(), point + collision_shape.position, shape.x, shape.y, dodge_lookahead)


## The collider's reach (its radius and the margin) and half its straight middle.
func _threat_shape() -> Vector2:
	var capsule := collision_shape.shape as CapsuleShape2D
	if capsule == null:
		return Vector2(12.0 + dodge_margin, 0.0)
	return Vector2(capsule.radius + dodge_margin, capsule.height * 0.5 - capsule.radius)


func _dodge(way: Vector2) -> void:
	_dodge_dir = way
	_dodge_cooldown_left = dodge_cooldown
	_perched = false
	_kick(Vector2(-0.2, 0.15))
	_enter(State.DODGE, dodge_time)


func is_dodging() -> bool:
	return _state == State.DODGE


# --- look -----------------------------------------------------------------------

func _update_look(delta: float) -> void:
	_spring(delta, 170.0, 11.0)
	var pose := Pose.FLY_1
	var height := fly_height
	var shake := 0.0
	var beat := int((_anim_time + _phase) * flutter_rate) % 4
	var bob := 1.0 if beat == 2 else (-1.0 if beat == 0 else 0.0)
	match _state:
		State.IDLE, State.APPROACH:
			pose = [Pose.FLY_0, Pose.FLY_1, Pose.FLY_2, Pose.FLY_3][beat]
			if _state == State.IDLE and _perched:
				height = perch_height
				bob = 0.0
				pose = Pose.SIT
				_next_sit_open -= delta
				if _next_sit_open <= 0.0:
					_next_sit_open = randf_range(2.0, 4.5)
					_sit_open_left = 0.35
				if _sit_open_left > 0.0:
					_sit_open_left -= delta
					pose = Pose.FLY_1
		State.DODGE:
			pose = [Pose.FLY_0, Pose.FLY_2][int(_anim_time * flutter_rate * 2.0) % 2]
		State.WINDUP:
			pose = Pose.OPEN
			bob = 0.0
			shake = 1.0 if int(_anim_time * 30.0) % 2 == 0 else -1.0
		State.FLAP:
			pose = Pose.FLAP
			bob = 0.0
		State.STALL:
			height = stall_height
			pose = Pose.STALL if int(_anim_time * 3.0) % 2 == 0 else Pose.FLY_1
			bob = 0.0
		State.TUMBLE:
			pose = Pose.TUMBLE
			height = fly_height * 0.7
			bob = 0.0
	if _hold_left > 0.0:
		pose = Pose.STALL
		height = fly_height * 0.8
		shake = 1.0 if int(_anim_time * 25.0) % 2 == 0 else -1.0
		bob = 0.0
	_set_pose(pose)
	_height = move_toward(_height, height, 70.0 * delta)
	if _state == State.TUMBLE:
		_spin += _spin_speed * delta
		_spin_speed = move_toward(_spin_speed, 0.0, tumble_spin * delta)
	else:
		_spin = move_toward(_spin, roundf(_spin / TAU) * TAU, 20.0 * delta)
	visual.position = Vector2(shake * pixel_size, -roundf(_height) - bob * pixel_size)
	visual.rotation = _spin
	visual.scale = (Vector2.ONE + _pulse) * _appear
	var span := 1.35 if pose == Pose.OPEN else (0.8 if pose == Pose.SIT else 1.0)
	shadow.scale = Vector2(span, 1.0) * _appear * lerpf(1.0, 0.8, clampf(_height / 40.0, 0.0, 1.0))


## Every look (NelvarEnemy).
func ask_looks() -> void:
	for pose: Pose in Pose.values():
		NelvarButterflyArt.body(self, pose)


func _set_pose(pose: Pose) -> void:
	if pose == _pose:
		return
	_pose = pose
	body.texture = NelvarButterflyArt.body(self, pose)


func _update_flutter_sound(delta: float) -> void:
	if flutter_stream == null or _perched or _state in [State.WINDUP, State.FLAP, State.TUMBLE]:
		return
	_flutter_left -= delta
	if _flutter_left > 0.0:
		return
	_flutter_left = randf_range(flutter_gap.x, flutter_gap.y)
	NelvarOneShotSound.play(get_parent(), flutter_stream, global_position, flutter_volume_db,
		randf_range(0.92, 1.08), 0.0)


func _break_off() -> void:
	_cancel_windup()


# The wings come apart into scales that twirl down and fade; the body drops.
func _on_death() -> void:
	_move_velocity = Vector2.ZERO
	var at := global_position + Vector2(0.0, -_height)
	var colors := [wing_color, wing_light, wing_shade, spot_color, wing_dark]
	for i in 18:
		var out := Vector2.from_angle(randf() * TAU)
		_dust.emit(at + out * randf_range(4.0, 16.0), out * randf_range(40.0, 110.0) + Vector2(0.0, -20.0),
			colors[i % colors.size()], randf_range(0.8, 1.3), 1, -35.0, randf_range(10.0, 22.0))
	_set_pose(Pose.TUMBLE)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(visual, "position:y", visual.position.y + _height * 0.7, death_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(visual, "rotation", visual.rotation + 1.2, death_duration)
	tween.tween_property(visual, "modulate:a", 0.0, death_duration)
	tween.tween_property(shadow, "modulate:a", 0.0, death_duration)
	tween.chain().tween_callback(_finish_death)


func _finish_death() -> void:
	if _leave_behind(_dust):
		_dust.release()
	queue_free()
