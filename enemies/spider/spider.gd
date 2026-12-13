class_name NelvarSpider
extends NelvarEnemy
## Паук-тенётник: the giant forest's ambush, the master of the ground at a giant's feet.
## The map lays its webs between the roots of a giant (NelvarSpiderWeb) and puts the
## spider in the crown above them (PERCH): out of sight and out of reach (is_hidden(): off
## the Enemies layer, compression does not pick it). It never leaves its giant.
##
## 1. Bite. When the player is under the crowns near one of its webs (NelvarSpiderWeb.alarm),
##    it comes down its thread (DESCEND, 1 s): its shadow on the ground grows and follows
##    the player slower than a step, no further than `leash` from the perch; `aim_lock`
##    before the drop it stops and the ring of the bite shows round it. It drops (DROP)
##    and bites whoever stands in the ring; then it hangs low (HANG, 1.6 s), within reach
##    of everything, and climbs back up (CLIMB) to wait in the crown (WAIT).
## 2. The thread. A shot at the thread over it (NelvarSpiderThread) cuts it: the spider
##    falls on its back (FALL), lies stunned with stars over its head (STUNNED), then runs
##    back to its giant (RUN) and climbs. On the ground the map's hazards reach it.
## 3. The wind. A wave in the descent swings it away on its thread (SWING): no bite. A
##    wave hanging only rocks it. Compression stops the descent and holds it where it is.
## 4. Its webs. An enemy caught in one of them is bitten (`prey_damage`) the same way, now
##    and then. A torn web is mended (SPIN) `regrow_delay` after it was torn, while the
##    player is far: it comes down over the web and weaves it again from the roots; a hit
##    or the player coming near breaks it off.
## 5. The spit (late maps, is_late()). When the player is not where it bites (no web's
##    alarm) but within `spit_range` of the perch, it comes halfway down (SPIT,
##    spit_descend): a pale ring under the player follows them, is fixed and turns warm as a
##    ball of sticky thread flies to it (spit_flight), and a small web (spit_radius) lies
##    there for spit_web_life seconds (spider_spit.gd). Halfway down its thread can be
##    cut; a push or compression before the throw breaks the spit off; the wave and
##    compression tear the small web like any other.
##
## The map puts it, not the spawner (head_count() 0). Its origin is the point of its shadow
## on the ground; the body hangs _height above it, the collider on the body (on the ground,
## at its feet). The webs are their own nodes and stay when it dies.

enum State { PERCH, DESCEND, DROP, HANG, SWING, CLIMB, WAIT, FALL, STUNNED, RUN, SPIN, SPIT }
enum Pose { DESCEND, HANG_0, HANG_1, BITE, FALLEN_0, FALLEN_1, RUN_0, RUN_1, CLIMB, DEATH }

const CANVAS := Vector2i(40, 34)
const PIVOT := Vector2(20.0, 17.0)
const LAYER_WORLD := 1
const LAYER_ENEMIES := 8
## The body's middle over the ground when it is down.
const GROUND_LIFT := 6.0
## The top of the body over its middle (the thread starts there).
const BODY_TOP := 16.0
## SPIN: the time to come down over the web before it weaves.
const SPIN_DESCEND := 0.8
## How near the perch it starts to climb its giant (RUN).
const PERCH_REACH := 14.0
const SPIT_SCRIPT := preload("res://enemies/spider/spider_spit.gd")

@export_category("Crown")
@export var crown_height: float = 520.0
## Under this the body is in view: it can be hit and its thread cut.
@export var seen_height: float = 300.0
@export var wait_time := Vector2(2.5, 3.5)
@export var climb_time: float = 0.9
## Under the crowns: the player is noticed only where the sun is under this (crown_cover).
@export var shade_limit: float = 0.5

@export_category("Bite")
@export var descend_time: float = 1.0
@export var descend_low: float = 90.0
@export var follow_speed: float = 150.0
@export var leash: float = 260.0
@export var aim_lock: float = 0.35
@export var drop_time: float = 0.12
@export var bite_radius: float = 30.0
@export var bite_damage: float = 12.0
@export var hang_time: float = 1.6
@export var hang_height: float = 22.0
@export var swing_time: float = 0.6
## A wave's push swings the body this fast along its thread.
@export var swing_push: float = 320.0

