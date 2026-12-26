class_name NelvarSalamander
extends NelvarEnemy
## Саламандра: the volcano's pusher, the first enemy that drags the player to itself along
## the ground (NelvarPlayer.tether). A big fiery lizard, dark red with a row of glowing
## spots down its back; it runs over the rim of the crater and the floes in short dashes,
## freezing between them, and leaps the narrow channels of lava (LEAP).
##
## 1. A place. Hunting, it looks for a spot (STALK) from where the line to the player
##    crosses lava — wide enough not to be stepped over, starting near the player — with no
##    stone on the line, and runs there. With no such spot for a while it makes do with any
##    spot in reach: then the pull brings the player to its jaws and it bites.
## 2. The aim (AIM, 0.8 s). It freezes facing the player, opens its mouth (the throat lit)
##    and raises its collar — the head grows twice as wide — and hisses; a narrow lane grows
##    on the ground from its mouth through the player, the chevrons pointing back at it. The
##    lane turns after the player slowly and locks 0.3 s before the shot (it turns light).
## 3. The shot (SHOOT). The tongue flies along the lane; whoever is in it on the ground is
##    caught (a player in the air is not). A stone in the way stops it there.
## 4. The pull. Caught, the player is held a moment (LATCH: the time to answer), then pulled
##    to its mouth (PULL) — through the lava, if there is any: the map burns them there as
##    always. Dragged all the way, the player is bitten and let go (RECOIL: it backs off).
## 5. A miss. The tongue sticks to the ground where it ends (STUCK, 1 s) and the Salamander
##    stands there open to anything, then rolls it in (RETRACT). Over the lava it does not
##    stick: it is rolled in at once.
##
## 6. Tongue and tail (late maps, is_late()). From the moment it catches the player, the
##    sector of its tail burns on the ground toward them; dragged all the way, the player
##    takes the tail instead of the jaws: hurt as by the bite and thrown (NelvarPlayer.launch,
##    a throw: no shove guard holds it) toward the nearest lava (whip_way). Torn off the
##    tongue (a wave, compression, 30 damage), let go or missed, there is no strike.
##
## A wave in the aim knocks it off (STAGGER) and the shot is lost; compression cancels the
## shot. On the tongue a wave or compression tears it off at once, and so does 30 damage
## of anything: it staggers. Pushed into the lava it dives like the little salamanders do
## (DIVE), burnt, and crawls out on the nearest shore coughing; off the summit's edge it
## falls like anyone. Before it has seen the player it basks by the lava.

enum State { IDLE, STALK, AIM, SHOOT, LATCH, PULL, RECOIL, STUCK, RETRACT, LEAP, STAGGER, DIVE,
	WHIP_WINDUP, WHIP }
enum Pose { IDLE, RUN_0, RUN_1, RUN_2, LOOK, CROUCH, LEAP, AIM, PULL, STUCK, STAGGER, DEATH, COIL, WHIP }

const DUST_SCRIPT := preload("res://enemies/runner/runner_dust.gd")
## Art canvas in texels; PIVOT is the body's ground middle on it, at the Visual's origin.
const CANVAS := Vector2i(46, 42)
const PIVOT := Vector2(23.0, 22.0)
## How fast it turns to the way it goes (radians a second, on the art's ground plane).
const TURN_RATE := 10.0
## Turns tried, in turn, to keep a run on firm ground.
const RUN_TURNS: Array[float] = [0.6, -0.6, 1.2, -1.2, 1.9, -1.9, PI]
## Directions round the player a spot to shoot from is looked for in.
const SPOT_DIRECTIONS := 16
## The line to the player and the way to a spot are probed this often (world units).
const PROBE := 8.0
## Its own physics layer (Enemies): off while it is under the lava.
const LAYER_ENEMIES := 8
## All the salamanders together look for places (_update_search, _look_for_bask) at most this
## long a physics step (microseconds): the rest waits for the next step.
const LOOK_BUDGET_USEC := 750
## So many spots are tried for one to bask on.
const BASK_TRIES := 14
## The grid it finds its way on (_flood_some), world units, and the ways from a cell.
const NAV_CELL := 24.0
const NAV_STEPS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]

@export_category("Run")
@export var run_speed: float = 230.0
@export var acceleration: float = 1200.0
## It runs in dashes: this long running, then this long frozen, looking about.
@export var dash_time := Vector2(0.4, 0.9)
@export var pause_time := Vector2(0.2, 0.5)
## A channel of lava no wider than this is leapt (as fall_at() measures it).
@export var leap_gap: float = 60.0
@export var crouch_time: float = 0.1
@export var leap_time: float = 0.35
@export var leap_height: float = 14.0
## Other Salamanders closer than this push it aside.
@export var separation_radius: float = 120.0

@export_category("Noticing")
@export var notice_range: float = 520.0
@export var forget_range: float = 1100.0
@export var first_delay := Vector2(1.0, 2.0)

@export_category("Place")
## Spots to shoot from: this far from the player, SPOT_DIRECTIONS ways round.
@export var spot_distances := PackedFloat32Array([130.0, 170.0, 210.0])
## Spots are looked for this often.
@export var search_gap: float = 0.3
## The lava on the line to the player: at least this wide, starting no further from them.
@export var min_lava_width: float = 40.0
@export var lava_reach: float = 120.0
## With no spot over lava for this long it shoots from anywhere in bare_range.
@export var stalk_give_up: float = 5.0
@export var bare_range := Vector2(90.0, 220.0)
## Closer than this to its spot it is there.
@export var arrive_distance: float = 16.0
## How far round itself it finds its way (running and leaping) to a spot.
@export var nav_radius: float = 320.0

@export_category("Aim")
@export var aim_time: float = 0.8
@export var aim_lock_time: float = 0.3
## How fast the lane turns after the player (radians a second): the balance of the dodge.
@export var lane_turn_speed: float = 1.2
## The player further than this (or in the air, or in claws) ends the aim.
@export var aim_leave: float = 300.0
@export var aim_cancel_cooldown: float = 1.0

@export_category("Tongue")
@export var tongue_range: float = 240.0
@export var tongue_half_width: float = 16.0
@export var tongue_speed: float = 1600.0
@export var tongue_cooldown := Vector2(4.0, 6.0)

@export_category("Pull")
@export var latch_time: float = 0.1
@export var pull_speed: float = 240.0
@export var pull_max: float = 1.2
## A player that moved less than a quarter of the pull in this long is stuck: it lets go.
@export var stall_time: float = 0.3
## The player this near the mouth is bitten.
@export var bite_distance: float = 26.0
@export var bite_damage: float = 14.0
## Damage of anything taken while it holds the player that tears the tongue off.
@export var break_damage: float = 30.0
@export var recoil_time: float = 0.5
@export var recoil_distance: float = 60.0

@export_category("Whip")
## A player on foot this near, it turns its back and whips them with its tail, shoving
## them off — toward the lava, if there is lava near behind them.
@export var whip_reach: float = 60.0
@export var whip_half_angle_degrees: float = 70.0
@export var whip_windup: float = 0.4
## It stands after the whip this long, open to anything.
@export var whip_recover: float = 0.4
@export var whip_cooldown: float = 2.5
@export var whip_damage: float = 6.0
@export var whip_push: float = 520.0
@export var whip_push_time: float = 0.3
## The shove turns up to this far (degrees) from straight away toward lava it finds
## within whip_lava_reach of the player.
@export var whip_lava_turn_degrees: float = 50.0
@export var whip_lava_reach: float = 90.0

