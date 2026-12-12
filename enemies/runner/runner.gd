class_name NelvarRunner
extends NelvarEnemy
## Бегунок: a tiny fluffy bird on long legs that lives to run. It chases the
## player, coming round from the side rather than straight on, and — when the
## way is clear and the player close enough — dashes:
##
## 1. Windup (0.6 s): it crouches, scratches the ground, chirps, and a dashed
##    arrow grows along the ground the way it will go. The arrow follows the
##    player and turns light when the aim locks, just before the dash.
## 2. Dash: straight along the arrow, fast, hurting more than at a walk.
## 3. A miss ends in a skid and a moment out of breath — the time to hit it.
##    Running into a trunk or a rock stuns it (stars over its head), and so
##    does an RMB wave that catches it crouching or dashing.
##
## Walking, it keeps off the brinks of the air islands (NelvarGround.EDGE_LAYER); a dash
## and its skid carry it past them, and over the sky it goes down through the clouds
## (the map calls fall()): a player at a brink can sidestep and let it fly off.
##
## Slower than a walking player, so it can be kited, but it catches up when
## the player stops to fight.
##
## On a late map (is_late()) a dash that ran its course (no trunk, no wave) is now and
## then followed at once by a second (double_dash_*): a shorter windup, the arrow drawn
## anew doubled and in another colour, locked aim_lock_time before as usual. None when the
## player is past dash_range_max, it is over a drop, or it was stunned. A wave or
## compression in the second windup breaks it off like the first; after a double the
## next dash waits longer.

const TRAIL_SCRIPT := preload("res://fx/wind_projectile_trail.gd")
const DUST_SCRIPT := preload("res://enemies/runner/runner_dust.gd")
## Art canvas in texels; ORIGIN is where the node origin sits on it (the lower
## body, so the collider covers the body and its y-sort is near the feet).
const CANVAS := Vector2i(24, 22)
const ORIGIN := Vector2(11.5, 14.5)
const GROUND_ROW := 20
## Angles tried, in turn, to get round a trunk when chasing (radians).
const STEER_ANGLES: Array[float] = [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3]

enum State { CHASE, WINDUP, DASH, SKID, RECOVER, STUNNED }
enum Pose { STAND, RUN_0, RUN_1, RUN_2, RUN_3, CROUCH, DASH, DIZZY }
enum Eye { OPEN, BLINK, FOCUS, DIZZY }

@export_category("Contact")
## contact_damage while it walks (0: running into it is harmless) and while it dashes.
@export var walk_contact_damage: float = 0.0
@export var dash_contact_damage: float = 14.0

@export_category("Chase")
@export var chase_speed: float = 250.0
@export var chase_acceleration: float = 1400.0
## It aims for a point this far from the player, turned off to one side.
@export var orbit_radius: float = 210.0
@export var orbit_angle: float = 0.65
@export var side_switch_time := Vector2(2.0, 4.0)
## Other Runners closer than this push it aside while chasing.
@export var separation_radius: float = 46.0
## Distance between footfalls (one frame of the run cycle).
@export var step_length: float = 20.0

@export_category("Dash")
@export var first_delay := Vector2(0.8, 1.6)
@export var dash_cooldown := Vector2(1.0, 2.0)
@export var dash_range_min: float = 160.0
@export var dash_range_max: float = 390.0
@export var windup_duration: float = 0.6
## The arrow stops following the player this long before the dash.
@export var aim_lock_time: float = 0.18
@export var aim_turn_speed: float = 6.0
@export var dash_speed: float = 760.0
@export var dash_duration: float = 0.42
@export var skid_duration: float = 0.3
@export var recover_duration: float = 0.55
## Stun after running into a trunk or rock, and after a wave knocks it over.
@export var bonk_stun: float = 1.4
@export var knock_stun: float = 0.9
@export var bonk_bounce: float = 220.0

@export_category("Double dash")
## On a late map: the chance a dash that ran its course is followed by a second…
@export var double_dash_chance: float = 0.5
## …after a windup this long (the first's is windup_duration)…
@export var double_windup: float = 0.35
## …and the pause before the next dash after a double is this many times the usual.
@export var double_cooldown_scale: float = 1.5
@export var double_telegraph_color := Color(1.0, 0.25, 0.35, 0.9)