@export_category("Thread")
@export var thread_width: float = 8.0
@export var thread_length: float = 360.0
@export var fall_time: float = 0.3
@export var stun_time: float = 2.2
@export var run_speed: float = 140.0
@export var run_give_up: float = 6.0

@export_category("Webs")
@export var regrow_delay: float = 25.0
@export var regrow_far: float = 450.0
@export var regrow_abandon: float = 300.0
@export var spin_height: float = 40.0
@export var spin_time: float = 3.0
@export var spin_retry: float = 10.0
@export var prey_damage: float = 30.0
@export var hunt_gap: float = 6.0

@export_category("Spit (late maps)")
## The player this near the perch (and not by a web) is spat at.
@export var spit_range: float = 360.0
## Seconds between two spits (the first comes after a share of it).
@export var spit_gap := Vector2(5.0, 8.0)
## Halfway down (to spit_height), the ring under the player following them…
@export var spit_descend: float = 0.6
@export var spit_height: float = 260.0
## …then fixed while the ball flies.
@export var spit_flight: float = 0.3
@export var spit_radius: float = 40.0
@export var spit_web_life: float = 6.0

@export_category("Visual")
@export_range(1, 8, 1) var pixel_size: int = 3
@export var outline_color := Color("1a120c")
@export var body_color := Color("3a2a20")
@export var body_light := Color("5c4434")
@export var chevron_color := Color("d8c9a8")
@export var eye_color := Color("c4472f")
@export var leg_color := Color("806650")
@export var joint_color := Color("dccca4")
@export var belly_color := Color("8a7058")
@export var silk_color := Color("e6ecee")
@export var shadow_color := Color(0.03, 0.02, 0.02, 0.68)
## Warm, so it shows on the white of a web.
@export var ring_color := Color(1.0, 0.62, 0.36, 0.95)
@export var ring_dark := Color(0.05, 0.04, 0.03, 0.7)
@export var star_color := Color("ffe27a")

@export_category("Sound")
@export var descend_stream: AudioStream
@export var bite_stream: AudioStream
@export var snap_stream: AudioStream
@export var thud_stream: AudioStream

## The point at the foot of its giant under the crown where it sits (world); the map sets
## it before adding the spider (unset: where it is put).
var perch := Vector2.INF
## Its webs (the map or the console makes them).
var webs: Array[NelvarSpiderWeb] = []
## What says where the crowns shade the floor (has sun_at(point)); null: shade everywhere.
var crown_cover: Object

var _state := State.PERCH
var _state_time := 0.0
var _state_length := 0.0
var _height := 520.0
var _grounded := false
var _exposed := true
var _move_velocity := Vector2.ZERO
## What it comes down for (the player or a caught enemy).
var _target: Node2D
var _locked := false
var _climb_from := 0.0
var _fall_from := 0.0
var _hunt_left := 0.0
var _spin_retry_left := 0.0
var _spin_web: NelvarSpiderWeb
## The body's swing along its thread (x, world units) and its speed.
var _swing := 0.0
var _swing_speed := 0.0
var _facing := 1.0
var _anim_time := 0.0
var _phase := 0.0
var _pose := -1
var _snap_left := 0.0
var _snap_height := 0.0
var _circle_shape: CircleShape2D
var _thread: NelvarSpiderThread
## The spit's ring before the throw (null otherwise), and the time till the next spit.
var _spit: Node2D
var _spit_left := 0.0

@onready var body: Sprite2D = $Visual/Body
@onready var shadow_mark: NelvarSpiderShadow = $Shadow
@onready var silk: Node2D = $Silk
@onready var stars: Node2D = $Stars


func _ready() -> void:
	super()
	if not perch.is_finite():
		perch = global_position
	global_position = perch
	_phase = randf() * TAU
	_height = crown_height
	_spit_left = randf_range(spit_gap.x, spit_gap.y) * 0.4
	body.scale = Vector2.ONE * pixel_size
	body.offset = Vector2(CANVAS) * 0.5 - PIVOT
	_circle_shape = (collision_shape.shape as CircleShape2D).duplicate()
	collision_shape.shape = _circle_shape
	shadow_mark.setup(self)
	silk.draw.connect(_draw_silk)
	stars.draw.connect(_draw_stars)
	_thread = NelvarSpiderThread.new()
	_thread.setup(self, thread_width, thread_length)
	add_child(_thread)
	_seek_player()
	_set_grounded(false)
	_enter(State.PERCH)
	_place_collider()
	_sync_layers()
	_set_pose(Pose.DESCEND)


