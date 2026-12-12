class_name NelvarShieldBearer
extends NelvarEnemy
## Щитоносец: the heavy of the ice cave, who holds ground. The first enemy with a guard on
## one side: a sharp ice shield in front (`facing`), which takes every hit from its front
## arc and hurts whoever touches it; hits from the side and behind reach the body. It
## turns slowly (turn_rate), so a player who keeps circling gets round it.
##
## 1. Approach. It walks at the player slowly and keeps keep_range from them.
## 2. Trail of spikes (RAISE 0.8 s -> slam -> STUCK 0.9 s). The shield goes up over its
##    head and a dashed strip shows on the floor ahead (NelvarSpikeTrail); the strip turns
##    after the player at half the turn and locks aim_lock_time before the slam. Then
##    spikes run along it and stand for trail_life: a strip of floor is shut. The strip
##    stops trail_gap short of a wall and needs free floor two player bodies wide along
##    one of its sides, or it does not strike (a narrow slit). After the slam the shield
##    is frozen in the floor: it neither turns nor moves (the window for a flank).
## 3. Side bash (BASH_WINDUP 0.35 s -> BASH). A player close at its side (not behind) is
##    shoved away by the shield (NelvarPlayer.shove, which slides on longer on ice).
##    On a late map (is_late()) it bashes both ways at once: a longer windup (both_windup)
##    with the shield drawn in to its chest and a sector lit on each side, the player's
##    and its mirror over `facing`; the back is never hit. After it, it stands OPEN for
##    both_recover. A wave or compression in the windup breaks it off, as the side bash.
##
## A wave into the shield knocks it off balance; a wave from the side or behind turns its
## back to the player; R compression drops the shield. Each leaves it OPEN for a moment:
## no guard on any side, so it works in a passage where nobody can get round it. Hits on
## the shield wear it down (shield_health): broken, the shield is gone for bare_time and
## grows back. Before it notices the player it walks its hall from wall to wall, round
## the ice of a lake.

const DUST_SCRIPT := preload("res://enemies/runner/runner_dust.gd")
## Art canvas in texels; PIVOT is the body's ground point on it, at the Visual's origin.
const CANVAS := Vector2i(44, 44)
const PIVOT := Vector2(22.0, 34.0)
## Directions the body and the shield are painted in (NelvarShieldBearerArt).
const SHIELD_DIRECTIONS := 16
## Angles tried, in turn, to get round a column (radians).
const STEER_ANGLES: Array[float] = [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3]
## How far ahead a step is looked at before it is taken.
const STEP_PROBE := 50.0

enum State { PATROL, APPROACH, RAISE, STUCK, BASH_WINDUP, BASH, OPEN }
## Body frames: standing and its breath in, the walk's four (right foot up, right foot
## down ahead, left foot up, left foot down ahead), then the same with the shield arm bare.
enum Pose { STAND, BREATH, WALK_0, WALK_1, WALK_2, WALK_3,
	BARE, BARE_BREATH, BARE_WALK_0, BARE_WALK_1, BARE_WALK_2, BARE_WALK_3 }
## World units walked per frame of the walk: the feet keep pace with the ground.
const STRIDE_FRAME := 13.0
## Seconds per breath frame when it stands.
const BREATH_TIME := 0.85

@export_category("Shield")
## The front arc the shield covers, degrees either side of `facing`.
@export var shield_arc_degrees: float = 55.0
## As much as the golem itself (max_health): breaking the shield is a fight of its own.
@export var shield_health: float = 175.0
## Broken, the shield is gone this long; it grows back over the last regrow_time of it.
@export var bare_time: float = 6.0
@export var regrow_time: float = 1.0
## Its point is this far in front of the body; a body that far from it hurts.
@export var shield_offset: float = 22.0
@export var shield_reach: float = 30.0
@export var shield_damage: float = 10.0
## Enemies that run into the shield bounce off it, unhurt.
@export var bounce_push: float = 260.0

@export_category("Movement")
@export var walk_speed: float = 90.0
@export var acceleration: float = 600.0
## Radians a second `facing` turns toward the player.
@export var turn_rate: float = 1.8
## It comes this near the player and stops; no nearer.
@export var keep_range := Vector2(60.0, 100.0)
@export var notice_range: float = 600.0
## Further than this it gives the player up.
@export var forget_range: float = 1100.0

@export_category("Trail")
## The player this far and in front (degrees either side of `facing`).
@export var trail_range := Vector2(140.0, 380.0)
@export var trail_arc_degrees: float = 40.0
@export var trail_cooldown := Vector2(4.0, 6.0)
@export var first_delay := Vector2(1.0, 2.0)
@export var raise_time: float = 0.8
@export var aim_lock_time: float = 0.3
@export var stuck_time: float = 0.9
@export var trail_max: float = 320.0
@export var trail_min: float = 120.0
@export var trail_width: float = 28.0
## The strip stops this short of a wall or a column.
@export var trail_gap: float = 40.0
@export var spike_speed: float = 650.0
@export var trail_damage: float = 12.0
## The spikes stand this long; one who walks in them is hurt by half trail_damage, not
## more often than trail_tick.
@export var trail_life: float = 2.5
@export var trail_tick: float = 0.6