@export_category("Visual")
## The art (NelvarRunnerArt) is painted in these.
@export_range(1, 8, 1) var pixel_size: int = 3
@export var outline_color := Color("3b2a4f")
@export var shade_color := Color("a99ccc")
@export var base_color := Color("dcd6f0")
@export var light_color := Color("f8f6ff")
@export var wing_color := Color("8c7fb4")
@export var eye_white := Color("ffffff")
@export var eye_color := Color("1f1630")
@export var crest_color := Color("f08a3c")
@export var crest_dark := Color("a8481e")
@export var leg_color := Color("e07a34")
@export var leg_back_color := Color("9a4520")
@export var dust_color := Color(0.82, 0.74, 0.6, 0.85)
@export var telegraph_color := Color(1.0, 0.5, 0.15, 0.9)
@export var telegraph_lock_color := Color(1.0, 0.93, 0.78, 0.95)
@export var star_color := Color("ffe27a")
@export var shadow_color := Color(0.0, 0.0, 0.0, 0.33)

@export_category("Sound")
@export var step_stream: AudioStream
@export var chirp_stream: AudioStream
@export var dash_stream: AudioStream
@export var skid_stream: AudioStream
@export var bonk_stream: AudioStream
@export var step_volume_db: float = -13.0

## Every Runner in the tree (_enter_tree/_exit_tree): the pack _separation() keeps
## apart, without asking the tree for the enemies group by every Runner each frame.
static var _pack: Array[NelvarRunner] = []

var _state := State.CHASE
var _state_time := 0.0
var _dash_cooldown_left := 0.0
var _dash_dir := Vector2.RIGHT
var _move_velocity := Vector2.ZERO
var _facing := 1.0
var _side := 1.0
var _side_time := 0.0
var _step_distance := 0.0
var _run_frame := 0
var _scratch_time := 0.0
var _hop := 0.0
var _anim_time := 0.0
var _pose := -1
var _eye := -1
var _trail: NelvarWindProjectileTrail
var _dust: NelvarRunnerDust
## Gone off a brink (fall()): it dies going down, not with a puff of feathers.
var _fell := false
## The windup or dash going on is the second of a double (late maps).
var _second_dash := false
## How long the windup going on lasts (the arrow grows over it).
var _windup_length := 0.0

@onready var shadow_sprite: Sprite2D = $Shadow/Sprite
@onready var legs: Sprite2D = $Visual/Legs
@onready var body: Sprite2D = $Visual/Body
@onready var stars: Node2D = $Stars
@onready var chirp_sound: AudioStreamPlayer2D = $ChirpSound


func _ready() -> void:
	super()
	contact_damage = walk_contact_damage
	_side = 1.0 if randf() < 0.5 else -1.0
	_side_time = randf_range(side_switch_time.x, side_switch_time.y)
	_next_blink = randf_range(1.5, 4.0)
	_dash_cooldown_left = randf_range(first_delay.x, first_delay.y)
	var offset := Vector2(CANVAS) * 0.5 - ORIGIN
	for sprite in [legs, body]:
		sprite.scale = Vector2.ONE * pixel_size
		sprite.offset = offset
		sprite.position = Vector2(0.0, -_feet_height())
	visual.position = Vector2(0.0, _feet_height())
	shadow.position = Vector2(0.0, _feet_height())
	shadow_sprite.texture = NelvarRunnerArt.shadow(self)
	shadow_sprite.scale = Vector2.ONE * pixel_size
	chirp_sound.stream = chirp_stream
	stars.draw.connect(_draw_stars)
	_dust = DUST_SCRIPT.new()
	add_child(_dust)
	_seek_player()
	_set_look(Pose.STAND, Eye.OPEN)


func _enter_tree() -> void:
	_pack.append(self)


# Freed by someone else mid-dash (a restart, the spawner): the wind trail lives
# with the parent and must be let go.
func _exit_tree() -> void:
	_pack.erase(self)
	_release_trail()


func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_seek_player()

	if _hold_left > 0.0:
		_update_hold(delta)
	else:
		_state_time -= delta
		_dash_cooldown_left -= delta
		match _state:
			State.CHASE:
				_update_chase(delta)
			State.WINDUP:
				_update_windup(delta)
			State.DASH:
				_update_dash(delta)
			State.SKID:
				_update_skid(delta)
			State.RECOVER, State.STUNNED:
				_move_velocity = _move_velocity.move_toward(Vector2.ZERO, chase_acceleration * delta)
				if _state_time <= 0.0:
					_end_pause()

	# В корнях ноги не идут: только атаки с места.
	if is_rooted():
		_move_velocity = Vector2.ZERO
	velocity = _move_velocity + _knockback_velocity
	move_and_slide()
	_check_collisions()
	_settle_knockback(delta)
	_count_steps(delta)