## A web of its own and the spider in the crown over it at `at` (the console, the tests):
## two roots fan out south from one point, the spider sits by their foot.
static func place_with_web(scene: PackedScene, parent: Node, at: Vector2, look_seed: int) -> NelvarSpider:
	var web := NelvarSpiderWeb.new()
	var hub := at + Vector2(0.0, -60.0)
	var ends := PackedVector2Array([hub + Vector2(-18.0, 0.0), hub + Vector2(-80.0, 110.0),
		hub + Vector2(18.0, 0.0), hub + Vector2(80.0, 110.0)])
	web.setup(ends, look_seed)
	parent.add_child(web)
	var spider := scene.instantiate() as NelvarSpider
	spider.perch = hub + Vector2(0.0, -16.0)
	spider.webs.append(web)
	spider.position = parent.to_local(spider.perch) if parent is Node2D else spider.perch
	parent.add_child(spider)
	return spider


func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_seek_player()
	_hunt_left -= delta
	_spin_retry_left -= delta
	_spit_left -= delta
	if _hold_left > 0.0:
		_move_velocity = Vector2.ZERO
		if _count_hold(delta):
			_kick(Vector2(-0.1, 0.12))
	else:
		_state_time -= delta
		match _state:
			State.PERCH:
				_update_perch()
			State.DESCEND:
				_update_descend(delta)
			State.DROP:
				_update_drop()
			State.HANG:
				_update_hang(delta)
			State.SWING:
				_height = move_toward(_height, hang_height, 300.0 * delta)
				if _state_time <= 0.0:
					_enter(State.HANG, hang_time)
			State.CLIMB:
				_update_climb()
			State.WAIT:
				global_position = perch
				_height = crown_height
				if _state_time <= 0.0:
					_enter(State.PERCH)
			State.FALL:
				_update_fall()
			State.STUNNED:
				_move_velocity = Vector2.ZERO
				if _state_time <= 0.0:
					_enter(State.RUN, run_give_up)
			State.RUN:
				_update_run()
			State.SPIN:
				_update_spin()
			State.SPIT:
				_update_spit()
	_update_swing(delta)
	if _grounded:
		velocity = _move_velocity + _knockback_velocity
		move_and_slide()
		_settle_knockback(delta)
	else:
		_knockback_velocity = Vector2.ZERO
	_place_collider()
	_sync_layers()


func _process(delta: float) -> void:
	_snap_left = maxf(_snap_left - delta, 0.0)
	if is_dead():
		silk.queue_redraw()
		return
	_anim_time += delta
	_update_look(delta)


# --- what attacks and the map do to it (NelvarEnemy) ----------------------------

## Up its thread; down on the ground only when fallen (stunned, running home).
func is_airborne() -> bool:
	return not _grounded


## In the crown (sitting, waiting, high on its thread): out of sight and out of reach.
func is_hidden() -> bool:
	match _state:
		State.PERCH, State.WAIT:
			return true
		State.CLIMB, State.SPIN:
			return _height > seen_height
	return false


## The map puts it: the spawner does not count it.
func head_count() -> int:
	return 0


## A shot cut its thread (NelvarSpiderThread): it falls on its back, stunned.
func cut() -> void:
	if is_dead() or _grounded or not _thread_on():
		return
	_abandon_spin(false)
	_cancel_spit()
	_locked = false
	_snap_height = _height
	_snap_left = 0.35
	_fall_from = _height
	NelvarOneShotSound.play(get_parent(), snap_stream, body_position(), -2.0, randf_range(0.95, 1.08), 0.0)
	_kick(Vector2(0.2, -0.2))
	_enter(State.FALL, fall_time)


func _on_hurt() -> void:
	_kick(Vector2(-0.12, 0.14))
	if _state == State.SPIN:
		_abandon_spin(true)


# A wave in the descent swings it off its aim; hanging, it only rocks. On the ground the
# push moves it as anyone.
func _on_knockback() -> void:
	if _grounded:
		return
	var push := signf(_knockback_velocity.x) if absf(_knockback_velocity.x) > 1.0 else (1.0 if randf() < 0.5 else -1.0)
	_knockback_velocity = Vector2.ZERO
	_swing_speed += push * swing_push
	match _state:
		State.DESCEND, State.DROP:
			_locked = false
			_enter(State.SWING, swing_time)
		State.SPIT:
			if _cancel_spit():
				_enter(State.SWING, swing_time)


