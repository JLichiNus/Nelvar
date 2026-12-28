class_name NelvarSkater
extends NelvarEnemy
## Конькобежец: the ice cave's pursuer, a pond skater on four long legs shod with blades of
## ice. It comes to the player by itself and never stands still.
##
## 1. The ring (CARVE). With open floor round the player it closes to `ring_radius` and skates
##    round them (`ring_offset` off its middle at most), cutting a shining groove (NelvarSkaterRing). Closed
##    (~1.85 s), the ice inside cracks and `crack_time` later spikes burst out of it. The
##    answer is to walk out, or to knock it off its ring: any push, hold or root breaks the
##    ring up. A player gone far outside, it gives up. One ring at a time in the world: the
##    others circle and wait.
## 2. The dash. Where it finds no room for a ring within `ring_patience` (a passage, a
##    cluttered hall) it crouches (WINDUP), a strip
##    on the floor shows the way, follows the player, fixes `dash_lock` before the dash and
##    turns light; then it shoots along it (DASH).
## 3. Into a wall, dashing or thrown there by a push, it sits dazed (STUNNED).
##
## It slides on ice: a push carries it far (knockback_scale, the ground's grip), into a drop
## too, and so may its dash; gliding by itself it stops at the brink. Touching it and its groove is harmless.
##
## On a late map (is_late()) another Skater near a ring being cut joins it (JOIN) from its own
## side: two cut one ring, and it closes sooner.

enum State { CHASE, JOIN, CARVE, WINDUP, DASH, RECOVER, STAGGER, STUNNED }
enum Pose { STAND, GLIDE, CUT, BRAKE, WINDUP, DASH, DIZZY }

const CANVAS := Vector2i(60, 48)
## The texel at its origin (the floor in the middle of its feet).
const PIVOT := Vector2(30.0, 31.0)
const LAYER_WORLD := 1
const GROUND_MASK := LAYER_WORLD | NelvarGround.EDGE_LAYER
const DUST_SCRIPT := preload("res://enemies/runner/runner_dust.gd")
## Angles tried in turn round an obstacle or a drop (radians), and how far ahead it looks.
const STEER_ANGLES: Array[float] = [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3]
const LOOK_AHEAD := 40.0
## The ring's middle is looked for toward the player and this far to the sides (radians).
const RING_TURNS: Array[float] = [0.0, 0.15, -0.15, 0.3, -0.3, 0.45, -0.45]
## The ring's room is asked at this many points of it, for a body this wide.
const RING_POINTS := 24
const RING_BODY := 16.0
## Seconds between looks for an attack (the ring's room is many queries).
const DECIDE_STEP := 0.15
## Off its place on the ring by this much, something stopped it.
const RING_SLACK := 24.0
## It rides into a ring along it, turned no more than this (radians) as it starts; only after
## `ANY_TURN_AFTER` seconds with no such ring it takes one with a sharper turn.
const SMOOTH_TURN := 0.5
const ANY_TURN_AFTER := 0.3
## The look: how far it glides in one cycle of strokes (a push of either side) and on the
## ring, and how fast it turns to its way (radians a second).
const STROKE_LENGTH := 190.0
const CUT_LENGTH := 170.0
const TURN_SPEED := 11.0

@export_category("Chase")
@export var chase_speed: float = 260.0
@export var chase_acceleration: float = 900.0
@export var min_grip: float = 0.35
## With no attack ready it circles the player this far off.
@export var wait_distance: float = 210.0
@export var first_delay := Vector2(0.6, 1.4)
@export var attack_cooldown := Vector2(2.5, 4.0)

@export_category("Ring")
@export var ring_radius: float = 120.0
@export var carve_speed: float = 408.0
## It looks for a ring with the player this far (the ring goes through where it stands)…
@export var ring_range := Vector2(75.0, 170.0)
## …the player at most this far off its middle…
@export var ring_offset: float = 55.0
## …and after this long (seconds) near them without room for one it dashes instead.
@export var ring_patience: float = 1.0
@export var crack_time: float = 0.6
@export var spikes_damage: float = 14.0
## The player this far outside the ring: it is left unfinished.
@export var give_up: float = 90.0
## A late map: it joins a ring being cut within this of it.
@export var join_range: float = 500.0

