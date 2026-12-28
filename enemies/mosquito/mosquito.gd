class_name NelvarMosquito
extends NelvarEnemy
## Комар: the second chaser of the air islands, beside the Runner. The Runner is dangerous
## from afar; the Mosquito close up. It flies low (its collider and origin are by its
## shadow on the ground, the body ~24 above, like the Butterfly's), small and quick, and
## weaves as it comes, so a shot at it on its way in often misses.
##
## 1. Approach. It comes at the player on the ground and, near, round them in an arc. A
##    player in flight it does not stab: it circles 90–150 off and waits for them to land.
## 2. Windup (0.6 s), with the player 60–130 off on the ground and no trunk between:
##    it stops (the only time it is still), lifts and leans back, its nose up and
##    glinting; a thin strip grows on the ground toward the player (NelvarMosquitoStabMark),
##    turns after them no faster than aim_turn_speed and is fixed aim_lock_time before
##    the stab; the buzz rises.
## 3. Stab (0.15 s): a dart along the strip. A player on it, on the ground, is hurt. A
##    trunk in the way catches the nose: stuck for stuck_time.
## 4. Recover (0.7 s) after a miss: low and nearly still, pulling the nose out.
##
## Now and then, with the player on the ground 220–420 off and in sight, it shoots a
## thorn instead (NelvarMosquitoThorn): it hangs, raises its abdomen, a dashed line and a
## cross show where the thorn will fly and stick in. A thorn that misses grows into a
## spike for a while (a low obstacle that hurts whoever touches it).
## On a late map (is_late()) the shot is a fan of three (fan_*): the abdomen is raised
## longer, three lines and crosses show, and the thorns stick in side by side, fan_spacing
## apart across the way to the player: a short wall of spikes. It is flown over, walked
## round or broken like any spike; the wave turns the thorns onto enemies.
##
## A stab that drew blood leaves it sated (BLOATED): it drinks for drink_time, then flies
## off slow and low with a big red belly and does not attack. Any hit bursts it (a wave
## throws it first: it bursts where it lands, or on a trunk or an enemy) into a splash
## that hurts the enemies round it, not the player (NelvarMosquitoSplash); a sated
## Mosquito in the splash bursts in turn. Left alone it digests in sated_time and hunts
## again.
##
## A wave in the windup, the stab or the aim sends it tumbling; compression breaks them off.
## An air hopper's gust (the "hopper_gusts" group) sends it tumbling round it, and it loses
## the player for a while. Before it notices the player it hovers in quick figures of eight
## over a bush (NelvarGround.resting_spots) and now and then flits to another.
##
## Like the Butterfly, the brinks do not stop it and the sky does not take it, but it keeps
## to the land (NelvarLowFlight).

const DUST_SCRIPT := preload("res://enemies/runner/runner_dust.gd")
## Art canvas in texels; PIVOT is the body's middle on it, at the Visual's origin (in the
## middle across, so the art flips about it).
const CANVAS := Vector2i(36, 28)
const PIVOT := Vector2(18.0, 15.0)
## The nose reaches this far ahead of its shadow in a stab.
const TIP_REACH := 12.0
## A gust this near its shadow catches it.
const GUST_REACH := 26.0
## Outside the free flight it looks for gusts this often.
const GUST_POLL := 0.1

enum State { IDLE, APPROACH, WINDUP, STAB, RECOVER, STUCK, SHOOT_AIM, DRINK, BLOATED, TUMBLE, LOST }
enum Pose { FLY_0, FLY_1, WINDUP, STAB, RECOVER, BLOATED_0, BLOATED_1, SHOOT, TUMBLE }

@export_category("Flight")
@export var fly_speed: float = 260.0
@export var acceleration: float = 1400.0
## The body's height over its shadow: flying, hovering over a bush.
@export var fly_height: float = 24.0
@export var idle_height: float = 20.0
## It weaves as it flies: the share of fly_speed it goes aside, and how often (a second).
@export var wobble: float = 0.5
@export var wobble_rate: float = 2.5
## Other Mosquitoes closer than this push it aside.
@export var separation_radius: float = 50.0
## Wing frames a second.
@export var wing_rate: float = 30.0
## Not ready to stab (or the player in flight), it circles this far from the player.
@export var hover_ring := Vector2(90.0, 150.0)
## Nearer than this it comes round in an arc (radians off the straight way).
@export var arc_distance: float = 160.0
@export var orbit_angle: float = 0.7
## Further than this it gives the player up.
@export var forget_range: float = 1100.0

