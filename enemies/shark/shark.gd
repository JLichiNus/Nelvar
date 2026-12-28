class_name NelvarShark
extends NelvarEnemy
## Огненная акула: the volcano's ambusher and shooter, the first enemy that lives in a
## drop. It swims in the crater's lava between the floes (NelvarGround.swim_depth); over
## the lava only its fin shows, and while it is under nothing reaches it (is_hidden(): off
## the Enemies layer, compression does not pick it, a shot over the fin only hisses).
##
## 1. Spit, from afar. The fin stops and the lava boils round it (0.8 s), the head comes
##    up and spits a clot of magma (NelvarMagmaSpit) that arcs to where the player stood;
##    it hangs over the lava a moment with its mouth open, then dives.
## 2. Bite, at the edge. A player by the lava (on the shore, a floe or a stone) is
##    ambushed: the fin goes under near the shore, the lava boils and a strip grows on the
##    ground toward the player (NelvarSharkLungeMark), turns after them slowly and locks;
##    the shark throws itself out along it and bites at its end. Then it lies on the shore
##    for a moment, thrashing (anything reaches it there), and slides back.
##
## Damage reaches it only while it is out. A wave knocks the spit out of it before it
## spits and pushes it about; compression keeps it out of the lava for as long as it
## holds. In the lava it is airborne (is_airborne()): the map's land hazards do not
## touch it; pushed off the shore into the lava, it dives unhurt (fall()).
##
## 3. Leap (late maps, is_late()). A player on a floe no wider than leap_width is leapt
##    over: the fin goes under by one side of the floe, the lava boils there (0.8 s) and
##    the strip of the leap lies across the floe, locking 0.3 s before; the shark leaps
##    out and over the floe in an arc to the lava on the other side, hurting whoever is
##    in the strip as it passes. A wave in the leap knocks it down onto the floe, where it
##    thrashes linger_time as after a bite; compression holds it as in a lunge.
##
## Where the lava does not lead to its target (a floe across the way, a ford too
## shallow), it goes deep and comes up somewhere nearer (DEEP). Before it notices the
## player it circles its pool, and now and then bites a Fire Hopper or a resting
## Pterodactyl at the lava's edge.
##
## A lunge passing over the shore seam of a lava bubble (the "shark_rams" group:
## NelvarLavaBubble.ram_point()) slams into the crust there instead of biting: the seam burns
## through and the shark thrashes on the shore as after a bite. Its clots open the far seams
## (NelvarMagmaSpit).
##
## The old shark of the bubbles (`keeper`, GDD §3.9): not the spawner's and out of its kind's
## count (head_count() 0), bigger, crust grown on its fin (`crusted`). It keeps to its
## `tether` (the map sets it to the bubble the Wanderer is near: it goes deep and comes up
## there, and stays within tether_radius), and never dies: at no health it dives (AWAY) and
## comes back away_time later, whole.

enum State { ROAM, STALK, AMBUSH, BOIL, SURFACE, OUT, DIVE, LUNGE, LINGER, RETURN, DEEP, LEAP, AWAY }
enum Pose { FIN_0, FIN_1, FIN_2, BOIL, SURFACE, SPIT, OUT, DIVE, LUNGE, LINGER_0, LINGER_1 }

const DUST_SCRIPT := preload("res://enemies/runner/runner_dust.gd")
const SPIT_SCENE := preload("res://enemies/shark/magma_spit.tscn")
## Art canvas in texels; PIVOT is the lava line (or the ground) under it, at the
## Visual's origin, in the middle across so a flip keeps it in place.
const CANVAS := Vector2i(48, 32)
const PIVOT := Vector2(24.0, 22.0)
const LAYER_ENEMIES := 8
## Ways across a floe tried for a leap (half a turn of them).
const LEAP_DIRECTIONS := 8
## Directions tried, in turn, to swim round a floe (radians).
const STEER_ANGLES: Array[float] = [0.0, 0.45, -0.45, 0.9, -0.9, 1.4, -1.4, 2.0, -2.0]
## A shore point by a victim is looked for this many ways round it, at three distances.
const SHORE_DIRECTIONS := 16
## Where to come up: rings round the target this far apart, this many of them.
const SURFACE_RING := 40.0
const SURFACE_RINGS := 6
## States in which it is under the lava.
const HIDDEN_STATES: Array[State] = [State.ROAM, State.STALK, State.AMBUSH, State.BOIL, State.DEEP, State.AWAY]

@export_category("Swimming")
@export var swim_speed: float = 170.0
@export var roam_speed: float = 90.0
@export var acceleration: float = 600.0
## It keeps to lava at least this deep, and looks this far ahead for it.
@export var swim_margin: float = 12.0
@export var swim_probe: float = 40.0
## It weaves a little as it swims: the share of its speed, and how often.
@export var wobble: float = 0.2
@export var wobble_rate: float = 1.6
## Other sharks closer than this push it aside (two fins never look like one).
@export var separation_radius: float = 160.0
## Going deep: when stuck this long, it is gone this long, and its ripple shows this long
## before it comes up, in lava this deep; it attacks no sooner than attack_lock after.
@export var stuck_time: float = 1.2
@export var deep_time: float = 1.5
@export var ripple_lead: float = 0.6
@export var surface_depth: float = 24.0
@export var attack_lock: float = 1.0
## A push in the lava moves it this much less.
@export var lava_knockback: float = 0.5

@export_category("Hunting")
@export var notice_range: float = 650.0
@export var forget_range: float = 1100.0
## It waits for a shot this far from the player, its spot asked again this often.
@export var stalk_range := Vector2(260.0, 420.0)
@export var retarget_time: float = 1.5
@export var first_delay := Vector2(1.0, 2.0)
## Before the player: circling its pool this far from where it settled, going deep now and then.
@export var roam_radius: float = 260.0
@export var roam_deep_gap := Vector2(10.0, 16.0)
## Fire Hoppers (and resting Pterodactyls) by the lava: a bite at one with this chance, no more often than this.
@export var hunt_chance: float = 0.5
@export var hunt_gap: float = 8.0

@export_category("Spit")
@export var spit_range := Vector2(220.0, 480.0)
@export var spit_cooldown := Vector2(3.0, 5.0)
@export var boil_time: float = 0.8
@export var surface_time: float = 0.25
@export var out_time: float = 0.7
@export var dive_time: float = 0.25
@export var spit_flight: float = 1.0
@export var spit_height: float = 70.0
@export var spit_radius: float = 30.0
@export var spit_damage: float = 10.0
## A spit turned by the wave flies on this far.
@export var deflect_distance: float = 220.0

@export_category("Bite")
## A victim on the ground this near lava it can swim to.
@export var bite_reach: float = 110.0
@export var bite_cooldown := Vector2(4.0, 6.0)
## The shore point is looked for this often; the fin goes under this near it.
@export var bite_search_time: float = 0.25
@export var ambush_hide: float = 80.0
## Given up after this long without getting there.
@export var ambush_time: float = 6.0
@export var bite_boil_time: float = 0.7
## How fast the strip turns after the victim (radians a second): the balance of the dodge.
@export var aim_turn_speed: float = 2.0
@export var aim_lock_time: float = 0.3
@export var lunge_time: float = 0.2
@export var lunge_length: float = 120.0
@export var lunge_width: float = 40.0
@export var lunge_height: float = 16.0
@export var bite_radius: float = 34.0
@export var bite_damage: float = 15.0
@export var linger_time: float = 1.2
@export var return_time: float = 0.4

