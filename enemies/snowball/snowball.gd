class_name NelvarSnowball
extends NelvarEnemy
## Снежные шарики: the crowd of the ice cave. Little balls of snow with twig arms and
## a sharp icicle, 4–6 at once (NelvarSnowBand), weak alone (one wave and a shot).
##
## 1. Roll. They roll as snowballs, arms and legs tucked (slower to start and to turn on
##    ice), and surround the player: each to its own place on a ring round them. Rolling
##    to its place it goes sideways to the player, its side open.
## 2. Throw (AIM 0.5 s). It stands, lifts the icicle over its head (a taller shape and a
##    creak), the icicle flashes white aim_lock_time before it flies and the aim locks.
##    The icicle (NelvarIcicle) flies straight to where the player was; a step aside is
##    enough. At most two of a band aim at once.
## 3. Stab (STAB_WINDUP 0.4 s -> STAB -> RECOVER 0.5 s). Now and then the band sends one
##    in close: it leans back, draws the icicle and pokes in its front arc.
## 4. Dodge. An LMB shot coming at its front (dodge_arc of `facing`) makes it hop aside;
##    a shot from the side or behind hits, and so does one while it aims, stabs, huddles
##    or tumbles, or within dodge_cooldown of the last hop. Waves and compression are
##    never dodged.
## 5. Huddle and clump. Three rolling close together huddle for a second (a circle grows
##    on the floor: NelvarHuddleMark), then stick into a clump: the same node, big
##    (clump_radius), slow, heavy, hurting by touch and charging at the player along an
##    arrow (NelvarChargeMark). A wave or a geyser breaks the clump back into three,
##    fanned out along the push; so does a charge into a wall, which leaves them tumbling.
##    The clump counts as three for the spawner (head_count) and its kill as three.
## 6. Volley (a late map, is_late()). Now and then (volley_cooldown) the band's ones on
##    the ring all aim at once: icicles up and glowing for volley_time, a thin line from
##    each to the player that locks volley_lock_time before they throw together, from
##    every side. The gaps between the lines are where to stand; a wave or compression
##    breaks the windup of those it reaches.
##
## Before it notices the player the band rolls about its hall, better on the ice.

## Small Snowball canvas in texels; PIVOT is its ground point there (the Visual's origin).
const CANVAS := Vector2i(24, 28)
const PIVOT := Vector2(12.0, 24.0)
## The clump's canvas and ground point.
const CLUMP_CANVAS := Vector2i(36, 36)
const CLUMP_PIVOT := Vector2(18.0, 32.0)
## Angles tried, in turn, to get round a column (radians).
const STEER_ANGLES: Array[float] = [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3]
const VOLLEY_LINE := preload("res://enemies/snowball/volley_line.gd")

enum State {
	PATROL, ROLL, STAND, AIM, THROWN, STAB_WINDUP, STAB, RECOVER, DODGE, HUDDLE, TUMBLE,
	CLUMP, CHARGE_WINDUP, CHARGE, BRAKE,
}
## Which side of it the player sees (NelvarSnowballArt): its face, its side, its back.
enum View { FRONT, SIDE, BACK }
enum Pose {
	ROLL_0, ROLL_1, ROLL_2, ROLL_3, STAND, AIM, AIM_FLASH, THROWN, STAB_BACK, STAB_FLASH,
	STAB, DODGE, TUMBLE, HUDDLE, CLUMP_0, CLUMP_1, CLUMP_2, CLUMP_3, CLUMP_WINDUP, CLUMP_BRAKE,
}

@export_category("Roll")
@export var roll_speed: float = 210.0
## Its own speeding up and slowing down, times the grip underfoot (no less than min_grip).
@export var roll_accel: float = 900.0
@export var min_grip: float = 0.35
## Radians a second `facing` turns: rolling (after its way) and standing (to the player).
@export var roll_turn: float = 4.0
@export var stand_turn: float = 8.0
## It brakes this long before it stands to attack.
@export var stand_time: float = 0.15
@export var separation_radius: float = 28.0
## The rolled distance of one frame of the turning ball.
@export var roll_frame_length: float = 8.0

@export_category("Band")
@export var notice_range: float = 520.0
## Further than this from every one of the band, the player is given up.
@export var forget_range: float = 1100.0
## Its place on the ring round the player is this far from them (picked once).
@export var ring := Vector2(170.0, 250.0)
## Of a band: at most this many aim at once, a throw no sooner than throw_gap after the
## last, at most max_stabbers go in for a stab.
@export var max_aiming: int = 2
@export var throw_gap: float = 0.35
@export var max_stabbers: int = 2
## How often it asks the band to go in for a stab.
@export var stab_wish := Vector2(2.0, 5.0)

@export_category("Throw")
@export var throw_range := Vector2(130.0, 300.0)
@export var aim_time: float = 0.5
@export var aim_lock_time: float = 0.15
@export var throw_cooldown := Vector2(2.0, 3.0)
@export var thrown_time: float = 0.3
@export var icicle_speed: float = 380.0
@export var icicle_range: float = 420.0
@export var icicle_damage: float = 5.0
@export var deflected_damage: float = 15.0
@export var deflected_speed_scale: float = 1.8

@export_category("Volley")
## On a late map the band throws together now and then: the windup (icicles glowing)…
@export var volley_time: float = 0.8
## …the aim locked this long before the throw…
@export var volley_lock_time: float = 0.25
## …no oftener than this for a band (the first half as long after it notices the player)…
@export var volley_cooldown: float = 10.0
## …and only with at least this many of it ready on the ring.
@export var volley_least: int = 3

@export_category("Stab")
## It stands for a stab this near the player (between the centres)...
@export var stab_reach: float = 40.0
@export var stab_windup: float = 0.4
@export var stab_lock_time: float = 0.15
## ...and hurts one on the ground this near and in this arc of its front (degrees).
@export var stab_hit: float = 50.0
@export var stab_arc_degrees: float = 60.0
@export var stab_damage: float = 4.0
@export var stab_lunge: float = 12.0
@export var stab_time: float = 0.1
@export var stab_recover: float = 0.5
@export var stab_cooldown: float = 1.2