@export_category("Stab")
## It winds up with the player on the ground this far off.
@export var stab_range := Vector2(60.0, 130.0)
@export var first_delay := Vector2(0.4, 0.8)
@export var windup_duration: float = 0.6
@export var windup_height: float = 32.0
## How fast the strip turns after the player (radians a second): the balance of the dodge.
@export var aim_turn_speed: float = 3.0
## The strip stops turning this long before the stab.
@export var aim_lock_time: float = 0.25
@export var stab_distance: float = 120.0
@export var stab_width: float = 14.0
@export var stab_time: float = 0.15
@export var stab_height: float = 14.0
@export var stab_damage: float = 12.0
@export var recover_time: float = 0.7
@export var recover_height: float = 16.0
## The nose caught in a trunk.
@export var stuck_time: float = 0.8
@export var stab_cooldown := Vector2(1.4, 2.2)

@export_category("Thorn")
@export var shoot_range := Vector2(220.0, 420.0)
@export var shoot_cooldown := Vector2(9.0, 14.0)
## The first shot comes no sooner than this after it noticed the player.
@export var first_shot_delay: float = 4.0
@export var shoot_aim_time: float = 0.7
@export var shoot_turn_speed: float = 2.0
@export var shoot_lock_time: float = 0.3
@export var thorn_speed: float = 420.0
## It flies this far past the aim point and sticks in there.
@export var thorn_overshoot: float = 40.0
@export var thorn_damage: float = 8.0
@export var thorn_deflected_damage: float = 15.0
@export_category("Thorn fan (late maps)")
## The aim of a fan lasts this much longer than shoot_aim_time…
@export var fan_extra_aim: float = 0.2
## …and its three thorns stick in this far apart (world units, across the way).
@export var fan_spacing: float = 28.0

@export_category("Spike")
@export var spike_radius: float = 12.0
@export var spike_life: float = 6.0
@export var spike_damage: float = 5.0
@export var spike_enemy_damage: float = 10.0
@export var max_spikes: int = 6

@export_category("Sated")
@export var drink_time: float = 0.3
@export var sated_speed_scale: float = 0.5
@export var sated_height: float = 16.0
## It keeps this far from the player, for the player to use it.
@export var sated_ring := Vector2(120.0, 200.0)
@export var sated_time: float = 12.0
## The last of sated_time its belly goes down.
@export var deflate_time: float = 0.8
## Thrown by a wave, it bursts this long after (or sooner, on a trunk or an enemy).
@export var throw_burst_time: float = 0.25
@export var splash_radius: float = 70.0
@export var splash_damage: float = 25.0
## Another sated Mosquito in the splash bursts this long after.
@export var chain_delay: float = 0.1

@export_category("Tumble")
@export var wave_tumble_time: float = 0.8
@export var gust_tumble_time: float = 1.0
## After a gust it has lost the player this long: off somewhere, no attacks.
@export var lost_time: float = 1.2
@export var tumble_spin: float = 16.0
## How fast a gust carries it round.
@export var gust_swirl: float = 190.0

@export_category("Idle")
@export var notice_range: float = 480.0
## Bushes this near are where it flits next.
@export var perch_search: float = 420.0
@export var hop_time := Vector2(3.0, 6.0)
@export var idle_speed: float = 140.0
## The figure of eight it flies over a bush.
@export var idle_radius: float = 18.0

@export_category("Visual")
@export_range(1, 8, 1) var pixel_size: int = 3
@export var outline_color := Color("120f17")
@export var body_color := Color("34313d")
@export var body_light := Color("5c5868")
@export var stripe_color := Color("eeecf4")
@export var wing_color := Color(0.88, 0.94, 1.0, 0.32)
@export var wing_rim := Color(0.94, 0.97, 1.0, 0.85)
@export var nose_color := Color("1a1720")
@export var nose_tip := Color("f4efe2")
@export var eye_color := Color("8a2433")
@export var blood_color := Color("d01f2e")
@export var blood_dark := Color("7c0f1a")
@export var blood_light := Color("ff9a9a")
@export var shadow_color := Color(0.0, 0.0, 0.0, 0.28)
@export var strip_color := Color(1.0, 0.88, 0.88, 0.9)
@export var strip_lock_color := Color(1.0, 1.0, 1.0, 1.0)
@export var strip_dark := Color(0.1, 0.03, 0.05, 0.7)
@export var thorn_color := Color("2a2530")
@export var thorn_tip := Color("efe8d8")
@export var spike_outline := Color(0.93, 0.9, 0.84, 0.85)