@export_category("Leap (late maps)")
## A player on a floe no wider than this (along the leap) is leapt over, no oftener than
## leap_cooldown; the boil before it, the arc's time and height, its damage.
@export var leap_width: float = 120.0
@export var leap_cooldown := Vector2(6.0, 9.0)
@export var leap_boil_time: float = 0.8
@export var leap_time: float = 0.5
@export var leap_height: float = 40.0
@export var leap_damage: float = 15.0

@export_category("Keeper (the bubbles' old shark)")
## Never dies, out of its kind's count; down at no health for away_time, then back whole.
@export var keeper := false
@export var away_time: float = 10.0
## How far from its tether it may go.
@export var tether_radius: float = 400.0

@export_category("Visual")
@export_range(1, 8, 1) var pixel_size: int = 3
## Lumps of crust grown on its fins (the old shark).
@export var crusted := false
@export var crust_color := Color("5a4c46")
@export var outline_color := Color("0d0806")
@export var fin_color := Color("1c1412")
@export var fin_glow := Color("ffe28a")
@export var body_color := Color("2a1d18")
@export var body_light := Color("4a332a")
@export var seam_color := Color("ff8a2a")
@export var mouth_color := Color("ffd36b")
@export var tooth_color := Color("fff1c4")
## The wake behind the fin: dark troughs and bright crests.
@export var wake_dark := Color(0.16, 0.05, 0.02, 0.6)
@export var wake_crest := Color("ffc46b")
@export var shadow_color := Color(0.0, 0.0, 0.0, 0.3)
## The boiling round the fin before an attack.
@export var boil_radius: float = 36.0
@export var bubble_color := Color("ffe9a8")
@export var bubble_rim := Color("8a2c10")
## The strip of the bite on the ground.
@export var mark_color := Color(1.0, 0.62, 0.25, 0.95)
@export var mark_lock_color := Color(1.0, 0.95, 0.78, 1.0)
@export var mark_dark := Color(0.12, 0.04, 0.02, 0.7)

@export_category("Sound")
@export var swim_stream: AudioStream
@export var boil_stream: AudioStream
@export var spit_stream: AudioStream
@export var lunge_stream: AudioStream
@export var splat_stream: AudioStream
@export var deflect_stream: AudioStream
@export var swim_gap := Vector2(0.5, 0.9)

## Every shark in the tree: the ones _separation() keeps apart, the volcano's flares.
static var _pod: Array[NelvarShark] = []

var _state := State.ROAM
var _state_time := 0.0
var _state_length := 0.0
var _swim_velocity := Vector2.ZERO
var _side := 1.0
var _phase := 0.0
var _anim_time := 0.0
var _facing := 1.0
var _home := Vector2.ZERO
## Where it swims (Vector2.INF: nowhere yet).
var _target := Vector2.INF
var _retarget_left := 0.0
var _search_left := 0.0
var _way_check_left := 0.0
var _stuck_left := 0.0
var _spit_cooldown_left := 0.0
var _bite_cooldown_left := 0.0
var _attack_lock_left := 0.0
var _hunt_left := 0.0
var _roam_deep_left := 0.0
## The boil before a bite (else a spit); who it is for and the lava point it strikes from.
var _bite := false
var _victim: Node2D
var _shore := Vector2.ZERO
var _aim_dir := Vector2.RIGHT
## The lunge: from the lava, the lava's edge on its way, where it ends; where it goes back.
var _lunge_from := Vector2.ZERO
var _lunge_edge := Vector2.ZERO
var _lunge_to := Vector2.ZERO
var _return_from := Vector2.ZERO
var _return_to := Vector2.ZERO
## The leap: the ambush and boil are for one; from and to (lava on either side), the
## floe's edges between; the player hurt already; its cooldown.
var _leaping := false
var _leap_from := Vector2.ZERO
var _leap_to := Vector2.ZERO
var _leap_edges: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _leap_hit := false
var _leap_cooldown_left := 0.0
## Going deep: toward what, and whether it has already moved to where it comes up.
var _deep_toward := Vector2.ZERO
var _deep_moved := false
var _exposed := false
## It has noticed the player (and goes back after them once an attack is over).
var _alerted := false
var _lift := 0.0
var _pose := -1
var _swim_sound_left := 0.0
var _ripple_left := 0.0
## Shots that already hissed over the fin.
var _hissed := {}
## A keeper's place (Vector2.INF: none): it keeps within tether_radius of it.
var tether := Vector2.INF
## The lunge slams into a bubble's shore seam here (Vector2.INF: no seam on its way), and
## that bubble.
var _ram_at := Vector2.INF
var _ram_by: Node
var _dust: NelvarRunnerDust
var _boil: NelvarSharkBoil
var _mark: NelvarSharkLungeMark

@onready var wake: NelvarSharkWake = $Shadow
@onready var body: Sprite2D = $Visual/Body
@onready var swim_sound: AudioStreamPlayer2D = $SwimSound
@onready var boil_sound: AudioStreamPlayer2D = $BoilSound


func _ready() -> void:
	super()
	_side = 1.0 if randf() < 0.5 else -1.0
	_phase = randf() * TAU
	_home = global_position
	_spit_cooldown_left = randf_range(first_delay.x, first_delay.y)
	_bite_cooldown_left = randf_range(first_delay.x, first_delay.y)
	_hunt_left = randf_range(1.0, hunt_gap)
	_roam_deep_left = randf_range(roam_deep_gap.x, roam_deep_gap.y)
	body.scale = Vector2.ONE * pixel_size
	body.offset = Vector2(CANVAS) * 0.5 - PIVOT
	swim_sound.stream = swim_stream
	boil_sound.stream = boil_stream
	wake.setup(self)
	_dust = DUST_SCRIPT.new()
	add_child(_dust)
	_boil = NelvarSharkBoil.new()
	_boil.setup(self, _dust)
	add_child(_boil)
	move_child(_boil, 0)
	_mark = NelvarSharkLungeMark.new()
	_mark.setup(self)
	add_child(_mark)
	_seek_player()
	_enter(State.ROAM)
	_set_pose(Pose.FIN_1)


func _enter_tree() -> void:
	_pod.append(self)


func _exit_tree() -> void:
	_pod.erase(self)