# Compression: the descent stops (no bite); it hangs where it is.
func _on_hold() -> void:
	_move_velocity = Vector2.ZERO
	match _state:
		State.DESCEND, State.DROP, State.CLIMB:
			_locked = false
			_enter(State.HANG, hang_time)
		State.SPIN:
			_abandon_spin(true)
			_enter(State.HANG, hang_time)
		State.SPIT:
			if _cancel_spit():
				_enter(State.HANG, hang_time)


## The state it is in (tests and the console).
func state() -> State:
	return _state


## The body's height over its shadow.
func height() -> float:
	return _height


## Where the body is, as a world point (the shadow is global_position).
func body_position() -> Vector2:
	return global_position + Vector2(_swing, -_height)


## True while the ring of the bite is fixed.
func is_locked() -> bool:
	return _locked


func thread() -> NelvarSpiderThread:
	return _thread


# --- states ---------------------------------------------------------------------

func _enter(state_to: State, time: float = 0.0) -> void:
	_state = state_to
	_state_time = time
	_state_length = time


func _progress() -> float:
	return clampf(1.0 - _state_time / maxf(_state_length, 0.001), 0.0, 1.0)


func _set_grounded(on: bool) -> void:
	_grounded = on
	collision_mask = (LAYER_WORLD | NelvarGround.EDGE_LAYER) if on else 0


func _update_perch() -> void:
	global_position = perch
	_height = crown_height
	var player := _alarmed_by()
	if player != null:
		_descend(player)
		return
	if _spit_due():
		_begin_spit()
		return
	if _hunt_left <= 0.0:
		var prey := _prey()
		if prey != null:
			_hunt_left = hunt_gap
			_descend(prey)
			return
	var web := _web_to_mend()
	if web != null:
		_spin_web = web
		global_position = web.middle()
		web.set_weave(0.0)
		_enter(State.SPIN, SPIN_DESCEND + spin_time)


## The player under the crowns near one of its webs (on foot or flying), or null.
func _alarmed_by() -> Node2D:
	if not _player_alive():
		return null
	var point := _player.global_position
	if crown_cover != null and float(crown_cover.call(&"sun_at", point)) >= shade_limit:
		return null
	for web in webs:
		if is_instance_valid(web) and web.alarm(point):
			return _player
	return null


## An enemy one of its webs holds, or null.
func _prey() -> NelvarEnemy:
	for web in webs:
		if not is_instance_valid(web):
			continue
		for enemy in web.caught():
			if is_instance_valid(enemy) and not enemy.is_dead():
				return enemy
	return null


## A web torn long enough ago, with the player far from it, or null.
func _web_to_mend() -> NelvarSpiderWeb:
	if _spin_retry_left > 0.0:
		return null
	for web in webs:
		if not is_instance_valid(web) or not web.is_torn() or web.torn_for() < regrow_delay:
			continue
		if _player_alive() and web.distance_to(_player.global_position) < regrow_far:
			continue
		return web
	return null


## Down the thread for `target`: the shadow starts over it (as near as the leash allows).
func _descend(target: Node2D) -> void:
	_target = target
	_locked = false
	_swing = 0.0
	_swing_speed = 0.0
	global_position = _leashed(target.global_position)
	NelvarOneShotSound.play(get_parent(), descend_stream, global_position, -4.0, randf_range(0.95, 1.05), 0.0)
	_enter(State.DESCEND, descend_time)


func _leashed(point: Vector2) -> Vector2:
	var away := point - perch
	return perch + away.limit_length(leash)


func _update_descend(delta: float) -> void:
	var t := _progress()
	_height = lerpf(crown_height, descend_low, 1.0 - (1.0 - t) * (1.0 - t))
	if not _locked:
		if _state_time <= aim_lock:
			_locked = true
		elif is_instance_valid(_target):
			global_position = global_position.move_toward(_leashed(_target.global_position), follow_speed * delta)
	if _state_time > 0.0:
		return
	# The target went past the leash: it hangs at its edge, no bite.
	if not is_instance_valid(_target) or _target.global_position.distance_to(perch) > leash + bite_radius:
		_locked = false
		_enter(State.HANG, hang_time)
		return
	_enter(State.DROP, drop_time)