@export_category("Dodge")
## Degrees either side of `facing` a shot must come from to be dodged.
@export var dodge_arc_degrees: float = 65.0
@export var dodge_margin: float = 6.0
@export var dodge_lookahead: float = 0.25
@export var dodge_speed: float = 360.0
@export var dodge_time: float = 0.18
@export var dodge_cooldown: float = 0.5

@export_category("Huddle")
## Three within this of their middle may huddle; by chance, in a range from the player.
@export var huddle_radius: float = 90.0
@export var huddle_chance: float = 0.4
@export var huddle_range := Vector2(160.0, 500.0)
@export var huddle_time: float = 1.0
## Three called together off the ring have this long to come near each other.
@export var gather_time: float = 3.0
## No huddle this long after the band notices the player, after a clump breaks, after a
## huddle is broken up.
@export var huddle_after_notice: float = 5.0
@export var huddle_after_break: float = 8.0
@export var huddle_after_cancel: float = 5.0

@export_category("Clump")
@export var clump_max_health: float = 180.0
@export var clump_radius: float = 26.0
@export var clump_speed: float = 140.0
@export var clump_contact_damage: float = 8.0
@export var clump_knockback_scale: float = 0.5
@export var charge_range := Vector2(150.0, 360.0)
@export var charge_windup: float = 0.7
@export var charge_lock_time: float = 0.25
## Radians a second the arrow turns after the player before it locks.
@export var charge_turn: float = 2.0
@export var charge_speed: float = 360.0
@export var charge_distance: float = 380.0
## On ice (grip_at under 1) the charge runs on this much further, and the arrow with it.
@export var charge_ice_stretch: float = 1.4
@export var charge_damage: float = 14.0
## The charge stops this short of a drop.
@export var charge_drop_gap: float = 20.0
@export var brake_time: float = 0.9
@export var charge_cooldown := Vector2(3.0, 4.0)

@export_category("Break")
## The three fly apart this many degrees either side of the push.
@export var break_fan_degrees: float = 35.0
@export var break_tumble: float = 0.6
## After a charge into a wall they lie this long.
@export var wall_tumble: float = 1.2
@export var wall_push: float = 220.0
## The broken Snowballs take no hit and no push this long (the same wave must not hit
## the new ones again).
@export var break_guard: float = 0.3

@export_category("Patrol")
@export var patrol_speed: float = 150.0
@export var patrol_reach := Vector2(150.0, 300.0)
@export var patrol_pause := Vector2(1.0, 3.0)
## Two of it rolling into each other this near bounce apart.
@export var bump_distance: float = 16.0

@export_category("Visual")
@export_range(1, 8, 1) var pixel_size: int = 3
@export var snow_shade := Color("9ab7d6")
@export var snow_base := Color("e2eef8")
@export var snow_light := Color("ffffff")
@export var outline_color := Color("2a3550")
@export var coal_color := Color("1a1a22")
@export var twig_color := Color("5a3a24")
@export var icicle_shade := Color("2f8fb4")
@export var icicle_color := Color("6fd2ea")
@export var icicle_light := Color("dcfbff")
@export var icicle_outline := Color("0e3346")
@export var shadow_color := Color(0.0, 0.0, 0.0, 0.3)
## The huddle's circle and the charge's arrow on the floor; every line has a dark twin.
@export var mark_color := Color(0.85, 0.95, 1.0, 0.9)
@export var mark_lock_color := Color(1.0, 1.0, 1.0, 1.0)
@export var mark_dark := Color(0.02, 0.1, 0.2, 0.7)

@export_category("Sound")
@export var roll_stream: AudioStream
@export var roll_volume_db: float = -18.0
## Only the rolling Snowball nearest the player rustles, and only this near.
@export var roll_sound_range: float = 420.0
@export var aim_stream: AudioStream
@export var throw_stream: AudioStream
@export var icicle_break_stream: AudioStream
@export var stab_wind_stream: AudioStream
@export var stab_stream: AudioStream
@export var dodge_stream: AudioStream
@export var huddle_stream: AudioStream
@export var form_stream: AudioStream
@export var charge_stream: AudioStream
@export var wall_stream: AudioStream
@export var break_stream: AudioStream

## Every Snowball in the tree: the ones _separation() keeps apart.
static var _all: Array[NelvarSnowball] = []

## The crowd it belongs to (NelvarSnowBand); a lone one has a band of its own.
var band: NelvarSnowBand
## Its place on the ring round the player.
var ring_distance := 200.0

var _state := State.PATROL
var _state_time := 0.0
## The way it looks, radians (screen: 0 right, PI/2 down).
var _facing := PI * 0.5
var _move_velocity := Vector2.ZERO
## The grip under it this physics step, asked of the ground once.
var _grip_now := 1.0
var _side := 1.0
var _clump := false
## A push has broken the clump; it falls apart at the end of the frame.
var _break_pending := false
var _throw_left := 0.0
var _stab_left := 0.0
var _stab_wish_left := 0.0
var _dodge_left := 0.0
var _charge_left := 0.0
var _guard_left := 0.0
## Sent in by the band for a stab (until it recovers).
var _stabbing := false
var _locked := false
var _aim_dir := Vector2.RIGHT
var _aim_target := Vector2.ZERO
var _dodge_dir := Vector2.RIGHT
var _huddle_spot := Vector2.ZERO
var _charge_length := 0.0
var _charge_travelled := 0.0
var _charge_hit := false
## What it is when small: its scene's health, share, push and shape.
var _small_health := 60.0
var _small_share := 1.0
var _small_knockback := 1.0
var _small_shape: Shape2D
var _small_shape_y := 0.0
var _clump_shape: CircleShape2D
var _roll_distance := 0.0
var _roll_frame := 0
var _anim_time := 0.0
var _phase := 0.0
var _pose := -1
var _view := -1
var _flip := 1.0
var _dust: NelvarRunnerDust
var _charge_mark: NelvarChargeMark
## The aim going on is the band's volley (a late map), and its line on the floor.
var _volley := false
var _volley_line: VOLLEY_LINE

@onready var shadow_sprite: Sprite2D = $Shadow/Sprite
@onready var body: Sprite2D = $Visual/Body
@onready var aim_sound: AudioStreamPlayer2D = $AimSound


