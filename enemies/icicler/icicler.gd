class_name NelvarIcicler
extends NelvarEnemy
## Сосульник: the ice cave's ambush, a clever icicle with eyes. It comes only on the ceiling
## of the dark cave, out of the sun (NelvarGround.ceiling_at, NelvarEnemyKind.ceiling) and lives there out of
## sight and out of reach (is_hidden(): off the Enemies layer, compression does not pick it).
##
## 1. On the ceiling (CEILING). Its shadow point crawls after the player, slower than a step,
##    and never leaves its own ceiling (without one: a circle of `free_leash` round where it
##    came). Now and then a few snowflakes fall from over it.
## 2. The drop. When the point has caught a player standing on the ground over firm floor
##    (`drop_reach`), snow pours from above and a shadow grows on the floor (AIM, 1.2 s); it
##    follows the player slower than half a step, and `aim_lock` before the fall it stops
##    and a light ring shows round it. It falls (FALL) and hurts whoever is in the ring on
##    the ground: the player (`impact_damage`) and enemies (`prey_damage`).
## 3. Stuck in the floor (STUCK, 3 s): an obstacle (on the World layer), pushes do not move
##    it, hits hurt it more (`stuck_damage_scale`). `rise_warn` before the end it shakes and
##    the cracks run wider; it pulls itself out (RISE) and stands on its little legs.
## 4. On foot to its death. It runs at the player (CHASE, sliding on ice) to the distance of
##    its thrust and keeps it (backing off a player too near), and from `thrust_range`
##    with a clear line it lies down sideways, point at the player (WINDUP):
##    the strip of the thrust shows on the floor, follows the player, fixes `thrust_lock`
##    before the thrust and turns light. The thrust (THRUST) runs along the strip and hurts
##    the player on it; a wall catches the point (WALL_STUCK). Then it gets up (RECOVER).
##    A push or compression in the windup breaks it off (STAGGER).
##
## On a late map (is_late()) its fall shakes cascade_count small icicles off the ceiling
## (cascade_icicle.gd, not enemies): from the impact toward the player, cascade_spacing
## apart, each with its own growing shadow and snow; they drop one after another
## (cascade_first, then every cascade_step). A step across the line is enough; a player in
## flight is not hit. Only over firm floor under its ceiling: the line ends where that ends.
##
## Its origin is the point of its shadow on the floor; the body hangs _height above it.
## It never goes back up: after the fall it is a ground enemy till it dies.

enum State { CEILING, AIM, FALL, STUCK, RISE, CHASE, WINDUP, THRUST, RECOVER, WALL_STUCK, STAGGER }
enum Pose { FALL, STUCK_0, STUCK_1, RISE_0, RISE_1, RISE_2, RUN_0, RUN_1, LANCE_SIDE, LANCE_UP,
	LANCE_DOWN, DEATH }

const CANVAS := Vector2i(36, 32)
## The texel at its origin (the floor under its base) on every pose's canvas.
const PIVOT := Vector2(18.0, 29.0)
const LAYER_WORLD := 1
const LAYER_ENEMIES := 8
## On foot it is stopped by the walls, the things and the brinks.
const GROUND_MASK := 1 | NelvarGround.EDGE_LAYER
const BODY_RADIUS := 10.0
## Lying sideways, its point is this far ahead of its origin (world units).
const TIP_REACH := 33.0
## The enemies' bodies it runs into in the thrust (round its point).
const PREY_REACH := 22.0
## The windup's lying down takes this long of it.
const TURN_TIME := 0.25
## Lying side on: its middle over its origin (world units), and the most it tilts to a
## slanting aim (radians).
const LANCE_MIDDLE := 24.0
const LANCE_TILT := 0.9
const CASCADE_SCRIPT := preload("res://enemies/icicler/cascade_icicle.gd")

@export_category("Ceiling")
@export var ceiling_height: float = 420.0
@export var crawl_speed: float = 160.0
@export var crawl_acceleration: float = 400.0
## Without a ceiling of the map's (a test, the console off a dark ceiling): a circle this wide
## round where it came.
@export var free_leash: float = 400.0
## Snowflakes from over it now and then.
@export var flake_gap := Vector2(2.0, 4.0)