@export_category("Tongue and tail (late maps)")
## The tail's sector grows this long from the catch (then burns whole till the strike).
@export var combo_warn: float = 0.4
## The strike's damage (instead of the bite's) and the throw: its speed, height and time.
@export var combo_damage: float = 14.0
@export var combo_throw_speed: float = 260.0
@export var combo_throw_height: float = 24.0
@export var combo_throw_time: float = 0.35

@export_category("Miss")
@export var stuck_time: float = 1.0
@export var retract_time: float = 0.3

@export_category("Stagger")
## Knocked off its aim or torn off the player.
@export var stagger_time: float = 0.6
## A wave in the aim: the tongue waits at least this long.
@export var stagger_cooldown: float = 2.0

@export_category("Lava")
@export var lava_burn: float = 15.0
@export var dive_time: float = 1.2
## It crawls out within this of where it dived; with no shore that near, it burns.
@export var shore_reach: float = 200.0
@export var cough_time: float = 1.0

@export_category("Idle")
## Basking: a spot this far from the lava, within idle_radius of home, every idle_gap.
@export var bask_range := Vector2(20.0, 40.0)
@export var idle_radius: float = 180.0
@export var idle_gap := Vector2(3.0, 7.0)

@export_category("Visual")
@export_range(1, 8, 1) var pixel_size: int = 3
@export var outline_color := Color("2a0b0a")
@export var body_color := Color("7e1f1a")
@export var body_light := Color("a8382a")
@export var body_shade := Color("5a1410")
@export var belly_color := Color("e0a070")
## The row of glowing spots down its back.
@export var spot_color := Color("ffb02e")
## The collar raised in the aim, and the throat lit in the open mouth.
@export var collar_color := Color("ffd83a")
@export var throat_color := Color("fff3c0")
@export var eye_color := Color("ffe36a")
@export var tongue_color := Color("f4aab4")
@export var tongue_tip := Color("fff0dc")
@export var shadow_color := Color(0.0, 0.0, 0.0, 0.35)
## The lane of the tongue.
@export var mark_color := Color(1.0, 0.62, 0.45, 0.95)
@export var mark_lock_color := Color(1.0, 0.95, 0.88, 1.0)
@export var mark_dark := Color(0.12, 0.02, 0.04, 0.8)
@export var ash_color := Color(0.36, 0.3, 0.3, 0.85)

@export_category("Sound")
@export var hiss_stream: AudioStream
@export var tongue_stream: AudioStream
@export var stick_stream: AudioStream
@export var pull_stream: AudioStream
@export var snap_stream: AudioStream
@export var bite_stream: AudioStream
@export var step_stream: AudioStream

## Every Salamander in the tree: kept apart.
static var _band: Array[NelvarSalamander] = []

var _state := State.STALK
var _state_time := 0.0
var _state_length := 0.0
var _move_velocity := Vector2.ZERO
var _side := 1.0
var _phase := 0.0
var _anim_time := 0.0
## It has noticed the player.
var _alerted := false
var _home := Vector2.ZERO
var _idle_left := 0.0
var _tongue_cooldown_left := 0.0
## The spot it runs to (Vector2.INF: none), whether it is a spot with no lava, the time
## till the next search, and how long it has hunted with no spot over lava.
var _spot := Vector2.INF
var _bare := false
var _search_left := 0.0
var _stalked := 0.0
## Where it can get to from where it stood at the search (_flood_some): cell -> the cell it
## is reached from; the grid's origin; the way to the spot (corners and leaps, the spot last).
var _nav_from := {}
var _nav_origin := Vector2.ZERO
var _path := PackedVector2Array()
## The search going on over several frames: the player's point it is for (Vector2.INF:
## none going on), the flood's queue, its head and the cells known free, the spots still to
## try, nearest first, whether they are the bare ones, and the one that fits if the flood
## gets to it (Vector2.INF: none yet).
var _search_at := Vector2.INF
var _flood_queue: Array[Vector2i] = []
var _flood_head := 0
var _flood_free := {}
var _spots_left: Array[Vector2] = []
var _spots_bare := false
var _spot_fit := Vector2.INF
## Looking for a spot to bask on: tries left (0: not looking) and a free one not by the lava.
var _bask_tries := 0
var _bask_fallback := Vector2.INF
## The physics step the salamanders last looked in and how long they did (_look_budget).
static var _look_step := -1
static var _look_spent := 0
## Running in dashes: what is left of this dash and of this pause.
var _run_left := 0.0
var _pause_left := 0.0
## The aim: where the tongue goes, whether the lane is locked.
var _aim_dir := Vector2.RIGHT
var _locked := false
## The tongue: where it leaves the mouth for this shot, how far its tip is; where the tip
## stuck; where it is rolled in from (Vector2.INF: nothing to roll in).
var _tongue_from := Vector2.ZERO
var _tip_distance := 0.0
var _tip := Vector2.ZERO
var _retract_from := Vector2.INF
## The pull: its health when it caught the player, where the player was at the last look
## for a stall, and when.
var _pull_from_health := 0.0
var _stall_from := Vector2.ZERO
var _stall_left := 0.0
## The leap: from, to, and what it was doing before it.
var _recoil_dir := Vector2.RIGHT
## The whip: the way to the player it swings at, and the time till the next.
var _whip_dir := Vector2.RIGHT
var _whip_cooldown_left := 0.0
## Late: the player on the tongue will be whipped once bitten; how long since the catch.
var _combo := false
var _combo_time := 0.0
var _leap_from := Vector2.ZERO
var _leap_to := Vector2.ZERO
var _hop := 0.0
## Under the lava: where it comes out.
var _hidden := false
var _dive_to := Vector2.ZERO
var _pose := -1
## The way it looks (NelvarSalamanderArt.heading_of) and the art's direction for it.
var _heading := 0.0
var _direction := -1
var _step_left := 0.0
var _pull_sound_left := 0.0
var _dust: NelvarRunnerDust
var _lane: NelvarGroundLane
var _whip_mark: NelvarSectorMark
var _tongue: NelvarSalamanderTongue

@onready var body: Sprite2D = $Visual/Body
@onready var shadow_sprite: Sprite2D = $Shadow/Sprite


func _ready() -> void:
	super()
	_side = 1.0 if randf() < 0.5 else -1.0
	_phase = randf() * TAU
	_heading = 0.0 if _side > 0.0 else PI
	_home = global_position
	_idle_left = randf_range(0.5, 2.0)
	_tongue_cooldown_left = randf_range(first_delay.x, first_delay.y)
	_run_left = randf_range(dash_time.x, dash_time.y)
	body.scale = Vector2.ONE * pixel_size
	body.offset = Vector2(CANVAS) * 0.5 - PIVOT
	var shade := shadow_color
	shadow_sprite.texture = NelvarEnemyArt.texture("salamander_shadow|%s" % shade,
		func() -> Image: return NelvarEnemyArt.shadow(Vector2(9.0, 4.0), shade))
	shadow_sprite.scale = Vector2.ONE * pixel_size
	_lane = NelvarGroundLane.new()
	_lane.configure(tongue_half_width, mark_color, mark_lock_color, mark_dark, true)
	add_child(_lane)
	_whip_mark = NelvarSectorMark.new()
	_whip_mark.configure(whip_reach, whip_half_angle_degrees, mark_color, mark_lock_color, mark_dark)
	add_child(_whip_mark)
	_tongue = NelvarSalamanderTongue.new()
	_tongue.configure(tongue_color, tongue_tip, mark_dark)
	add_child(_tongue)
	_dust = DUST_SCRIPT.new()
	add_child(_dust)
	_seek_player()
	_enter(State.IDLE)
	_set_pose(Pose.IDLE)


func _enter_tree() -> void:
	_band.append(self)


func _exit_tree() -> void:
	_band.erase(self)