@export_category("Dash")
@export var dash_range := Vector2(90.0, 320.0)
@export var windup_time: float = 0.6
@export var dash_lock: float = 0.25
@export var aim_turn_speed: float = 5.0
@export var dash_speed: float = 750.0
@export var dash_distance: float = 300.0
@export var dash_width: float = 20.0
@export var dash_damage: float = 12.0

@export_category("Pauses")
@export var recover_time: float = 0.8
@export var stagger_time: float = 0.6
@export var wall_stun: float = 1.2
## A push at least this fast into a wall stuns it.
@export var wall_speed: float = 200.0

@export_category("Visual")
@export_range(1, 8, 1) var pixel_size: int = 3
@export var outline_color := Color("0b1024")
@export var body_deep := Color("241a4a")
@export var body_dark := Color("3b2c74")
@export var body_color := Color("5b48a4")
@export var body_light := Color("8f7fd6")
@export var leg_color := Color("4a3a8c")
@export var leg_back_color := Color("2c2258")
@export var band_color := Color("58e0f0")
@export var eye_color := Color("ffe08a")
@export var blade_color := Color("6fd2ea")
@export var blade_light := Color("f4feff")
@export var shadow_color := Color(0.0, 0.0, 0.0, 0.3)
@export var chip_color := Color("b9f3ff")
@export var star_color := Color("ffe27a")
@export var strip_color := Color(0.82, 0.93, 1.0, 0.9)
@export var strip_lock_color := Color(1.0, 1.0, 1.0, 1.0)

@export_category("Sound")
@export var carve_stream: AudioStream
@export var crack_stream: AudioStream
@export var spikes_stream: AudioStream
@export var windup_stream: AudioStream
@export var dash_stream: AudioStream
@export var bonk_stream: AudioStream

var _state := State.CHASE
var _state_time := 0.0
var _state_length := 0.0
var _cooldown_left := 0.0
var _decide_left := 0.0
## How long it has been ready and near the player with no room for a ring.
var _ring_wait := 0.0
var _move_velocity := Vector2.ZERO
var _side := 1.0
## The way it is seen to face (radians), and the heading painted for it (_turn_look).
var _heading := 0.0
var _heading_step := 0
var _aim := Vector2.RIGHT
var _locked := false
var _dash_from := Vector2.ZERO
var _dash_hit := false
var _ring: NelvarSkaterRing
var _ring_index := -1
## The cycle of its strokes, 0..1.
var _stroke := 0.0
var _chip_left := 0.0
var _anim_time := 0.0
## The look on the body now: pose, frame, heading, lean.
var _look := Vector4i(-1, 0, 0, 0)
var _dust: NelvarRunnerDust
var _probe := CircleShape2D.new()

@onready var body: Sprite2D = $Visual/Body
@onready var shadow_sprite: Sprite2D = $Shadow/Sprite
@onready var stars: Node2D = $Stars
@onready var strip: NelvarIciclerThrustMark = $Strip
@onready var carve_sound: AudioStreamPlayer2D = $CarveSound


func _ready() -> void:
	super()
	_side = 1.0 if randf() < 0.5 else -1.0
	_cooldown_left = randf_range(first_delay.x, first_delay.y)
	_probe.radius = RING_BODY
	body.scale = Vector2.ONE * pixel_size
	body.offset = Vector2(CANVAS) * 0.5 - PIVOT
	shadow_sprite.texture = NelvarSkaterArt.shadow(self)
	shadow_sprite.scale = Vector2.ONE * pixel_size
	strip.half_width = dash_width * 0.5
	strip.color = strip_color
	strip.lock_color = strip_lock_color
	carve_sound.stream = carve_stream
	stars.draw.connect(_draw_stars)
	_dust = DUST_SCRIPT.new()
	add_child(_dust)
	_seek_player()
	_heading = (_player.global_position - global_position).angle() if _player != null else 0.0
	_heading_step = roundi(_heading / NelvarSkaterArt.STEP)
	_set_look(Pose.STAND)