func _ready() -> void:
	super()
	_side = 1.0 if randf() < 0.5 else -1.0
	_phase = randf() * TAU
	_facing = randf() * TAU
	ring_distance = randf_range(ring.x, ring.y)
	_stab_wish_left = randf_range(stab_wish.x, stab_wish.y)
	_throw_left = randf_range(0.5, throw_cooldown.y)
	_small_health = max_health
	_small_share = kill_share
	_small_knockback = knockback_scale
	_small_shape = collision_shape.shape
	_small_shape_y = collision_shape.position.y
	body.scale = Vector2.ONE * pixel_size
	shadow_sprite.scale = Vector2.ONE * pixel_size
	aim_sound.stream = aim_stream
	_dust = NelvarRunnerDust.new()
	add_child(_dust)
	_charge_mark = NelvarChargeMark.new()
	_charge_mark.setup(self)
	add_child(_charge_mark)
	_volley_line = VOLLEY_LINE.new()
	_volley_line.color = mark_color
	_volley_line.lock_color = mark_lock_color
	_volley_line.dark = mark_dark
	add_child(_volley_line)
	_seek_player()
	_update_look(0.0)
	# Not gathered into a band by whoever brought it: a band of its own.
	_own_band.call_deferred()


func _enter_tree() -> void:
	_all.append(self)


func _exit_tree() -> void:
	_all.erase(self)


## The Snowballs that came with it (itself first): one band.
func gather(group: Array[NelvarEnemy]) -> void:
	var made := NelvarSnowBand.new()
	for enemy in group:
		var snowball := enemy as NelvarSnowball
		if snowball != null and not snowball.is_dead():
			made.join(snowball)


func _own_band() -> void:
	if band == null and not is_dead():
		NelvarSnowBand.new().join(self)


# --- what it is ------------------------------------------------------------------

func state() -> State:
	return _state


func is_clump() -> bool:
	return _clump


func head_count() -> int:
	return 3 if _clump else 1


## The way it looks.
func facing() -> Vector2:
	return Vector2.from_angle(_facing)


func is_aiming() -> bool:
	return not is_dead() and (_state == State.AIM or (_state == State.STAND and not _stabbing))


func is_stabbing() -> bool:
	return not is_dead() and _stabbing


## On the ground it rolls (or is pushed) through the snow; a dodge is a hop.
func roll_track() -> float:
	if is_dead() or _state == State.DODGE:
		return 0.0
	return (NelvarSnowballArt.CLUMP_RADIUS if _clump else NelvarSnowballArt.RADIUS) * pixel_size


func is_rolling() -> bool:
	return (_state == State.ROLL or _state == State.PATROL or _state == State.CLUMP) \
		and _move_velocity.length() > 40.0


## Free to join a huddle: a small one rolling, not held, not sent in for a stab.
func can_huddle() -> bool:
	return not is_dead() and not _clump and _state == State.ROLL and _hold_left <= 0.0 \
		and not _stabbing and _guard_left <= 0.0


## The point the clump's charge is aimed along (for tests).
func charge_direction() -> Vector2:
	return _aim_dir


func charge_length() -> float:
	return _charge_length


# --- what attacks do to it (NelvarEnemy) ---------------------------------------

# Just broken out of a clump it takes nothing (the same wave would hit it again).
func _absorb(amount: float, _from: Vector2) -> float:
	if _guard_left > 0.0:
		return 0.0
	if _state == State.PATROL:
		_alert_band()
	return amount


func apply_knockback(force: Vector2) -> void:
	if _guard_left > 0.0 or is_dead():
		return
	if _clump and _hold_left <= 0.0:
		# Deferred: a wave's push comes from a physics signal, where no body may be added.
		if not _break_pending:
			_break_pending = true
			_break_clump.call_deferred(force * _small_knockback, break_tumble)
		return
	super(force)


func _on_hurt() -> void:
	_kick(Vector2(-0.14, 0.16))


# A wave or a geyser breaks a huddle up and a windup off.
func _on_knockback() -> void:
	if band != null and band.huddle.has(self):
		band.cancel_huddle()
	if _state in [State.AIM, State.STAND, State.STAB_WINDUP, State.STAB, State.HUDDLE]:
		_cancel_attack()
		_enter(State.TUMBLE, 0.3)
	_alert_band()


# R compression: held still; a windup, a huddle or a charge is lost.
func _on_hold() -> void:
	if band != null and band.huddle.has(self):
		band.cancel_huddle()
	_cancel_attack()
	_move_velocity = Vector2.ZERO
	if _clump:
		_charge_left = randf_range(charge_cooldown.x, charge_cooldown.y)
		_enter(State.CLUMP)
	elif _state != State.PATROL:
		_enter(State.ROLL)
	_alert_band()


func can_ride() -> bool:
	return not is_dead()


func wants_ride() -> bool:
	return (_state == State.ROLL or _state == State.CLUMP) and band != null and band.alerted and super()


# A wind current takes it (a guest on the islands): whatever it was at is lost.
func _on_ride() -> void:
	if band != null and band.huddle.has(self):
		band.cancel_huddle()
	_cancel_attack()
	_stabbing = false
	_move_velocity = Vector2.ZERO
	_back_to_roll()


func _cancel_attack() -> void:
	_fade_out(aim_sound, 0.06)
	_charge_mark.clear()
	if _stabbing and _state in [State.STAB_WINDUP, State.STAB, State.RECOVER]:
		_stabbing = false
		_stab_left = stab_cooldown


func _alert_band() -> void:
	if band != null:
		band.alert()


## The band has noticed the player.
func wake() -> void:
	if _state == State.PATROL:
		_enter(State.ROLL)
		_kick(Vector2(0.08, -0.1))