@export_category("Drop")
@export var drop_reach: float = 50.0
@export var drop_delay: float = 2.5
## The floor under the shadow must be firm this far round (NelvarGround.is_firm_drop).
@export var firm_radius: float = 24.0
@export var aim_time: float = 1.2
@export var aim_follow: float = 140.0
@export var aim_lock: float = 0.4
@export var fall_time: float = 0.15
@export var impact_radius: float = 34.0
@export var impact_damage: float = 20.0
@export var prey_damage: float = 30.0

@export_category("Cascade")
## On a late map the fall shakes this many small icicles loose (from x to y)…
@export var cascade_count := Vector2i(2, 3)
## …in a line toward the player this far apart (the first this far from the impact)…
@export var cascade_spacing: float = 44.0
## …the first dropping this long after the impact, each next cascade_step later…
@export var cascade_first: float = 0.55
@export var cascade_step: float = 0.25
## …each hurting a player on the ground this near.
@export var cascade_radius: float = 18.0
@export var cascade_damage: float = 8.0

@export_category("Stuck")
@export var stuck_time: float = 3.0
@export var stuck_damage_scale: float = 1.5
@export var rise_warn: float = 0.6
@export var rise_time: float = 0.5

@export_category("Chase")
@export var chase_speed: float = 200.0
@export var chase_acceleration: float = 900.0
@export var min_grip: float = 0.35
## It closes to this far and keeps there (the thrust's own distance); nearer than
## thrust_range.x + `back_off` it steps back, so it is never too close to thrust.
@export var lance_distance: float = 100.0
@export var back_off: float = 20.0

@export_category("Thrust")
## The player between these (world units) and on the ground, nothing in the way.
@export var thrust_range := Vector2(40.0, 160.0)
@export var windup_time: float = 0.6
@export var thrust_lock: float = 0.25
@export var aim_turn_speed: float = 5.0
@export var thrust_distance: float = 130.0
@export var thrust_time: float = 0.2
@export var thrust_width: float = 16.0
@export var thrust_damage: float = 14.0
@export var recover_time: float = 0.8
@export var wall_stuck: float = 1.2
@export var stagger_time: float = 0.6
@export var thrust_cooldown := Vector2(1.2, 2.0)
## The first thrust after it got up, no sooner.
@export var first_thrust: float = 0.6

@export_category("Visual")
@export_range(1, 8, 1) var pixel_size: int = 3
@export var body_color := Color("dff4ff")
@export var shade_color := Color("8fc3de")
@export var light_color := Color("f6fdff")
@export var outline_color := Color("3c5f7e")
@export var eye_color := Color("7fe8f2")
@export var crack_color := Color("5d86a6")
@export var shadow_color := Color(0.03, 0.05, 0.1, 0.6)
@export var snow_color := Color("eef6ff")
@export var ring_color := Color(0.9, 0.97, 1.0, 0.95)
@export var ring_flash := Color(1.0, 1.0, 1.0, 1.0)
@export var ring_dark := Color(0.04, 0.06, 0.12, 0.7)
@export var strip_color := Color(0.82, 0.93, 1.0, 0.9)
@export var strip_lock_color := Color(1.0, 1.0, 1.0, 1.0)

@export_category("Sound")
@export var crack_stream: AudioStream
@export var impact_stream: AudioStream
@export var rise_stream: AudioStream
@export var windup_stream: AudioStream
@export var thrust_stream: AudioStream

var _state := State.CEILING
var _state_time := 0.0
var _state_length := 0.0
var _height := 420.0
var _grounded := false
var _layer := -1
var _move_velocity := Vector2.ZERO
## Its ceiling (ground.ceiling_at where it came), -1: the free circle round _home.
var _ceiling := -1
var _home := Vector2.ZERO
var _age := 0.0
var _locked := false
var _warned := false
var _aim := Vector2.RIGHT
var _thrust_from := Vector2.ZERO
var _thrust_hit := false
var _cooldown_left := 0.0
var _flake_left := 0.0
var _facing := 1.0
var _anim_time := 0.0
var _step := 0.0
var _pose := -1
var _cracks := -1
var _circle_shape: CircleShape2D

@onready var body: Sprite2D = $Visual/Body
@onready var glint: Node2D = $Visual/Glint
@onready var mark: NelvarIciclerMark = $Shadow
@onready var thrust_mark: NelvarIciclerThrustMark = $ThrustMark
@onready var snow: CPUParticles2D = $Snow
@onready var flakes: CPUParticles2D = $Flakes