@export_category("Sound")
@export var buzz_stream: AudioStream
@export var windup_stream: AudioStream
@export var stab_stream: AudioStream
@export var drink_stream: AudioStream
@export var shoot_stream: AudioStream
@export var sprout_stream: AudioStream
@export var pop_stream: AudioStream
@export var buzz_volume_db: float = -14.0
## A snatch of buzz now and then in flight.
@export var buzz_gap := Vector2(0.3, 0.6)

## Every Mosquito in the tree: the ones the separation keeps apart.
static var _swarm: Array[NelvarMosquito] = []

var _state := State.IDLE
var _state_time := 0.0
var _clock := 0.0
var _stab_cooldown_left := 0.0
var _shoot_cooldown_left := 0.0
var _aim_dir := Vector2.RIGHT
var _move_velocity := Vector2.ZERO
var _side := 1.0
var _phase := 0.0
var _stab_from := Vector2.ZERO
var _stab_hit := false
var _shot_distance := 300.0
## Seconds till it bursts (INF: not going to); thrown by a wave meanwhile.
var _burst_left := INF
var _thrown := false
## Dying of a burst: the lethal hit passes _absorb.
var _bursting := false
## The gust it tumbles round (INF: a wave's tumble), and whether it loses the player after.
var _tumble_center := Vector2.INF
var _lost_dir := Vector2.RIGHT
var _gust_poll_left := 0.0
## The bush it hovers over (Vector2.INF: none, it hovers over _home).
var _perch := Vector2.INF
var _home := Vector2.ZERO
var _hop_left := 0.0
var _height := 24.0
var _spin := 0.0
var _spin_speed := 0.0
var _facing := 1.0
var _anim_time := 0.0
var _buzz_left := 0.0
var _pose := -1
var _mark: NelvarMosquitoStabMark
## The fan's two side lines (late maps).
var _side_marks: Array[NelvarMosquitoStabMark] = []
## The aim going on is a fan of three; how long the aim lasts.
var _fan := false
var _shoot_aim_length := 0.7
var _dust: NelvarRunnerDust

@onready var shadow_sprite: Sprite2D = $Shadow/Sprite
@onready var body: Sprite2D = $Visual/Body
@onready var windup_sound: AudioStreamPlayer2D = $WindupSound


func _ready() -> void:
	super()
	_side = 1.0 if randf() < 0.5 else -1.0
	_phase = randf() * TAU
	_height = idle_height
	_home = global_position
	_stab_cooldown_left = randf_range(first_delay.x, first_delay.y)
	body.scale = Vector2.ONE * pixel_size
	body.offset = Vector2(CANVAS) * 0.5 - PIVOT
	shadow_sprite.texture = NelvarMosquitoArt.shadow(self)
	shadow_sprite.scale = Vector2.ONE * pixel_size
	windup_sound.stream = windup_stream
	_mark = NelvarMosquitoStabMark.new()
	_mark.setup(self)
	add_child(_mark)
	for i in 2:
		var side := NelvarMosquitoStabMark.new()
		side.setup(self)
		add_child(side)
		_side_marks.append(side)
	_dust = DUST_SCRIPT.new()
	add_child(_dust)
	_seek_player()
	_set_pose(Pose.FLY_0)
	_pick_perch()


func _enter_tree() -> void:
	_swarm.append(self)


func _exit_tree() -> void:
	_swarm.erase(self)


func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_seek_player()
	_clock += delta
	if _hold_left > 0.0:
		_move_velocity = Vector2.ZERO
		if _count_hold(delta):
			_kick(Vector2(-0.1, 0.12))
	else:
		_state_time -= delta
		_stab_cooldown_left -= delta
		_shoot_cooldown_left -= delta
		_check_gusts(delta)
		match _state:
			State.IDLE:
				_update_idle(delta)
			State.APPROACH:
				_update_approach(delta)
			State.WINDUP:
				_update_windup(delta)
			State.STAB:
				pass
			State.RECOVER, State.STUCK:
				_brake(delta)
				if _state_time <= 0.0:
					_stab_cooldown_left = randf_range(stab_cooldown.x, stab_cooldown.y)
					_enter(State.APPROACH)
			State.SHOOT_AIM:
				_update_shoot_aim(delta)
			State.DRINK:
				_move_velocity = Vector2.ZERO
				if _state_time <= 0.0:
					_enter(State.BLOATED, sated_time)
			State.BLOATED:
				_update_bloated(delta)
			State.TUMBLE:
				_update_tumble(delta)
			State.LOST:
				_fly_toward(_lost_dir * 100.0, fly_speed * 0.7, delta)
				if _state_time <= 0.0:
					_enter(State.APPROACH)
	if _burst_left != INF:
		_burst_left -= delta
		if _burst_left <= 0.0:
			_burst()
			return
	velocity = _move_velocity + _weave() + _knockback_velocity
	move_and_slide()
	if _state == State.STAB and _hold_left <= 0.0:
		_update_stab()
	if _thrown:
		_check_thrown()
	_settle_knockback(delta)