func _process(delta: float) -> void:
	if is_dead():
		return
	_anim_time += delta
	_update_look(delta)
	if _state == State.WINDUP:
		queue_redraw()
	if _state == State.STUNNED:
		stars.queue_redraw()


# --- what attacks do to it (NelvarEnemy) ---------------------------------------

func _on_hurt() -> void:
	_kick(Vector2(-0.12, 0.14))
	_hop = 2.0


func _on_knockback() -> void:
	# Caught crouching or mid-dash, it is knocked off its feet.
	if _state == State.WINDUP or _state == State.DASH:
		_stun(knock_stun, false)


# R compression: held still; a windup or a dash it was in is lost.
func _on_hold() -> void:
	if _state in [State.WINDUP, State.DASH, State.SKID]:
		_cancel_dash()
		_enter(State.RECOVER, 0.3)
	_move_velocity = Vector2.ZERO


# The Sculptor's roots: a windup or a dash it was in is lost; it stands where it is.
func _on_root() -> void:
	if _state in [State.WINDUP, State.DASH, State.SKID]:
		_cancel_dash()
		_enter(State.RECOVER, 0.3)
	_move_velocity = Vector2.ZERO


func is_stunned() -> bool:
	return _state == State.STUNNED and not is_dead()


# --- states -------------------------------------------------------------------

func _enter(state: State, time: float = 0.0) -> void:
	_state = state
	_state_time = time
	# The brinks stop it, except in a dash and its skid.
	if state == State.DASH or state == State.SKID:
		collision_mask &= ~NelvarGround.EDGE_LAYER
	else:
		collision_mask |= NelvarGround.EDGE_LAYER
	queue_redraw()
	stars.queue_redraw()


func _update_chase(delta: float) -> void:
	_side_time -= delta
	if _side_time <= 0.0:
		_side_time = randf_range(side_switch_time.x, side_switch_time.y)
		if randf() < 0.5:
			_side = -_side
	if not _player_alive():
		_move_velocity = _move_velocity.move_toward(Vector2.ZERO, chase_acceleration * delta)
		return
	var target := _chase_target()
	var to_target := target - _ground()
	var wanted := Vector2.ZERO
	if to_target.length() > 12.0:
		wanted = _steer(to_target.normalized()) * chase_speed
	wanted = (wanted + _separation() * chase_speed).limit_length(chase_speed)
	_move_velocity = _move_velocity.move_toward(wanted, chase_acceleration * delta)
	if absf(_move_velocity.x) > 25.0:
		_facing = signf(_move_velocity.x)
	if _can_dash():
		_start_windup()


# A point beside the player, off to this Runner's side: coming near, it curves
# round and closes in from the flank.
func _chase_target() -> Vector2:
	var player_at := _player.global_position
	var from_player := _ground() - player_at
	if from_player.length_squared() < 1.0:
		from_player = Vector2.RIGHT
	return player_at + from_player.normalized().rotated(_side * orbit_angle) * orbit_radius


# Runners keep a little apart, so a pack reads as several birds, not a heap.
func _separation() -> Vector2:
	var push := Vector2.ZERO
	var at := global_position
	var reach := separation_radius * separation_radius
	for other in _pack:
		if other == self or other.is_dead():
			continue
		var away := at - other.global_position
		var distance_squared := away.length_squared()
		if distance_squared > 0.0001 and distance_squared < reach:
			var distance := sqrt(distance_squared)
			push += away / distance * (1.0 - distance / separation_radius)
	return push


func _steer(direction: Vector2) -> Vector2:
	for angle in STEER_ANGLES:
		var candidate := direction.rotated(angle * _side)
		if not test_move(global_transform, candidate * 22.0):
			return candidate
	return direction


func _can_dash() -> bool:
	if _dash_cooldown_left > 0.0 or not _player_alive() or is_rooted():
		return false
	var to_player := _player.global_position - _ground()
	var distance := to_player.length()
	if distance < dash_range_min or distance > dash_range_max:
		return false
	# Only with a clear run: no trunk or rock between it and the player.
	return not test_move(global_transform, to_player * 0.9)