func _ready() -> void:
	super()
	_home = global_position
	_ceiling = ground.ceiling_at(_home) if ground != null else -1
	_height = ceiling_height
	_flake_left = randf_range(0.5, flake_gap.y)
	body.scale = Vector2.ONE * pixel_size
	body.offset = Vector2(CANVAS) * 0.5 - PIVOT
	_circle_shape = (collision_shape.shape as CircleShape2D).duplicate()
	_circle_shape.radius = BODY_RADIUS
	collision_shape.shape = _circle_shape
	mark.setup(self)
	thrust_mark.setup(self)
	glint.draw.connect(_draw_glint)
	for particles in [snow, flakes]:
		particles.scale_amount_min = NelvarPixelArt.PIXEL
		particles.scale_amount_max = NelvarPixelArt.PIXEL
		particles.color = snow_color
		particles.emitting = false
	_seek_player()
	_set_grounded(false)
	_enter(State.CEILING)
	_sync_layers()
	_update_look(0.0)


func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_seek_player()
	_age += delta
	_cooldown_left -= delta
	if _hold_left > 0.0:
		_move_velocity = Vector2.ZERO
		if _count_hold(delta):
			_kick(Vector2(-0.1, 0.12))
	else:
		_state_time -= delta
		match _state:
			State.CEILING:
				_update_ceiling(delta)
			State.AIM:
				_update_aim(delta)
			State.FALL:
				_update_fall()
			State.STUCK:
				_update_stuck()
			State.RISE:
				if _state_time <= 0.0:
					_cooldown_left = maxf(_cooldown_left, first_thrust)
					_enter(State.CHASE)
			State.CHASE:
				_update_chase(delta)
			State.WINDUP:
				_update_windup(delta)
			State.THRUST:
				_move_velocity = _aim * thrust_distance / maxf(thrust_time, 0.01)
			State.RECOVER, State.STAGGER:
				_brake(delta, 2.0)
				if _state_time <= 0.0:
					_enter(State.CHASE)
			State.WALL_STUCK:
				_move_velocity = Vector2.ZERO
				if _state_time <= 0.0:
					_enter(State.RECOVER, recover_time)
	if _grounded:
		if _state == State.STUCK or _state == State.RISE or _state == State.WALL_STUCK:
			_knockback_velocity = Vector2.ZERO
		velocity = _move_velocity + _knockback_velocity
		move_and_slide()
		if _state == State.THRUST:
			_update_thrust()
		_settle_knockback(delta, _grip())
	else:
		_knockback_velocity = Vector2.ZERO
	_sync_layers()


func _process(delta: float) -> void:
	if is_dead():
		return
	_anim_time += delta
	_update_look(delta)


# --- what attacks and the map do to it (NelvarEnemy) ----------------------------

## Up on the ceiling and falling: the map's drops, the water and the geysers do not reach it.
func is_airborne() -> bool:
	return not _grounded


## On the ceiling and aiming from it: out of sight and out of reach.
func is_hidden() -> bool:
	return _state == State.CEILING or _state == State.AIM


## Out of reach up there; in the floor (and pulling out of it) it cracks under hits.
func _absorb(amount: float, _from: Vector2) -> float:
	if not _grounded:
		return 0.0
	if _state == State.STUCK or _state == State.RISE:
		return amount * stuck_damage_scale
	return amount


## Nothing pushes it up there; frozen in the floor it is only rocked (_on_knockback).
func apply_knockback(force: Vector2) -> void:
	if not _grounded:
		return
	super(force)


## Compression does not reach it up there.
func apply_hold(duration: float) -> void:
	if not _grounded:
		return
	super(duration)


func _on_hurt() -> void:
	_kick(Vector2(-0.12, 0.14))


func _on_knockback() -> void:
	match _state:
		State.STUCK, State.RISE, State.WALL_STUCK:
			_knockback_velocity = Vector2.ZERO
			_kick(Vector2(0.08, -0.06))
		State.WINDUP, State.THRUST:
			_stagger()


# Compression: frozen in the floor it is held there (the clock of STUCK stops); in the
# windup or the thrust it loses it.
func _on_hold() -> void:
	_move_velocity = Vector2.ZERO
	if _state == State.WINDUP or _state == State.THRUST:
		_stagger()


## The state it is in (tests and the console).
func state() -> State:
	return _state


## The body's height over its shadow.
func height() -> float:
	return _height