# --- every frame ------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_seek_player()
	_throw_left -= delta
	_stab_left -= delta
	_stab_wish_left -= delta
	_dodge_left -= delta
	_charge_left -= delta
	_guard_left -= delta
	if band != null:
		band.tick(self, delta)
	if _update_ride(delta):
		return
	var grip := _grip()
	_grip_now = grip
	if _hold_left > 0.0:
		_move_velocity = Vector2.ZERO
		if _count_hold(delta):
			_kick(Vector2(-0.1, 0.12))
	else:
		_state_time -= delta
		if _can_dodge():
			_try_dodge(grip)
		match _state:
			State.PATROL:
				_update_patrol(delta, grip)
			State.ROLL:
				_update_roll(delta, grip)
			State.STAND:
				_brake(delta, grip, 3.0)
				_face_player(delta)
				if _state_time <= 0.0:
					if _stabbing:
						_start_stab()
					else:
						_start_aim()
			State.AIM:
				_update_aim(delta, grip)
			State.THROWN, State.RECOVER, State.TUMBLE:
				_brake(delta, grip, 1.5)
				if _state_time <= 0.0:
					if _state == State.RECOVER:
						_stabbing = false
						_stab_left = stab_cooldown
					_back_to_roll()
			State.STAB_WINDUP:
				_update_stab_windup(delta, grip)
			State.STAB:
				_move_velocity = _aim_dir * stab_lunge / maxf(stab_time, 0.01)
				if _state_time <= 0.0:
					_move_velocity = Vector2.ZERO
					_enter(State.RECOVER, stab_recover)
			State.DODGE:
				_move_velocity = _dodge_dir * dodge_speed
				if _state_time <= 0.0:
					# On ice the hop slides on.
					_move_velocity *= lerpf(0.8, 0.25, clampf((grip - 0.15) / 0.85, 0.0, 1.0))
					_back_to_roll()
			State.HUDDLE:
				_update_huddle(delta)
			State.CLUMP:
				_update_clump(delta, grip)
			State.CHARGE_WINDUP:
				_update_charge_windup(delta)
			State.CHARGE:
				_move_velocity = _aim_dir * charge_speed
			State.BRAKE:
				_brake(delta, grip, 1.3)
				if _state_time <= 0.0:
					_charge_left = randf_range(charge_cooldown.x, charge_cooldown.y)
					_enter(State.CLUMP)
		_keep_off_drops()
	velocity = _move_velocity + _knockback_velocity
	var from := global_position
	move_and_slide()
	_hold_brink(from)
	if _state == State.CHARGE and not is_dead():
		_update_charge(from)
	_settle_knockback(delta, grip)
	_count_roll(delta)


func _process(delta: float) -> void:
	if is_dead():
		return
	_anim_time += delta
	_update_look(delta)


func _enter(state_to: State, time: float = 0.0) -> void:
	_state = state_to
	_state_time = time
	_locked = false
	if state_to != State.AIM and _volley:
		# Thrown or broken off: the volley's line goes.
		_volley = false
		_volley_line.clear()


func _back_to_roll() -> void:
	if _clump:
		_enter(State.CLUMP)
	elif band != null and not band.alerted:
		_enter(State.PATROL)
	else:
		_enter(State.ROLL)


func _grip() -> float:
	return ground.grip_at(global_position) if ground != null else 1.0


func _brake(delta: float, grip: float, strength := 1.0) -> void:
	_move_velocity = _move_velocity.move_toward(Vector2.ZERO,
		roll_accel * strength * maxf(grip, min_grip) * delta)


func _face_player(delta: float, rate := -1.0) -> void:
	if _player_alive():
		_facing = rotate_toward(_facing, (_player.global_position - global_position).angle(),
			(stand_turn if rate < 0.0 else rate) * delta)


## Rolling, it looks the way it rolls; slow or still, at the player (if the band is on
## them).
func _update_facing(delta: float) -> void:
	if _move_velocity.length() > 40.0:
		_facing = rotate_toward(_facing, _move_velocity.angle(), roll_turn * delta)
	elif band != null and band.alerted:
		_face_player(delta)


## Toward `target` at `speed`, round columns, off drops, apart from the others.
func _roll_to(target: Vector2, speed: float, delta: float, grip: float) -> void:
	var to := target - global_position
	var distance := to.length()
	var wanted := Vector2.ZERO
	if distance > 10.0:
		wanted = _steer(to / distance) * speed * clampf(distance / 50.0, 0.25, 1.0)
	wanted = (wanted + _separation() * speed).limit_length(speed)
	_move_velocity = _move_velocity.move_toward(wanted, roll_accel * maxf(grip, min_grip) * delta)
	_update_facing(delta)


func _player_airborne() -> bool:
	return _player.has_method("is_airborne") and _player.call("is_airborne")


func _player_sees() -> bool:
	var player := _player as NelvarPlayer
	return player == null or player.can_see(global_position)


# --- patrol and the ring --------------------------------------------------------

func _update_patrol(delta: float, grip: float) -> void:
	if _noticed():
		_alert_band()
		return
	if band == null or band.patrol_target == Vector2.INF:
		_brake(delta, grip)
		_update_facing(delta)
		return
	var index := band.members.find(self)
	var spot := band.patrol_target + Vector2.from_angle(index * 2.1 + _phase) * 26.0
	_roll_to(spot, patrol_speed, delta, grip)


func _noticed() -> bool:
	if not _player_alive():
		return false
	if _player.global_position.distance_squared_to(global_position) > notice_range * notice_range:
		return false
	return _player_sees()


func _update_roll(delta: float, grip: float) -> void:
	if band != null and not band.alerted:
		_enter(State.PATROL)
		return
	if not _player_alive():
		_brake(delta, grip)
		return
	var to := _player.global_position - global_position
	var distance := to.length()
	if _stabbing:
		if distance <= stab_reach and not _player_airborne():
			_stand()
			return
		_roll_to(_player.global_position, roll_speed, delta, grip)
		return
	var gathering := band != null and band.gathering.has(self)
	if _stab_wish_left <= 0.0 and not gathering:
		_stab_wish_left = randf_range(stab_wish.x, stab_wish.y)
		if _stab_left <= 0.0 and distance < throw_range.y + 40.0 and band != null and band.claim_stab(self):
			_stabbing = true
			return
	if not gathering and _can_throw(distance, to):
		_stand()
		return
	# On another of the islands: to the current that leads to the player's.
	var mouth := _crossing(delta)
	if mouth.is_finite():
		_roll_to(mouth, roll_speed, delta, grip)
		return
	var spot := band.slot_point(self, _player) if band != null else _player.global_position
	_roll_to(spot, roll_speed, delta, grip)


func _stand() -> void:
	_enter(State.STAND, stand_time)
	_kick(Vector2(-0.06, 0.08))


# --- the throw -----------------------------------------------------------------

func _can_throw(distance: float, to: Vector2) -> bool:
	if _throw_left > 0.0 or distance < throw_range.x or distance > throw_range.y:
		return false
	if band != null and not band.can_aim(self):
		return false
	if not clear_line(global_position, global_position + to):
		return false
	return _player_sees()