@export_category("Bash")
@export var bash_reach: float = 70.0
## The player's angle from `facing` it bashes at (degrees): the side, not the back.
@export var bash_side := Vector2(55.0, 135.0)
@export var bash_cooldown: float = 2.0
@export var bash_windup: float = 0.35
## The sector the bash sweeps, degrees either side of the way to the player.
@export var bash_half_angle_degrees: float = 50.0
@export var bash_push: float = 480.0
@export var bash_time: float = 0.3
@export var bash_damage: float = 6.0
## It stands after the bash this long.
@export var bash_recover: float = 0.3

@export_category("Bash both ways")
## On a late map the bash sweeps both sides: its windup, longer than bash_windup…
@export var both_windup: float = 0.55
## …and how long it stands open on every side after it.
@export var both_recover: float = 1.0

@export_category("Open")
@export var open_time: float = 1.2
@export var open_after_hold: float = 0.8
## A string of waves keeps it open no longer than this in a row...
@export var open_max: float = 2.0
## ...and after it the next wave into the shield only pushes it, for this long.
@export var steady_time: float = 1.5

@export_category("Patrol")
@export var patrol_speed: float = 55.0
## It turns away from a wall this near.
@export var patrol_probe: float = 80.0
@export var patrol_turn_time := Vector2(4.0, 8.0)

@export_category("Visual")
@export_range(1, 8, 1) var pixel_size: int = 3
## The rock of the golem, darkest to lit, and its outline.
@export var outline_color := Color("10131b")
@export var body_dark := Color("262c3a")
@export var body_color := Color("3d4658")
@export var body_light := Color("5d6a82")
@export var body_shine := Color("8794ad")
## Its eyes and the seam across its chest.
@export var eye_color := Color("8ff8ff")
@export var eye_core := Color("ffffff")
@export var frost_color := Color("d8eef8")
## The ice of the block, the crystals on its back and the trail's spikes.
@export var shield_shade := Color("1b5a86")
@export var shield_color := Color("3a9dcc")
@export var shield_light := Color("80dcf2")
@export var shield_edge := Color("e6fdff")
@export var shield_outline := Color("0a2742")
@export var shadow_color := Color(0.0, 0.0, 0.0, 0.3)
## The trail's strip and the bash's sector on the floor; every line has a dark twin.
@export var mark_color := Color(0.75, 0.93, 1.0, 0.9)
@export var mark_lock_color := Color(1.0, 1.0, 1.0, 1.0)
@export var mark_dark := Color(0.02, 0.1, 0.2, 0.7)

@export_category("Sound")
@export var step_stream: AudioStream
@export var clang_stream: AudioStream
@export var raise_stream: AudioStream
@export var slam_stream: AudioStream
@export var spikes_stream: AudioStream
@export var swing_stream: AudioStream
@export var bash_stream: AudioStream
@export var stagger_stream: AudioStream
@export var break_stream: AudioStream
@export var grow_stream: AudioStream
@export var step_volume_db: float = -14.0
@export var step_gap: float = 0.55

var _state := State.PATROL
var _state_time := 0.0
## The way the shield looks, radians (screen: 0 right, PI/2 down).
var _facing := PI * 0.5
var _move_velocity := Vector2.ZERO
var _side := 1.0
var _trail_cooldown_left := 0.0
var _bash_cooldown_left := 0.0
var _steady_left := 0.0
## Time it has been OPEN in a row (open_max).
var _open_streak := 0.0
var _shield_left := 175.0
## > 0 while the shield is broken.
var _bare_left := 0.0
## The trail it is raising (null outside RAISE) and the last one it struck (tests).
var _trail: NelvarSpikeTrail
var _last_trail: NelvarSpikeTrail
var _trail_locked := false
## With no room for a trail it looks again only after this (its rays are not for every frame).
var _room_check_left := 0.0
var _trail_length := 0.0
var _bash_dir := Vector2.RIGHT
## The last hit (_absorb): its frame, where it came from and whether the shield took it.
var _hit_frame := -1
var _hit_from := Vector2.INF
var _hit_guarded := false
## Enemy instance id -> time left before it bounces off the shield again.
var _bounced := {}
var _patrol_left := 0.0
var _patrol_angle := 0.0
## The way it picked keeps off the ice (false: there was no other way).
var _patrol_dry := true
var _step_left := 0.0
var _anim_time := 0.0
var _phase := 0.0
## Frames of the walk taken so far (fractional), advanced by the distance walked.
var _stride := 0.0
## The shield's own jolt when it takes a hit, 0..1.
var _shield_jolt := 0.0
var _pose := -1
var _body_index := -1
var _shield_index := -1
var _shield_stage := -1
var _dust: NelvarRunnerDust
var _bash_mark: NelvarSectorMark
## The bash going on sweeps both sides (a late map): its second sector, toward _bash_other.
var _both := false
var _bash_other := Vector2.LEFT
var _other_mark: NelvarSectorMark
var _stars: Stars