func _update_drop() -> void:
	_height = lerpf(descend_low, hang_height, _progress())
	if _state_time > 0.0:
		return
	_height = hang_height
	_bite()
	_locked = false
	_enter(State.HANG, hang_time)


## Whoever stands in the ring: the player on foot, or the caught enemy it came for.
func _bite() -> void:
	var bit := false
	var player := _player as NelvarPlayer if _player_alive() else null
	if player != null and not player.is_airborne() and not player.is_falling() \
			and player.global_position.distance_to(global_position) <= bite_radius:
		player.take_damage(bite_damage, global_position)
		bit = true
	var prey := _target as NelvarEnemy
	if prey != null and is_instance_valid(prey) and not prey.is_dead() \
			and prey.global_position.distance_to(global_position) <= bite_radius + 10.0:
		prey.take_damage(prey_damage, global_position)
		bit = true
	_kick(Vector2(0.18, -0.22))
	NelvarOneShotSound.play(get_parent(), bite_stream, body_position(), -1.0 if bit else -6.0,
		randf_range(0.95, 1.05), 0.0)


func _update_hang(delta: float) -> void:
	_height = move_toward(_height, hang_height, 300.0 * delta)
	if _state_time <= 0.0:
		_climb()


func _climb() -> void:
	_locked = false
	_climb_from = _height
	_set_grounded(false)
	_enter(State.CLIMB, climb_time * (1.0 - _climb_from / crown_height * 0.5))


func _update_climb() -> void:
	var t := _progress()
	_height = lerpf(_climb_from, crown_height, t * t)
	if _state_time <= 0.0:
		_swing = 0.0
		_swing_speed = 0.0
		global_position = perch
		_height = crown_height
		_enter(State.WAIT, randf_range(wait_time.x, wait_time.y))


func _update_fall() -> void:
	var t := _progress()
	_height = lerpf(_fall_from, 0.0, t * t)
	if _state_time > 0.0:
		return
	_height = 0.0
	_swing = 0.0
	_swing_speed = 0.0
	_set_grounded(true)
	NelvarOneShotSound.play(get_parent(), thud_stream, global_position, -3.0, randf_range(0.95, 1.05), 0.0)
	_kick(Vector2(0.3, -0.25))
	_enter(State.STUNNED, stun_time)


## Home to its giant along the ground (the bark slides it round), then up the trunk.
func _update_run() -> void:
	var away := perch - global_position
	if away.length() <= PERCH_REACH or _state_time <= 0.0:
		_move_velocity = Vector2.ZERO
		_climb()
		return
	_move_velocity = away.normalized() * run_speed
	if absf(away.x) > 4.0:
		_facing = signf(away.x)


func _update_spin() -> void:
	var web := _spin_web
	if not is_instance_valid(web):
		_climb()
		return
	if _player_alive() and web.distance_to(_player.global_position) < regrow_abandon:
		_abandon_spin(false)
		_climb()
		return
	var elapsed := _state_length - _state_time
	if elapsed < SPIN_DESCEND:
		var t := elapsed / SPIN_DESCEND
		_height = lerpf(crown_height, spin_height, 1.0 - (1.0 - t) * (1.0 - t))
		return
	_height = spin_height
	web.set_weave((elapsed - SPIN_DESCEND) / maxf(spin_time, 0.01))
	if _state_time <= 0.0:
		web.set_weave(1.0)
		_spin_web = null
		_climb()


## A late map, its time come, the player on foot within spit_range of the perch.
func _spit_due() -> bool:
	if _spit_left > 0.0 or not _player_alive() or not is_late():
		return false
	var player := _player as NelvarPlayer
	if player != null and (player.is_airborne() or player.is_falling()):
		return false
	return _player.global_position.distance_to(perch) <= spit_range