func _start_aim() -> void:
	_enter(State.AIM, aim_time)
	_kick(Vector2(-0.08, 0.12))
	if aim_sound.stream != null:
		aim_sound.volume_db = -6.0
		aim_sound.play()


func _update_aim(delta: float, grip: float) -> void:
	_brake(delta, grip, 3.0)
	if not _locked:
		_face_player(delta)
		if _state_time <= (volley_lock_time if _volley else aim_lock_time):
			_locked = true
			_aim_target = _player.global_position if _player_alive() else global_position + facing() * 100.0
			_aim_dir = (_aim_target - global_position).normalized()
			if _aim_dir == Vector2.ZERO:
				_aim_dir = facing()
			_facing = _aim_dir.angle()
	if _volley:
		var target := _aim_target if _locked else (_player.global_position if _player_alive() else global_position)
		_volley_line.show_line(global_position, target, _locked)
	if _state_time <= 0.0:
		_throw()


## Ready to join the band's volley: rolling on its ring (not a clump, not going in for a
## stab or called to a huddle), in throw range of a player it sees, the line clear.
func can_volley() -> bool:
	if _clump or _stabbing or _state != State.ROLL or not _player_alive() or _player_airborne():
		return false
	if band != null and band.gathering.has(self):
		return false
	var to := _player.global_position - global_position
	var distance := to.length()
	if distance < throw_range.x or distance > throw_range.y:
		return false
	return clear_line(global_position, _player.global_position) and _player_sees()


## Its part in the band's volley: a long windup, the icicle up and glowing, its line on the floor.
func start_volley() -> void:
	_enter(State.AIM, volley_time)
	_volley = true
	_move_velocity = Vector2.ZERO
	_kick(Vector2(-0.1, 0.14))
	if aim_sound.stream != null:
		aim_sound.volume_db = -8.0
		aim_sound.play()


func is_in_volley() -> bool:
	return _volley and _state == State.AIM


func _throw() -> void:
	_enter(State.THROWN, thrown_time)
	_throw_left = randf_range(throw_cooldown.x, throw_cooldown.y)
	if band != null:
		band.thrown()
	_kick(Vector2(0.14, -0.1))
	var icicle := NelvarIcicle.new()
	icicle.setup(self)
	var parent := get_parent()
	if parent == null:
		return
	parent.add_child(icicle)
	icicle.launch(global_position + _aim_dir * 10.0, _aim_dir)
	NelvarOneShotSound.play(parent, throw_stream, global_position, -5.0, randf_range(0.95, 1.05), 0.0)


# --- the stab ------------------------------------------------------------------

func _start_stab() -> void:
	_enter(State.STAB_WINDUP, stab_windup)
	NelvarOneShotSound.play(get_parent(), stab_wind_stream, global_position, -6.0, 1.0, 0.0)


func _update_stab_windup(delta: float, grip: float) -> void:
	_brake(delta, grip, 3.0)
	if not _locked:
		_face_player(delta)
		if _state_time <= stab_lock_time:
			_locked = true
			_aim_dir = facing()
	if _state_time <= 0.0:
		_stab()


func _stab() -> void:
	_enter(State.STAB, stab_time)
	_kick(Vector2(0.16, -0.1))
	NelvarOneShotSound.play(get_parent(), stab_stream, global_position, -4.0, 1.0, 0.0)
	var player := NelvarHopperLanding.player_on_ground_near(self, global_position, stab_hit)
	if player == null:
		return
	var to := player.global_position - global_position
	if to.length() > 1.0 and absf(_aim_dir.angle_to(to)) > deg_to_rad(stab_arc_degrees):
		return
	player.take_damage(stab_damage, global_position)


# --- the dodge ---------------------------------------------------------------------

func _can_dodge() -> bool:
	if _clump or _dodge_left > 0.0 or _guard_left > 0.0:
		return false
	return _state in [State.PATROL, State.ROLL, State.STAND, State.THROWN, State.RECOVER]


## A shot about to hit it from its front arc: it hops aside, away from the shot's line,
## or the other way if that side has a drop, a wall or another shot; with neither it
## takes the shot.
func _try_dodge(grip: float) -> void:
	var reach := _radius() + dodge_margin
	var center := global_position + collision_shape.position
	var arc := deg_to_rad(dodge_arc_degrees)
	for node in get_tree().get_nodes_in_group(&"player_shots"):
		var shot := node as NelvarWindProjectile
		if shot == null or shot.is_queued_for_deletion():
			continue
		var side := NelvarShotThreat.side(shot, center, reach, 0.0, dodge_lookahead)
		if is_nan(side):
			continue
		if absf(facing().angle_to(-shot.direction)) > arc:
			continue
		var away := shot.direction.orthogonal() * (signf(side) if absf(side) > 0.5 else _side)
		var reach_out := dodge_speed * dodge_time / maxf(grip, min_grip)
		for way: Vector2 in [away, -away]:
			if _clear_hop(way, reach_out, reach):
				_dodge(way)
				return
		return


func _clear_hop(way: Vector2, length: float, reach: float) -> bool:
	if test_move(global_transform, way * minf(length, 40.0)):
		return false
	if not _safe_way(way, length + 12.0, 6.0):
		return false
	var end := global_position + collision_shape.position + way * dodge_speed * dodge_time
	return not NelvarShotThreat.any(get_tree(), end, reach, 0.0, dodge_lookahead)


func _dodge(way: Vector2) -> void:
	if band != null and band.alerted and _stabbing and _state == State.RECOVER:
		_stabbing = false
	_dodge_dir = way
	_dodge_left = dodge_cooldown
	_fade_out(aim_sound, 0.05)
	_enter(State.DODGE, dodge_time)
	_kick(Vector2(-0.18, 0.2))
	NelvarOneShotSound.play(get_parent(), dodge_stream, global_position, -6.0, randf_range(0.95, 1.08), 0.0)
	for i in 5:
		var out := Vector2.from_angle(randf() * TAU)
		_dust.emit(global_position + out * 6.0, Vector2(out.x * 50.0, -20.0 + out.y * 15.0),
			snow_light if i % 2 == 0 else snow_base, randf_range(0.3, 0.5), 1, 12.0)