## True while the ring of the fall or the strip of the thrust is fixed.
func is_locked() -> bool:
	return _locked


## The way of the thrust (unit).
func aim() -> Vector2:
	return _aim


## Seconds left in the state it is in.
func state_left() -> float:
	return _state_time


# --- states ---------------------------------------------------------------------

func _enter(state_to: State, time: float = 0.0) -> void:
	_state = state_to
	_state_time = time
	_state_length = time


func _progress() -> float:
	return clampf(1.0 - _state_time / maxf(_state_length, 0.001), 0.0, 1.0)


func _set_grounded(on: bool) -> void:
	_grounded = on
	collision_mask = GROUND_MASK if on else 0


func _grip() -> float:
	return maxf(ground.grip_at(global_position) if ground != null else 1.0, min_grip)


func _brake(delta: float, strength := 1.0) -> void:
	_move_velocity = _move_velocity.move_toward(Vector2.ZERO, chase_acceleration * strength * _grip() * delta)


## The point is on its own ceiling.
func _on_ceiling(point: Vector2) -> bool:
	if _ceiling >= 0 and ground != null:
		return ground.ceiling_at(point) == _ceiling
	return point.distance_to(_home) <= free_leash


## The floor at the point takes the fall.
func _firm(point: Vector2) -> bool:
	return ground == null or ground.is_firm_drop(point, firm_radius)


## The player is there, alive, on the ground (not in flight, not falling into a drop).
func _player_on_ground() -> bool:
	if not _player_alive():
		return false
	var player := _player as NelvarPlayer
	return player == null or not (player.is_airborne() or player.is_falling())


## The shadow point a step toward `target` at `speed`, kept on its ceiling: it slides
## along the edge (one axis at a time) and stops where neither will do.
func _crawl_to(target: Vector2, speed: float, delta: float, firm := false) -> void:
	var step := (target - global_position).limit_length(speed * delta)
	for move: Vector2 in [step, Vector2(step.x, 0.0), Vector2(0.0, step.y)]:
		if move.length_squared() < 0.0001:
			continue
		var next := global_position + move
		if _on_ceiling(next) and (not firm or _firm(next)):
			global_position = next
			return


func _update_ceiling(delta: float) -> void:
	_height = ceiling_height
	_flake_left -= delta
	if _flake_left <= 0.0:
		_flake_left = randf_range(flake_gap.x, flake_gap.y)
		flakes.restart()
	if not _player_alive():
		_move_velocity = Vector2.ZERO
		return
	var to := _player.global_position - global_position
	var wanted := to.normalized() * minf(crawl_speed, to.length() * 4.0) if to.length() > 1.0 else Vector2.ZERO
	_move_velocity = _move_velocity.move_toward(wanted, crawl_acceleration * delta)
	var before := global_position
	_crawl_to(global_position + _move_velocity * delta, INF, delta)
	if global_position.is_equal_approx(before):
		_move_velocity = Vector2.ZERO
	if _age >= drop_delay and _player_on_ground() \
			and _player.global_position.distance_to(global_position) <= drop_reach and _firm(global_position):
		_start_aim()


func _start_aim() -> void:
	_locked = false
	_move_velocity = Vector2.ZERO
	snow.emitting = true
	NelvarOneShotSound.play(get_parent(), crack_stream, global_position, -6.0, randf_range(0.95, 1.05), 0.0)
	_enter(State.AIM, aim_time)


func _update_aim(delta: float) -> void:
	if not _locked:
		if _state_time <= aim_lock:
			_locked = true
			NelvarOneShotSound.play(get_parent(), crack_stream, global_position, -1.0, randf_range(0.85, 0.92), 0.0)
		elif _player_alive():
			_crawl_to(_player.global_position, aim_follow, delta, true)
	if _state_time <= 0.0:
		snow.emitting = false
		_enter(State.FALL, fall_time)


func _update_fall() -> void:
	var t := _progress()
	_height = lerpf(ceiling_height, 0.0, t * t)
	if _state_time > 0.0:
		return
	_height = 0.0
	_set_grounded(true)
	_impact()
	_locked = false
	_warned = false
	_enter(State.STUCK, stuck_time)