## Halfway down over the perch, the ring under the player.
func _begin_spit() -> void:
	_spit_left = randf_range(spit_gap.x, spit_gap.y)
	_locked = false
	_swing = 0.0
	_swing_speed = 0.0
	global_position = perch
	var spit := SPIT_SCRIPT.new()
	spit.radius = spit_radius
	spit.web_life = spit_web_life
	spit.lead = spit_descend + spit_flight
	spit.color = silk_color
	spit.dark = ring_dark
	spit.locked_color = ring_color
	get_parent().add_child(spit)
	spit.aim(_player.global_position)
	_spit = spit
	NelvarOneShotSound.play(get_parent(), descend_stream, global_position, -6.0, randf_range(1.05, 1.15), 0.0)
	_enter(State.SPIT, spit_descend + spit_flight)


func _update_spit() -> void:
	var t := clampf((_state_length - _state_time) / maxf(spit_descend, 0.01), 0.0, 1.0)
	_height = lerpf(crown_height, spit_height, 1.0 - (1.0 - t) * (1.0 - t))
	if not _locked and is_instance_valid(_spit):
		if _player_alive():
			_spit.call(&"aim", _player.global_position)
		if _state_time <= spit_flight:
			_locked = true
			_spit.call(&"throw", body_position(), _state_time)
			_spit = null
			_kick(Vector2(0.16, -0.2))
			NelvarOneShotSound.play(get_parent(), bite_stream, body_position(), -8.0, randf_range(1.2, 1.35), 0.0)
	if _state_time <= 0.0:
		_climb()


## The spit's ring goes before the throw; true if there was one (a thrown ball lands).
func _cancel_spit() -> bool:
	if not is_instance_valid(_spit):
		_spit = null
		return false
	_spit.call(&"cancel")
	_spit = null
	return true


## The mending is broken off: the web stays torn; `retry`: not again for spin_retry.
func _abandon_spin(retry: bool) -> void:
	if is_instance_valid(_spin_web):
		_spin_web.stop_weave()
	_spin_web = null
	if retry:
		_spin_retry_left = spin_retry
	if _state == State.SPIN:
		_climb()


## The swing along the thread dies down (a pendulum).
func _update_swing(delta: float) -> void:
	if _grounded:
		_swing = 0.0
		_swing_speed = 0.0
		return
	var length := maxf(_height, 60.0)
	_swing_speed += (-_swing * 980.0 / length - _swing_speed * 2.2) * delta
	_swing += _swing_speed * delta
	_swing = clampf(_swing, -90.0, 90.0)


func _thread_on() -> bool:
	match _state:
		State.DESCEND, State.DROP, State.HANG, State.SWING, State.SPIT:
			return true
		State.SPIN, State.CLIMB:
			return _height <= seen_height
	return false


func _place_collider() -> void:
	if _grounded:
		_circle_shape.radius = 10.0
		collision_shape.position = Vector2(0.0, -GROUND_LIFT)
	else:
		_circle_shape.radius = 12.0
		collision_shape.position = Vector2(_swing, -_height)
	_thread.place(_thread_on() and not is_dead(), Vector2(_swing, -_height - BODY_TOP))


## Off the Enemies layer while hidden (hits come from physics signals: deferred).
func _sync_layers() -> void:
	var exposed := not is_hidden() and not is_dead()
	if exposed == _exposed:
		return
	_exposed = exposed
	set_deferred("collision_layer", LAYER_ENEMIES if exposed else 0)


# --- look -----------------------------------------------------------------------

func _update_look(delta: float) -> void:
	_spring(delta, 170.0, 11.0)
	var beat := int((_anim_time + _phase) * 3.0) % 2
	var pose := Pose.HANG_0
	var tilt := 0.0
	var bob := 0.0
	match _state:
		State.DESCEND, State.SPIT:
			pose = Pose.DESCEND if not _locked else Pose.BITE
		State.DROP:
			pose = Pose.BITE
		State.HANG, State.SWING:
			pose = [Pose.HANG_0, Pose.HANG_1][beat]
			bob = sin((_anim_time + _phase) * 2.5)
		State.SPIN:
			pose = [Pose.HANG_0, Pose.HANG_1][int(_anim_time * 6.0) % 2]
		State.CLIMB, State.PERCH, State.WAIT:
			pose = Pose.CLIMB
		State.FALL:
			pose = Pose.DEATH
			tilt = _progress() * PI * _facing
		State.STUNNED:
			pose = [Pose.FALLEN_0, Pose.FALLEN_1][int(_anim_time * 7.0) % 2]
		State.RUN:
			pose = [Pose.RUN_0, Pose.RUN_1][int(_anim_time * 10.0) % 2]
	if _hold_left > 0.0 and not _grounded:
		pose = Pose.DESCEND
	_set_pose(pose)
	if not _grounded and _state != State.FALL:
		tilt = -atan2(_swing, maxf(_height, 60.0) + 40.0)
	var lift := GROUND_LIFT if _grounded else _height
	visual.position = (Vector2(_swing, -lift + bob * pixel_size * 0.5) / pixel_size).round() * pixel_size
	visual.rotation = tilt if _state != State.STUNNED else 0.0
	var flip := _facing if _state == State.RUN else 1.0
	visual.scale = Vector2(flip, 1.0) * (Vector2.ONE + _pulse) * _appear
	var ring := _locked and (_state == State.DESCEND or _state == State.DROP)
	var flash := ring and (_state == State.DROP or _state_time <= 0.1)
	shadow_mark.show_shadow(_height if not _grounded else hang_height, ring, flash)
	silk.queue_redraw()
	if _state == State.STUNNED:
		stars.queue_redraw()