func is_dodging() -> bool:
	return _state == State.DODGE


# --- the huddle and the clump ---------------------------------------------------

## The band picked it for a huddle at `center`, its place `index` of three round it.
func start_huddle(center: Vector2, index: int) -> void:
	_cancel_attack()
	_stabbing = false
	_huddle_spot = center + Vector2.from_angle(-PI * 0.5 + index * TAU / 3.0) * 9.0
	_enter(State.HUDDLE)
	_kick(Vector2(0.1, -0.12))


func end_huddle() -> void:
	if _state == State.HUDDLE:
		_back_to_roll()


func _update_huddle(delta: float) -> void:
	var to := _huddle_spot - global_position
	var wanted := to.limit_length(1.0) * roll_speed * clampf(to.length() / 20.0, 0.0, 1.0)
	_move_velocity = _move_velocity.move_toward(wanted, roll_accel * 2.0 * delta)
	_facing += 9.0 * delta * _side
	if randf() < delta * 10.0:
		var out := Vector2.from_angle(randf() * TAU)
		_dust.emit(global_position + out * 8.0, Vector2(out.x * 40.0, -40.0), snow_light, 0.4, 1, -50.0)


## Goes into the clump: gone without a death (it is not a kill).
func vanish() -> void:
	_dead = true
	_cancel_attack()
	remove_from_group(&"enemies")
	collision_shape.set_deferred("disabled", true)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(visual, "scale", Vector2(0.3, 0.3), 0.12)
	tween.tween_property(visual, "modulate:a", 0.0, 0.12)
	tween.tween_property(shadow, "modulate:a", 0.0, 0.12)
	tween.chain().tween_callback(_finish_death)


## Three stuck into one, here: `health` and `share` are theirs added up.
func become_clump(center: Vector2, total_health: float, share: float) -> void:
	_clump = true
	_stabbing = false
	global_position = center
	_move_velocity = Vector2.ZERO
	max_health = clump_max_health
	health = total_health
	kill_share = share
	contact_damage = clump_contact_damage
	knockback_scale = clump_knockback_scale
	if _clump_shape == null:
		_clump_shape = CircleShape2D.new()
		_clump_shape.radius = clump_radius
	collision_shape.shape = _clump_shape
	collision_shape.position.y = _small_shape_y - (clump_radius - _small_radius()) * 0.4
	_charge_left = randf_range(0.6, 1.2)
	_enter(State.CLUMP)
	_kick(Vector2(0.3, -0.3))
	NelvarOneShotSound.play(get_parent(), form_stream, global_position, -3.0, 1.0, 0.0)
	_snow_cloud(global_position, 16, 26.0)


## The clump falls back into three: the health split evenly, two made anew beside it, all
## three pushed along `push` and fanned out, tumbling for `tumble` seconds.
func _break_clump(push: Vector2, tumble: float) -> void:
	_break_pending = false
	if not _clump or is_dead():
		return
	var parent := get_parent()
	_clump = false
	_charge_mark.clear()
	var each := maxf(health / 3.0, 1.0)
	max_health = _small_health
	health = each
	kill_share = _small_share
	contact_damage = 0.0
	knockback_scale = _small_knockback
	collision_shape.shape = _small_shape
	collision_shape.position.y = _small_shape_y
	var way := push.normalized() if push.length() > 1.0 else Vector2.from_angle(randf() * TAU)
	var strength := push.length()
	var fan := deg_to_rad(break_fan_degrees)
	var pieces: Array[NelvarSnowball] = [self]
	var scene := load(scene_file_path) as PackedScene if not scene_file_path.is_empty() else null
	for k in [-1.0, 1.0]:
		if scene == null or parent == null:
			break
		var piece := scene.instantiate() as NelvarSnowball
		piece.ground = ground
		piece.location_number = location_number
		piece.position = position + way.orthogonal() * k * 14.0
		if band != null:
			band.join(piece)
		parent.add_child(piece)
		piece.health = each
		piece._facing = _facing
		pieces.append(piece)
	for i in pieces.size():
		var piece := pieces[i]
		var angle := 0.0 if i == 0 else fan * (-1.0 if i == 1 else 1.0)
		piece._knockback_velocity = way.rotated(angle) * strength
		piece._move_velocity = Vector2.ZERO
		piece._guard_left = break_guard
		piece._enter(State.TUMBLE, tumble)
		piece._kick(Vector2(0.2, -0.2))
	if band != null:
		band.clump_broken()
	NelvarOneShotSound.play(parent, break_stream, global_position, -2.0, 1.0, 0.0)
	_snow_cloud(global_position, 18, 30.0)


func _update_clump(delta: float, grip: float) -> void:
	if not _player_alive() or (band != null and not band.alerted):
		_brake(delta, grip)
		return
	var to := _player.global_position - global_position
	var distance := to.length()
	if _can_charge(distance, to):
		_start_charge()
		return
	if _charge_left <= 0.0 and distance < charge_range.x + 20.0:
		# Too near for a run: it rolls back to take one.
		_roll_to(global_position - to / maxf(distance, 0.01) * 60.0, clump_speed * 0.7, delta, grip)
		return
	var mouth := _crossing(delta)
	_roll_to(mouth if mouth.is_finite() else _player.global_position, clump_speed, delta, grip)


func _can_charge(distance: float, to: Vector2) -> bool:
	if _charge_left > 0.0 or distance < charge_range.x or distance > charge_range.y:
		return false
	if not clear_line(global_position, global_position + to):
		return false
	return _player_sees()


func _start_charge() -> void:
	_enter(State.CHARGE_WINDUP, charge_windup)
	_aim_dir = (_player.global_position - global_position).normalized()
	_facing = _aim_dir.angle()
	_charge_length = charge_path(_aim_dir)
	_kick(Vector2(-0.12, 0.12))
	NelvarOneShotSound.play(get_parent(), charge_stream, global_position, -4.0, 1.0, 0.0)