func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_seek_player()
	if _state == State.DIVE:
		_update_dive(delta)
		return
	if _hold_left > 0.0:
		_move_velocity = Vector2.ZERO
		if _count_hold(delta):
			_kick(Vector2(-0.1, 0.12))
	else:
		_state_time -= delta
		_tongue_cooldown_left -= delta
		_whip_cooldown_left -= delta
		match _state:
			State.IDLE:
				_update_idle(delta)
			State.STALK:
				_update_stalk(delta)
			State.AIM:
				_update_aim(delta)
			State.SHOOT:
				_update_shoot(delta)
			State.LATCH:
				_update_latch(delta)
			State.PULL:
				_update_pull(delta)
			State.RECOIL:
				_update_recoil(delta)
			State.STUCK:
				_update_stuck(delta)
			State.RETRACT:
				_update_retract(delta)
			State.LEAP:
				_update_leap()
			State.STAGGER:
				_update_stagger(delta)
			State.WHIP_WINDUP:
				_update_whip_windup(delta)
			State.WHIP:
				_update_whip(delta)
	if _state == State.LEAP:
		_knockback_velocity = Vector2.ZERO
		return
	_keep_off_drops()
	velocity = _move_velocity + _knockback_velocity
	move_and_slide()
	_settle_knockback(delta)


func _process(delta: float) -> void:
	if is_dead():
		return
	_anim_time += delta
	_update_look(delta)
	_update_sounds(delta)


# --- what attacks and the map do to it (NelvarEnemy) ----------------------------

## Off the ground in a leap over a channel, and under the lava.
func is_airborne() -> bool:
	return _hidden or (_state == State.LEAP and _state_length - _state_time >= crouch_time)


func is_hidden() -> bool:
	return _hidden


## Pushed into the lava it dives, burnt, and crawls out on the nearest shore; off the
## summit's edge it falls like anyone.
func fall() -> void:
	if is_dead() or is_airborne():
		return
	if ground == null or ground.swim_depth(global_position) <= 0.0:
		super()
		return
	_let_everything_go()
	for i in 16:
		var way := Vector2.from_angle(randf() * TAU)
		_dust.emit(global_position + way * 6.0, way * randf_range(50.0, 130.0) + Vector2(0.0, -80.0),
			[Color("ffb347"), Color("ffe08a"), Color("ff6a2a")][i % 3], randf_range(0.3, 0.6), 1, -160.0)
	take_damage(lava_burn)
	if is_dead():
		return
	var shore := _shore_near(global_position)
	if shore == Vector2.INF:
		take_damage(LETHAL_DAMAGE)
		return
	_dive_to = shore
	_set_hidden(true)
	_knockback_velocity = Vector2.ZERO
	_move_velocity = Vector2.ZERO
	_enter(State.DIVE, dive_time)


func _on_hurt() -> void:
	_kick(Vector2(-0.14, 0.16))
	if _state == State.LATCH or _state == State.PULL:
		if _pull_from_health - health >= break_damage:
			_snap()
		return
	if not _alerted:
		_wake()


# A wave knocks it off its aim; on the tongue it tears the tongue off (the push passes:
# it can be pushed into the lava by the same wave). In the air or under the lava, nothing.
func _on_knockback() -> void:
	match _state:
		State.AIM:
			_cancel_aim(stagger_cooldown)
			_stagger(stagger_time)
		State.WHIP_WINDUP:
			_whip_mark.clear()
			_stagger(stagger_time)
		State.LATCH, State.PULL:
			_snap()
		State.LEAP, State.DIVE:
			_knockback_velocity = Vector2.ZERO


# Compression cancels the shot and tears the tongue off; it holds it where it is.
func _on_hold() -> void:
	_move_velocity = Vector2.ZERO
	match _state:
		State.AIM:
			_cancel_aim(stagger_cooldown)
			_hunt()
		State.WHIP_WINDUP:
			_whip_mark.clear()
			_hunt()
		State.SHOOT:
			_lane.clear()
			_retract(_tongue_from + _aim_dir * _tip_distance)
		State.LATCH, State.PULL:
			_snap()


## The state it is in (tests and the console).
func state() -> State:
	return _state


## The spot it runs to for its shot (Vector2.INF: none; tests).
func spot() -> Vector2:
	return _spot


## True while the lane is locked.
func is_locked() -> bool:
	return _locked


## Where the tongue leaves its mouth looking `way`.
func mouth_toward(way: Vector2) -> Vector2:
	var heading := NelvarSalamanderArt.heading_of(way)
	return global_position + NelvarSalamanderArt.mouth_offset(heading) * pixel_size


# --- states ---------------------------------------------------------------------

func _enter(state_to: State, time: float = 0.0) -> void:
	_state = state_to
	_state_time = time
	_state_length = time
	# Off the tongue without the bite (torn off, let go, lost): no whip after it.
	if _combo and state_to != State.LATCH and state_to != State.PULL:
		_combo = false
		_whip_mark.clear()


func _progress() -> float:
	return clampf(1.0 - _state_time / maxf(_state_length, 0.001), 0.0, 1.0)


func _elapsed() -> float:
	return _state_length - _state_time


func _brake(delta: float, rate: float = -1.0) -> void:
	_move_velocity = _move_velocity.move_toward(Vector2.ZERO, (acceleration if rate < 0.0 else rate) * delta)


func _player_node() -> NelvarPlayer:
	return _player as NelvarPlayer if _player_alive() else null


func _noticed() -> bool:
	if not _player_alive():
		return false
	if _player.global_position.distance_squared_to(global_position) > notice_range * notice_range:
		return false
	var player := _player as NelvarPlayer
	return player == null or player.can_see(global_position)


## On its feet, where the tongue reaches it.
func _on_foot(player: NelvarPlayer) -> bool:
	return player != null and not player.is_dead() and not player.is_airborne() and not player.is_falling()


## The player has been seen (or it was hit): after them.
func _wake() -> void:
	_alerted = true
	if _state == State.IDLE:
		_hunt()


func _go_idle() -> void:
	_alerted = false
	_home = global_position
	_spot = Vector2.INF
	_enter(State.IDLE)


## Back to hunting (or to basking, if it has lost the player).
func _hunt() -> void:
	_spot = Vector2.INF
	_bare = false
	_search_left = 0.0
	_search_at = Vector2.INF
	_bask_tries = 0
	_path.clear()
	_stalked = 0.0
	_locked = false
	if _alerted:
		_enter(State.STALK)
	else:
		_enter(State.IDLE)


func _update_idle(delta: float) -> void:
	if _noticed():
		_wake()
		return
	if _spot != Vector2.INF and global_position.distance_to(_spot) > arrive_distance:
		_run_toward(_spot, delta)
		return
	_brake(delta)
	_idle_left -= delta
	if _idle_left <= 0.0 and _look_for_bask():
		_idle_left = randf_range(idle_gap.x, idle_gap.y)


func _update_stalk(delta: float) -> void:
	var player := _player_node()
	if player == null or player.global_position.distance_to(global_position) > forget_range:
		_go_idle()
		return
	if _can_whip(player):
		_start_whip(player)
		return
	_stalked += delta
	_search_left -= delta
	if _search_at != Vector2.INF or _search_left <= 0.0:
		_update_search(player.global_position)
	if _spot == Vector2.INF:
		# Nowhere to shoot from yet: it keeps round the player, out of reach of a step.
		var away := global_position - player.global_position
		var dir := away.normalized() if away.length_squared() > 1.0 else Vector2.RIGHT
		_run_toward(player.global_position + dir.rotated(0.5 * _side) * 200.0, delta)
		return
	if global_position.distance_to(_spot) > arrive_distance:
		while _path.size() > 1 and global_position.distance_to(_path[0]) < 14.0:
			_path.remove_at(0)
		_run_toward(_path[0] if not _path.is_empty() else _spot, delta)
		return
	_brake(delta)
	if _tongue_cooldown_left <= 0.0 and _on_foot(player) and not player.is_grabbed() \
			and _can_aim(player.global_position):
		_start_aim(player)