@onready var shadow_sprite: Sprite2D = $Shadow/Sprite
@onready var body: Sprite2D = $Visual/Body
@onready var shield: Sprite2D = $Visual/Shield
@onready var raise_sound: AudioStreamPlayer2D = $RaiseSound


## Frost stars circling over its head while it is OPEN.
class Stars extends Node2D:
	var shown := false
	var color := Color.WHITE
	var dark := Color.BLACK
	var _age := 0.0

	func _process(delta: float) -> void:
		_age += delta
		queue_redraw()

	func _draw() -> void:
		if not shown:
			return
		var texel := NelvarPixelArt.FIGURE_TEXEL
		for i in 3:
			var a := _age * 5.0 + TAU * i / 3.0
			var at := (Vector2(cos(a) * 14.0, sin(a) * 4.0) / texel).floor() * texel
			for offset: Vector2 in [Vector2.ZERO, Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
				var tint := color if offset == Vector2.ZERO else Color(color, 0.7)
				draw_rect(Rect2(at + offset * texel + Vector2(0, texel), Vector2.ONE * texel), dark)
				draw_rect(Rect2(at + offset * texel, Vector2.ONE * texel), tint)


func _ready() -> void:
	super()
	_side = 1.0 if randf() < 0.5 else -1.0
	_phase = randf() * TAU
	_stride = _phase
	_facing = randf() * TAU
	_patrol_angle = _facing
	_shield_left = shield_health
	_trail_cooldown_left = randf_range(first_delay.x, first_delay.y)
	for sprite in [body, shield]:
		sprite.scale = Vector2.ONE * pixel_size
		sprite.offset = Vector2(CANVAS) * 0.5 - PIVOT
	shadow_sprite.texture = NelvarShieldBearerArt.shadow(self)
	shadow_sprite.scale = Vector2.ONE * pixel_size
	raise_sound.stream = raise_stream
	_bash_mark = NelvarSectorMark.new()
	_bash_mark.configure(bash_reach, bash_half_angle_degrees, mark_color, mark_lock_color, mark_dark)
	add_child(_bash_mark)
	_other_mark = NelvarSectorMark.new()
	_other_mark.configure(bash_reach, bash_half_angle_degrees, mark_color, mark_lock_color, mark_dark)
	add_child(_other_mark)
	_dust = DUST_SCRIPT.new()
	add_child(_dust)
	_stars = Stars.new()
	_stars.color = frost_color
	_stars.dark = mark_dark
	_stars.position = Vector2(0.0, -24.0 * pixel_size)
	visual.add_child(_stars)
	_seek_player()
	_update_look(0.0)


func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_seek_player()
	_trail_cooldown_left -= delta
	_bash_cooldown_left -= delta
	_steady_left -= delta
	_room_check_left -= delta
	_update_shield_life(delta)
	if _hold_left > 0.0:
		_move_velocity = Vector2.ZERO
		if _count_hold(delta):
			_open(open_after_hold)
	else:
		_state_time -= delta
		match _state:
			State.PATROL:
				_update_patrol(delta)
			State.APPROACH:
				_update_approach(delta)
			State.RAISE:
				_update_raise(delta)
			State.STUCK:
				_move_velocity = Vector2.ZERO
				if _state_time <= 0.0:
					_enter(State.APPROACH)
			State.BASH_WINDUP:
				_brake(delta)
				var swing := 1.0 - _state_time / maxf(_bash_windup_length(), 0.01)
				_bash_mark.show_sector(global_position, _bash_dir, swing)
				if _both:
					_other_mark.show_sector(global_position, _bash_other, swing)
				if _state_time <= 0.0:
					_bash()
			State.BASH:
				_brake(delta)
				if _state_time <= 0.0:
					_enter(State.APPROACH)
			State.OPEN:
				_open_streak += delta
				_brake(delta)
				if _state_time <= 0.0:
					_steady_left = steady_time
					_enter(State.APPROACH)
	if _guarding():
		_shield_touch(delta)
	velocity = _move_velocity + _knockback_velocity
	move_and_slide()
	_settle_knockback(delta, ground.grip_at(global_position) if ground != null else 1.0)


func _process(delta: float) -> void:
	if is_dead():
		return
	_anim_time += delta
	_update_look(delta)
	_update_step_sound(delta)


# --- the shield --------------------------------------------------------------------

## The way the shield looks.
func facing() -> Vector2:
	return Vector2.from_angle(_facing)


## Where the shield is: shield_offset in front of the body.
func shield_point() -> Vector2:
	return global_position + facing() * shield_offset


## The point lies in the shield's front arc.
func in_front(point: Vector2) -> bool:
	var to := point - global_position
	if to.length_squared() < 1.0:
		return true
	return absf(facing().angle_to(to)) <= deg_to_rad(shield_arc_degrees)


## The shield is up: whole, not knocked aside (OPEN) and not dropped (held).
func _guarding() -> bool:
	return not is_dead() and _bare_left <= 0.0 and _state != State.OPEN and _hold_left <= 0.0


## A hit from `from` is taken by the shield (the LMB shot stops on it, as on a wall).
func guards_from(from: Vector2) -> bool:
	return from.is_finite() and _guarding() and in_front(from)


func shield_left() -> float:
	return _shield_left


func is_bare() -> bool:
	return _bare_left > 0.0


func is_open() -> bool:
	return _state == State.OPEN or _hold_left > 0.0


## The state it is in (for tests and the console).
func state() -> State:
	return _state


## The trail it is raising now (null outside RAISE), and the last one it struck.
func raising_trail() -> NelvarSpikeTrail:
	return _trail


func last_trail() -> NelvarSpikeTrail:
	return _last_trail if is_instance_valid(_last_trail) else null


func _absorb(amount: float, from: Vector2) -> float:
	_hit_frame = Engine.get_physics_frames()
	_hit_from = from
	_hit_guarded = guards_from(from)
	if _state == State.PATROL:
		_wake()
	if not _hit_guarded:
		return amount
	_shield_left -= amount
	_clang(from)
	if _shield_left <= 0.0:
		_break_shield()
	return 0.0


# The hit rings on the shield: white splinters off its rim, the shield jolts, the body
# does not flash.
func _clang(from: Vector2) -> void:
	_shield_jolt = 1.0
	NelvarOneShotSound.play(get_parent(), clang_stream, global_position, -3.0, randf_range(0.94, 1.06), 0.0)
	var rim := shield_point() + Vector2(0.0, -10.0 * pixel_size * 0.5)
	var back := (from - rim).normalized() if from.is_finite() else facing()
	for i in 6:
		var way := back.rotated(randf_range(-1.1, 1.1))
		_dust.emit(rim + way * randf_range(2.0, 8.0), way * randf_range(70.0, 160.0),
			shield_edge if i % 2 == 0 else shield_color, randf_range(0.2, 0.35), 1, -40.0)


func _break_shield() -> void:
	_shield_left = 0.0
	_bare_left = bare_time
	_cancel_trail()
	if _state == State.RAISE:
		_enter(State.APPROACH)
	NelvarOneShotSound.play(get_parent(), break_stream, global_position, -2.0, 1.0, 0.0)
	_shards(shield_point(), 14)
	_kick(Vector2(0.18, -0.14))


func _update_shield_life(delta: float) -> void:
	if _bare_left <= 0.0:
		return
	var was := _bare_left
	_bare_left -= delta
	if was > regrow_time and _bare_left <= regrow_time:
		NelvarOneShotSound.play(get_parent(), grow_stream, global_position, -6.0, 1.0, 0.0)
	if _bare_left <= 0.0:
		_bare_left = 0.0
		_shield_left = shield_health


## The player touching the shield is hurt (their invulnerability spaces it out); other
## enemies running into it bounce off.
func _shield_touch(delta: float) -> void:
	var point := shield_point()
	var player := NelvarHopperLanding.player_on_ground_near(self, point, shield_reach + NelvarPlayer.BODY_RADIUS)
	if player != null and in_front(player.global_position):
		player.take_damage(shield_damage, point)
	for id: int in _bounced.keys():
		_bounced[id] -= delta
		if _bounced[id] <= 0.0:
			_bounced.erase(id)
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if enemy == self or _bounced.has(enemy.get_instance_id()):
			continue
		var at := enemy.global_position
		if at.distance_squared_to(point) <= shield_reach * shield_reach and in_front(at):
			enemy.apply_knockback((at - global_position).normalized() * bounce_push)
			_bounced[enemy.get_instance_id()] = 0.5


# --- what attacks do to it (NelvarEnemy) ---------------------------------------

func _on_hurt() -> void:
	_kick(Vector2(-0.08, 0.1))


# A wave: into the shield it knocks it off balance; from the side or behind it turns it
# round, its back to the player. Either way it is OPEN (not while steady after one).
func _on_knockback() -> void:
	var from := _hit_from if _hit_frame == Engine.get_physics_frames() else Vector2.INF
	if not from.is_finite():
		from = global_position - _knockback_velocity.normalized() * 60.0
	if _state == State.OPEN:
		_open(open_time)
		return
	if _steady_left > 0.0:
		return
	var guarded := _hit_guarded if _hit_frame == Engine.get_physics_frames() else guards_from(from)
	if not guarded and _bare_left <= 0.0:
		_facing = (global_position - from).angle()
	_open(open_time)


# R compression: the shield drops while it holds; what it began is lost.
func _on_hold() -> void:
	_cancel_attack()
	_trail_cooldown_left = randf_range(trail_cooldown.x, trail_cooldown.y)
	_bash_cooldown_left = bash_cooldown
	_move_velocity = Vector2.ZERO
	if _state != State.PATROL:
		_enter(State.APPROACH)
	else:
		_wake()


## Open on every side for `time`; again while open, longer, but not past open_max in a row.
func _open(time: float) -> void:
	if _state == State.OPEN:
		_state_time = maxf(_state_time, minf(time, open_max - _open_streak))
		return
	_cancel_attack()
	_enter(State.OPEN, time)
	_open_streak = 0.0
	_move_velocity = Vector2.ZERO
	_kick(Vector2(0.16, -0.12))
	NelvarOneShotSound.play(get_parent(), stagger_stream, global_position, -3.0, 1.0, 0.0)


func _cancel_attack() -> void:
	_cancel_trail()
	_bash_mark.clear()
	_other_mark.clear()


func _cancel_trail() -> void:
	if _trail != null and is_instance_valid(_trail):
		_trail.clear()
	_trail = null
	_fade_out(raise_sound, 0.08)


# --- states -------------------------------------------------------------------

func _enter(state_to: State, time: float = 0.0) -> void:
	_state = state_to
	_state_time = time


func _brake(delta: float) -> void:
	_move_velocity = _move_velocity.move_toward(Vector2.ZERO, acceleration * 2.0 * delta)


func _turn_toward(angle: float, rate: float, delta: float) -> void:
	_facing = rotate_toward(_facing, angle, rate * delta)


func _noticed() -> bool:
	if not _player_alive():
		return false
	if _player.global_position.distance_squared_to(global_position) > notice_range * notice_range:
		return false
	var player := _player as NelvarPlayer
	return player == null or player.can_see(global_position)


func _wake() -> void:
	if _state != State.PATROL:
		return
	_kick(Vector2(0.06, -0.08))
	_trail_cooldown_left = maxf(_trail_cooldown_left, randf_range(first_delay.x, first_delay.y))
	_enter(State.APPROACH)


func _update_approach(delta: float) -> void:
	if not _player_alive() or _player.global_position.distance_squared_to(global_position) \
			> forget_range * forget_range:
		_enter(State.PATROL)
		return
	var to := _player.global_position - global_position
	var distance := to.length()
	_turn_toward(to.angle(), turn_rate, delta)
	if _can_bash(to):
		_start_bash(to)
		return
	if _can_trail(to):
		_start_raise()
		return
	if distance > keep_range.y:
		_walk(to / distance, walk_speed, delta)
	elif distance < keep_range.x:
		_brake(delta)
	else:
		# Between the ranges it closes in slowly: near enough to touch with the shield.
		_walk(to / maxf(distance, 0.01), walk_speed * 0.4, delta)


func _walk(direction: Vector2, speed: float, delta: float) -> void:
	_move_velocity = _move_velocity.move_toward(_steer(direction) * speed, acceleration * delta)


## The first of STEER_ANGLES off `direction` with floor and no wall a probe ahead; none:
## it stands.
func _steer(direction: Vector2) -> Vector2:
	for angle in STEER_ANGLES:
		var candidate := direction.rotated(angle * _side)
		if _clear_step(candidate, STEP_PROBE):
			return candidate
	return Vector2.ZERO


func _clear_step(direction: Vector2, probe: float) -> bool:
	if ground != null and not ground.is_walkable(global_position + direction * probe):
		return false
	return not test_move(global_transform, direction * probe * 0.6)


# --- the trail of spikes ---------------------------------------------------------

func _can_trail(to: Vector2) -> bool:
	if _trail_cooldown_left > 0.0 or _bare_left > 0.0:
		return false
	var distance := to.length()
	if distance < trail_range.x or distance > trail_range.y:
		return false
	if absf(facing().angle_to(to)) > deg_to_rad(trail_arc_degrees):
		return false
	var player := _player as NelvarPlayer
	if player != null and not player.can_see(global_position):
		return false
	if _room_check_left > 0.0:
		return false
	if trail_length(shield_point(), facing()) >= trail_min:
		return true
	_room_check_left = 0.25
	return false


func _start_raise() -> void:
	_enter(State.RAISE, raise_time)
	_move_velocity = Vector2.ZERO
	_trail_locked = false
	_trail = NelvarSpikeTrail.new()
	_trail.setup(self)
	get_parent().add_child(_trail)
	_kick(Vector2(-0.06, 0.12))
	if raise_sound.stream != null:
		raise_sound.volume_db = -4.0
		raise_sound.play()


func _update_raise(delta: float) -> void:
	_move_velocity = Vector2.ZERO
	var locked := _state_time <= aim_lock_time
	if not locked and _player_alive():
		_turn_toward((_player.global_position - global_position).angle(), turn_rate * 0.5, delta)
	if locked and not _trail_locked:
		_trail_locked = true
		_trail_length = trail_length(shield_point(), facing())
		if _trail_length < trail_min:
			# No room for it after all: it walks nearer, the cooldown not begun.
			_cancel_trail()
			_enter(State.APPROACH)
			return
	var length := _trail_length if locked else trail_length(shield_point(), facing())
	if _trail != null:
		_trail.aim(shield_point(), facing(), maxf(length, 0.0),
			1.0 - _state_time / maxf(raise_time, 0.01), locked)
	if _state_time <= 0.0:
		_slam()


func _slam() -> void:
	_enter(State.STUCK, stuck_time)
	_trail_cooldown_left = stuck_time + randf_range(trail_cooldown.x, trail_cooldown.y)
	_kick(Vector2(0.22, -0.2))
	NelvarOneShotSound.play(get_parent(), slam_stream, global_position, -1.0, 1.0, 0.0)
	NelvarOneShotSound.play(get_parent(), spikes_stream, shield_point() + facing() * _trail_length * 0.5,
		-3.0, 1.0, 0.0)
	var at := shield_point()
	for i in 10:
		var way := Vector2.from_angle(randf() * TAU)
		_dust.emit(at + way * randf_range(4.0, 14.0), Vector2(way.x * 90.0, way.y * 40.0 - 20.0),
			frost_color, randf_range(0.4, 0.7), 2, 14.0)
	if _trail != null and is_instance_valid(_trail):
		_trail.erupt()
		_last_trail = _trail
	_trail = null


## How long a trail from `from` along `way` may run: up to trail_max, trail_gap short
## of a wall, a column or a drop in its way; and no longer than one of the two lines a
## player's two bodies out on either side of it runs free (room to step round it).
func trail_length(from: Vector2, way: Vector2) -> float:
	var length := _free_run(from, way, trail_max + trail_gap) - trail_gap
	if length <= 0.0:
		return 0.0
	var aside := trail_width * 0.5 + 2.0 * NelvarPlayer.BODY_RADIUS + 6.0
	var side := way.orthogonal() * aside
	var room := maxf(_free_run(from + side, way, length), _free_run(from - side, way, length))
	return minf(length, room)


## How far from `from` along `way` (up to `reach`) the floor runs free: no wall or column
## (the World layer; brinks are low, the spikes run over them) and no drop.
func _free_run(from: Vector2, way: Vector2, reach: float) -> float:
	var free := reach
	var space := get_world_2d().direct_space_state
	var query := PhysicsRayQueryParameters2D.create(from, from + way * reach, NelvarObstacle.WORLD_LAYER)
	query.hit_from_inside = true
	var exclude: Array[RID] = []
	for _try in 4:
		query.exclude = exclude
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		var hit_body := hit.collider as CollisionObject2D
		if hit_body != null and hit_body.collision_layer & NelvarGround.EDGE_LAYER != 0:
			exclude.append(hit.rid)
			continue
		free = from.distance_to(hit.position)
		break
	if ground != null:
		var step := 12.0
		var d := 0.0
		while d <= free:
			if not ground.is_walkable(from + way * d):
				return d
			d += step
	return free


# --- the side bash ----------------------------------------------------------------

func _can_bash(to: Vector2) -> bool:
	if _bash_cooldown_left > 0.0:
		return false
	var player := _player as NelvarPlayer
	if player == null or player.is_airborne() or player.is_falling():
		return false
	if to.length() > bash_reach:
		return false
	var off := rad_to_deg(absf(facing().angle_to(to)))
	return off >= bash_side.x and off <= bash_side.y


func _start_bash(to: Vector2) -> void:
	_bash_dir = to.normalized()
	_both = is_late()
	# The player's side mirrored over the way it looks: the other side, never the back.
	var front := facing()
	_bash_other = (front * 2.0 * _bash_dir.dot(front) - _bash_dir).normalized()
	_enter(State.BASH_WINDUP, _bash_windup_length())
	_move_velocity = Vector2.ZERO
	_kick(Vector2(-0.05, 0.08) * (1.6 if _both else 1.0))
	NelvarOneShotSound.play(get_parent(), swing_stream, global_position, -4.0, 0.85 if _both else 1.0, 0.0)
	_bash_mark.show_sector(global_position, _bash_dir, 0.0)
	if _both:
		_other_mark.show_sector(global_position, _bash_other, 0.0)


func _bash_windup_length() -> float:
	return both_windup if _both else bash_windup


## A body of `radius` at `point` is in the bash's sector.
## Both ways (a late map): in either of its two sectors.
func in_bash_sector(point: Vector2, radius: float) -> bool:
	return _in_sector(point, radius, _bash_dir) or (_both and _in_sector(point, radius, _bash_other))


func _in_sector(point: Vector2, radius: float, way: Vector2) -> bool:
	var to := point - global_position
	var distance := to.length()
	if distance > bash_reach + radius:
		return false
	if distance <= radius + 4.0:
		return true
	return absf(way.angle_to(to)) <= deg_to_rad(bash_half_angle_degrees) + asin(minf(radius / distance, 1.0))


func _bash() -> void:
	_enter(State.BASH, bash_recover)
	_bash_cooldown_left = bash_cooldown
	_bash_mark.strike()
	if _both:
		# Swung out both ways it stands open on every side: the window for the flank.
		_other_mark.strike()
		_enter(State.OPEN, both_recover)
		_open_streak = 0.0
	_kick(Vector2(0.15, -0.1))
	NelvarOneShotSound.play(get_parent(), bash_stream, global_position, -2.0, 1.0, 0.0)
	var player := _player as NelvarPlayer
	if player == null or not _player_alive() or player.is_airborne() or player.is_falling():
		return
	if not in_bash_sector(player.global_position, NelvarPlayer.BODY_RADIUS):
		return
	var way := (player.global_position - global_position).normalized()
	player.take_damage(bash_damage, global_position)
	player.shove(way * bash_push, bash_time)


# --- patrol -----------------------------------------------------------------------

## Without the player it walks its hall from wall to wall, round the ice; it turns away
## from a wall patrol_probe ahead, slowly, and walks on once it faces the new way.
func _update_patrol(delta: float) -> void:
	if _noticed():
		_wake()
		return
	_patrol_left -= delta
	if _patrol_left <= 0.0 or not _patrol_clear(Vector2.from_angle(_patrol_angle), _patrol_dry):
		_pick_patrol_way()
	_turn_toward(_patrol_angle, turn_rate, delta)
	var way := facing()
	if absf(angle_difference(_facing, _patrol_angle)) < 0.3 and _patrol_clear(way, false):
		_move_velocity = _move_velocity.move_toward(way * patrol_speed, acceleration * delta)
	else:
		_brake(delta)


func _pick_patrol_way() -> void:
	_patrol_left = randf_range(patrol_turn_time.x, patrol_turn_time.y)
	var start := randf() * TAU
	for dry in [true, false]:
		for i in 12:
			var angle := start + TAU * i / 12.0
			if _patrol_clear(Vector2.from_angle(angle), dry):
				_patrol_angle = angle
				_patrol_dry = dry
				return
	# Walled in: it stands and looks again soon.
	_patrol_angle = _facing
	_patrol_dry = false
	_patrol_left = 1.0


func _patrol_clear(way: Vector2, avoid_ice: bool) -> bool:
	if not _clear_step(way, patrol_probe):
		return false
	if avoid_ice and ground != null:
		for k in [0.6, 1.0]:
			if ground.grip_at(global_position + way * patrol_probe * k) < 1.0:
				return false
	return true


# --- look -----------------------------------------------------------------------

func _update_look(delta: float) -> void:
	_spring(delta, 140.0, 12.0)
	_shield_jolt = move_toward(_shield_jolt, 0.0, delta * 5.0)
	var walking := _move_velocity.length() > 15.0
	var look := facing()
	var shield_angle := _facing
	var lift := 0.0
	var tilt := 0.0
	var shake := 0.0
	match _state:
		State.RAISE:
			var t := 1.0 - _state_time / maxf(raise_time, 0.01)
			lift = 8.0 * minf(1.0, t * 3.0)
			if _state_time <= aim_lock_time:
				shake = 1.0 if int(_anim_time * 30.0) % 2 == 0 else -1.0
		State.STUCK:
			lift = -2.0
		State.BASH_WINDUP:
			var t := 1.0 - _state_time / maxf(_bash_windup_length(), 0.01)
			if _both:
				# Drawn in to its chest, low and shaking at the last: it swings out both ways.
				_shield_jolt = maxf(_shield_jolt, 2.0 * t)
				lift = -2.0 * t
				if t > 0.6:
					shake = 1.0 if int(_anim_time * 30.0) % 2 == 0 else -1.0
			else:
				shield_angle = rotate_toward(_facing, _bash_dir.angle(), t * PI * 0.6)
		State.BASH:
			shield_angle = _bash_dir.angle()
		State.OPEN:
			shield_angle = _facing + _side * 1.7
			lift = -2.0
			tilt = sin(_anim_time * 9.0) * 0.1
	if _hold_left > 0.0:
		lift = -3.0
		shake = 1.0 if int(_anim_time * 25.0) % 2 == 0 else -1.0
	var body_index := posmod(roundi(look.angle() / (TAU / SHIELD_DIRECTIONS)), SHIELD_DIRECTIONS)
	var base := Pose.BARE if _bare_left > 0.0 else Pose.STAND
	var pose := base + int((_anim_time + _phase) / BREATH_TIME) % 2
	var bob := 0.0
	if walking:
		_stride += _move_velocity.length() * delta / STRIDE_FRAME
		var frame := int(_stride) % 4
		pose = base + 2 + frame
		# Up as a foot swings through, down as it lands.
		bob = 1.0 if frame % 2 == 0 else 0.0
	if pose != _pose or body_index != _body_index:
		_pose = pose
		_body_index = body_index
		body.texture = NelvarShieldBearerArt.body(self, body_index, pose)
	# The shield: its direction, its cracks, before the body or behind it.
	var index := posmod(roundi(shield_angle / (TAU / SHIELD_DIRECTIONS)), SHIELD_DIRECTIONS)
	var stage := 0
	if _bare_left <= 0.0:
		var share := _shield_left / maxf(shield_health, 1.0)
		stage = 0 if share > 0.75 else (1 if share > 0.5 else (2 if share > 0.25 else 3))
	if index != _shield_index or stage != _shield_stage:
		_shield_index = index
		_shield_stage = stage
		shield.texture = NelvarShieldBearerArt.shield(self, index, stage)
	var shield_way := Vector2.from_angle(index * TAU / SHIELD_DIRECTIONS)
	var ahead := shield_way.y > -0.3
	if ahead != (shield.get_index() > body.get_index()):
		visual.move_child(shield, body.get_index() + (1 if ahead else 0))
	var grow := 1.0
	if _bare_left > 0.0:
		grow = clampf(1.0 - _bare_left / maxf(regrow_time, 0.01), 0.0, 1.0)
	shield.visible = grow > 0.0
	shield.scale = Vector2.ONE * pixel_size * lerpf(0.35, 1.0, grow)
	shield.modulate = Color(1.0, 1.0, 1.0, lerpf(0.4, 1.0, grow))
	var jolt := -shield_way * _shield_jolt * 2.0
	shield.position = (Vector2(jolt.x, -lift + jolt.y * 0.5) * pixel_size).round()
	visual.position = Vector2(shake * pixel_size, -bob * pixel_size)
	visual.rotation = tilt
	visual.scale = (Vector2.ONE + _pulse) * _appear
	shadow.scale = Vector2.ONE * _appear
	_stars.shown = _state == State.OPEN or _hold_left > 0.0
	_stars.visible = _stars.shown
	_stars.set_process(_stars.shown)


func _update_step_sound(delta: float) -> void:
	if step_stream == null or _move_velocity.length() < 15.0:
		return
	_step_left -= delta
	if _step_left > 0.0:
		return
	_step_left = step_gap
	NelvarOneShotSound.play(get_parent(), step_stream, global_position, step_volume_db,
		randf_range(0.9, 1.05), 0.0)


# Splinters of the shield fly apart and fall.
func _shards(at: Vector2, count: int) -> void:
	var colors := [shield_color, shield_edge, shield_shade, frost_color]
	for i in count:
		var out := Vector2.from_angle(randf() * TAU)
		_dust.emit(at + out * randf_range(2.0, 12.0) + Vector2(0.0, -24.0),
			out * randf_range(50.0, 140.0) + Vector2(0.0, -30.0),
			colors[i % colors.size()], randf_range(0.5, 0.9), 1 + i % 2, -60.0)


func _break_off() -> void:
	_cancel_attack()


# The shield falls and shatters; the body settles and crumbles into frost.
func _on_death() -> void:
	_move_velocity = Vector2.ZERO
	_stars.shown = false
	if _bare_left <= 0.0:
		_shards(shield_point(), 16)
	shield.visible = false
	for i in 14:
		var out := Vector2.from_angle(randf() * TAU)
		_dust.emit(global_position + Vector2(out.x * randf_range(4.0, 26.0), -randf_range(4.0, 40.0)),
			Vector2(out.x * randf_range(20.0, 60.0), randf_range(-30.0, 10.0)),
			frost_color if i % 3 != 0 else body_light, randf_range(0.6, 1.1), 2, 10.0)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(visual, "scale:y", 0.4, death_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(visual, "modulate:a", 0.0, death_duration)
	tween.tween_property(shadow, "modulate:a", 0.0, death_duration)
	tween.chain().tween_callback(_finish_death)


func _finish_death() -> void:
	if _leave_behind(_dust):
		_dust.release()
	queue_free()