func _update_charge_windup(delta: float) -> void:
	_move_velocity = -_aim_dir * 15.0
	if not _locked:
		if _player_alive():
			var wanted := (_player.global_position - global_position).angle()
			_aim_dir = Vector2.from_angle(rotate_toward(_aim_dir.angle(), wanted, charge_turn * delta))
			_facing = _aim_dir.angle()
		_charge_length = charge_path(_aim_dir)
		if _state_time <= charge_lock_time:
			_locked = true
	var progress := 1.0 - _state_time / maxf(charge_windup, 0.01)
	_charge_mark.show_arrow(global_position, _aim_dir, _charge_length, progress, _locked)
	if randf() < delta * 14.0:
		_dust.emit(global_position - _aim_dir * 20.0 + Vector2(randf_range(-12.0, 12.0), 0.0),
			Vector2(-_aim_dir.x * 60.0, -30.0), snow_light, 0.4, 1, -40.0)
	if _state_time <= 0.0:
		_enter(State.CHARGE)
		_charge_travelled = 0.0
		_charge_hit = false
		_charge_mark.strike()


## How far a charge along `way` runs: charge_distance (longer on ice), to a wall (it
## breaks on it), and charge_drop_gap short of a drop.
func charge_path(way: Vector2) -> float:
	var grip := _grip()
	var stretch := lerpf(charge_ice_stretch, 1.0, clampf((grip - 0.15) / 0.85, 0.0, 1.0))
	var length := charge_distance * stretch
	var space := get_world_2d().direct_space_state
	var from := global_position
	var query := PhysicsRayQueryParameters2D.create(from, from + way * length, NelvarObstacle.WORLD_LAYER)
	var exclude: Array[RID] = [get_rid()]
	query.exclude = exclude
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		length = from.distance_to(hit.position)
	if ground != null:
		var d := 0.0
		while d <= length:
			if not ground.is_walkable(from + way * (d + clump_radius)):
				return maxf(d - charge_drop_gap, 0.0)
			d += 8.0
	return length


func _update_charge(from: Vector2) -> void:
	_charge_travelled += from.distance_to(global_position)
	if not _charge_hit:
		var player := NelvarHopperLanding.player_on_ground_near(self, global_position,
			clump_radius + NelvarPlayer.BODY_RADIUS + 4.0)
		if player != null and not player.is_flight_protected():
			_charge_hit = true
			player.take_damage(charge_damage, global_position)
	for i in get_slide_collision_count():
		var other := get_slide_collision(i).get_collider() as CollisionObject2D
		if other != null and other.collision_layer & NelvarObstacle.WORLD_LAYER != 0 \
				and other.collision_layer & NelvarGround.EDGE_LAYER == 0:
			NelvarOneShotSound.play(get_parent(), wall_stream, global_position, -2.0, 1.0, 0.0)
			_break_clump(-_aim_dir * wall_push, wall_tumble)
			return
	if _charge_travelled >= _charge_length or (_charge_travelled > 20.0 and velocity.length() < 1.0):
		_charge_mark.clear()
		_enter(State.BRAKE, brake_time)


# --- getting about ------------------------------------------------------------------

## The first of STEER_ANGLES off `direction` with floor and no column ahead; none: stand.
func _steer(direction: Vector2) -> Vector2:
	var probe := _stop_distance() + _radius()
	for angle in STEER_ANGLES:
		var candidate := direction.rotated(angle * _side)
		if test_move(global_transform, candidate * minf(probe, 30.0)):
			continue
		if not _safe_way(candidate, probe, 10.0):
			continue
		return candidate
	return Vector2.ZERO


## How far it rolls on before it stops, at its speed and on this grip.
func _stop_distance() -> float:
	var accel := roll_accel * maxf(_grip_now, min_grip)
	var speed := _move_velocity.length()
	return maxf(speed * speed / (2.0 * accel), 24.0)


## Floor all the way `reach` along `way` (a point every `step`, so a narrow crack is not
## stepped over) and a body's width to either side ahead (so it does not creep off a
## brink it rolls along).
func _safe_way(way: Vector2, reach: float, step: float) -> bool:
	if ground == null:
		return true
	var at := global_position
	var d := step
	while d < reach + step:
		if not ground.is_walkable(at + way * minf(d, reach)):
			return false
		d += step
	var aside := way.orthogonal() * _radius() * 0.8
	var ahead := way * _radius() * 0.8
	return ground.is_walkable(at + ahead + aside) and ground.is_walkable(at + ahead - aside)


## The last guard of _keep_off_drops: a step of its own (sliding along a wall can turn
## it) that ended over a drop is taken back. Only a push carries it over.
func _hold_brink(from: Vector2) -> void:
	if ground == null or _knockback_velocity.length_squared() > 400.0:
		return
	if not ground.is_walkable(global_position) and ground.is_walkable(from):
		global_position = from
		_move_velocity = Vector2.ZERO


## Its own roll never takes it over a brink: about to, it stops dead (only a push does).
func _keep_off_drops() -> void:
	if ground == null or _move_velocity.length() < 1.0 or _state == State.CHARGE:
		return
	var reach := _radius() + 6.0 + _move_velocity.length() * get_physics_process_delta_time()
	if not _safe_way(_move_velocity.normalized(), reach, 5.0):
		_move_velocity = Vector2.ZERO


## Snowballs keep a little apart, so a crowd reads as a crowd; two that roll into each
## other fast bounce.
func _separation() -> Vector2:
	var push := Vector2.ZERO
	var at := global_position
	for other in _all:
		if other == self or other.is_dead() or other._state == State.HUDDLE:
			continue
		var reach := separation_radius + (clump_radius - _small_radius() if other._clump or _clump else 0.0)
		var away := at - other.global_position
		var distance_squared := away.length_squared()
		if distance_squared < 0.0001 or distance_squared > reach * reach:
			continue
		var distance := sqrt(distance_squared)
		push += away / distance * (1.0 - distance / reach)
		if not _clump and not other._clump and distance < bump_distance \
				and (_move_velocity - other._move_velocity).length() > roll_speed * 0.9:
			# Its own way, not a push: the brink check still holds it.
			_move_velocity += away / distance * 120.0
			_kick(Vector2(0.15, -0.15))
	return push


## Nothing solid (the World layer) between the two points.
func clear_line(from: Vector2, to: Vector2) -> bool:
	if not is_inside_tree():
		return true
	var query := PhysicsRayQueryParameters2D.create(from, to, NelvarObstacle.WORLD_LAYER)
	var exclude: Array[RID] = [get_rid()]
	query.exclude = exclude
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _radius() -> float:
	var circle := collision_shape.shape as CircleShape2D
	return circle.radius if circle != null else 11.0