func _process(delta: float) -> void:
	if is_dead():
		return
	_anim_time += delta
	_update_look(delta)
	_update_buzz(delta)


# --- what attacks do to it (NelvarEnemy) ---------------------------------------

func _on_hurt() -> void:
	_kick(Vector2(-0.16, 0.18))
	if _state == State.IDLE:
		_wake()


## Sated, any hit bursts it (a moment later: a wave throws it first).
func _absorb(amount: float, _from: Vector2) -> float:
	if _bursting or not is_sated():
		return amount
	if amount > 0.0:
		burst_after(0.0)
	return 0.0


# A wave throws a sated one to burst where it lands; it breaks a windup, a stab or an aim
# off and sends it tumbling.
func _on_knockback() -> void:
	if is_sated():
		_burst_left = throw_burst_time
		_thrown = true
	elif _state in [State.WINDUP, State.STAB, State.SHOOT_AIM]:
		_tumble(wave_tumble_time, Vector2.INF)


# R compression: held still; an attack it was in is lost and the stab waits again.
func _on_hold() -> void:
	if _state in [State.WINDUP, State.STAB, State.SHOOT_AIM]:
		_cancel_attack()
		_stab_cooldown_left = randf_range(stab_cooldown.x, stab_cooldown.y)
		_enter(State.APPROACH)
	elif _state in [State.TUMBLE, State.LOST, State.STUCK, State.RECOVER]:
		_enter(State.APPROACH)
	_move_velocity = Vector2.ZERO


## It flies: the sky past the brinks does not take it.
func is_airborne() -> bool:
	return true


## The state it is in (for tests and the console).
func state() -> State:
	return _state


## Drinking or sated: any hit bursts it.
func is_sated() -> bool:
	return _state == State.DRINK or _state == State.BLOATED


## Bursts in `delay` seconds (another's splash), or sooner if it was going to.
func burst_after(delay: float) -> void:
	if is_dead():
		return
	_burst_left = minf(_burst_left, maxf(delay, 0.0))


## The stab's strip or the thorn's way: where it points.
func aim_direction() -> Vector2:
	return _aim_dir


func stab_mark() -> NelvarMosquitoStabMark:
	return _mark


# --- states -------------------------------------------------------------------

func _enter(state_to: State, time: float = 0.0) -> void:
	_state = state_to
	_state_time = time


func _brake(delta: float, strength := 1.0) -> void:
	_move_velocity = _move_velocity.move_toward(Vector2.ZERO, acceleration * strength * delta)


func _update_idle(delta: float) -> void:
	if _noticed():
		_wake()
		return
	_hop_left -= delta
	if _hop_left <= 0.0:
		_pick_perch()
	var center := _perch if _perch != Vector2.INF else _home
	var t := _clock * 2.2 + _phase
	var target := center + Vector2(sin(t), sin(t * 2.0) * 0.5) * idle_radius
	_fly_toward(target - global_position, idle_speed, delta)


func _noticed() -> bool:
	if not _player_alive():
		return false
	if _player.global_position.distance_squared_to(global_position) > notice_range * notice_range:
		return false
	var player := _player as NelvarPlayer
	return player == null or player.can_see(global_position)


## After the player: the first stab soon, the first shot not before first_shot_delay.
func _wake() -> void:
	_kick(Vector2(0.1, -0.12))
	_stab_cooldown_left = maxf(_stab_cooldown_left, randf_range(first_delay.x, first_delay.y))
	_shoot_cooldown_left = maxf(_shoot_cooldown_left, first_shot_delay)
	_enter(State.APPROACH)


func _pick_perch() -> void:
	_hop_left = randf_range(hop_time.x, hop_time.y)
	var spots := ground.resting_spots(global_position, perch_search) if ground != null \
		else PackedVector2Array()
	var choices: Array[Vector2] = []
	for spot in spots:
		if spot.distance_squared_to(_perch) > 4.0:
			choices.append(spot)
	if choices.is_empty():
		_perch = Vector2.INF
		# Blown over the sky, it hovers round the last land it had.
		if ground == null or ground.is_walkable(global_position):
			_home = global_position
		return
	_perch = choices.pick_random()