func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_seek_player()
	if _hold_left > 0.0:
		_swim_velocity = Vector2.ZERO
		if _count_hold(delta):
			_let_go()
	else:
		_state_time -= delta
		_spit_cooldown_left -= delta
		_bite_cooldown_left -= delta
		_attack_lock_left -= delta
		_hunt_left -= delta
		_leap_cooldown_left -= delta
		if _in_lava_state() and _state != State.DEEP and _state != State.AWAY and _depth(global_position) < 0.0:
			# A sunk stone came up over it.
			_go_deep(_target if _target != Vector2.INF else global_position)
		elif tether.is_finite() and is_hidden() and _state != State.DEEP and _state != State.AWAY \
				and global_position.distance_to(tether) > tether_radius + 60.0:
			# A keeper strays no further: down and up again by its place.
			_go_deep(tether)
		match _state:
			State.ROAM:
				_update_roam(delta)
			State.STALK:
				_update_stalk(delta)
			State.AMBUSH:
				_update_ambush(delta)
			State.BOIL:
				_update_boil(delta)
			State.SURFACE:
				_brake(delta)
				if _state_time <= 0.0:
					_spit()
			State.OUT:
				_brake(delta)
				if _state_time <= 0.0:
					_enter(State.DIVE, dive_time)
			State.DIVE:
				_brake(delta)
				if _state_time <= 0.0:
					_under()
					_spit_cooldown_left = randf_range(spit_cooldown.x, spit_cooldown.y)
					_after_attack()
			State.LUNGE:
				_update_lunge()
			State.LINGER:
				_update_linger(delta)
			State.RETURN:
				_update_return()
			State.DEEP:
				_update_deep()
			State.LEAP:
				_update_leap()
			State.AWAY:
				if _state_time <= 0.0:
					health = max_health
					_go_deep(tether if tether.is_finite() else global_position)
	_move(delta)
	_hiss_shots()


func _process(delta: float) -> void:
	if is_dead():
		return
	_anim_time += delta
	_update_look(delta)
	_update_sounds(delta)


# --- what attacks and the map do to it (NelvarEnemy) ----------------------------

func is_hidden() -> bool:
	return _state in HIDDEN_STATES


## In the lava (under it or out of it) the land's hazards do not reach it; lying on the
## shore after a bite they do.
func is_airborne() -> bool:
	return _state != State.LINGER


## Pushed into the lava from the shore: it dives, unhurt. Off the summit's edge it is gone.
func fall() -> void:
	if not is_dead() and _depth(global_position) > 0.0:
		_splash_in()
		return
	super()


func _on_hurt() -> void:
	_kick(Vector2(-0.12, 0.14))
	if _state == State.ROAM:
		_wake()


# A wave before the spit knocks it out of the shark: it dives without it. In a leap it is
# knocked down where it is: onto the floe (thrashing) or into the lava.
func _on_knockback() -> void:
	if _state == State.LEAP:
		_knock_down()
	elif _state == State.SURFACE:
		_spit_cooldown_left = randf_range(spit_cooldown.x, spit_cooldown.y)
		_enter(State.DIVE, dive_time)


# R compression: it stays as it was caught, out of the lava; an attack not yet made is lost.
func _on_hold() -> void:
	_swim_velocity = Vector2.ZERO
	match _state:
		State.BOIL:
			_cancel_boil()
			_after_attack()
		State.SURFACE:
			_spit_cooldown_left = randf_range(spit_cooldown.x, spit_cooldown.y)
			_enter(State.OUT, out_time)
		State.DIVE:
			_enter(State.OUT, out_time)
		State.LUNGE, State.RETURN, State.LEAP:
			_mark.clear()
			_lift = 0.0
			_bite_cooldown_left = randf_range(bite_cooldown.x, bite_cooldown.y)
			if _depth(global_position) > 0.0:
				_enter(State.OUT, out_time)
			else:
				_enter(State.LINGER, linger_time)


## Let go: straight back under.
func _let_go() -> void:
	_kick(Vector2(-0.1, 0.12))
	if _state == State.LINGER:
		_start_return()
	elif not is_hidden():
		_enter(State.DIVE, dive_time)


## The state it is in (tests, the console).
func state() -> State:
	return _state


## A keeper is out of its kind's count (and the crowd's).
func head_count() -> int:
	return 0 if keeper else super()


## A keeper never dies: it dives and comes back later, whole.
func _die() -> void:
	if not keeper:
		super()
		return
	if _state == State.AWAY:
		return
	_break_off()
	_under()
	_mark.clear()
	_swim_velocity = Vector2.ZERO
	_knockback_velocity = Vector2.ZERO
	_hold_left = 0.0
	wake.ring(global_position, 0.6, true)
	for i in 10:
		var way := Vector2.from_angle(randf() * TAU)
		_dust.emit(global_position + way * 6.0, way * randf_range(60.0, 140.0) + Vector2(0, -70),
			[seam_color, wake_crest, mouth_color][i % 3], randf_range(0.3, 0.6), 1, -220.0)
	NelvarOneShotSound.play(get_parent(), splat_stream, global_position, -4.0, 0.75, 0.0)
	_enter(State.AWAY, away_time)


## A keeper's place: it goes deep and comes up by it (Vector2.INF: it lives as any shark).
func tether_to(point: Vector2) -> void:
	if point == tether:
		return
	tether = point
	if not point.is_finite():
		return
	_home = point
	_target = Vector2.INF
	if is_hidden() and _state != State.DEEP and _state != State.AWAY:
		_go_deep(point)


func _near_tether(point: Vector2) -> bool:
	return not tether.is_finite() or point.distance_to(tether) <= tether_radius


## Where the bite's strip points.
func aim_direction() -> Vector2:
	return _aim_dir


## Lava boiling round the sharks about to strike: centre (x, y), radius, strength (the
## volcano lights it).
static func flares() -> Array[Vector4]:
	var result: Array[Vector4] = []
	for shark in _pod:
		if shark._state == State.BOIL and not shark.is_dead():
			var at := shark.global_position
			var progress := 1.0 - shark._state_time / maxf(shark._state_length, 0.01)
			result.append(Vector4(at.x, at.y, shark.boil_radius * 1.4, 0.3 + progress * 0.7))
	return result


## Lava for a new shark near `point` on `lava_ground`: the point itself, or the nearest within
## `reach` (Vector2.INF: none, or no ground).
static func lava_near(lava_ground: NelvarGround, point: Vector2, reach: float, depth: float = 24.0) -> Vector2:
	if lava_ground == null:
		return Vector2.INF
	if lava_ground.can_swim_at(point, depth):
		return point
	var radius := 30.0
	while radius <= reach:
		var count := maxi(8, ceili(TAU * radius / 40.0))
		for i in count:
			var at := point + Vector2.from_angle(TAU * i / count) * radius
			if lava_ground.can_swim_at(at, depth):
				return at
		radius += 30.0
	return Vector2.INF


# --- states ---------------------------------------------------------------------

func _enter(state_to: State, time: float = 0.0) -> void:
	_state = state_to
	_state_time = time
	_state_length = time
	_stuck_left = stuck_time
	var exposed := not is_hidden()
	if exposed != _exposed:
		_exposed = exposed
		# Hit from a physics signal: layers only deferred.
		set_deferred("collision_layer", LAYER_ENEMIES if exposed else 0)
	knockback_scale = 1.0 if state_to == State.LINGER else lava_knockback