func _small_radius() -> float:
	var circle := _small_shape as CircleShape2D
	return circle.radius if circle != null else 11.0


func _count_roll(delta: float) -> void:
	var speed := velocity.length()
	if speed < 20.0:
		return
	_roll_distance += speed * delta
	var length := roll_frame_length * (2.0 if _clump else 1.0)
	if _roll_distance >= length:
		_roll_distance -= length
		_roll_frame = (_roll_frame + 1) % 4


# --- look -----------------------------------------------------------------------

func _update_look(delta: float) -> void:
	_spring(delta, 170.0, 11.0)
	var pose := Pose.ROLL_0
	var lift := 0.0
	var shake := 0.0
	var tilt := 0.0
	if _clump:
		pose = [Pose.CLUMP_0, Pose.CLUMP_1, Pose.CLUMP_2, Pose.CLUMP_3][_roll_frame]
		if _state == State.CHARGE_WINDUP:
			pose = Pose.CLUMP_WINDUP
			shake = 1.0 if int(_anim_time * 30.0) % 2 == 0 else -1.0
		elif _state == State.BRAKE:
			pose = Pose.CLUMP_BRAKE
	else:
		match _state:
			State.PATROL, State.ROLL:
				pose = [Pose.ROLL_0, Pose.ROLL_1, Pose.ROLL_2, Pose.ROLL_3][_roll_frame]
				if _move_velocity.length() < 30.0:
					pose = Pose.STAND
			State.STAND:
				pose = Pose.STAND
			State.AIM:
				# In a volley the icicle glows the whole windup.
				pose = Pose.AIM_FLASH if _volley or _state_time <= aim_lock_time else Pose.AIM
				if _state_time <= (volley_lock_time if _volley else aim_lock_time):
					shake = 1.0 if int(_anim_time * 30.0) % 2 == 0 else -1.0
			State.THROWN:
				pose = Pose.THROWN
			State.STAB_WINDUP:
				pose = Pose.STAB_FLASH if _state_time <= stab_lock_time else Pose.STAB_BACK
			State.STAB:
				pose = Pose.STAB
			State.RECOVER:
				pose = Pose.STAND
			State.DODGE:
				pose = Pose.DODGE
				lift = 3.0 * sin(PI * clampf(1.0 - _state_time / maxf(dodge_time, 0.01), 0.0, 1.0))
			State.HUDDLE:
				pose = Pose.HUDDLE
				shake = 1.0 if int(_anim_time * 20.0) % 2 == 0 else -1.0
			State.TUMBLE:
				pose = Pose.TUMBLE
				tilt = sin(_anim_time * 12.0) * 0.15
	if is_riding():
		lift = _ride_height()
		if not _clump:
			pose = Pose.TUMBLE
			tilt = sin(_anim_time * 12.0) * 0.15
	if _hold_left > 0.0:
		shake = 1.0 if int(_anim_time * 25.0) % 2 == 0 else -1.0
	var view := View.FRONT
	var flip := 1.0
	if not _clump:
		var look := facing()
		if absf(look.x) > absf(look.y) * 1.2:
			view = View.SIDE
			flip = signf(look.x)
		elif look.y < 0.0:
			view = View.BACK
	else:
		flip = -1.0 if facing().x < -0.1 else (1.0 if facing().x > 0.1 else _flip)
	_flip = flip
	_set_look(view, pose)
	visual.position = Vector2(shake, -lift).round() * pixel_size
	visual.rotation = tilt
	visual.scale = Vector2(flip, 1.0) * (Vector2.ONE + _pulse) * _appear
	shadow.scale = Vector2.ONE * _appear * (1.0 - lift * 0.06)


func _set_look(view: int, pose: int) -> void:
	if view == _view and pose == _pose:
		return
	var was_clump := _pose >= Pose.CLUMP_0
	_view = view
	_pose = pose
	body.texture = NelvarSnowballArt.body(self, view, pose)
	var clump_look := pose >= Pose.CLUMP_0
	if clump_look != was_clump or body.offset == Vector2.ZERO:
		var canvas := CLUMP_CANVAS if clump_look else CANVAS
		var pivot := CLUMP_PIVOT if clump_look else PIVOT
		body.offset = Vector2(canvas) * 0.5 - pivot
		shadow_sprite.texture = NelvarSnowballArt.shadow(self, clump_look)


## A puff of snow round `at`.
func _snow_cloud(at: Vector2, count: int, spread: float) -> void:
	for i in count:
		var out := Vector2.from_angle(randf() * TAU)
		_dust.emit(at + Vector2(out.x * randf_range(2.0, spread), -randf_range(2.0, spread)),
			Vector2(out.x * randf_range(30.0, 90.0), randf_range(-50.0, -10.0)),
			snow_light if i % 3 != 0 else snow_shade, randf_range(0.4, 0.8), 1 + i % 2, 8.0)


func _break_off() -> void:
	_cancel_attack()
	if band != null:
		if band.huddle.has(self):
			band.cancel_huddle()
		if band.clump == self:
			band.clump = null


# It crumbles into snow and bits of its icicle; a clump into a big cloud.
func _on_death() -> void:
	_move_velocity = Vector2.ZERO
	if band != null:
		band.leave(self)
	var at := global_position + Vector2(0.0, -14.0 if not _clump else -28.0)
	_snow_cloud(at, 20 if _clump else 10, 34.0 if _clump else 12.0)
	for i in (6 if _clump else 3):
		var out := Vector2.from_angle(randf() * TAU)
		_dust.emit(at + out * 4.0, out * randf_range(50.0, 120.0) + Vector2(0.0, -30.0),
			icicle_color if i % 2 == 0 else icicle_light, randf_range(0.4, 0.7), 1, -60.0)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(visual, "scale:y", visual.scale.y * 0.3, death_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(visual, "scale:x", visual.scale.x * 1.3, death_duration)
	tween.tween_property(visual, "modulate:a", 0.0, death_duration)
	tween.tween_property(shadow, "modulate:a", 0.0, death_duration)
	tween.chain().tween_callback(_finish_death)


func _finish_death() -> void:
	if band != null:
		band.leave(self)
	if _leave_behind(_dust):
		_dust.release()
	queue_free()