# --- the place to shoot from ------------------------------------------------------------

## The search for a spot to shoot the player from, and the way there, a little every
## step (LOOK_BUDGET_USEC) while it runs on to the last spot: the spots round the player (at
## `at` as it began) nearest first — the first over lava it can get to wins; with none,
## after stalk_give_up, any bare one. Too far from the player to have one, it has none (it
## closes in first).
func _update_search(at: Vector2) -> void:
	if _search_at == Vector2.INF:
		if global_position.distance_to(at) > nav_radius + spot_distances[spot_distances.size() - 1]:
			_end_search(Vector2.INF, false)
			return
		_search_at = at
		_nav_from.clear()
		_nav_origin = global_position
		_nav_from[Vector2i.ZERO] = Vector2i.ZERO
		_flood_queue.clear()
		_flood_head = 0
		_flood_free.clear()
		_spots_left.clear()
		_spots_bare = false
		_spot_fit = Vector2.INF
		if ground != null:
			_flood_queue.append(Vector2i.ZERO)
			_spots_left = _spots_round(at)
	var began := Time.get_ticks_usec()
	var budget := _look_budget()
	if budget > 0:
		_search_some(began + budget)
		_look_spent += Time.get_ticks_usec() - began


## Goes on with the search till `until` (microseconds) or its end. A spot is measured first,
## and only for one that fits the flood goes on, no further than to it.
func _search_some(until: int) -> void:
	while true:
		if _spot_fit != Vector2.INF:
			_flood_some(until, _nav_cell(_spot_fit))
			if _nav_reaches(_spot_fit):
				_end_search(_spot_fit, _spots_bare)
				return
			if _flood_head < _flood_queue.size():
				return
			_spot_fit = Vector2.INF
		if _spots_left.is_empty():
			if _spots_bare or _stalked < stalk_give_up:
				_end_search(Vector2.INF, false)
				return
			_spots_bare = true
			_spots_left = _bare_spots(_search_at)
		if Time.get_ticks_usec() > until:
			return
		var spot_now: Vector2 = _spots_left.pop_front()
		if _nav_may_reach(spot_now) and (ground == null or ground.can_spawn_at(spot_now, 12.0)) \
				and (_spots_bare or _over_lava(_search_at, spot_now)) and _line_clear(_search_at, spot_now):
			_spot_fit = spot_now


## What is left of this physics step's LOOK_BUDGET_USEC (microseconds).
static func _look_budget() -> int:
	var step := Engine.get_physics_frames()
	if step != _look_step:
		_look_step = step
		_look_spent = 0
	return LOOK_BUDGET_USEC - _look_spent


func _end_search(spot_now: Vector2, bare: bool) -> void:
	_spot = spot_now
	_bare = bare
	_search_at = Vector2.INF
	_search_left = search_gap
	_path.clear()
	if spot_now == Vector2.INF:
		return
	_path = _path_to(spot_now)
	# It has run on while the search went on: corners already behind it are dropped.
	while _path.size() > 1 and global_position.distance_to(_path[1]) < _path[0].distance_to(_path[1]):
		_path.remove_at(0)


## The spots round the player at `at`, nearest to itself first.
func _spots_round(at: Vector2) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	for radius in spot_distances:
		for i in SPOT_DIRECTIONS:
			spots.append(at + Vector2.from_angle(TAU * i / SPOT_DIRECTIONS) * radius)
	var here := global_position
	spots.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.distance_squared_to(here) < b.distance_squared_to(here))
	return spots


## Between the player at `at` and the spot lies lava wide enough not to be crossed before it
## burns, starting near the player.
func _over_lava(at: Vector2, spot_now: Vector2) -> bool:
	if ground == null:
		return false
	var span := ground.drop_span(at, spot_now, lava_reach, min_lava_width)
	return span.x >= 0.0 and span.y - span.x >= min_lava_width and span.x <= lava_reach


## The spots bare_range from the player at `at`, the nearest way round from where it is first.
func _bare_spots(at: Vector2) -> Array[Vector2]:
	var away := global_position - at
	var distance := away.length()
	var dir := away / distance if distance > 1.0 else Vector2.RIGHT
	var radius := clampf(distance, bare_range.x + 10.0, bare_range.y - 10.0)
	var spots: Array[Vector2] = []
	for turn: float in [0.0, 0.4, -0.4, 0.8, -0.8, 1.4, -1.4, PI]:
		spots.append(at + dir.rotated(turn * _side) * radius)
	return spots


## From where it stands now: the player in reach, the line clear, and lava on it (or, with
## a bare spot, the player bare_range away).
func _can_aim(at: Vector2) -> bool:
	var mouth := mouth_toward(at - global_position)
	if mouth.distance_to(at) > tongue_range - 8.0 or not _line_clear(at, global_position):
		return false
	if _bare:
		var distance := global_position.distance_to(at)
		return distance >= bare_range.x and distance <= bare_range.y
	return _over_lava(at, global_position)


## No stone on the line from `from` to `to` for the tongue to stick to (its own end spared).
func _line_clear(from: Vector2, to: Vector2) -> bool:
	if ground == null:
		return true
	var length := from.distance_to(to) - 16.0
	var d := 0.0
	while d < length:
		if ground.hits_solid(from.move_toward(to, d), tongue_half_width):
			return false
		d += PROBE
	return true


## Where it can run and leap to from where it stood as the search began: a flood over a
## grid of NAV_CELL round it (nav_radius) through free ground, leaping over drops no wider
## than leap_gap; every cell reached keeps the cell it was reached from. Goes on till it
## reaches `goal`, till `until` (microseconds) or the end.
func _flood_some(until: int, goal: Vector2i) -> void:
	var reach := ceili(nav_radius / NAV_CELL)
	while _flood_head < _flood_queue.size() and not _nav_from.has(goal):
		if Time.get_ticks_usec() > until:
			return
		var cell := _flood_queue[_flood_head]
		_flood_head += 1
		for step in NAV_STEPS:
			var next := cell + step
			if _nav_from.has(next) or absi(next.x) > reach or absi(next.y) > reach:
				continue
			if _nav_free(next):
				_nav_from[next] = cell
				_flood_queue.append(next)
				continue
			# Not free: a leap over it, to free ground two or three cells on.
			for k in [2, 3]:
				var far: Vector2i = cell + step * k
				if absi(far.x) > reach or absi(far.y) > reach or _nav_from.has(far):
					break
				if not _nav_free(far):
					continue
				if _leap_clear(_nav_point(cell), _nav_point(far)):
					_nav_from[far] = cell
					_flood_queue.append(far)
				break


func _nav_point(cell: Vector2i) -> Vector2:
	return _nav_origin + Vector2(cell) * NAV_CELL


func _nav_cell(point: Vector2) -> Vector2i:
	return Vector2i(((point - _nav_origin) / NAV_CELL).round())


func _nav_free(cell: Vector2i) -> bool:
	if not _flood_free.has(cell):
		_flood_free[cell] = ground.can_spawn_at(_nav_point(cell), 6.0)
	return _flood_free[cell]