func _in_lava_state() -> bool:
	return _state != State.LUNGE and _state != State.LINGER and _state != State.RETURN \
		and _state != State.LEAP


## How deep the lava is at the point (no map: lava everywhere).
func _depth(point: Vector2) -> float:
	return ground.swim_depth(point) if ground != null else INF


func _brake(delta: float) -> void:
	_swim_velocity = _swim_velocity.move_toward(Vector2.ZERO, acceleration * 2.0 * delta)


func _noticed() -> bool:
	if not _player_alive():
		return false
	if _player.global_position.distance_squared_to(global_position) > notice_range * notice_range:
		return false
	var player := _player as NelvarPlayer
	return player == null or player.can_see(global_position)


## The player is noticed: after them.
func _wake() -> void:
	_alerted = true
	_retarget_left = 0.0
	_search_left = 0.0
	_spit_cooldown_left = maxf(_spit_cooldown_left, randf_range(first_delay.x, first_delay.y) * 0.5)
	_enter(State.STALK)


## Back to its pool, without the player.
func _go_roam() -> void:
	_alerted = false
	_home = tether if tether.is_finite() else global_position
	_target = Vector2.INF
	_enter(State.ROAM)


func _after_attack() -> void:
	_victim = null
	_leaping = false
	if _alerted and _player_alive() and _player.global_position.distance_squared_to(global_position) \
			< forget_range * forget_range:
		_retarget_left = 0.0
		_enter(State.STALK)
	elif _noticed():
		_wake()
	else:
		_go_roam()


func _can_attack() -> bool:
	return _attack_lock_left <= 0.0 and _depth(global_position) >= swim_margin


## On its feet, where a spit or a bite reaches it: not flying, thrown or falling.
func _on_foot(node: Node2D) -> bool:
	if not is_instance_valid(node):
		return false
	var player := node as NelvarPlayer
	if player != null:
		return not player.is_dead() and not player.is_airborne() and not player.is_falling()
	var enemy := node as NelvarEnemy
	if enemy != null:
		return not enemy.is_dead() and not enemy.is_airborne()
	return true


func _update_roam(delta: float) -> void:
	if _noticed():
		_wake()
		return
	if _hunt():
		return
	_roam_deep_left -= delta
	if _roam_deep_left <= 0.0:
		_roam_deep_left = randf_range(roam_deep_gap.x, roam_deep_gap.y)
		var spot := _roam_point(false)
		if spot != Vector2.INF:
			_go_deep(spot)
			return
	if _target == Vector2.INF or global_position.distance_to(_target) < 30.0:
		_target = _roam_point(true)
	var to := (_target if _target != Vector2.INF else global_position) - global_position
	_swim_toward(to, roam_speed, delta)
	_check_way(delta)


## A spot of its pool to swim to: deep lava round home (`open`: straight there).
func _roam_point(open: bool) -> Vector2:
	for attempt in 10:
		var spot := _home + Vector2.from_angle(randf() * TAU) * randf_range(60.0, roam_radius)
		if _depth(spot) >= surface_depth and (not open or not _blocked(global_position, spot)):
			return spot
	return Vector2.INF


## A Fire Hopper or a resting Pterodactyl by the lava: now and then, an ambush.
func _hunt() -> bool:
	if _hunt_left > 0.0 or _bite_cooldown_left > 0.0 or not _can_attack():
		return false
	_hunt_left = 0.5
	for enemy in NelvarEnemy.on_ground(get_tree()):
		var prey := enemy is NelvarHopper or (enemy is NelvarPterodactyl and (enemy as NelvarPterodactyl).is_resting())
		if not prey or enemy.global_position.distance_squared_to(global_position) > 700.0 * 700.0:
			continue
		var shore := _shore_near(enemy.global_position)
		if shore == Vector2.INF:
			continue
		_hunt_left = hunt_gap
		if randf() < hunt_chance:
			_ambush(enemy, shore)
			return true
		return false
	return false


func _update_stalk(delta: float) -> void:
	if not _player_alive() or _player.global_position.distance_squared_to(global_position) \
			> forget_range * forget_range:
		_go_roam()
		return
	_retarget_left -= delta
	if _retarget_left <= 0.0 or _target == Vector2.INF:
		_retarget_left = retarget_time
		var spot := _stalk_point()
		if spot != Vector2.INF:
			_target = spot
	_search_left -= delta
	# A bite comes before a spit: a player by the lava is ambushed.
	if _search_left <= 0.0:
		_search_left = bite_search_time
		if _bite_cooldown_left <= 0.0 and _can_attack() and _on_foot(_player):
			if is_late() and _leap_cooldown_left <= 0.0 and _plan_leap(_player.global_position):
				_ambush(_player, _leap_from)
				_leaping = true
				return
			var shore := _shore_near(_player.global_position)
			if shore != Vector2.INF and _near_tether(shore):
				_ambush(_player, shore)
				return
	if _spit_cooldown_left <= 0.0 and _can_attack() and _on_foot(_player):
		var distance := global_position.distance_to(_player.global_position)
		if distance >= spit_range.x and distance <= spit_range.y:
			_start_boil(false)
			return
	var to := (_target if _target != Vector2.INF else global_position) - global_position
	_swim_toward(to, swim_speed * clampf(to.length() / 80.0, 0.3, 1.0), delta)
	_check_way(delta)


## Deep lava in reach of a spit at the player, the nearest to the shark (Vector2.INF: none).
func _stalk_point() -> Vector2:
	var player_at := _player.global_position
	var from := global_position - player_at
	var base := from.angle() if from.length_squared() > 1.0 else randf() * TAU
	var best := Vector2.INF
	var best_distance := INF
	for k in 9:
		var way := Vector2.from_angle(base + (k - 4) * 0.35 * _side)
		for r in [stalk_range.x, (stalk_range.x + stalk_range.y) * 0.5, stalk_range.y]:
			var spot: Vector2 = player_at + way * r
			if _depth(spot) < surface_depth or not _near_tether(spot):
				continue
			var distance := spot.distance_squared_to(global_position)
			if distance < best_distance:
				best_distance = distance
				best = spot
	return best


## The lava point nearest to `at` it can bite from (within bite_reach of it, deep enough),
## the nearest of those to the shark; Vector2.INF when `at` is not by the lava.
func _shore_near(at: Vector2) -> Vector2:
	if _depth(at) > 0.0:
		return Vector2.INF
	for ring in 3:
		var radius := bite_reach * (ring + 1) / 3.0
		var best := Vector2.INF
		var best_distance := INF
		for i in SHORE_DIRECTIONS:
			var spot := at + Vector2.from_angle(TAU * i / SHORE_DIRECTIONS) * radius
			if _depth(spot) < swim_margin:
				continue
			var distance := spot.distance_squared_to(global_position)
			if distance < best_distance:
				best_distance = distance
				best = spot
		if best != Vector2.INF:
			return best
	return Vector2.INF


func _ambush(victim: Node2D, shore: Vector2) -> void:
	_victim = victim
	_shore = shore
	_target = shore
	_search_left = bite_search_time
	_enter(State.AMBUSH, ambush_time)