## Whoever is in the ring on the ground: the player and the enemies.
func _impact() -> void:
	var hit := false
	if _player_on_ground() and _player.global_position.distance_to(global_position) <= impact_radius:
		_player.call("take_damage", impact_damage, global_position)
		hit = true
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if enemy != self and is_instance_valid(enemy) and not enemy.is_dead() \
				and enemy.global_position.distance_to(global_position) <= impact_radius:
			enemy.take_damage(prey_damage, global_position)
			hit = true
	_kick(Vector2(0.25, -0.3))
	var parent := get_parent()
	if is_late():
		_shake_cascade()
	if parent != null:
		NelvarPixelBurst.spawn(parent, global_position + Vector2(0.0, -6.0), light_color, 10,
			Vector2(60.0, 170.0), 0.5, 80.0, 420.0)
		NelvarPixelBurst.spawn(parent, global_position + Vector2(0.0, -4.0), snow_color, 8,
			Vector2(40.0, 110.0), 0.7, 90.0, 300.0)
	NelvarOneShotSound.play(parent, impact_stream, global_position, -1.0 if hit else -3.0,
		randf_range(0.95, 1.05), 0.0)


## The small icicles its fall shakes loose (a late map), in a line toward the player (any
## way when they stand on it), over firm floor under its ceiling. Returns how many.
func _shake_cascade() -> int:
	var parent := get_parent()
	if parent == null:
		return 0
	var way := Vector2.from_angle(randf() * TAU)
	if _player_alive() and _player.global_position.distance_to(global_position) > 8.0:
		way = global_position.direction_to(_player.global_position)
	var count := randi_range(cascade_count.x, maxi(cascade_count.x, cascade_count.y))
	var made := 0
	for i in count:
		var at := global_position + way * cascade_spacing * (i + 1)
		if not _on_ceiling(at) or not _firm(at):
			break
		var icicle: CASCADE_SCRIPT = CASCADE_SCRIPT.new()
		parent.add_child(icicle)
		icicle.setup(self, at, cascade_first + cascade_step * i, cascade_radius, cascade_damage)
		icicle.add_to_group(&"icicler_cascade")
		made += 1
	return made


func _update_stuck() -> void:
	_move_velocity = Vector2.ZERO
	if not _warned and _state_time <= rise_warn:
		_warned = true
		NelvarOneShotSound.play(get_parent(), rise_stream, global_position, -4.0, randf_range(0.95, 1.05), 0.0)
	if _state_time <= 0.0:
		_kick(Vector2(-0.2, 0.25))
		NelvarPixelBurst.spawn(get_parent(), global_position + Vector2(0.0, -4.0), snow_color, 6,
			Vector2(30.0, 90.0), 0.5, 70.0, 300.0)
		_enter(State.RISE, rise_time)


func _update_chase(delta: float) -> void:
	var wanted := Vector2.ZERO
	if _player_alive():
		var to := _player.global_position - global_position
		var distance := to.length()
		if distance > lance_distance:
			wanted = to / distance * chase_speed
		elif distance < thrust_range.x + back_off and distance > 0.01:
			wanted = -to / distance * chase_speed * 0.6
	_move_velocity = _move_velocity.move_toward(wanted, chase_acceleration * _grip() * delta)
	if absf(_move_velocity.x) > 20.0:
		_facing = signf(_move_velocity.x)
	_step += _move_velocity.length() * delta
	if _can_thrust():
		_start_windup()


func _can_thrust() -> bool:
	if _cooldown_left > 0.0 or not _player_on_ground():
		return false
	var distance := _player.global_position.distance_to(global_position)
	if distance < thrust_range.x or distance > thrust_range.y:
		return false
	var query := PhysicsRayQueryParameters2D.create(global_position, _player.global_position, LAYER_WORLD,
		[get_rid()])
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _start_windup() -> void:
	_aim = global_position.direction_to(_player.global_position)
	_locked = false
	_move_velocity *= 0.3
	NelvarOneShotSound.play(get_parent(), windup_stream, global_position, -3.0, randf_range(0.95, 1.05), 0.0)
	_enter(State.WINDUP, windup_time)


func _update_windup(delta: float) -> void:
	_brake(delta, 3.0)
	if not _locked:
		if _state_time <= thrust_lock:
			_locked = true
			_move_velocity = Vector2.ZERO
		elif _player_alive():
			var wanted := (_player.global_position - global_position).angle()
			_aim = Vector2.from_angle(rotate_toward(_aim.angle(), wanted, aim_turn_speed * delta))
	if _state_time <= 0.0:
		_start_thrust()