func _start_windup(length: float = windup_duration) -> void:
	_windup_length = length
	_enter(State.WINDUP, length)
	_dash_dir = (_player.global_position - _ground()).normalized()
	_facing = signf(_dash_dir.x) if absf(_dash_dir.x) > 0.05 else _facing
	_move_velocity = _move_velocity * 0.3
	_scratch_time = 0.0
	if chirp_sound.stream != null:
		chirp_sound.volume_db = -2.0
		chirp_sound.play()


func _update_windup(delta: float) -> void:
	_move_velocity = _move_velocity.move_toward(Vector2.ZERO, chase_acceleration * 2.0 * delta)
	if _state_time > aim_lock_time and _player_alive():
		var wanted := (_player.global_position - _ground()).angle()
		_dash_dir = Vector2.from_angle(rotate_toward(_dash_dir.angle(), wanted, aim_turn_speed * delta))
		if absf(_dash_dir.x) > 0.05:
			_facing = signf(_dash_dir.x)
	# Scratching the ground: earth flies back from under its feet.
	_scratch_time -= delta
	if _scratch_time <= 0.0:
		_scratch_time = 0.12
		var back := Vector2(-_facing, 0.0)
		for _i in 2:
			_dust.emit(_ground() + Vector2(randf_range(-4, 4), 0),
				back * randf_range(60, 130) + Vector2(0, randf_range(-90, -40)),
				dust_color, randf_range(0.25, 0.4), 1, -260.0)
	if _state_time <= 0.0:
		_start_dash()


func _start_dash() -> void:
	_enter(State.DASH, dash_duration)
	_move_velocity = _dash_dir * dash_speed
	contact_damage = dash_contact_damage
	_kick(Vector2(0.18, -0.12))
	NelvarOneShotSound.play(get_parent(), dash_stream, global_position, -3.0, 1.0, 0.0)
	_trail = TRAIL_SCRIPT.new()
	_trail.spacing = 7.0
	_trail.lifetime = Vector2(0.2, 0.36)
	var parent := get_parent()
	if parent != null:
		parent.add_child(_trail)
	for _i in 6:
		_dust.emit(_ground(), -_dash_dir * randf_range(40, 120) + Vector2(randf_range(-40, 40), -20),
			dust_color, randf_range(0.3, 0.45), 2)


func _update_dash(_delta: float) -> void:
	_move_velocity = _dash_dir * dash_speed
	if is_instance_valid(_trail):
		_trail.follow(global_position + Vector2(0.0, -6.0), _dash_dir)
	if _state_time <= 0.0:
		if _can_double():
			_release_trail()
			contact_damage = walk_contact_damage
			_second_dash = true
			_start_windup(double_windup)
		else:
			_start_skid()


## A dash just run out may be followed by a second: a late map, the luck, the player
## within dash_range_max, firm ground under it (not out over the sky).
func _can_double() -> bool:
	if _second_dash or not is_late() or is_rooted() or not _player_alive():
		return false
	if ground != null and ground.fall_at(_ground()) != NelvarGround.NO_DROP:
		return false
	if _player.global_position.distance_to(_ground()) > dash_range_max:
		return false
	return randf() < double_dash_chance


func _start_skid() -> void:
	_release_trail()
	_enter(State.SKID, skid_duration)
	contact_damage = walk_contact_damage
	NelvarOneShotSound.play(get_parent(), skid_stream, global_position, -4.0, 1.0, 0.0)


func _update_skid(delta: float) -> void:
	_move_velocity = _move_velocity.move_toward(
		Vector2.ZERO, dash_speed / maxf(skid_duration, 0.01) * delta)
	# A spray of dust ahead of its braking feet.
	if randf() < 0.8:
		_dust.emit(_ground() + _dash_dir * 6.0,
			_dash_dir * randf_range(30, 90) + Vector2(randf_range(-30, 30), randf_range(-50, -10)),
			dust_color, randf_range(0.25, 0.4), 1 + int(randf() < 0.3))
	if _state_time <= 0.0:
		_enter(State.RECOVER, recover_duration)
		_dash_cooldown_left = randf_range(dash_cooldown.x, dash_cooldown.y)
		if _second_dash:
			_second_dash = false
			_dash_cooldown_left *= double_cooldown_scale


func _end_pause() -> void:
	contact_damage = walk_contact_damage
	_enter(State.CHASE)


func _update_hold(delta: float) -> void:
	_move_velocity = Vector2.ZERO
	if _count_hold(delta):
		_kick(Vector2(-0.1, 0.12))