func _update_ambush(delta: float) -> void:
	# A victim up in the air for a moment (a jump, a flight) is waited for; a dead one is not.
	if not is_instance_valid(_victim) or (_victim.has_method("is_dead") and _victim.call("is_dead")):
		_after_attack()
		return
	_search_left -= delta
	if _search_left <= 0.0:
		_search_left = bite_search_time
		var shore := _shore_near(_victim.global_position)
		if _leaping:
			shore = _leap_from if _plan_leap(_victim.global_position) else Vector2.INF
		if shore == Vector2.INF or _state_time <= 0.0:
			_after_attack()
			return
		_shore = shore
		_target = shore
	if _victim.global_position.distance_to(_shore) > (leap_width + swim_margin * 2.0 if _leaping else bite_reach) + 40.0:
		_after_attack()
		return
	var to := _shore - global_position
	if to.length() < 10.0 and _on_foot(_victim):
		_start_boil(true)
		return
	_swim_toward(to, swim_speed * clampf(to.length() / 60.0, 0.4, 1.0), delta)
	_check_way(delta)


## Under the lava by the shore, waiting: only a ripple shows.
func _submerged() -> bool:
	return (_state == State.AMBUSH and global_position.distance_to(_shore) < ambush_hide) \
		or (_state == State.BOIL and _bite)


func _start_boil(bite: bool) -> void:
	_bite = bite
	_enter(State.BOIL, (leap_boil_time if _leaping else bite_boil_time) if bite else boil_time)
	_kick(Vector2(0.15, -0.12))
	if bite and _leaping:
		_aim_dir = (_leap_to - _leap_from).normalized()
		_facing = signf(_aim_dir.x) if absf(_aim_dir.x) > 0.1 else _facing
	elif bite:
		_aim_dir = (_victim.global_position - global_position).normalized()
		_facing = signf(_aim_dir.x) if absf(_aim_dir.x) > 0.1 else _facing
		_plan_lunge()
	elif _player_alive():
		var dx := _player.global_position.x - global_position.x
		_facing = signf(dx) if absf(dx) > 1.0 else _facing
	_boil.start(_aim_dir if bite else Vector2.ZERO)
	if boil_sound.stream != null:
		boil_sound.volume_db = -4.0
		boil_sound.play()


func _update_boil(delta: float) -> void:
	_brake(delta)
	var progress := 1.0 - _state_time / maxf(_state_length, 0.01)
	_boil.progress = progress
	if _bite:
		if not is_instance_valid(_victim) or (_victim is NelvarEnemy and (_victim as NelvarEnemy).is_dead()):
			_cancel_boil()
			_after_attack()
			return
		var locked := _state_time <= aim_lock_time
		if _leaping:
			_boil.stretch = _aim_dir
			_mark.show_strip(_leap_edges[0], _leap_edges[1], progress, locked)
		elif not locked:
			var wanted := (_victim.global_position - global_position).angle()
			_aim_dir = Vector2.from_angle(rotate_toward(_aim_dir.angle(), wanted, aim_turn_speed * delta))
			_plan_lunge()
		if not _leaping:
			_boil.stretch = _aim_dir
			_mark.show_strip(_lunge_edge, _lunge_to, progress, locked)
	if _state_time > 0.0:
		return
	_boil.stop()
	if _bite and _leaping:
		_leap()
	elif _bite:
		_lunge()
	else:
		_kick(Vector2(-0.2, 0.25))
		_enter(State.SURFACE, surface_time)


func _cancel_boil() -> void:
	_boil.stop()
	_mark.clear()
	_fade_out(boil_sound, 0.1)
	if _leaping:
		_leap_cooldown_left = randf_range(leap_cooldown.x, leap_cooldown.y)
	if _bite:
		_bite_cooldown_left = randf_range(bite_cooldown.x, bite_cooldown.y)
	else:
		_spit_cooldown_left = randf_range(spit_cooldown.x, spit_cooldown.y)


## The spit: a clot of magma to where the player stands now.
func _spit() -> void:
	_enter(State.OUT, out_time)
	_kick(Vector2(0.25, -0.2))
	if not _player_alive():
		return
	var to := _player.global_position
	_facing = signf(to.x - global_position.x) if absf(to.x - global_position.x) > 1.0 else _facing
	var spit := SPIT_SCENE.instantiate() as NelvarMagmaSpit
	spit.radius = spit_radius
	spit.damage = spit_damage
	spit.deflect_distance = deflect_distance
	spit.splat_stream = splat_stream
	spit.deflect_stream = deflect_stream
	get_parent().add_child(spit)
	var mouth := global_position + Vector2(_facing * 14.0, 0.0)
	spit.launch(mouth, to, spit_flight, spit_height, 30.0, ground)
	NelvarOneShotSound.play(get_parent(), spit_stream, global_position, -2.0, randf_range(0.95, 1.05), 0.0)
	for i in 6:
		_dust.emit(mouth + Vector2(0.0, -30.0), Vector2(randf_range(-60, 60), randf_range(-120, -40)),
			[seam_color, mouth_color, fin_glow][i % 3], randf_range(0.35, 0.6), 1, -160.0)


## Where the lunge goes along _aim_dir: from the lava's edge on the way to the victim (at
## the lock), no further than lunge_length from that edge and short of a wall.
func _plan_lunge() -> void:
	var from := global_position
	_lunge_edge = from + _aim_dir * (bite_reach + swim_margin)
	var step := 6.0
	var d := 0.0
	while d <= bite_reach + swim_margin:
		var at := from + _aim_dir * d
		if _depth(at) < 0.0:
			_lunge_edge = at
			break
		d += step
	var reach := bite_radius * 0.5
	if is_instance_valid(_victim):
		reach = clampf((_victim.global_position - _lunge_edge).dot(_aim_dir), bite_radius * 0.5, lunge_length)
	_lunge_to = _lunge_edge + _aim_dir * reach
	var space := get_world_2d().direct_space_state
	var query := PhysicsRayQueryParameters2D.create(from, _lunge_to, 1)
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		var stop: Vector2 = hit["position"]
		_lunge_to = stop - _aim_dir * 16.0
		if (_lunge_to - from).dot(_aim_dir) < (_lunge_edge - from).dot(_aim_dir):
			_lunge_edge = _lunge_to


func _lunge() -> void:
	_lunge_from = global_position
	_return_to = global_position
	_find_ram()
	_enter(State.LUNGE, lunge_time)
	_kick(Vector2(0.3, -0.25))
	NelvarOneShotSound.play(get_parent(), lunge_stream, global_position, -1.0, randf_range(0.95, 1.05), 0.0)
	wake.ring(global_position, 0.4, true)
	for i in 8:
		var way := _aim_dir.rotated(randf_range(-1.2, 1.2))
		_dust.emit(global_position + way * 8.0, way * randf_range(80.0, 180.0) + Vector2(0, -60),
			[seam_color, mouth_color, wake_crest][i % 3], randf_range(0.3, 0.55), 1, -200.0)