## From `from` to `to` lies a drop no wider than leap_gap and nothing else in the way.
func _leap_clear(from: Vector2, to: Vector2) -> bool:
	var length := from.distance_to(to)
	var run := 0.0
	var widest := 0.0
	var d := PROBE
	while d < length:
		var point := from.move_toward(to, d)
		if ground.is_walkable(point):
			if ground.hits_solid(point, 4.0):
				return false
			run = 0.0
		else:
			run += PROBE
			widest = maxf(widest, run)
			if widest > leap_gap:
				return false
		d += PROBE
	return widest > 0.0


## The flood reached the spot, or may yet: it is on the grid, on free ground.
func _nav_may_reach(point: Vector2) -> bool:
	if _nav_reaches(point):
		return true
	var cell := _nav_cell(point)
	var reach := ceili(nav_radius / NAV_CELL)
	return _flood_head < _flood_queue.size() and absi(cell.x) <= reach and absi(cell.y) <= reach \
		and _nav_free(cell)


## The flood reached the spot (anywhere, with no map).
func _nav_reaches(point: Vector2) -> bool:
	return ground == null or _nav_from.has(_nav_cell(point))


## The way from the flood's origin to `point`: the cells where it turns or leaps, then the
## point itself.
func _path_to(point: Vector2) -> PackedVector2Array:
	var path := PackedVector2Array()
	if ground != null:
		var cells: Array[Vector2i] = []
		var cell := _nav_cell(point)
		while cell != Vector2i.ZERO and _nav_from.has(cell):
			cells.append(cell)
			cell = _nav_from[cell]
		cells.append(Vector2i.ZERO)
		cells.reverse()
		for i in range(1, cells.size() - 1):
			if cells[i + 1] - cells[i] != cells[i] - cells[i - 1]:
				path.append(_nav_point(cells[i]))
	path.append(point)
	return path


## It can get from `from` to `to` straight, leaping no channel wider than leap_gap.
func _reachable(from: Vector2, to: Vector2) -> bool:
	if ground == null:
		return true
	var length := from.distance_to(to)
	var steps := maxi(1, ceili(length / PROBE))
	var run := 0.0
	for i in steps + 1:
		if ground.is_walkable(from.lerp(to, float(i) / steps)):
			run = 0.0
		else:
			run += length / steps
			if run > leap_gap:
				return false
	return true


## Looks for a spot to bask on, a little every step (LOOK_BUDGET_USEC): by the lava
## (bask_range from it), near home. Any free one if none is by the lava; Vector2.INF if none
## at all. True once _spot is it.
func _look_for_bask() -> bool:
	if ground == null:
		_spot = _home + Vector2.from_angle(randf() * TAU) * randf_range(20.0, idle_radius)
		return true
	var began := Time.get_ticks_usec()
	var budget := _look_budget()
	if budget <= 0:
		return false
	if _bask_tries <= 0:
		_bask_tries = BASK_TRIES
		_bask_fallback = Vector2.INF
	while _bask_tries > 0 and Time.get_ticks_usec() - began <= budget:
		_bask_tries -= 1
		var spot_now := _home + Vector2.from_angle(randf() * TAU) * randf_range(20.0, idle_radius)
		if not ground.can_spawn_at(spot_now, 12.0) or not _reachable(global_position, spot_now):
			continue
		if ground.nearest_drop(spot_now, bask_range.x) == Vector2.INF \
				and ground.nearest_drop(spot_now, bask_range.y) != Vector2.INF:
			_bask_tries = 0
			_bask_fallback = spot_now
		elif _bask_fallback == Vector2.INF:
			_bask_fallback = spot_now
	_look_spent += Time.get_ticks_usec() - began
	if _bask_tries > 0:
		return false
	_spot = _bask_fallback
	return true


## The nearest free ground within shore_reach (it crawls out there), or Vector2.INF.
func _shore_near(at: Vector2) -> Vector2:
	if ground == null:
		return at
	var radius := 12.0
	while radius <= shore_reach:
		var steps := maxi(12, ceili(TAU * radius / 24.0))
		for i in steps:
			var spot_now := at + Vector2.from_angle(TAU * i / steps) * radius
			if ground.can_spawn_at(spot_now, 12.0):
				return spot_now
		radius += 12.0
	return Vector2.INF


# --- running --------------------------------------------------------------------------

## Toward `target` in dashes, turning off lava and stones, leaping narrow channels.
func _run_toward(target: Vector2, delta: float) -> void:
	var way := target - global_position
	var distance := way.length()
	if distance < 4.0:
		_brake(delta)
		return
	if _pause_left > 0.0:
		_pause_left -= delta
		_brake(delta)
		if _pause_left <= 0.0:
			_run_left = randf_range(dash_time.x, dash_time.y)
		return
	_run_left -= delta
	if _run_left <= 0.0:
		_pause_left = randf_range(pause_time.x, pause_time.y)
		_brake(delta)
		return
	if is_rooted():
		_brake(delta)
		return
	var step := _step_way(way / distance, true)
	if _state == State.LEAP:
		return
	if step == Vector2.ZERO:
		# Lava or a stone all round ahead: it stops dead, no sliding on into it.
		_move_velocity = Vector2.ZERO
		return
	var speed := minf(run_speed, distance * 6.0)
	# A turn takes the speed it has along at once.
	_move_velocity = step * minf(_move_velocity.length(), speed)
	_move_velocity = _move_velocity.move_toward(step * speed + _separation() * run_speed * 0.6, acceleration * delta)


## The way on from `dir` that keeps to firm ground, or ZERO. With `leaps`, lava right ahead
## with firm ground near past it starts a leap (and gives ZERO).
func _step_way(dir: Vector2, leaps: bool) -> Vector2:
	if _can_step(dir):
		return dir
	if leaps:
		var landing := _leap_landing(dir)
		if landing != Vector2.INF:
			_start_leap(landing)
			return Vector2.ZERO
	for turn in RUN_TURNS:
		var candidate := dir.rotated(turn * _side)
		if _can_step(candidate):
			return candidate
	return Vector2.ZERO


## Free ground 24 ahead the way `dir` (no lava, no edge, no sinking stone, no geyser) and
## no stone in the way.
func _can_step(dir: Vector2) -> bool:
	if test_move(global_transform, dir * 12.0):
		return false
	return ground == null or ground.can_spawn_at(global_position + dir * 24.0, 0.0)


## Where a leap the way `dir` comes down: lava right ahead, no wider than leap_gap, firm
## ground past it. Vector2.INF: no leap.
func _leap_landing(dir: Vector2) -> Vector2:
	if ground == null:
		return Vector2.INF
	var entered := -1.0
	var d := 8.0
	while d <= 36.0 + leap_gap + 8.0:
		var point := global_position + dir * d
		var walkable := ground.is_walkable(point)
		if entered < 0.0:
			if not walkable:
				if d > 36.0:
					return Vector2.INF
				entered = d
		elif walkable:
			if d - entered > leap_gap:
				return Vector2.INF
			for on: float in [14.0, 8.0, 20.0]:
				if ground.can_spawn_at(point + dir * on, 6.0):
					return point + dir * on
			return Vector2.INF
		d += 4.0
	return Vector2.INF


## Its own running never takes it over a brink (a push may): it stops short.
func _keep_off_drops() -> void:
	if ground == null or _move_velocity.length_squared() < 1.0:
		return
	var ahead := global_position + _move_velocity.normalized() * 14.0
	if ground.is_walkable(ahead) and (ground.can_spawn_at(ahead, 0.0)
			or not ground.can_spawn_at(global_position, 0.0)):
		return
	_move_velocity = Vector2.ZERO