# Freed by someone else mid-ring (the spawner, a restart): the ring must not wait for it.
func _exit_tree() -> void:
	_leave_ring()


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
		_cooldown_left -= delta
		match _state:
			State.CHASE:
				_update_chase(delta)
			State.JOIN:
				_update_join(delta)
			State.CARVE:
				_update_carve(delta)
			State.WINDUP:
				_update_windup(delta)
			State.DASH:
				_move_velocity = _aim * dash_speed
			State.RECOVER, State.STAGGER, State.STUNNED:
				_brake(delta)
				if _state_time <= 0.0:
					_enter(State.CHASE)
	if is_rooted():
		_move_velocity = Vector2.ZERO
	if _state != State.DASH and _state != State.CARVE:
		_hold_brink()
	# On the ring its place is counted already with its cold and pace.
	var scale_by := 1.0 if _state == State.CARVE else cold_scale * pace
	velocity = _move_velocity * scale_by + _knockback_velocity
	move_and_slide()
	match _state:
		State.CARVE:
			_check_ring()
		State.DASH:
			_update_dash()
	_check_thrown()
	_settle_knockback(delta, _grip())


func _process(delta: float) -> void:
	if is_dead():
		return
	_anim_time += delta
	_update_look(delta)


# --- what attacks and the map do to it (NelvarEnemy) ----------------------------

func _on_hurt() -> void:
	_kick(Vector2(-0.12, 0.14))


func _on_knockback() -> void:
	if _state != State.STUNNED:
		_break_attack(State.STAGGER, stagger_time)


func _on_hold() -> void:
	_break_attack(State.CHASE, 0.0)
	_move_velocity = Vector2.ZERO


func _on_root() -> void:
	_break_attack(State.CHASE, 0.0)
	_move_velocity = Vector2.ZERO


## Into a ring, a windup or a dash: it is lost, and the next attack waits. Otherwise a push
## changes nothing but its way.
func _break_attack(state_to: State, time: float) -> void:
	if _state not in [State.JOIN, State.CARVE, State.WINDUP, State.DASH]:
		return
	_end_attack()
	_move_velocity = Vector2.ZERO
	_enter(state_to, time)


func state() -> State:
	return _state


func is_locked() -> bool:
	return _locked


func aim() -> Vector2:
	return _aim


## The ring it is cutting; null when none.
func ring() -> NelvarSkaterRing:
	return _ring if is_instance_valid(_ring) else null


## The player is there, alive and on the ground (not in flight, not falling into a drop).
static func stands(who: Node2D) -> bool:
	if not is_instance_valid(who) or who.has_method("is_dead") and who.call("is_dead"):
		return false
	var player := who as NelvarPlayer
	return player == null or not (player.is_airborne() or player.is_falling())


# --- states ---------------------------------------------------------------------

func _enter(state_to: State, time: float = 0.0) -> void:
	_state = state_to
	_state_time = time
	_state_length = time
	# The brinks do not stop a dash.
	collision_mask = LAYER_WORLD if state_to == State.DASH else GROUND_MASK
	stars.queue_redraw()


func _grip() -> float:
	return maxf(ground.grip_at(global_position) if ground != null else 1.0, min_grip)


func _brake(delta: float) -> void:
	_move_velocity = _move_velocity.move_toward(Vector2.ZERO, chase_acceleration * _grip() * delta)


func _drops(point: Vector2) -> bool:
	return ground != null and ground.fall_at(point) != NelvarGround.NO_DROP


## Its own glide never takes it over a brink: the blades bite and it stops short, however
## slippery the ice. A push and a dash still carry it over.
func _hold_brink() -> void:
	var speed := _move_velocity.length()
	if speed < 1.0:
		return
	var way := _move_velocity / speed
	for reach: float in [8.0, 16.0 + speed * 0.05]:
		if _drops(global_position + way * reach):
			_move_velocity = Vector2.ZERO
			return


## To the circle of its attack's distance round the player, along its tangent, then round it:
## one smooth line, which leads straight into the ring.
func _update_chase(delta: float) -> void:
	if not _player_alive():
		_brake(delta)
		return
	var to := _player.global_position - global_position
	var distance := to.length()
	var toward := to / distance if distance > 0.01 else Vector2.RIGHT
	var keep := ring_radius if _cooldown_left <= 0.0 and not _ring_near() else wait_distance
	# Off the way to the player: up to a right angle at the circle, more inside it.
	var turn := asin(minf(keep / maxf(distance, 1.0), 1.0))
	if distance < keep:
		turn += clampf((keep - distance) / 60.0, 0.0, 1.0) * PI / 4.0
	var speed := chase_speed * lerpf(0.6, 1.0, clampf((distance - keep) / 80.0, 0.0, 1.0))
	_glide(toward.rotated(-turn * _side) * speed, delta)
	_decide_left -= delta
	if _cooldown_left <= 0.0 and _decide_left <= 0.0:
		_decide_left = DECIDE_STEP
		_decide(distance)