func _update_lunge() -> void:
	var t := clampf(1.0 - _state_time / maxf(_state_length, 0.01), 0.0, 1.0)
	global_position = _lunge_from.lerp(_lunge_to, 1.0 - (1.0 - t) * (1.0 - t))
	_lift = sin(PI * t) * lunge_height
	if _ram_at.is_finite() and (global_position - _lunge_from).dot(_aim_dir) >= (_ram_at - _lunge_from).dot(_aim_dir):
		_ram()
		return
	if t < 1.0:
		return
	_lift = 0.0
	global_position = _lunge_to
	_mark.clear()
	_bite_now()
	_bite_cooldown_left = randf_range(bite_cooldown.x, bite_cooldown.y)
	if _depth(global_position) > 0.0:
		# A narrow stone: it falls back in.
		_splash_in()
		return
	for i in 6:
		_dust.emit(global_position + Vector2(randf_range(-20, 20), 0), Vector2(randf_range(-50, 50), randf_range(-40, -10)),
			Color(0.3, 0.22, 0.18, 0.7), randf_range(0.4, 0.7), 2, 20.0)
	_enter(State.LINGER, linger_time)


## A bubble's shore seam on the lunge's way (NelvarLavaBubble.ram_point()): the nearest.
func _find_ram() -> void:
	_ram_at = Vector2.INF
	_ram_by = null
	for node in get_tree().get_nodes_in_group(&"shark_rams"):
		var at: Vector2 = node.call(&"ram_point", _lunge_from, _lunge_to)
		if at.is_finite() and (not _ram_at.is_finite() or at.distance_to(_lunge_from) < _ram_at.distance_to(_lunge_from)):
			_ram_at = at
			_ram_by = node


## Head first into the crust at the seam: it burns through, no bite; the shark thrashes there
## as after a bite (or drops back into the lava, if that is where it stopped).
func _ram() -> void:
	global_position = _ram_at
	_lift = 0.0
	_mark.clear()
	_bite_cooldown_left = randf_range(bite_cooldown.x, bite_cooldown.y)
	if is_instance_valid(_ram_by):
		_ram_by.call(&"rammed", _ram_at)
	_ram_at = Vector2.INF
	_ram_by = null
	_kick(Vector2(-0.3, 0.3))
	NelvarOneShotSound.play(get_parent(), splat_stream, global_position, -2.0, 0.6, 0.0)
	for i in 10:
		var way := _aim_dir.rotated(PI + randf_range(-1.0, 1.0))
		_dust.emit(global_position + way * 6.0, way * randf_range(50.0, 120.0) + Vector2(0, -60),
			[body_color, body_light, seam_color][i % 3], randf_range(0.35, 0.6), 1 + i % 2, -160.0)
	if _depth(global_position) > 0.0:
		_splash_in()
		return
	_enter(State.LINGER, linger_time * 1.3)


## The jaws close: whoever is in the circle at the strip's end, on the ground, is bitten.
func _bite_now() -> void:
	var at := global_position
	var player := _player as NelvarPlayer
	if player != null and _on_foot(player) \
			and at.distance_to(player.global_position) < bite_radius + NelvarPlayer.BODY_RADIUS:
		player.take_damage(bite_damage, at)
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if enemy != self and enemy.global_position.distance_to(at) < bite_radius + 10.0:
			enemy.take_damage(bite_damage)
			# A resting Pterodactyl goes up crying.
			if enemy is NelvarPterodactyl:
				(enemy as NelvarPterodactyl).startle()


func _update_linger(delta: float) -> void:
	velocity = _knockback_velocity
	move_and_slide()
	_settle_knockback(delta)
	velocity = Vector2.ZERO
	if _depth(global_position) > NelvarGround.DROP_MARGIN:
		_splash_in()
		return
	if _state_time <= 0.0:
		_start_return()


# --- the leap over a floe (late maps) ---------------------------------------------

## A way across the floe `at` stands on, no wider than leap_width, with lava deep enough
## on both sides: _leap_from (the side nearer the shark), _leap_to and the floe's edges
## between. The narrowest of LEAP_DIRECTIONS; false when `at` is not on such a floe.
func _plan_leap(at: Vector2) -> bool:
	if _depth(at) > 0.0:
		return false
	var best := INF
	for i in LEAP_DIRECTIONS:
		var way := Vector2.from_angle(PI * i / LEAP_DIRECTIONS)
		# No further than would still be narrower than the best so far.
		var ahead := _edge_along(at, way, minf(leap_width, best))
		if ahead == Vector2.INF:
			continue
		var behind := _edge_along(at, -way, minf(leap_width, best - at.distance_to(ahead) + 1.0))
		if behind == Vector2.INF:
			continue
		var width := ahead.distance_to(behind)
		var out_ahead := ahead + way * (swim_margin + 10.0)
		var out_behind := behind - way * (swim_margin + 10.0)
		if width >= best or _depth(out_ahead) < swim_margin or _depth(out_behind) < swim_margin:
			continue
		best = width
		var near_ahead := out_ahead.distance_squared_to(global_position) < out_behind.distance_squared_to(global_position)
		_leap_from = out_ahead if near_ahead else out_behind
		_leap_to = out_behind if near_ahead else out_ahead
		_leap_edges[0] = ahead if near_ahead else behind
		_leap_edges[1] = behind if near_ahead else ahead
	return best < INF


## The lava's edge from `at` along `way`, no further than `reach` (Vector2.INF: none).
func _edge_along(at: Vector2, way: Vector2, reach: float) -> Vector2:
	var d := ground.lava_edge(at, way, reach, 4.0) if ground != null else (4.0 if reach >= 4.0 else INF)
	return at + way * d if d < INF else Vector2.INF


func _leap() -> void:
	_leap_hit = false
	_lunge_from = global_position
	_return_to = _leap_to
	_mark.clear()
	_enter(State.LEAP, leap_time)
	_kick(Vector2(0.3, -0.25))
	NelvarOneShotSound.play(get_parent(), lunge_stream, global_position, -1.0, randf_range(0.85, 0.95), 0.0)
	wake.ring(global_position, 0.4, true)
	for i in 8:
		var way := _aim_dir.rotated(randf_range(-1.2, 1.2))
		_dust.emit(global_position + way * 8.0, way * randf_range(80.0, 180.0) + Vector2(0, -60),
			[seam_color, mouth_color, wake_crest][i % 3], randf_range(0.3, 0.55), 1, -200.0)


## The arc over the floe: whoever is in the strip as it passes over is hurt, once; down in
## the lava on the far side it is under again.
func _update_leap() -> void:
	var t := clampf(1.0 - _state_time / maxf(_state_length, 0.01), 0.0, 1.0)
	var before := global_position
	global_position = _lunge_from.lerp(_leap_to, t)
	_lift = sin(PI * t) * leap_height
	var player := _player as NelvarPlayer
	if not _leap_hit and player != null and _on_foot(player):
		var closest := Geometry2D.get_closest_point_to_segment(player.global_position, before, global_position)
		if closest.distance_to(player.global_position) < lunge_width * 0.5 + NelvarPlayer.BODY_RADIUS:
			_leap_hit = true
			player.take_damage(leap_damage, global_position)
	if t < 1.0:
		return
	_leap_cooldown_left = randf_range(leap_cooldown.x, leap_cooldown.y)
	_bite_cooldown_left = randf_range(bite_cooldown.x, bite_cooldown.y)
	_land_from_leap()