func _start_thrust() -> void:
	_thrust_from = global_position
	_thrust_hit = false
	_locked = true
	_move_velocity = _aim * thrust_distance / maxf(thrust_time, 0.01)
	_kick(Vector2(0.15, -0.1))
	NelvarOneShotSound.play(get_parent(), thrust_stream, global_position, -2.0, randf_range(0.95, 1.05), 0.0)
	_enter(State.THRUST, thrust_time)


## After the move: the player on the way the point went is hit (once); a wall catches the
## point; an enemy in the way stops it.
func _update_thrust() -> void:
	var tip := global_position + _aim * TIP_REACH
	if not _thrust_hit and _player_on_ground():
		var closest := Geometry2D.get_closest_point_to_segment(_player.global_position, _thrust_from, tip)
		if _player.global_position.distance_to(closest) <= thrust_width * 0.5 + NelvarPlayer.BODY_RADIUS:
			_thrust_hit = true
			_player.call("take_damage", thrust_damage, global_position)
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		if collision.get_normal().dot(_aim) < -0.55:
			_end_thrust()
			NelvarOneShotSound.play(get_parent(), impact_stream, tip, -6.0, randf_range(1.25, 1.4), 0.0)
			NelvarPixelBurst.spawn(get_parent(), tip, light_color, 6, Vector2(40.0, 110.0), 0.4, 80.0, 360.0)
			_kick(Vector2(0.2, -0.2))
			_enter(State.WALL_STUCK, wall_stuck)
			return
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if enemy != self and is_instance_valid(enemy) and enemy.global_position.distance_to(tip) <= PREY_REACH:
			_end_thrust()
			_enter(State.RECOVER, recover_time)
			return
	if _state_time <= 0.0 or global_position.distance_to(_thrust_from) >= thrust_distance:
		_end_thrust()
		_enter(State.RECOVER, recover_time)


func _end_thrust() -> void:
	_move_velocity = Vector2.ZERO
	_locked = false
	_cooldown_left = randf_range(thrust_cooldown.x, thrust_cooldown.y)


## Knocked out of the windup or the thrust: no thrust, a moment to come round.
func _stagger() -> void:
	_end_thrust()
	_enter(State.STAGGER, stagger_time)


## On the World layer frozen in the floor (an obstacle), on the Enemies layer on the ground,
## on none up on the ceiling (hits come from physics signals: deferred).
func _sync_layers() -> void:
	var layer := 0
	if _grounded and not is_dead():
		layer = LAYER_ENEMIES | (LAYER_WORLD if _state == State.STUCK else 0)
	if layer == _layer:
		return
	_layer = layer
	set_deferred("collision_layer", layer)


# --- look -----------------------------------------------------------------------