func _update_approach(delta: float) -> void:
	if not _player_alive() or _player.global_position.distance_squared_to(global_position) \
			> forget_range * forget_range:
		_pick_perch()
		_enter(State.IDLE)
		return
	var player_at := _player.global_position
	var from_player := global_position - player_at
	var distance := from_player.length()
	if distance < 1.0:
		from_player = Vector2.RIGHT * _side
		distance = 1.0
	var grounded := _player_on_ground()
	var can_stab := grounded and _stab_cooldown_left <= 0.0
	if can_stab and distance >= stab_range.x and distance <= stab_range.y and _clear_to(player_at):
		_start_windup()
		return
	if grounded and _shoot_cooldown_left <= 0.0 and distance >= shoot_range.x \
			and distance <= shoot_range.y and _sees_player():
		_start_shoot_aim()
		return
	var target: Vector2
	if can_stab:
		var arc := orbit_angle if distance < arc_distance else orbit_angle * 0.3
		target = player_at + from_player.normalized().rotated(_side * arc) * (stab_range.x + stab_range.y) * 0.5
	else:
		var ring := clampf(distance, hover_ring.x, hover_ring.y)
		target = player_at + from_player.normalized().rotated(_side * 0.6) * ring
	_fly_toward(target - global_position, fly_speed, delta)


func _player_on_ground() -> bool:
	if not _player_alive():
		return false
	var player := _player as NelvarPlayer
	return player == null or not (player.is_airborne() or player.is_flight_protected() or player.is_falling())


func _sees_player() -> bool:
	var player := _player as NelvarPlayer
	return player == null or player.can_see(global_position)


## No trunk between it and `point`.
func _clear_to(point: Vector2) -> bool:
	return not test_move(global_transform, (point - global_position) * 0.9)


# Toward `to` at `speed`, round trunks, keeping to the land and apart from the others.
func _fly_toward(to: Vector2, speed: float, delta: float) -> void:
	var wanted := Vector2.ZERO
	var distance := to.length()
	if distance > 4.0:
		wanted = NelvarLowFlight.steer(self, ground, to / distance, _side) * speed * clampf(distance / 50.0, 0.25, 1.0)
	wanted += NelvarLowFlight.separation(self, _swarm, separation_radius) * fly_speed
	wanted = wanted.limit_length(maxf(speed, fly_speed * 0.5))
	_move_velocity = _move_velocity.move_toward(wanted, acceleration * delta)


## The weave across its way in free flight: never a straight line.
func _weave() -> Vector2:
	if not (_state in [State.APPROACH, State.LOST, State.BLOATED]) or _hold_left > 0.0:
		return Vector2.ZERO
	var speed := _move_velocity.length()
	if speed < 20.0:
		return Vector2.ZERO
	var amount := wobble * minf(speed, fly_speed)
	return _move_velocity.orthogonal() / speed * sin(TAU * wobble_rate * _clock + _phase) * amount


func _start_windup() -> void:
	_enter(State.WINDUP, windup_duration)
	_aim_dir = (_player.global_position - global_position).normalized()
	_move_velocity *= 0.2
	_kick(Vector2(0.15, -0.15))
	if windup_sound.stream != null:
		windup_sound.pitch_scale = 1.0
		windup_sound.volume_db = -4.0
		windup_sound.play()
	_show_stab(false)


func _update_windup(delta: float) -> void:
	_brake(delta, 3.0)
	var locked := _state_time <= aim_lock_time
	if not locked and _player_alive():
		_aim_dir = _turn_toward(_player.global_position, aim_turn_speed * delta)
	_show_stab(locked)
	if _state_time <= 0.0:
		_start_stab()


func _show_stab(locked: bool) -> void:
	var grown := 1.0 - _state_time / maxf(windup_duration, 0.01)
	_mark.show_stab(global_position, global_position + _aim_dir * (stab_distance + 20.0), grown, locked)


func _turn_toward(point: Vector2, step: float) -> Vector2:
	var wanted := (point - global_position).angle()
	return Vector2.from_angle(rotate_toward(_aim_dir.angle(), wanted, step))


func _start_stab() -> void:
	_stab_from = global_position
	_stab_hit = false
	_move_velocity = _aim_dir * stab_distance / maxf(stab_time, 0.01)
	_kick(Vector2(0.2, -0.12))
	NelvarOneShotSound.play(get_parent(), stab_stream, global_position, -3.0, randf_range(0.95, 1.08), 0.0)
	_enter(State.STAB, stab_time)