## Down from a leap (its end or a wave): into the lava, or onto the floe to thrash there.
func _land_from_leap() -> void:
	_leaping = false
	_lift = 0.0
	if _depth(global_position) > 0.0:
		_splash_in()
		return
	_aim_dir = (_leap_to - _lunge_from).normalized()
	_return_to = _leap_to
	for i in 6:
		_dust.emit(global_position + Vector2(randf_range(-20, 20), 0), Vector2(randf_range(-50, 50), randf_range(-40, -10)),
			Color(0.3, 0.22, 0.18, 0.7), randf_range(0.4, 0.7), 2, 20.0)
	_enter(State.LINGER, linger_time)


## A wave in the leap: it falls where it is.
func _knock_down() -> void:
	_leap_cooldown_left = randf_range(leap_cooldown.x, leap_cooldown.y)
	_kick(Vector2(0.3, -0.3))
	_land_from_leap()


## Back down the shore into the lava it came from (or the nearest).
func _start_return() -> void:
	var to := _return_to
	if _depth(to) < swim_margin:
		to = _surface_point(global_position, swim_margin)
	if to == Vector2.INF:
		# No lava near any more (a floe drifted over it): it waits on the shore.
		_enter(State.LINGER, 0.5)
		return
	_return_from = global_position
	_return_to = to
	_enter(State.RETURN, return_time)


func _update_return() -> void:
	var t := clampf(1.0 - _state_time / maxf(_state_length, 0.01), 0.0, 1.0)
	global_position = _return_from.lerp(_return_to, t * t)
	if t >= 1.0:
		_splash_in()


## Into the lava with a splash, under it, unhurt.
func _splash_in() -> void:
	_mark.clear()
	_lift = 0.0
	_knockback_velocity = Vector2.ZERO
	_swim_velocity = Vector2.ZERO
	wake.ring(global_position, 0.45, true)
	for i in 10:
		var way := Vector2.from_angle(randf() * TAU)
		_dust.emit(global_position + way * 6.0, way * randf_range(60.0, 140.0) + Vector2(0, -70),
			[seam_color, wake_crest, mouth_color][i % 3], randf_range(0.3, 0.6), 1, -220.0)
	NelvarOneShotSound.play(get_parent(), splat_stream, global_position, -6.0, randf_range(0.85, 0.95), 0.0)
	_under()
	_after_attack()


## Under the lava again: what was left of an attack goes.
func _under() -> void:
	_boil.stop()
	_mark.clear()
	_lift = 0.0


# --- swimming -----------------------------------------------------------------

## Toward `to` at `speed`, round the floes, apart from the other sharks.
func _swim_toward(to: Vector2, speed: float, delta: float) -> void:
	var wanted := Vector2.ZERO
	var distance := to.length()
	if distance > 8.0:
		var way := _steer(to / distance, minf(swim_probe, distance))
		wanted = way * speed
		if way != Vector2.ZERO:
			wanted += way.orthogonal() * sin(_anim_time * wobble_rate + _phase) * speed * wobble
	wanted += _separation() * swim_speed
	_swim_velocity = _swim_velocity.move_toward(wanted.limit_length(swim_speed), acceleration * delta)
	if distance > 30.0 and _swim_velocity.length() < speed * 0.3:
		_stuck_left -= delta
	else:
		_stuck_left = stuck_time


## The first way near `direction` with lava deep enough `probe` ahead (no further than the
## target, which may lie by the shore); none (ZERO) when boxed in.
func _steer(direction: Vector2, probe: float) -> Vector2:
	for angle in STEER_ANGLES:
		var candidate := direction.rotated(angle * _side)
		if _depth(global_position + candidate * probe) >= swim_margin:
			return candidate
	return Vector2.ZERO


func _separation() -> Vector2:
	var push := Vector2.ZERO
	for other in _pod:
		if other == self or other.is_dead() or other._state == State.DEEP or other._state == State.AWAY:
			continue
		var away := global_position - other.global_position
		var distance := away.length()
		if distance > 0.01 and distance < separation_radius:
			push += away / distance * (1.0 - distance / separation_radius)
	return push


## Stuck, or the way to the target crosses land: it goes deep.
func _check_way(delta: float) -> void:
	if _stuck_left <= 0.0:
		_go_deep(_target if _target != Vector2.INF else global_position)
		return
	_way_check_left -= delta
	if _way_check_left > 0.0 or _target == Vector2.INF:
		return
	_way_check_left = 0.5
	if _blocked(global_position, _target):
		_go_deep(_target)


## Somewhere on the straight way the lava is too shallow (a floe, a ford).
func _blocked(from: Vector2, to: Vector2) -> bool:
	var steps := ceili(from.distance_to(to) / 24.0)
	for i in range(1, steps + 1):
		if _depth(from.lerp(to, float(i) / steps)) < swim_margin:
			return true
	return false


## Moves it: in the lava never into shallower lava than swim_margin (unless deeper than
## where it is); on the shore it slides against walls (_update_linger).
func _move(delta: float) -> void:
	if not _in_lava_state() or _state == State.DEEP or _state == State.AWAY:
		return
	var step := (_swim_velocity + _knockback_velocity) * delta
	_settle_knockback(delta)
	if step.length_squared() < 0.0001:
		return
	var here := _depth(global_position)
	for candidate in [step, Vector2(step.x, 0.0), Vector2(0.0, step.y)]:
		var next: Vector2 = global_position + candidate
		var depth := _depth(next)
		if depth >= swim_margin or depth > here:
			global_position = next
			return
	_swim_velocity = Vector2.ZERO


## Down: gone for deep_time, up again nearer `toward`.
func _go_deep(toward: Vector2) -> void:
	_deep_toward = toward
	_deep_moved = false
	_swim_velocity = Vector2.ZERO
	_under()
	wake.ring(global_position, 0.35, false)
	_enter(State.DEEP, deep_time)


func _update_deep() -> void:
	if not _deep_moved and _state_time <= ripple_lead:
		_deep_moved = true
		var spot := _surface_point(_deep_toward, surface_depth)
		if spot == Vector2.INF:
			spot = _surface_point(global_position, surface_depth)
		if spot == Vector2.INF:
			spot = _surface_point(global_position, swim_margin, 4.0)
		if spot == Vector2.INF:
			# No lava left anywhere near: it is gone.
			queue_free()
			return
		global_position = spot
		_swim_velocity = Vector2.ZERO
		wake.ring(spot, ripple_lead, true)
	if _state_time <= 0.0:
		_attack_lock_left = attack_lock
		_way_check_left = 1.5
		_victim = null
		if (_alerted and _player_alive()) or _noticed():
			_wake()
		else:
			_go_roam()