func _glide(wanted: Vector2, delta: float) -> void:
	var speed := wanted.length()
	if speed > 1.0:
		wanted = _steer(wanted / speed) * speed
	_move_velocity = _move_velocity.move_toward(wanted, chase_acceleration * _grip() * delta)


## `direction`, turned off what is in the way: a wall, a thing, a drop. None is open: it stops.
func _steer(direction: Vector2) -> Vector2:
	for angle in STEER_ANGLES:
		var way := direction.rotated(angle * _side)
		if not test_move(global_transform, way * LOOK_AHEAD * 0.6) and not _drops(global_position + way * LOOK_AHEAD) \
				and not _drops(global_position + way * LOOK_AHEAD * 0.5):
			# Turned right round, it circles the other way.
			if absf(angle) > 1.5:
				_side = -_side
			return way
	return Vector2.ZERO


func _decide(distance: float) -> void:
	if not stands(_player) or is_rooted():
		return
	var near := _ring_near()
	if near != null:
		if is_late() and near.has_room() and near.center.distance_to(global_position) <= join_range:
			_ring = near
			_enter(State.JOIN, 1.5)
		return
	if distance >= ring_range.x and distance <= ring_range.y:
		var center := _find_center(PI if _ring_wait >= ANY_TURN_AFTER else SMOOTH_TURN)
		if center.is_finite():
			_start_ring(center)
			return
	if distance > dash_range.y:
		return
	_ring_wait += DECIDE_STEP
	if distance >= dash_range.x and _ring_wait >= ring_patience and _clear_way(_player.global_position):
		_start_windup()


## The ring being cut or cracking now, anyone's; null when none.
func _ring_near() -> NelvarSkaterRing:
	for node in get_tree().get_nodes_in_group(NelvarSkaterRing.GROUP):
		var other := node as NelvarSkaterRing
		if other != null and other.is_live() and not other.is_queued_for_deletion():
			return other
	return null


## The middle of a ring through where it stands, with the player near it (ring_offset) and
## room all round, that turns it by `max_turn` at most off its way (the least first); INF when
## none.
func _find_center(max_turn: float) -> Vector2:
	var toward := global_position.direction_to(_player.global_position)
	var turns := {}
	for turn in RING_TURNS:
		var center := global_position + toward.rotated(turn) * ring_radius
		if center.distance_to(_player.global_position) <= ring_offset:
			turns[center] = _turn_into(center)
	var centers: Array = turns.keys()
	centers.sort_custom(func(a: Vector2, b: Vector2) -> bool: return float(turns[a]) < float(turns[b]))
	for center: Vector2 in centers:
		if float(turns[center]) > max_turn:
			break
		if _ring_room(center):
			return center
	return Vector2.INF


## How sharply (radians) it has to turn off its way to ride round `center`; standing, not at all.
func _turn_into(center: Vector2) -> float:
	if _move_velocity.length() <= 20.0:
		return 0.0
	return absf(PI / 2.0 - absf(_move_velocity.angle_to(center - global_position)))


## Nothing stands on the ring round `center` and it crosses no drop.
func _ring_room(center: Vector2) -> bool:
	var space := get_world_2d().direct_space_state
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = _probe
	query.collision_mask = GROUND_MASK
	query.exclude = [get_rid()]
	for i in RING_POINTS:
		var point := center + Vector2.from_angle(TAU * i / RING_POINTS) * ring_radius
		if _drops(point):
			return false
		query.transform = Transform2D(0.0, point + collision_shape.position)
		if not space.intersect_shape(query, 1).is_empty():
			return false
	return true


## No wall and no drop between it and `point`.
func _clear_way(point: Vector2) -> bool:
	if ground != null and ground.drop_span(global_position, point).x >= 0.0:
		return false
	return not test_move(global_transform, (point - global_position) * 0.9)