## After the move: the player on the way the nose went is hit (once); a trunk catches it.
func _update_stab() -> void:
	var tip := global_position + _aim_dir * TIP_REACH
	if not _stab_hit and _player_on_ground():
		var closest := Geometry2D.get_closest_point_to_segment(_player.global_position, _stab_from, tip)
		if _player.global_position.distance_to(closest) <= stab_width * 0.5 + NelvarPlayer.BODY_RADIUS:
			_stab_hit = true
			var player := _player as NelvarPlayer
			var before := player.health if player != null else 0.0
			_player.call("take_damage", stab_damage, global_position)
			if player != null and player.health < before:
				_start_drink()
				return
	for i in get_slide_collision_count():
		if get_slide_collision(i).get_normal().dot(_aim_dir) < -0.55:
			_end_stab()
			NelvarPixelBurst.spawn(get_parent(), tip, Color(0.55, 0.45, 0.35), 5, Vector2(30.0, 90.0), 0.4, 80.0, 300.0)
			_kick(Vector2(0.25, -0.2))
			_enter(State.STUCK, stuck_time)
			return
	if _state_time <= 0.0 or global_position.distance_to(_stab_from) >= stab_distance:
		_end_stab()
		_enter(State.RECOVER, recover_time)


func _end_stab() -> void:
	_move_velocity = _aim_dir * 30.0
	_mark.clear()


func _start_drink() -> void:
	_end_stab()
	_move_velocity = Vector2.ZERO
	_kick(Vector2(-0.1, 0.2))
	NelvarOneShotSound.play(get_parent(), drink_stream, global_position, -4.0, randf_range(0.95, 1.05), 0.0)
	_enter(State.DRINK, drink_time)


func _update_bloated(delta: float) -> void:
	if _state_time <= 0.0:
		_thrown = false
		_stab_cooldown_left = randf_range(stab_cooldown.x, stab_cooldown.y)
		_kick(Vector2(0.15, -0.1))
		_enter(State.APPROACH)
		return
	var speed := fly_speed * sated_speed_scale
	if not _player_alive():
		_brake(delta)
		return
	var player_at := _player.global_position
	var from_player := global_position - player_at
	if from_player.length_squared() < 1.0:
		from_player = Vector2.RIGHT * _side
	var ring := clampf(from_player.length(), sated_ring.x, sated_ring.y)
	_fly_toward(player_at + from_player.normalized().rotated(_side * 0.25) * ring - global_position, speed, delta)
	_move_velocity = _move_velocity.limit_length(speed)


func _start_shoot_aim() -> void:
	_fan = is_late()
	_shoot_aim_length = shoot_aim_time + (fan_extra_aim if _fan else 0.0)
	_enter(State.SHOOT_AIM, _shoot_aim_length)
	_aim_dir = (_player.global_position - global_position).normalized()
	_shot_distance = clampf(global_position.distance_to(_player.global_position), shoot_range.x, shoot_range.y)
	_move_velocity *= 0.2
	_kick(Vector2(0.1, -0.15))
	if windup_sound.stream != null:
		windup_sound.pitch_scale = 0.7
		windup_sound.volume_db = -10.0
		windup_sound.play()
	_show_shot(false)


func _update_shoot_aim(delta: float) -> void:
	_brake(delta, 3.0)
	var locked := _state_time <= shoot_lock_time
	if not locked and _player_alive():
		_aim_dir = _turn_toward(_player.global_position, shoot_turn_speed * delta)
		_shot_distance = clampf(global_position.distance_to(_player.global_position),
			shoot_range.x * 0.5, shoot_range.y)
	_show_shot(locked)
	if _state_time <= 0.0:
		_fire()


func _show_shot(locked: bool) -> void:
	var grown := 1.0 - _state_time / maxf(_shoot_aim_length, 0.01)
	var reach := _shot_distance + thorn_overshoot
	var ways := shot_ways()
	_mark.show_shot(global_position, global_position + ways[0] * reach, grown, locked)
	for i in _side_marks.size():
		if i + 1 < ways.size():
			_side_marks[i].show_shot(global_position, global_position + ways[i + 1] * reach, grown, locked)


## The ways the thorns of this shot fly: the aim, and on a fan the two beside it, turned so
## they stick in fan_spacing apart.
func shot_ways() -> Array[Vector2]:
	var ways: Array[Vector2] = [_aim_dir]
	if _fan:
		var turn := atan2(fan_spacing, maxf(_shot_distance + thorn_overshoot, 1.0))
		ways.append(_aim_dir.rotated(-turn))
		ways.append(_aim_dir.rotated(turn))
	return ways


func _clear_marks() -> void:
	_mark.clear()
	for side in _side_marks:
		side.clear()