func _separation() -> Vector2:
	var push := Vector2.ZERO
	var at := global_position
	for other in _band:
		if other == self or other.is_dead():
			continue
		var away := at - other.global_position
		var distance := away.length()
		if distance > 0.01 and distance < separation_radius:
			push += away / distance * (1.0 - distance / separation_radius)
	return push


func _start_leap(landing: Vector2) -> void:
	_leap_from = global_position
	_leap_to = landing
	_move_velocity = Vector2.ZERO
	_kick(Vector2(0.15, -0.2))
	# The leap goes back to the hunt (or the basking) where it came down.
	_enter(State.LEAP, crouch_time + leap_time)


func _update_leap() -> void:
	var elapsed := _elapsed()
	if elapsed < crouch_time:
		return
	var t := clampf((elapsed - crouch_time) / maxf(leap_time, 0.001), 0.0, 1.0)
	global_position = _leap_from.lerp(_leap_to, t)
	_hop = sin(PI * t) * leap_height
	if _state_time > 0.0:
		return
	_hop = 0.0
	_kick(Vector2(-0.2, 0.2))
	for i in 5:
		_dust.emit(global_position + Vector2(randf_range(-12, 12), 0.0), Vector2(randf_range(-40, 40), randf_range(-25, -5)),
			Color(0.3, 0.24, 0.22, 0.7), randf_range(0.3, 0.6), 1, 20.0)
	_enter(State.STALK if _alerted else State.IDLE)


# --- the shot ---------------------------------------------------------------------------

func _start_aim(player: NelvarPlayer) -> void:
	_aim_dir = (player.global_position - global_position).normalized()
	_locked = false
	_move_velocity = Vector2.ZERO
	_kick(Vector2(0.2, -0.22))
	NelvarOneShotSound.play(get_parent(), hiss_stream, global_position, -2.0, randf_range(0.95, 1.05), 0.0)
	_enter(State.AIM, aim_time)


func _update_aim(delta: float) -> void:
	_brake(delta, 3000.0)
	var player := _player_node()
	if player == null or player.global_position.distance_to(global_position) > aim_leave \
			or player.is_airborne() or player.is_grabbed() or player.is_falling():
		_cancel_aim(aim_cancel_cooldown)
		_hunt()
		return
	_locked = _state_time <= aim_lock_time
	if not _locked:
		var wanted := (player.global_position - mouth_toward(_aim_dir)).angle()
		_aim_dir = Vector2.from_angle(rotate_toward(_aim_dir.angle(), wanted, lane_turn_speed * delta))
	_lane.show_lane(mouth_toward(_aim_dir), _aim_dir, tongue_range, _progress(), _locked)
	if _state_time <= 0.0:
		_shoot()


## The aim is lost: the mouth shuts, the tongue waits at least `cooldown`.
func _cancel_aim(cooldown: float) -> void:
	_lane.clear()
	_locked = false
	_tongue_cooldown_left = maxf(_tongue_cooldown_left, cooldown)


func _shoot() -> void:
	_tongue_from = mouth_toward(_aim_dir)
	_tip_distance = 0.0
	NelvarOneShotSound.play(get_parent(), tongue_stream, global_position, -1.0, randf_range(0.95, 1.05), 0.0)
	_kick(Vector2(-0.12, 0.1))
	_enter(State.SHOOT, tongue_range / maxf(tongue_speed, 1.0))


func _update_shoot(delta: float) -> void:
	_brake(delta, 3000.0)
	var before := _tip_distance
	_tip_distance = minf(_tip_distance + tongue_speed * delta, tongue_range)
	var a := _tongue_from + _aim_dir * before
	var b := _tongue_from + _aim_dir * _tip_distance
	var stone := _first_solid(a, b)
	if stone != Vector2.INF:
		b = stone
		_tip_distance = _tongue_from.distance_to(stone)
	_tongue.show_tongue(_tongue_from, b)
	_lane.fade(_tip_distance / tongue_range)
	var player := _player_node()
	if player != null and _on_foot(player):
		var closest := Geometry2D.get_closest_point_to_segment(player.global_position, a, b)
		if closest.distance_to(player.global_position) < tongue_half_width + NelvarPlayer.BODY_RADIUS \
				and player.tether(self):
			_latch()
			return
	if stone != Vector2.INF or _tip_distance >= tongue_range:
		_miss(b)


## The first point from `a` to `b` where the tongue meets a stone, or Vector2.INF.
func _first_solid(a: Vector2, b: Vector2) -> Vector2:
	if ground == null:
		return Vector2.INF
	var length := a.distance_to(b)
	var d := 0.0
	while d <= length:
		var point := a.move_toward(b, d)
		if ground.hits_solid(point, 2.0):
			return point
		d += 4.0
	return Vector2.INF


## The tongue missed and ended at `tip`: it sticks there, unless that is over a drop.
func _miss(tip: Vector2) -> void:
	_lane.clear()
	_locked = false
	_tip = tip
	if ground != null and ground.fall_at(tip) != NelvarGround.NO_DROP:
		_retract(tip)
		return
	NelvarOneShotSound.play(get_parent(), stick_stream, tip, -3.0, randf_range(0.95, 1.05), 0.0)
	for i in 4:
		_dust.emit(tip, Vector2.from_angle(randf() * TAU) * randf_range(20.0, 50.0), Color(0.3, 0.24, 0.22, 0.7),
			randf_range(0.3, 0.5), 1, 15.0)
	_enter(State.STUCK, stuck_time)


func _update_stuck(delta: float) -> void:
	_brake(delta, 3000.0)
	_tongue.show_tongue(mouth_toward(_aim_dir), _tip, 0.0, 1.5)
	if _state_time <= 0.0:
		_retract(_tip)


## The tongue is rolled in from `from` (RETRACT), then the hunt goes on; the tongue waits.
func _retract(from: Vector2) -> void:
	_retract_from = from
	_tongue_cooldown_left = maxf(_tongue_cooldown_left, randf_range(tongue_cooldown.x, tongue_cooldown.y))
	_enter(State.RETRACT, retract_time)


func _update_retract(delta: float) -> void:
	_brake(delta, 3000.0)
	_roll_in_tongue()
	if _state_time <= 0.0:
		_tongue.clear()
		_retract_from = Vector2.INF
		_hunt()


## Rolls in the tongue left out (from _retract_from) over the first retract_time of a state.
func _roll_in_tongue() -> void:
	if _retract_from == Vector2.INF:
		return
	var t := _elapsed() / maxf(retract_time, 0.001)
	if t >= 1.0:
		_tongue.clear()
		_retract_from = Vector2.INF
		return
	var mouth := mouth_toward(_aim_dir)
	_tongue.show_tongue(mouth, _retract_from.lerp(mouth, t * t))


# --- the pull ---------------------------------------------------------------------------

func _latch() -> void:
	_lane.clear()
	_locked = false
	_pull_from_health = health
	_kick(Vector2(-0.2, 0.22))
	NelvarOneShotSound.play(get_parent(), stick_stream, global_position, -1.0, randf_range(1.05, 1.15), 0.0)
	_enter(State.LATCH, latch_time)
	_combo = is_late()
	_combo_time = 0.0
	if _combo:
		_show_combo(0.0)


## The tail's sector toward the player on the tongue (late maps), `delta` on from the last.
func _show_combo(delta: float) -> void:
	if not _combo:
		return
	_combo_time += delta
	_whip_dir = _aim_dir
	_whip_mark.show_sector(global_position, _whip_dir, _combo_time / maxf(combo_warn, 0.01))


## The player the tongue holds, or null when it holds no one any more.
func _held_player() -> NelvarPlayer:
	var player := _player as NelvarPlayer
	if is_instance_valid(player) and player.is_tethered_by(self):
		return player
	return null