func _update_look(delta: float) -> void:
	_spring(delta, 170.0, 11.0)
	var pose := Pose.RUN_0
	var shake := 0.0
	var lift := 0.0
	var flip := 1.0
	match _state:
		State.AIM, State.FALL:
			pose = Pose.FALL
			lift = _height
			if _state == State.AIM and _locked:
				shake = 1.0 if int(_anim_time * 24.0) % 2 == 0 else -1.0
		State.STUCK:
			pose = Pose.STUCK_0
			if _state_time <= rise_warn or _hold_left > 0.0:
				pose = [Pose.STUCK_0, Pose.STUCK_1][int(_anim_time * 20.0) % 2]
		State.RISE:
			pose = [Pose.RISE_0, Pose.RISE_1, Pose.RISE_2][mini(int(_progress() * 3.0), 2)]
			lift = sin(_progress() * PI) * 18.0
		State.CHASE:
			pose = Pose.RUN_0
			if _move_velocity.length() > 30.0:
				pose = [Pose.RUN_0, Pose.RUN_1][int(_step / 18.0) % 2]
			flip = _facing
		State.WINDUP:
			var elapsed := _state_length - _state_time
			pose = Pose.RISE_2 if elapsed < TURN_TIME else _lance_pose()
		State.THRUST, State.WALL_STUCK:
			pose = _lance_pose()
		State.RECOVER:
			pose = _lance_pose() if _progress() < 0.5 else Pose.RISE_2
		State.STAGGER:
			pose = Pose.RISE_1
			shake = 1.0 if int(_anim_time * 14.0) % 2 == 0 else -1.0
	if pose == Pose.LANCE_SIDE or pose == Pose.RISE_1:
		flip = -1.0 if _aim.x < 0.0 else 1.0
	_set_pose(pose)
	visual.visible = _state != State.CEILING
	var texel := float(pixel_size)
	visual.position = (Vector2(shake * texel, -lift) / texel).round() * texel
	visual.scale = Vector2(flip, 1.0) * (Vector2.ONE + _pulse) * _appear
	# Side on, it tilts to the slant of its aim, about its own middle.
	visual.rotation = 0.0
	if pose == Pose.LANCE_SIDE:
		visual.rotation = clampf(wrapf(_aim.angle() - (0.0 if flip > 0.0 else PI), -PI, PI), -LANCE_TILT, LANCE_TILT)
		var middle := Vector2(0.0, -LANCE_MIDDLE)
		visual.position += middle - middle.rotated(visual.rotation)
	var cracks := 0.0
	var fade := 1.0
	if _state == State.STUCK:
		cracks = 1.0
		if _state_time <= rise_warn:
			cracks += 1.0 - _state_time / maxf(rise_warn, 0.01)
	elif _state == State.RISE:
		cracks = 2.0
		fade = 1.0 - _progress()
	var ring := (_state == State.AIM and _locked) or _state == State.FALL
	var flash := _state == State.FALL or (_state == State.AIM and _state_time <= 0.1)
	mark.show_mark(_state, _progress() if _state == State.AIM else 1.0, ring, flash, cracks, fade)
	if _state == State.WINDUP or _state == State.THRUST:
		var from := global_position if _state == State.WINDUP else _thrust_from
		var grow := clampf((_state_length - _state_time) / maxf(windup_time - thrust_lock, 0.01), 0.0, 1.0) \
			if _state == State.WINDUP else 1.0
		thrust_mark.show_strip(from, from + _aim * (thrust_distance + TIP_REACH), grow, _locked)
	else:
		thrust_mark.clear()
	glint.queue_redraw()


## Lying sideways, point along the aim: side on, or end on (up or down the screen).
func _lance_pose() -> Pose:
	if absf(_aim.y) <= 0.77:
		return Pose.LANCE_SIDE
	return Pose.LANCE_UP if _aim.y < 0.0 else Pose.LANCE_DOWN


## Every look (NelvarEnemy).
func ask_looks() -> void:
	for cracks in 4:
		for pose: Pose in Pose.values():
			NelvarIciclerArt.body(self, pose, cracks)


func _set_pose(pose: Pose) -> void:
	var cracks := clampi(int((1.0 - health / maxf(max_health, 1.0)) * 4.0), 0, 3)
	if pose == _pose and cracks == _cracks:
		return
	_pose = pose
	_cracks = cracks
	body.texture = NelvarIciclerArt.body(self, pose, cracks)


## Its point flashes white in the windup (brighter once the aim is fixed).
func _draw_glint() -> void:
	if is_dead() or _state != State.WINDUP or _state_length - _state_time < TURN_TIME:
		return
	var texel := float(pixel_size)
	var tip := NelvarIciclerArt.tip(_pose) * texel
	var color := light_color
	color.a = 1.0 if _locked else 0.55 + 0.45 * sin(_anim_time * 30.0)
	var size := 2 if _locked else 1
	for offset: Vector2 in [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var at := tip + offset * texel * size
		glint.draw_rect(Rect2((at / texel).floor() * texel, Vector2(texel, texel)), color)


func _break_off() -> void:
	_locked = false
	snow.emitting = false
	thrust_mark.clear()


# It splits into pieces in a spray of ice and fades.
func _on_death() -> void:
	_move_velocity = Vector2.ZERO
	_set_pose(Pose.DEATH)
	visual.visible = true
	glint.queue_redraw()
	mark.show_mark(State.CHASE, 1.0, false, false, 0.0, 1.0)
	var parent := get_parent()
	if parent != null:
		var at := global_position + Vector2(0.0, -24.0)
		NelvarPixelBurst.spawn(parent, at, light_color, 12, Vector2(60.0, 160.0), 0.6, 100.0, 380.0)
		NelvarPixelBurst.spawn(parent, at, shade_color, 8, Vector2(40.0, 120.0), 0.6, 100.0, 380.0)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(visual, "scale", visual.scale * Vector2(1.25, 0.85), death_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "modulate:a", 0.0, death_duration)
	tween.chain().tween_callback(queue_free)