func _start_ring(center: Vector2) -> void:
	var parent := get_parent()
	if parent == null:
		return
	# The way it already glides.
	var out := global_position - center
	var turn := signf(out.cross(_move_velocity)) if _move_velocity.length() > 20.0 else _side
	_ring = NelvarSkaterRing.new()
	_ring.damage = spikes_damage * damage_scale
	_ring.crack_time = crack_time
	_ring.crack_stream = crack_stream
	_ring.spikes_stream = spikes_stream
	parent.add_child(_ring)
	_ring.begin(self, center, ring_radius, out.angle(), turn if turn != 0.0 else 1.0)
	_ring_index = 0
	_start_carve()


func _start_carve() -> void:
	_kick(Vector2(0.12, -0.1))
	carve_sound.volume_db = -3.0
	carve_sound.play()
	_enter(State.CARVE)
	# Its first step is along the ring already, not one more of its old way.
	_update_carve(get_physics_process_delta_time())


## A late map: to the nearest point of another's ring, to cut the rest of it.
func _update_join(delta: float) -> void:
	if ring() == null or not _ring.has_room() or _state_time <= 0.0:
		_ring = null
		_enter(State.CHASE)
		return
	var angle := (global_position - _ring.center).angle()
	var place := _ring.point_at(angle)
	if global_position.distance_to(place) > 14.0:
		_glide(global_position.direction_to(place) * carve_speed, delta)
		return
	_ring_index = _ring.join(self, angle)
	if _ring_index < 0:
		_ring = null
		_enter(State.CHASE)
	else:
		_start_carve()


func _update_carve(delta: float) -> void:
	if ring() == null or not _ring.is_cutting():
		_end_attack()
		_enter(State.CHASE)
		return
	if not _player_alive() or _player.global_position.distance_to(_ring.center) > ring_radius + give_up:
		_end_attack()
		_enter(State.RECOVER, recover_time * 0.5)
		return
	var done := _ring.advance(_ring_index, carve_speed * cold_scale * pace / ring_radius * delta)
	_move_velocity = ((_ring.point_of(_ring_index) - global_position) / maxf(delta, 0.001)) \
		.limit_length(carve_speed * 2.0)
	_throw_chips(delta)
	if done:
		# Its part is cut: the ring goes on without it.
		# The last step is a short one: it glides off along the ring at its full speed.
		var out := global_position - _ring.center
		_move_velocity = out.normalized().rotated(PI / 2.0 * _ring.way) * carve_speed
		_ring = null
		_end_attack()
		_enter(State.RECOVER, recover_time)


## Something in its way threw it off the ring (after the move).
func _check_ring() -> void:
	if ring() != null and _ring.is_cutting() \
			and global_position.distance_to(_ring.point_of(_ring_index)) > RING_SLACK:
		_stun()


func _start_windup() -> void:
	_aim = global_position.direction_to(_player.global_position)
	_locked = false
	_move_velocity *= 0.3
	NelvarOneShotSound.play(get_parent(), windup_stream, global_position, -3.0, 1.0, 0.0)
	_enter(State.WINDUP, windup_time)


func _update_windup(delta: float) -> void:
	_brake(delta)
	if not _locked:
		if _state_time <= dash_lock:
			_locked = true
			_move_velocity = Vector2.ZERO
		elif _player_alive():
			var wanted := (_player.global_position - global_position).angle()
			_aim = Vector2.from_angle(rotate_toward(_aim.angle(), wanted, aim_turn_speed * delta))
	if _state_time <= 0.0:
		_dash_from = global_position
		_dash_hit = false
		_kick(Vector2(0.18, -0.12))
		_move_velocity = Vector2.ZERO
		NelvarOneShotSound.play(get_parent(), dash_stream, global_position, -2.0, 1.0, 0.0)
		_enter(State.DASH, dash_distance / maxf(dash_speed, 1.0) * 2.0)