func _update_latch(delta: float) -> void:
	_move_velocity = Vector2.ZERO
	var player := _held_player()
	if player == null:
		_lost_hold()
		return
	player.drag(Vector2.ZERO)
	_aim_toward(player.global_position)
	_show_combo(delta)
	_tongue.show_tongue(mouth_toward(_aim_dir), player.global_position)
	if _state_time <= 0.0:
		_stall_from = player.global_position
		_stall_left = stall_time
		_pull_sound_left = 0.0
		_enter(State.PULL, pull_max)


func _update_pull(delta: float) -> void:
	_move_velocity = Vector2.ZERO
	var player := _held_player()
	if player == null:
		_lost_hold()
		return
	_aim_toward(player.global_position)
	_show_combo(delta)
	var mouth := mouth_toward(_aim_dir)
	var to := mouth - player.global_position
	if to.length() <= bite_distance:
		_bite(player)
		return
	player.drag(to.normalized() * pull_speed)
	_tongue.show_tongue(mouth, player.global_position, minf(6.0, to.length() * 0.04))
	_stall_left -= delta
	if _stall_left <= 0.0:
		if player.global_position.distance_to(_stall_from) < pull_speed * stall_time * 0.25:
			_let_go(player)
			return
		_stall_from = player.global_position
		_stall_left = stall_time
	if _state_time <= 0.0:
		_let_go(player)


func _aim_toward(point: Vector2) -> void:
	var way := point - global_position
	if way.length_squared() > 1.0:
		_aim_dir = way.normalized()


## The player is off the tongue some other way (the lava took them, a geyser threw them,
## they died): the tongue is rolled in from where they were.
func _lost_hold() -> void:
	var from := _tongue.tip() if _tongue.is_shown() else mouth_toward(_aim_dir)
	_retract(from)


func _bite(player: NelvarPlayer) -> void:
	if _combo:
		_tail_strike(player)
		return
	player.take_damage(bite_damage, global_position)
	player.untether()
	NelvarOneShotSound.play(get_parent(), bite_stream, global_position, -1.0, randf_range(0.95, 1.05), 0.0)
	_kick(Vector2(0.25, -0.2))
	_recoil(player.global_position)


## Late: at its mouth the player takes the tail, its sector burning since the catch:
## hurt, thrown toward the nearest lava, let go. It stands whip_recover after, open.
func _tail_strike(player: NelvarPlayer) -> void:
	_combo = false
	_tongue.clear()
	_retract_from = Vector2.INF
	_tongue_cooldown_left = randf_range(tongue_cooldown.x, tongue_cooldown.y)
	_whip_cooldown_left = whip_cooldown
	_whip_mark.strike()
	_kick(Vector2(0.2, -0.15))
	NelvarOneShotSound.play(get_parent(), snap_stream, global_position, -2.0, randf_range(0.75, 0.85), 0.0)
	player.take_damage(combo_damage, global_position)
	player.launch(whip_way(player.global_position) * combo_throw_speed, combo_throw_height, combo_throw_time)
	_enter(State.WHIP, whip_recover)


## Lets go of a player it cannot pull any further (stuck on a stone, or too long).
func _let_go(player: NelvarPlayer) -> void:
	player.untether()
	_recoil(player.global_position)


## Backs off from `from` (the player) for a moment, the tongue rolling in.
func _recoil(from: Vector2) -> void:
	_retract_from = _tongue.tip() if _tongue.is_shown() else Vector2.INF
	_tongue_cooldown_left = randf_range(tongue_cooldown.x, tongue_cooldown.y)
	var away := global_position - from
	_recoil_dir = away.normalized() if away.length_squared() > 1.0 else Vector2.from_angle(randf() * TAU)
	_enter(State.RECOIL, recoil_time)


func _update_recoil(delta: float) -> void:
	_roll_in_tongue()
	var step := _step_way(_recoil_dir, false)
	var wanted := step * recoil_distance / maxf(recoil_time, 0.01) * 1.6
	_move_velocity = _move_velocity.move_toward(wanted, acceleration * 2.0 * delta)
	if _state_time <= 0.0:
		_tongue.clear()
		_retract_from = Vector2.INF
		_hunt()


## The tongue is torn off (three hits, a wave, compression): the player goes, it staggers.
func _snap() -> void:
	var player := _held_player()
	var from := _tongue.tip() if _tongue.is_shown() else Vector2.INF
	if player != null:
		from = player.global_position
		player.untether()
	_lane.clear()
	_locked = false
	NelvarOneShotSound.play(get_parent(), snap_stream, global_position, -1.0, randf_range(0.95, 1.05), 0.0)
	_tongue_cooldown_left = maxf(_tongue_cooldown_left, randf_range(tongue_cooldown.x, tongue_cooldown.y))
	_stagger(stagger_time)
	_retract_from = from


func _stagger(time: float) -> void:
	_move_velocity = Vector2.ZERO
	_retract_from = Vector2.INF
	_kick(Vector2(0.25, -0.25))
	_enter(State.STAGGER, time)


func _update_stagger(delta: float) -> void:
	_brake(delta, 2000.0)
	_roll_in_tongue()
	if _state_time <= 0.0:
		_tongue.clear()
		_retract_from = Vector2.INF
		_hunt()


# --- the tail whip ---------------------------------------------------------------------

## The player on foot within the whip's reach, and the whip ready.
func _can_whip(player: NelvarPlayer) -> bool:
	return _whip_cooldown_left <= 0.0 and _on_foot(player) and not player.is_grabbed() \
			and not player.is_tethered() \
			and player.global_position.distance_to(global_position) <= whip_reach


func _start_whip(player: NelvarPlayer) -> void:
	var to := player.global_position - global_position
	_whip_dir = to.normalized() if to.length_squared() > 1.0 else Vector2.from_angle(_heading)
	_move_velocity = Vector2.ZERO
	_kick(Vector2(-0.08, 0.1))
	NelvarOneShotSound.play(get_parent(), hiss_stream, global_position, -6.0, randf_range(1.3, 1.4), 0.0)
	_whip_mark.show_sector(global_position, _whip_dir, 0.0)
	_enter(State.WHIP_WINDUP, whip_windup)


func _update_whip_windup(delta: float) -> void:
	_brake(delta, 3000.0)
	_whip_mark.show_sector(global_position, _whip_dir, _progress())
	if _state_time <= 0.0:
		_whip()


## A body of `radius` at `point` is in the whip's sector.
func in_whip_sector(point: Vector2, radius: float) -> bool:
	var to := point - global_position
	var distance := to.length()
	if distance > whip_reach + radius:
		return false
	if distance <= radius + 4.0:
		return true
	return absf(_whip_dir.angle_to(to)) <= deg_to_rad(whip_half_angle_degrees) + asin(minf(radius / distance, 1.0))


func _whip() -> void:
	_enter(State.WHIP, whip_recover)
	_whip_cooldown_left = whip_cooldown
	_whip_mark.strike()
	_kick(Vector2(0.2, -0.15))
	NelvarOneShotSound.play(get_parent(), snap_stream, global_position, -2.0, randf_range(0.75, 0.85), 0.0)
	var player := _player_node()
	if not _on_foot(player) or player.is_grabbed() or player.is_tethered():
		return
	if not in_whip_sector(player.global_position, NelvarPlayer.BODY_RADIUS):
		return
	player.take_damage(whip_damage, global_position)
	player.shove(whip_way(player.global_position) * whip_push, whip_push_time)