# A dash into a trunk or a rock: it bounces off and sits dazed. The brinks do not
# stop a dash (_enter): it runs on into the sky.
func _check_collisions() -> void:
	if _state != State.DASH:
		return
	for i in get_slide_collision_count():
		var normal := get_slide_collision(i).get_normal()
		if normal.dot(_dash_dir) < -0.55:
			_knockback_velocity = normal * bonk_bounce
			_stun(bonk_stun, true)
			return


func _stun(time: float, bonk: bool) -> void:
	_cancel_dash()
	_move_velocity = Vector2.ZERO
	contact_damage = 0.0
	_enter(State.STUNNED, time)
	_dash_cooldown_left = maxf(_dash_cooldown_left, time + 0.6)
	_kick(Vector2(0.3, -0.35) if bonk else Vector2(0.15, -0.2))
	if bonk:
		NelvarOneShotSound.play(get_parent(), bonk_stream, global_position, -2.0, 1.0, 0.0)
		for _i in 8:
			var out := Vector2.from_angle(randf() * TAU)
			_dust.emit(_ground() + out * 6.0, out * randf_range(50, 110), dust_color,
				randf_range(0.3, 0.5), 2)


func _cancel_dash() -> void:
	_second_dash = false
	_fade_out(chirp_sound, 0.08)
	_release_trail()
	contact_damage = walk_contact_damage


func _release_trail() -> void:
	if is_instance_valid(_trail):
		_trail.release(global_position + Vector2(0.0, -6.0), _dash_dir, 0)
	_trail = null


func _count_steps(delta: float) -> void:
	if _state != State.CHASE and _state != State.SKID:
		return
	var speed := velocity.length()
	if speed < 30.0:
		return
	_step_distance += speed * delta
	if _step_distance < step_length:
		return
	_step_distance -= step_length
	if _state == State.SKID:
		return
	_run_frame = (_run_frame + 1) % 4
	# Frames 0 and 2 are footfalls: a tap and a little dust behind.
	if _run_frame % 2 == 0:
		NelvarOneShotSound.play(get_parent(), step_stream, _ground(), step_volume_db, 1.0, 0.05)
		_dust.emit(_ground() + Vector2(-_facing * 4.0, 0.0),
			Vector2(-_facing * randf_range(20, 50), randf_range(-25, -5)),
			dust_color, randf_range(0.2, 0.32), 1)


func _ground() -> Vector2:
	return global_position + Vector2(0.0, _feet_height())


func _feet_height() -> float:
	return (GROUND_ROW + 0.5 - ORIGIN.y) * pixel_size


# --- look -----------------------------------------------------------------------

func _update_look(delta: float) -> void:
	_spring(delta, 180.0, 12.0)
	_hop = move_toward(_hop, 0.0, delta * 14.0)

	var pose := Pose.STAND
	var eye := Eye.OPEN
	var bob := 0.0
	var shake := 0.0
	match _state:
		State.CHASE:
			if velocity.length() > 30.0:
				pose = [Pose.RUN_0, Pose.RUN_1, Pose.RUN_2, Pose.RUN_3][_run_frame]
				bob = 1.0 if _run_frame % 2 == 1 else 0.0
		State.WINDUP:
			pose = Pose.CROUCH
			eye = Eye.FOCUS
			if _state_time < _windup_length * 0.4:
				shake = 1.0 if int(_anim_time * 30.0) % 2 == 0 else -1.0
		State.DASH:
			pose = Pose.DASH
			eye = Eye.FOCUS
		State.SKID:
			pose = Pose.CROUCH
		State.RECOVER:
			# Out of breath: a quick heave of the body.
			bob = 1.0 if int(_anim_time * 10.0) % 2 == 0 else 0.0
		State.STUNNED:
			pose = Pose.DIZZY
			eye = Eye.DIZZY
	if _hold_left > 0.0:
		pose = Pose.CROUCH
		eye = Eye.BLINK
		shake = 1.0 if int(_anim_time * 25.0) % 2 == 0 else -1.0

	if eye == Eye.OPEN and _blinking(delta, 0.1):
		eye = Eye.BLINK
	_set_look(pose, eye)

	body.position = Vector2(0.0, -_feet_height() - bob * pixel_size)
	visual.position = Vector2(shake * pixel_size, _feet_height() - roundf(_hop) * pixel_size)
	visual.scale = Vector2(_facing, 1.0) * (Vector2.ONE + _pulse) * _appear
	shadow.scale = Vector2.ONE * _appear