func _fire() -> void:
	_clear_marks()
	for way in shot_ways():
		var thorn := NelvarMosquitoThorn.new()
		thorn.setup(self)
		get_parent().add_child(thorn)
		thorn.launch(global_position + way * 10.0, way, _shot_distance + thorn_overshoot - 10.0)
	NelvarOneShotSound.play(get_parent(), shoot_stream, global_position, -4.0, randf_range(0.95, 1.08), 0.0)
	_kick(Vector2(-0.15, 0.15))
	_move_velocity = -_aim_dir * 60.0
	_shoot_cooldown_left = randf_range(shoot_cooldown.x, shoot_cooldown.y)
	_stab_cooldown_left = maxf(_stab_cooldown_left, 0.5)
	_enter(State.APPROACH)


func _tumble(time: float, around: Vector2) -> void:
	_cancel_attack()
	_tumble_center = around
	_enter(State.TUMBLE, time)
	_move_velocity = Vector2.ZERO
	var turn := 1.0 if _knockback_velocity.x >= 0.0 else -1.0
	_spin_speed = tumble_spin * (turn if around == Vector2.INF else _side)
	_stab_cooldown_left = maxf(_stab_cooldown_left, time + 0.6)
	_kick(Vector2(0.25, -0.25))


func _update_tumble(delta: float) -> void:
	if _tumble_center != Vector2.INF:
		# Swirled round the gust and flung out of it.
		var out := global_position - _tumble_center
		if out.length_squared() < 1.0:
			out = Vector2.RIGHT
		out = out.normalized()
		_move_velocity = out.orthogonal() * gust_swirl * _side + out * gust_swirl * 0.3
	else:
		_brake(delta)
	if _state_time > 0.0:
		return
	if _tumble_center != Vector2.INF:
		_lost_dir = Vector2.from_angle(randf() * TAU)
		_enter(State.LOST, lost_time)
	else:
		_enter(State.APPROACH)


func _cancel_attack() -> void:
	_clear_marks()
	_fade_out(windup_sound, 0.08)
	if _state == State.STAB:
		_end_stab()


## A live gust near its shadow: tumbled round it (sated, only carried along).
func _check_gusts(delta: float) -> void:
	if _state == State.TUMBLE:
		return
	if not (_state in [State.IDLE, State.APPROACH, State.LOST]):
		_gust_poll_left -= delta
		if _gust_poll_left > 0.0:
			return
		_gust_poll_left = GUST_POLL
	for node in get_tree().get_nodes_in_group(&"hopper_gusts"):
		var gust := node as NelvarHopperGust
		if gust == null or gust.is_fading() \
				or gust.global_position.distance_squared_to(global_position) > GUST_REACH * GUST_REACH:
			continue
		if is_sated():
			var out := (global_position - gust.global_position).normalized()
			_knockback_velocity = out.orthogonal() * gust_swirl * _side + out * gust_swirl * 0.5
		else:
			_tumble(gust_tumble_time, gust.global_position)
		return


# --- bursting ---------------------------------------------------------------------

## Thrown sated: a trunk or an enemy it runs into bursts it at once.
func _check_thrown() -> void:
	if get_slide_collision_count() > 0:
		_burst()
		return
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as NelvarEnemy
		if enemy != null and enemy != self and not enemy.is_dead() \
				and enemy.global_position.distance_squared_to(global_position) < 18.0 * 18.0:
			_burst()
			return


func _burst() -> void:
	if is_dead():
		return
	_burst_left = INF
	var splash := NelvarMosquitoSplash.new()
	splash.setup(self)
	splash.height = _height
	splash.position = position
	get_parent().add_child(splash)
	_bursting = true
	death_stream = pop_stream
	take_damage(LETHAL_DAMAGE)


# --- look -----------------------------------------------------------------------

## 0..1: how full the belly is (it fills as it drinks, goes down as it digests).
func _bloat() -> float:
	match _state:
		State.DRINK:
			return 1.0 - clampf(_state_time / maxf(drink_time, 0.01), 0.0, 1.0)
		State.BLOATED:
			return clampf(_state_time / maxf(deflate_time, 0.01), 0.0, 1.0)
	return 0.0