## The way the whip shoves a player at `at`: straight away from it, or turned up to
## whip_lava_turn_degrees toward the nearest lava (any drop) within whip_lava_reach.
func whip_way(at: Vector2) -> Vector2:
	var away := at - global_position
	var out := away.normalized() if away.length_squared() > 1.0 else _whip_dir
	if ground == null:
		return out
	var best := out
	var nearest := INF
	var turn := deg_to_rad(whip_lava_turn_degrees)
	for k: float in [0.0, 0.5, -0.5, 1.0, -1.0]:
		var way := out.rotated(turn * k)
		var d := 12.0
		while d <= whip_lava_reach and d < nearest:
			if ground.fall_at(at + way * d) != NelvarGround.NO_DROP:
				nearest = d
				best = way
				break
			d += PROBE
	return best


func _update_whip(delta: float) -> void:
	_brake(delta, 3000.0)
	if _state_time <= 0.0:
		_hunt()


# --- the lava -----------------------------------------------------------------------------

func _update_dive(delta: float) -> void:
	_state_time -= delta
	_knockback_velocity = Vector2.ZERO
	_move_velocity = Vector2.ZERO
	if _state_time > 0.0:
		return
	var shore := _dive_to
	if ground != null and not ground.can_spawn_at(shore, 12.0):
		shore = _shore_near(shore)
	if shore == Vector2.INF:
		_set_hidden(false)
		take_damage(LETHAL_DAMAGE)
		return
	global_position = shore
	_set_hidden(false)
	for i in 10:
		var way := Vector2.from_angle(randf() * TAU)
		_dust.emit(shore + way * 4.0, way * randf_range(30.0, 90.0) + Vector2(0.0, -50.0),
			[Color("ffb347"), Color("ff6a2a"), ash_color][i % 3], randf_range(0.3, 0.6), 1, -60.0)
	_stagger(cough_time)


func _set_hidden(on: bool) -> void:
	_hidden = on
	visual.visible = not on
	shadow.visible = not on
	collision_layer = 0 if on else LAYER_ENEMIES


## Lets the player, the lane and the tongue go (a dive, a death).
func _let_everything_go() -> void:
	var player := _held_player()
	if player != null:
		player.untether()
	_lane.clear()
	_whip_mark.clear()
	_tongue.clear()
	_locked = false
	_retract_from = Vector2.INF


# --- look -----------------------------------------------------------------------------

func _update_look(delta: float) -> void:
	_spring(delta, 150.0, 11.0)
	var pose := Pose.IDLE
	var running := _move_velocity.length() > 30.0
	var shake := 0.0
	match _state:
		State.IDLE, State.STALK, State.RECOIL:
			if running:
				pose = [Pose.RUN_0, Pose.RUN_1, Pose.RUN_2][int((_anim_time + _phase) * 14.0) % 3]
			elif _state == State.IDLE:
				# Basking, it lifts its head now and then.
				pose = Pose.LOOK if fmod(_anim_time + _phase, 4.0) < 0.9 else Pose.IDLE
			else:
				# Frozen between dashes, it looks about.
				pose = Pose.LOOK if fmod(_anim_time + _phase, 1.4) < 0.9 else Pose.IDLE
		State.LEAP:
			pose = Pose.CROUCH if _elapsed() < crouch_time else Pose.LEAP
		State.AIM, State.SHOOT:
			pose = Pose.AIM
			if _locked:
				shake = 1.0 if int(_anim_time * 30.0) % 2 == 0 else -1.0
		State.LATCH, State.PULL, State.RETRACT:
			pose = Pose.PULL
		State.STUCK:
			pose = Pose.STUCK if int(_anim_time * 12.0) % 2 == 0 else Pose.PULL
		State.STAGGER:
			pose = Pose.STAGGER
			shake = 1.0 if int(_anim_time * 20.0) % 2 == 0 else -1.0
		State.WHIP_WINDUP:
			pose = Pose.COIL
			if _state_time < 0.15:
				shake = 1.0 if int(_anim_time * 30.0) % 2 == 0 else -1.0
		State.WHIP:
			pose = Pose.WHIP
	if _hold_left > 0.0:
		pose = Pose.STAGGER
		shake = 1.0 if int(_anim_time * 24.0) % 2 == 0 else -1.0
	_turn(delta)
	_set_pose(pose)
	visual.position = Vector2(shake * pixel_size, -_hop).round()
	visual.scale = (Vector2.ONE + _pulse) * _appear
	shadow.scale = Vector2.ONE * _appear * (1.0 - 0.3 * _hop / maxf(leap_height, 1.0))


## Turns to the way it looks: the tongue's way while it aims and pulls, the leap, the run.
func _turn(delta: float) -> void:
	var way := Vector2.ZERO
	var rate := TURN_RATE
	match _state:
		State.AIM, State.SHOOT, State.LATCH, State.PULL, State.STUCK, State.RETRACT:
			way = _aim_dir
			rate = TURN_RATE * 3.0
		State.LEAP:
			way = _leap_to - _leap_from
		State.WHIP_WINDUP, State.WHIP:
			# Its back to the player: the tail swings at them.
			way = -_whip_dir
			rate = TURN_RATE * 3.0
		_:
			if _move_velocity.length() > 20.0:
				way = _move_velocity
	if way.length_squared() > 0.0001:
		_heading = rotate_toward(_heading, NelvarSalamanderArt.heading_of(way), rate * delta)


## Every look (NelvarEnemy).
func ask_looks() -> void:
	for pose: Pose in Pose.values():
		for direction in NelvarSalamanderArt.DIRECTIONS:
			NelvarSalamanderArt.body(self, pose, direction)


func _set_pose(pose: Pose) -> void:
	var direction := NelvarSalamanderArt.direction_of(_heading)
	if pose == _pose and direction == _direction:
		return
	_pose = pose
	_direction = direction
	body.texture = NelvarSalamanderArt.body(self, pose, direction)


func _update_sounds(delta: float) -> void:
	if _move_velocity.length() > 60.0 and _state != State.LEAP:
		_step_left -= delta
		if _step_left <= 0.0:
			_step_left = 0.16
			NelvarOneShotSound.play(get_parent(), step_stream, global_position, -12.0, randf_range(0.9, 1.1), 0.0)
	if _state == State.PULL:
		_pull_sound_left -= delta
		if _pull_sound_left <= 0.0:
			_pull_sound_left = 0.5
			NelvarOneShotSound.play(get_parent(), pull_stream, global_position, -4.0, randf_range(0.95, 1.05), 0.0)


func _break_off() -> void:
	_let_everything_go()


# It rolls onto its back, its spots go out one after another and it crumbles to ash.
func _on_death() -> void:
	_move_velocity = Vector2.ZERO
	_hop = 0.0
	visual.visible = true
	_set_pose(Pose.DEATH)
	var tween := create_tween()
	tween.tween_property(visual, "modulate", Color(0.45, 0.4, 0.4), death_duration)
	tween.parallel().tween_property(shadow, "modulate:a", 0.0, death_duration)
	tween.tween_callback(_crumble)


func _crumble() -> void:
	var in_lava := ground != null and ground.swim_depth(global_position) > 0.0
	var colors := [ash_color, body_shade, ash_color, spot_color.darkened(0.5)] if not in_lava \
		else [Color("ffb347"), Color("ffe08a"), Color("ff6a2a"), ash_color]
	for i in 20:
		var out := Vector2.from_angle(randf() * TAU)
		_dust.emit(global_position + out * randf_range(2.0, 22.0) + Vector2(0.0, -4.0),
			out * randf_range(20.0, 80.0) + Vector2(0.0, -25.0), colors[i % colors.size()],
			randf_range(0.6, 1.1), 1 + i % 2, 22.0 if not in_lava else -60.0)
	visual.visible = false
	if _leave_behind(_dust):
		_dust.release()
	queue_free()