func _set_look(pose: Pose, eye: Eye) -> void:
	var pose_changed := pose != _pose
	if pose_changed:
		_pose = pose
		legs.texture = NelvarRunnerArt.legs(self, pose)
	if pose_changed or eye != _eye or body.texture == null:
		_eye = eye
		body.texture = NelvarRunnerArt.body(self, pose, eye)


# The dashed arrow on the ground, under the Runner (it is drawn before its
# children): it grows out during the windup, its dashes run forward, and it
# turns light once the aim is locked.
func _draw() -> void:
	if is_dead() or _state != State.WINDUP:
		return
	var progress := 1.0 - clampf(_state_time / maxf(_windup_length, 0.01), 0.0, 1.0)
	var locked := _state_time <= aim_lock_time
	var color := telegraph_lock_color if locked else telegraph_color
	if _second_dash and not locked:
		color = double_telegraph_color
	color.a *= lerpf(0.35, 1.0, progress)
	var length := dash_speed * dash_duration * minf(1.0, progress * 1.6)
	var texel := float(pixel_size)
	var start := Vector2(0.0, _feet_height())
	var march := fmod(_anim_time * 90.0, 15.0)
	# The second of a double: two rows of dashes side by side.
	var rows := PackedFloat32Array([-1.5, 1.5] if _second_dash else [0.0])
	var across := _dash_dir.orthogonal() * texel
	var d := 16.0 + march
	while d < length - 6.0:
		for row in rows:
			for k in 3:
				var at := start + _dash_dir * (d + k * texel) + across * row
				draw_rect(Rect2((at / texel).floor() * texel, Vector2(texel, texel)), color)
		d += 15.0
	if length > 30.0:
		# The head: a small chevron.
		var tip := start + _dash_dir * length
		var side := _dash_dir.orthogonal()
		for k in 3:
			for s in [-1.0, 1.0]:
				var at: Vector2 = tip - _dash_dir * k * texel + side * s * k * texel
				draw_rect(Rect2((at / texel).floor() * texel, Vector2(texel, texel)), color)


# Three little stars circling over its head while it is dazed.
func _draw_stars() -> void:
	if is_dead() or _state != State.STUNNED:
		return
	var texel := float(pixel_size)
	var center := Vector2(0.0, (1.0 - ORIGIN.y) * texel)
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
	_cancel_dash()


## Off a brink into the sky: it goes down through the clouds.
func fall() -> void:
	if not is_dead():
		_fell = true
	super()


# A puff of feathers and a little jump, and it is gone; off a brink, it drops away
# below, fluttering, into the pale clouds.
func _on_death() -> void:
	_move_velocity = Vector2.ZERO
	queue_redraw()
	stars.queue_redraw()
	if _fell:
		_drop_away()
		return
	var colors := [base_color, light_color, shade_color, crest_color]
	for i in 14:
		var out := Vector2.from_angle(randf() * TAU)
		_dust.emit(global_position + Vector2(0.0, -12.0) + out * 6.0,
			out * randf_range(60.0, 150.0) + Vector2(0.0, -40.0),
			colors[i % colors.size()], randf_range(0.7, 1.1), 1, -40.0, randf_range(12.0, 24.0))
	_set_look(Pose.DIZZY, Eye.DIZZY)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(visual, "position:y", visual.position.y - 12.0, death_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(visual, "scale", visual.scale * 1.25, death_duration)
	tween.tween_property(visual, "modulate:a", 0.0, death_duration)
	tween.tween_property(shadow, "modulate:a", 0.0, death_duration)
	tween.chain().tween_callback(_finish_death)


func _drop_away() -> void:
	var colors := [base_color, light_color, shade_color]
	for i in 6:
		_dust.emit(global_position + Vector2(randf_range(-8, 8), -12.0),
			Vector2(randf_range(-40, 40), randf_range(-90, -40)),
			colors[i % colors.size()], randf_range(0.6, 0.9), 1, -30.0, randf_range(12.0, 24.0))
	_set_look(Pose.DASH, Eye.DIZZY)
	var time := maxf(death_duration, 0.75)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(visual, "position:y", visual.position.y + 90.0, time) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(visual, "scale", visual.scale * 0.25, time) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(visual, "modulate", Color(0.86, 0.92, 1.0, 0.0), time)
	tween.tween_property(shadow, "modulate:a", 0.0, 0.15)
	tween.chain().tween_callback(_finish_death)


func _finish_death() -> void:
	# The dust and feathers already in the air drift on without it.
	if _leave_behind(_dust):
		_dust.release()
	queue_free()