## After the move: the player on the way it went is hit (once); a wall stuns it.
func _update_dash() -> void:
	if not _dash_hit and stands(_player):
		var closest := Geometry2D.get_closest_point_to_segment(_player.global_position, _dash_from, global_position)
		if _player.global_position.distance_to(closest) <= dash_width * 0.5 + NelvarPlayer.BODY_RADIUS:
			_dash_hit = true
			_player.call("take_damage", dash_damage * damage_scale, global_position)
	_throw_chips(get_physics_process_delta_time())
	for i in get_slide_collision_count():
		if get_slide_collision(i).get_normal().dot(_aim) < -0.55:
			_stun()
			return
	if _state_time <= 0.0 or global_position.distance_to(_dash_from) >= dash_distance:
		_end_attack()
		_move_velocity = _aim * chase_speed * 0.6
		_enter(State.RECOVER, recover_time)


## A push has thrown it into a wall (after the move).
func _check_thrown() -> void:
	if _state == State.STUNNED or _knockback_velocity.length() < wall_speed:
		return
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var wall := hit.get_collider() as CollisionObject2D
		if wall != null and wall.collision_layer & LAYER_WORLD != 0 \
				and hit.get_normal().dot(_knockback_velocity.normalized()) < -0.5:
			_stun()
			return


func _stun() -> void:
	_end_attack()
	_move_velocity = Vector2.ZERO
	_knockback_velocity = Vector2.ZERO
	_kick(Vector2(0.3, -0.35))
	NelvarOneShotSound.play(get_parent(), bonk_stream, global_position, -2.0, 1.0, 0.0)
	for i in 8:
		var out := Vector2.from_angle(randf() * TAU)
		_dust.emit(global_position + out * 6.0, out * randf_range(50.0, 120.0), chip_color, randf_range(0.3, 0.5), 2)
	_enter(State.STUNNED, wall_stun)


## Whatever it was doing is over: the ring left (broken up if not done), the strip gone.
func _end_attack() -> void:
	_leave_ring()
	_locked = false
	_ring_wait = 0.0
	strip.clear()
	_fade_out(carve_sound, 0.1)
	_cooldown_left = randf_range(attack_cooldown.x, attack_cooldown.y)


func _leave_ring() -> void:
	# Joining, it has no part in the ring yet.
	if is_instance_valid(_ring) and _ring_index >= 0:
		_ring.break_up()
	_ring = null
	_ring_index = -1


# --- look -----------------------------------------------------------------------

## Chips of ice fly back from under its blades.
func _throw_chips(delta: float) -> void:
	_chip_left -= delta
	if _chip_left > 0.0:
		return
	_chip_left = 0.04
	var back := -_move_velocity.normalized()
	_dust.emit(global_position + back * 24.0 + Vector2(0.0, 6.0),
		back.rotated(randf_range(-0.7, 0.7)) * randf_range(60.0, 150.0) + Vector2(0.0, -40.0),
		chip_color, randf_range(0.2, 0.4), 1, -160.0)


func _update_look(delta: float) -> void:
	_spring(delta, 170.0, 11.0)
	var speed := _move_velocity.length()
	var pose := Pose.STAND
	var lean := 0
	var shake := 0.0
	match _state:
		State.CHASE, State.JOIN:
			if speed > 25.0:
				pose = Pose.GLIDE
				_stroke += speed * delta / STROKE_LENGTH
		State.CARVE:
			pose = Pose.CUT
			_stroke += speed * delta / CUT_LENGTH
			if ring() != null:
				lean = int(_ring.way)
		State.RECOVER:
			if speed > 40.0:
				pose = Pose.BRAKE
				_throw_chips(delta)
		State.WINDUP:
			pose = Pose.WINDUP
			if _locked:
				shake = 1.0 if int(_anim_time * 28.0) % 2 == 0 else -1.0
		State.DASH:
			pose = Pose.DASH
		State.STAGGER, State.STUNNED:
			pose = Pose.DIZZY
	if _hold_left > 0.0:
		pose = Pose.WINDUP
		shake = 1.0 if int(_anim_time * 25.0) % 2 == 0 else -1.0
	_stroke = fposmod(_stroke, 1.0)
	if _state == State.WINDUP or _state == State.DASH:
		_turn_look(_aim.angle(), delta)
	elif speed > 25.0:
		_turn_look(_move_velocity.angle(), delta)
	_set_look(pose, lean)
	visual.position = Vector2(shake * pixel_size, 0.0)
	visual.scale = Vector2(-1.0 if _flipped() else 1.0, 1.0) * (Vector2.ONE + _pulse) * _appear
	shadow.scale = Vector2.ONE * _appear
	if _state == State.WINDUP or _state == State.DASH:
		var from := global_position if _state == State.WINDUP else _dash_from
		var grown := clampf((_state_length - _state_time) / maxf(windup_time - dash_lock, 0.01), 0.0, 1.0) \
			if _state == State.WINDUP else 1.0
		strip.show_strip(from, from + _aim * dash_distance, grown, _locked)
	if _state == State.STUNNED:
		stars.queue_redraw()