## Lava at least `depth` deep where a shark may come up, nearest to `around` (rings
## SURFACE_RING apart, `spread` times wider), away from the other sharks; Vector2.INF: none.
func _surface_point(around: Vector2, depth: float, spread: float = 1.0) -> Vector2:
	for ring in SURFACE_RINGS:
		var count := 1 if ring == 0 else 8
		for i in count:
			var spot := around + Vector2.from_angle(TAU * (i + 0.5 * (ring % 2)) / count) * ring * SURFACE_RING * spread
			if _depth(spot) < depth or (ground != null and not ground.can_swim_at(spot, depth)):
				continue
			if not _clear_of_pod(spot):
				continue
			return spot
	return Vector2.INF


func _clear_of_pod(spot: Vector2) -> bool:
	for other in _pod:
		if other != self and not other.is_dead() and other.global_position.distance_to(spot) < separation_radius * 0.5:
			return false
	return true


## A shot passing over the fin hisses in the lava: it did not miss, it cannot hurt it there.
func _hiss_shots() -> void:
	if not is_hidden() or _state == State.DEEP or _state == State.AWAY:
		return
	var fin := global_position + Vector2(0.0, -12.0)
	for node in get_tree().get_nodes_in_group(&"player_shots"):
		var shot := node as Node2D
		if shot == null or shot.global_position.distance_squared_to(fin) > 26.0 * 26.0:
			continue
		var id := shot.get_instance_id()
		if _hissed.has(id):
			continue
		_hissed[id] = true
		for i in 3:
			_dust.emit(fin + Vector2(randf_range(-6, 6), randf_range(-4, 4)),
				Vector2(randf_range(-40, 40), randf_range(-90, -40)), [fin_glow, seam_color][i % 2],
				randf_range(0.25, 0.45), 1, -120.0)
		NelvarOneShotSound.play(get_parent(), swim_stream, global_position, -4.0, 1.4)
	if _hissed.size() > 32:
		_hissed.clear()


# --- look -----------------------------------------------------------------------

func _update_look(delta: float) -> void:
	_spring(delta, 160.0, 10.0)
	if _swim_velocity.length() > 15.0 and absf(_swim_velocity.x) > 8.0 and _in_lava_state() \
			and _state != State.BOIL:
		_facing = signf(_swim_velocity.x)
	elif _state == State.LUNGE or _state == State.LINGER or _state == State.LEAP:
		_facing = signf(_aim_dir.x) if absf(_aim_dir.x) > 0.1 else _facing
	var beat := int((_anim_time + _phase) * 5.0) % 4
	var pose: int = [Pose.FIN_0, Pose.FIN_1, Pose.FIN_2, Pose.FIN_1][beat]
	var shown := true
	var shake := 0.0
	match _state:
		State.AMBUSH:
			shown = not _submerged()
		State.BOIL:
			shown = not _bite
			pose = Pose.BOIL
			shake = 1.0 if int(_anim_time * 28.0) % 2 == 0 else -1.0
		State.SURFACE:
			pose = Pose.SURFACE
		State.OUT:
			pose = Pose.SPIT if _state_length - _state_time < 0.18 else Pose.OUT
		State.DIVE:
			pose = Pose.DIVE
		State.LUNGE, State.LEAP:
			pose = Pose.LUNGE
		State.LINGER, State.RETURN:
			pose = [Pose.LINGER_0, Pose.LINGER_1][int(_anim_time * 7.0) % 2]
		State.DEEP:
			shown = false
	if _hold_left > 0.0:
		shake = 1.0 if int(_anim_time * 25.0) % 2 == 0 else -1.0
		pose = Pose.LINGER_0 if _state == State.LINGER else Pose.OUT
	body.visible = shown
	_set_pose(pose)
	body.flip_h = _facing < 0.0
	visual.position = Vector2(shake * pixel_size, -roundf(_lift / pixel_size) * pixel_size)
	visual.scale = (Vector2.ONE + _pulse) * _appear
	var swimming := shown and _in_lava_state() and _swim_velocity.length() > 30.0
	var on_land := _state == State.LUNGE or _state == State.LINGER or _state == State.RETURN \
		or _state == State.LEAP
	wake.follow(global_position, _swim_velocity, swimming, on_land)
	if _state == State.AMBUSH and not shown:
		_ripple_left -= delta
		if _ripple_left <= 0.0:
			_ripple_left = 0.45
			wake.ring(global_position, 0.5, true, 0.45)


## Every look (NelvarEnemy).
func ask_looks() -> void:
	for pose: int in Pose.values():
		NelvarSharkArt.body(self, pose)


func _set_pose(pose: int) -> void:
	if pose == _pose:
		return
	_pose = pose
	body.texture = NelvarSharkArt.body(self, pose)


func _update_sounds(delta: float) -> void:
	if swim_stream == null or not body.visible or not _in_lava_state() or _swim_velocity.length() < 30.0:
		return
	_swim_sound_left -= delta
	if _swim_sound_left > 0.0:
		return
	_swim_sound_left = randf_range(swim_gap.x, swim_gap.y)
	swim_sound.pitch_scale = randf_range(0.9, 1.1)
	swim_sound.play()


func _appear_over(duration: float) -> void:
	super(duration)
	if is_node_ready():
		wake.ring(global_position, maxf(duration, 0.4), true)


func _break_off() -> void:
	_boil.stop()
	_mark.clear()
	_fade_out(boil_sound, 0.08)


# The body cracks and falls apart into coals; over the lava they sink with sparks.
func _on_death() -> void:
	_swim_velocity = Vector2.ZERO
	var at := global_position + Vector2(0.0, -10.0 - _lift)
	var in_lava := _depth(global_position) > 0.0
	var colors := [body_color, body_light, seam_color, mouth_color, fin_color]
	for i in 20:
		var out := Vector2.from_angle(randf() * TAU)
		_dust.emit(at + out * randf_range(2.0, 18.0) * Vector2(1.0, 0.5),
			out * randf_range(30.0, 90.0) + Vector2(0.0, -50.0), colors[i % colors.size()],
			randf_range(0.6, 1.1), 2 if i % 3 == 0 else 1, -150.0)
	if in_lava:
		wake.ring(global_position, 0.6, true)
		for i in 10:
			_dust.emit(global_position + Vector2(randf_range(-16, 16), randf_range(-4, 4)),
				Vector2(randf_range(-30, 30), randf_range(-110, -50)), [fin_glow, seam_color][i % 2],
				randf_range(0.5, 0.9), 1, 30.0)
	var tween := create_tween().set_parallel(true)
	visual.modulate = Color(1.6, 1.1, 0.7)
	tween.tween_property(visual, "modulate", Color(2.0, 0.9, 0.4, 0.0), death_duration)
	tween.tween_property(visual, "position:y", visual.position.y + (8.0 if in_lava else 2.0), death_duration)
	tween.chain().tween_callback(_finish_death)


func _finish_death() -> void:
	if _leave_behind(_dust):
		_dust.release()
	if _leave_behind(wake):
		wake.release()
	_boil.stop()
	queue_free()