func _set_pose(pose: Pose) -> void:
	if pose == _pose:
		return
	_pose = pose
	body.texture = NelvarSpiderArt.body(self, pose)


# The thread: a line one texel wide from the top of the body up toward the crown, fading
# into the dark of the crown; cut, its end flies up.
func _draw_silk() -> void:
	var texel := float(pixel_size)
	if not is_dead() and (_thread_on() or _state == State.CLIMB or _state == State.SPIN):
		var top := Vector2(_swing, -_height - BODY_TOP)
		var anchor := Vector2(0.0, -crown_height - 120.0)
		_silk_line(top, anchor, texel, 0.0)
	if _snap_left > 0.0:
		var rise := (0.35 - _snap_left) * 900.0
		var from := Vector2(0.0, -_snap_height - BODY_TOP - rise)
		_silk_line(from, from + Vector2(0.0, -80.0), texel, 1.0 - _snap_left / 0.35)


func _silk_line(from: Vector2, to: Vector2, texel: float, fade: float) -> void:
	var length := from.distance_to(to)
	var steps := maxi(1, ceili(length / texel))
	for i in steps:
		var at := from.lerp(to, float(i) / steps)
		var up := from.distance_to(at)
		var color := silk_color
		color.a = (1.0 - fade) * (0.9 if up < 300.0 else clampf(1.0 - (up - 300.0) / 120.0, 0.0, 0.9))
		if color.a <= 0.02:
			break
		silk.draw_rect(Rect2((at / texel).floor() * texel, Vector2(texel, texel)), color)


# Three little stars circling over it while it lies stunned.
func _draw_stars() -> void:
	if is_dead() or _state != State.STUNNED:
		return
	var texel := float(pixel_size)
	var center := Vector2(0.0, -GROUND_LIFT - 46.0)
	for i in 3:
		var angle := _anim_time * 5.0 + i * TAU / 3.0
		var at := center + Vector2(cos(angle) * 15.0, sin(angle) * 5.0)
		var color := star_color
		if sin(angle) < 0.0:
			color = color.darkened(0.35)
		var cell := (at / texel).floor() * texel
		var cross := [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]
		for offset in (cross if sin(angle) >= 0.0 else [Vector2.ZERO]):
			stars.draw_rect(Rect2(cell + offset * texel, Vector2(texel, texel)), color)


func _break_off() -> void:
	_cancel_spit()
	_locked = false
	if is_instance_valid(_spin_web):
		_spin_web.stop_weave()
	_spin_web = null
	_thread.place(false, Vector2.ZERO)


# The thread snaps; the body drops to the ground with its legs curled and fades away.
func _exit_tree() -> void:
	_cancel_spit()


func _on_death() -> void:
	_cancel_spit()
	_move_velocity = Vector2.ZERO
	_set_pose(Pose.DEATH)
	stars.queue_redraw()
	if not _grounded:
		_snap_height = _height
		_snap_left = 0.35
	var tween := create_tween()
	tween.tween_method(_drop_dead, visual.position.y, -GROUND_LIFT, death_duration * 0.4) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "modulate:a", 0.0, death_duration * 0.6)
	tween.tween_callback(queue_free)


func _drop_dead(y: float) -> void:
	visual.position.y = y
	shadow_mark.show_shadow(maxf(-y, hang_height), false, false)