## Turns what is seen toward `angle`. The painted heading changes only once it is well past
## the middle between two of them, so it does not flicker there.
func _turn_look(angle: float, delta: float) -> void:
	_heading = wrapf(rotate_toward(_heading, angle, TURN_SPEED * delta), -PI, PI)
	var off := wrapf(_heading - _heading_step * NelvarSkaterArt.STEP, -PI, PI)
	if absf(off) > NelvarSkaterArt.STEP * 0.6:
		_heading_step = wrapi(_heading_step + roundi(off / NelvarSkaterArt.STEP), -8, 8)


## Facing left it is the right one mirrored.
func _flipped() -> bool:
	return absi(_heading_step) > 4


## Every look (NelvarEnemy): it leans only round its ring (CUT).
func ask_looks() -> void:
	for pose: Pose in Pose.values():
		for lean: int in ([1, -1] if pose == Pose.CUT else [0]):
			for frame in NelvarSkaterArt.frames(pose):
				for heading in NelvarSkaterArt.HEADINGS:
					NelvarSkaterArt.body(self, pose, frame, heading, lean)


func _set_look(pose: Pose, lean: int = 0) -> void:
	# From up through right to down: 0..8.
	var heading := _heading_step + 4
	var phase := _stroke
	if _flipped():
		heading = (8 - _heading_step if _heading_step > 0 else -8 - _heading_step) + 4
		lean = -lean
		# Mirrored, the other side pushes.
		if pose == Pose.GLIDE:
			phase = fposmod(phase + 0.5, 1.0)
	var count := NelvarSkaterArt.frames(pose)
	var look := Vector4i(pose, int(phase * count) % count, heading, lean)
	if look == _look:
		return
	_look = look
	body.texture = NelvarSkaterArt.body(self, pose, look.y, heading, lean)


## Every colour its look depends on, for the key of its textures.
func palette() -> Array[Color]:
	return [outline_color, body_deep, body_dark, body_color, body_light, leg_color, leg_back_color,
		band_color, eye_color, blade_color, blade_light]


# Little stars circling over it while it is dazed.
func _draw_stars() -> void:
	if is_dead() or _state != State.STUNNED:
		return
	var texel := float(pixel_size)
	for i in 3:
		var angle := _anim_time * 5.0 + i * TAU / 3.0
		var cell := ((Vector2(0.0, -72.0) + Vector2(cos(angle) * 24.0, sin(angle) * 7.0)) / texel).floor() * texel
		var front := sin(angle) >= 0.0
		for offset: Vector2 in ([Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN] if front else [Vector2.ZERO]):
			stars.draw_rect(Rect2(cell + offset * texel, Vector2(texel, texel)),
				star_color if front else star_color.darkened(0.35))


func _break_off() -> void:
	_end_attack()


# Its legs give way in a spray of ice, and it fades.
func _on_death() -> void:
	_move_velocity = Vector2.ZERO
	_set_look(Pose.DIZZY)
	stars.queue_redraw()
	var parent := get_parent()
	if parent != null:
		var at := global_position + Vector2(0.0, -26.0)
		NelvarPixelBurst.spawn(parent, at, blade_light, 10, Vector2(60.0, 160.0), 0.6, 100.0, 380.0)
		NelvarPixelBurst.spawn(parent, at, body_color, 8, Vector2(40.0, 120.0), 0.6, 100.0, 380.0)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(visual, "scale", visual.scale * Vector2(1.25, 0.6), death_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(visual, "modulate:a", 0.0, death_duration)
	tween.tween_property(shadow, "modulate:a", 0.0, death_duration)
	tween.chain().tween_callback(_finish_death)


func _finish_death() -> void:
	if _leave_behind(_dust):
		_dust.release()
	queue_free()