func _update_look(delta: float) -> void:
	_spring(delta, 200.0, 12.0)
	var wing := int((_anim_time + _phase) * wing_rate) % 2
	var pose: Pose = Pose.FLY_0 if wing == 0 else Pose.FLY_1
	var height := fly_height
	var shake := 0.0
	# It never hangs level: a fine tremble up and down.
	var jitter := sin(_anim_time * 11.0 + _phase) * 1.2 + sin(_anim_time * 27.0) * 0.6
	var bloat := _bloat()
	var face := _move_velocity.x
	match _state:
		State.IDLE:
			height = idle_height
		State.WINDUP:
			pose = Pose.WINDUP
			height = windup_height
			jitter *= 0.3
			face = _aim_dir.x
		State.STAB:
			pose = Pose.STAB
			height = stab_height
			jitter = 0.0
			face = _aim_dir.x
		State.RECOVER:
			pose = Pose.RECOVER
			height = recover_height
			jitter *= 0.4
			face = _aim_dir.x
		State.STUCK:
			pose = Pose.RECOVER
			height = stab_height
			jitter = 0.0
			shake = 1.0 if int(_anim_time * 24.0) % 2 == 0 else -1.0
			face = _aim_dir.x
		State.SHOOT_AIM:
			pose = Pose.SHOOT
			jitter *= 0.3
			shake = 1.0 if int(_anim_time * 30.0) % 2 == 0 else 0.0
			face = _aim_dir.x
		State.DRINK, State.BLOATED:
			if bloat > 0.4:
				pose = Pose.BLOATED_0 if wing == 0 else Pose.BLOATED_1
			height = lerpf(fly_height, sated_height, bloat)
			if _state == State.DRINK:
				face = _aim_dir.x
		State.TUMBLE:
			pose = Pose.TUMBLE
			height = fly_height * 0.7
	if _hold_left > 0.0:
		pose = Pose.RECOVER if not is_sated() else pose
		shake = 1.0 if int(_anim_time * 25.0) % 2 == 0 else -1.0
		jitter = 0.0
	if absf(face) > 1.0:
		_facing = signf(face)
	_set_pose(pose)
	body.flip_h = _facing < 0.0
	_height = move_toward(_height, height, 160.0 * delta)
	if _state == State.TUMBLE:
		_spin += _spin_speed * delta
		_spin_speed = move_toward(_spin_speed, 0.0, tumble_spin * 0.5 * delta)
	else:
		_spin = move_toward(_spin, roundf(_spin / TAU) * TAU, 24.0 * delta)
	visual.position = Vector2(shake * pixel_size, -roundf(_height + jitter))
	visual.rotation = _spin
	var swell := 1.0 + 0.12 * bloat
	visual.scale = (Vector2.ONE + _pulse) * _appear * swell
	shadow.scale = Vector2.ONE * _appear * (1.0 + 0.4 * bloat) * lerpf(1.0, 0.8, clampf(_height / 40.0, 0.0, 1.0))


## Every look (NelvarEnemy).
func ask_looks() -> void:
	for pose: Pose in Pose.values():
		NelvarMosquitoArt.body(self, pose)


func _set_pose(pose: Pose) -> void:
	if pose == _pose:
		return
	_pose = pose
	body.texture = NelvarMosquitoArt.body(self, pose)


func _update_buzz(delta: float) -> void:
	if buzz_stream == null or _state in [State.WINDUP, State.SHOOT_AIM, State.STUCK, State.TUMBLE]:
		return
	_buzz_left -= delta
	if _buzz_left > 0.0:
		return
	_buzz_left = randf_range(buzz_gap.x, buzz_gap.y)
	var volume := buzz_volume_db - (6.0 if _state == State.IDLE else 0.0)
	var pitch := randf_range(0.94, 1.06) * (0.8 if is_sated() else 1.0)
	NelvarOneShotSound.play(get_parent(), buzz_stream, global_position, volume, pitch, 0.0)


func _break_off() -> void:
	_cancel_attack()


# A plain one drops tumbling and fades; a sated one is gone in its splash.
func _on_death() -> void:
	_move_velocity = Vector2.ZERO
	_burst_left = INF
	_clear_marks()
	if _bursting:
		visual.visible = false
		shadow.visible = false
		var at := global_position + Vector2(0.0, -_height)
		for i in 10:
			var out := Vector2.from_angle(randf() * TAU)
			var tint: Color = [blood_color, blood_light, blood_dark][i % 3]
			_dust.emit(at + out * 3.0, out * randf_range(60.0, 140.0), tint, randf_range(0.3, 0.5), 1, -120.0)
		create_tween().tween_callback(_finish_death).set_delay(0.05)
		return
	_set_pose(Pose.TUMBLE)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(visual, "position:y", visual.position.y + _height * 0.8, death_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(visual, "rotation", visual.rotation + 2.5 * _facing, death_duration)
	tween.tween_property(visual, "modulate:a", 0.0, death_duration)
	tween.tween_property(shadow, "modulate:a", 0.0, death_duration)
	tween.chain().tween_callback(_finish_death)


func _finish_death() -> void:
	if _leave_behind(_dust):
		_dust.release()
	queue_free()
