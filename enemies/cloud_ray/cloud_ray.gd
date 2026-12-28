class_name NelvarCloudRay
extends NelvarEnemy
## Облачный скат: the shooter of the air islands, the first enemy that lives in the open
## sky past the islands' edge (NelvarGround.sky_gap). Almost all the time it swims under
## the sea of clouds, where only a ripple shows (NelvarCloudRayWake) and nothing reaches
## it (is_hidden(): off the Enemies layer, compression does not pick it, a hit does
## nothing); under the clouds it swims straight, under the islands too.
##
## 1. Stand. With the player near a brink (nearest_drop within engage_edge) it picks a
##    spot 180–320 out from the nearest shore and 260–560 from the player and swims there.
## 2. Volley. It rises over the clouds and brightens (0.6 s), charges a glow on its belly
##    (0.5 s) and shoots three clots of cloud (NelvarCloudBolt) 0.4 s apart, each straight
##    at where the player is then; it hangs a moment, dims and dives. Only now it is hit.
## 3. Pass. After two volleys it lines up under the clouds, a ripple runs along the shore
##    (0.8 s), and it sweeps low along the edge past the player, a wing over the brink:
##    harmless, a window for close attacks. Compression holds it there (can_be_held()).
##
## On a late map (is_late()) the last clot of a volley is aimed ahead (lead_*): where the
## player will be in lead_time, walking on as they walk now. It is bigger, with a dark core,
## and a cross shows on the ground where it is aimed from the moment it is shot: a sharp
## turn or a stop takes the player out of its way. A wave bats it back like the others.
##
## A wave over the clouds drives it away from the island (out, never toward the land),
## breaks off its volley and keeps it from shooting for scare_time; it bats its clots
## back. With the player away from every brink it drifts under the clouds off the nearest
## shore and now and then shows itself for a moment. Without a map there is no sky to
## keep to: it stands round the player and comes up anywhere.

enum State { DEEP, STALK, PEEK, RISE, CHARGE, VOLLEY, HOVER, DIVE, LINE_UP, PASS_WARN, PASS, SCARED }
enum Pose {
	GLIDE_0, GLIDE_1, GLIDE_2, GLIDE_3, RISE_0, RISE_1, CHARGE_0, CHARGE_1, SHOT,
	PASS_0, PASS_1, PASS_2, PASS_3, TUMBLE_0, TUMBLE_1, TUMBLE_2,
}

const BOLT_SCENE := preload("res://enemies/cloud_ray/cloud_bolt.tscn")
const DUST_SCRIPT := preload("res://enemies/runner/runner_dust.gd")
## Art canvas in texels; PIVOT is the body's middle on it, at the Visual's origin.
const CANVAS := Vector2i(92, 72)
const PIVOT := Vector2(46.0, 36.0)
## Headings it is drawn in (the art turns, it is seen from above).
const SECTORS := 8
const LAYER_ENEMIES := 8
## Turns of the way out tried round a shore point for a spot to stand (radians).
const HOLD_TURNS: Array[float] = [0.0, 0.35, -0.35, 0.7, -0.7]
## The pass's path is walked along the shore in steps this long.
const PASS_STEP := 12.0
## The way its shadow falls on the clouds per unit of height (the sun is upper right).
const SHADOW_FALL := Vector2(-0.45, 0.6)

@export_category("Swimming")
@export var swim_speed: float = 260.0
@export var acceleration: float = 500.0
## Under the clouds with the player away from every brink.
@export var drift_speed: float = 120.0

@export_category("Standing")
## The player is "at the edge" within this of a brink: only then it attacks.
@export var engage_edge: float = 260.0
## Its spot: this far out from the shore nearest the player (aimed at), within hold_range
## of every shore and player_range of the player.
@export var hold_distance: float = 240.0
@export var hold_range := Vector2(180.0, 320.0)
@export var player_range := Vector2(260.0, 560.0)
## The spot is picked again this often, or when the player has moved this far.
@export var retarget_time: float = 1.5
@export var retarget_move: float = 120.0
@export var arrive_distance: float = 24.0
## Two rays: their spots this far apart, the second rises this long after the first.
@export var pair_distance: float = 200.0
@export var pair_gap: float = 1.0
## It rises only this far inside the camera's view (no shots from off screen).
@export var view_margin: float = 48.0

@export_category("Height")
## Its body over its point on the islands' plane: over the clouds, and on the pass.
@export var hover_height: float = 24.0
@export var pass_height: float = 8.0

@export_category("Volley")
@export var rise_time: float = 0.6
@export var charge_time: float = 0.5
@export var bolt_count: int = 3
@export var bolt_gap: float = 0.4
@export var hover_time: float = 0.6
@export var dive_time: float = 0.4
@export var volley_gap := Vector2(2.5, 3.5)
@export var first_volley: float = 1.5

@export_category("Bolt")
@export var bolt_speed: float = 230.0
@export var bolt_range: float = 720.0
@export var bolt_radius: float = 8.0
@export var bolt_damage: float = 8.0
@export var deflected_damage: float = 15.0

@export_category("Lead clot")
## On a late map the volley's last clot is aimed where the player will be this many seconds
## on, at their present velocity…
@export var lead_time: float = 0.5
## …no nearer to the ray than this (else straight at the player)…
@export var lead_min_distance: float = 80.0
## …and is this much bigger than the others.
@export var lead_radius_scale: float = 1.4

@export_category("Pass")
@export var volleys_before_pass: int = 2
@export var pass_warn_time: float = 0.8
@export var pass_speed: float = 300.0
## Out from the shore along the whole way, how long it is, the least that will do, and
## how far from the shore each point of it may be.
@export var pass_offset: float = 36.0
@export var pass_length: float = 360.0
@export var pass_min: float = 160.0
@export var pass_corridor: float = 60.0
## Given up when the start is not reached in this long.
@export var line_up_time: float = 5.0
## How far an island's cliff hangs down the screen past its shore: the strip shown before
## the pass goes below it.
@export var cliff_cover: float = 56.0

@export_category("Scare")
@export var tumble_time: float = 0.4
@export var scare_time: float = 3.0

@export_category("Peek")
## Away from the player: up for a moment now and then.
@export var peek_gap := Vector2(8.0, 14.0)
@export var peek_time: float = 1.0

@export_category("Visual")
@export_range(1, 8, 1) var pixel_size: int = 3
@export var body_color := Color("d4e6f7")
@export var wing_shade := Color("a3c1e2")
@export var belly_color := Color("f4faff")
@export var outline_color := Color("5b78a8")
@export var eye_color := Color("2b4166")
@export var glow_color := Color("c8f7ff")
@export var glow_core := Color.WHITE
@export var glow_rim := Color("4cc8ff")
## The clouds it parts, their shade, and the dark of it under them.
@export var cloud_color := Color("ffffff")
@export var cloud_shade := Color("ccd6ee")
@export var wake_dark := Color(0.16, 0.25, 0.48, 0.16)
@export var shadow_color := Color(0.12, 0.2, 0.42, 0.25)
## Its brightness coming up (dull) and over the clouds (bright).
@export var dim := 0.7
@export var bright := 1.15
@export var wing_rate: float = 4.0

@export_category("Sound")
@export var rise_stream: AudioStream
@export var charge_stream: AudioStream
@export var shot_stream: AudioStream
@export var pass_stream: AudioStream

## Every ray in the tree: they keep their spots apart and do not rise together.
static var _pod: Array[NelvarCloudRay] = []

var _state := State.DEEP
var _state_time := 0.0
var _state_length := 0.0
var _swim_velocity := Vector2.ZERO
## Where it swims (Vector2.INF: no spot that will do).
var _target := Vector2.INF
## Where the player was when the spot was picked.
var _target_for := Vector2.INF
var _retarget_left := 0.0
## The brink nearest the player (Vector2.INF: none within engage_edge), asked this often.
var _edge := Vector2.INF
var _edge_left := 0.0
var _volley_left := 0.0
var _calm_left := 0.0
var _peek_left := 0.0
var _volleys := 0
var _shots_left := 0
var _shot_left := 0.0
var _rose_frame := -1000000
var _pass_path := PackedVector2Array()
var _pass_lengths := PackedFloat32Array()
var _pass_at := 0.0
var _exposed := false
var _heading := Vector2.LEFT
var _recoil := Vector2.ZERO
var _anim_time := 0.0
var _phase := 0.0
var _pose := -1
var _sector := -1
var _dust: NelvarRunnerDust

@onready var wake: NelvarCloudRayWake = $Wake
@onready var body: Sprite2D = $Visual/Body
@onready var shadow_sprite: Sprite2D = $Shadow
@onready var charge_sound: AudioStreamPlayer2D = $ChargeSound
@onready var pass_sound: AudioStreamPlayer2D = $PassSound


func _ready() -> void:
	super()
	_phase = randf() * TAU
	_volley_left = first_volley
	_peek_left = randf_range(peek_gap.x, peek_gap.y)
	body.scale = Vector2.ONE * pixel_size
	body.offset = Vector2(CANVAS) * 0.5 - PIVOT
	shadow_sprite.scale = Vector2.ONE * pixel_size
	charge_sound.stream = charge_stream
	pass_sound.stream = pass_stream
	wake.setup(self)
	_dust = DUST_SCRIPT.new()
	add_child(_dust)
	_seek_player()
	_enter(State.DEEP)
	_update_look(0.0)


func _enter_tree() -> void:
	_pod.append(self)


func _exit_tree() -> void:
	_pod.erase(self)


func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_seek_player()
	_edge_left -= delta
	if _edge_left <= 0.0:
		_edge_left = 0.25
		_edge = _find_edge()
	if _hold_left > 0.0:
		_swim_velocity = Vector2.ZERO
		if _count_hold(delta):
			_let_go()
	else:
		_state_time -= delta
		_volley_left -= delta
		_calm_left -= delta
		match _state:
			State.DEEP:
				_update_deep(delta)
			State.STALK:
				_update_stalk(delta)
			State.PEEK:
				_brake(delta)
				if _state_time <= 0.0:
					_enter(State.DEEP)
			State.RISE:
				_brake(delta)
				if _state_time <= 0.0:
					_charge()
			State.CHARGE:
				_brake(delta)
				_aim()
				if _state_time <= 0.0:
					_shots_left = bolt_count
					_shot_left = 0.0
					_enter(State.VOLLEY)
			State.VOLLEY:
				_update_volley(delta)
			State.HOVER:
				_brake(delta)
				if _state_time <= 0.0:
					_dive()
			State.DIVE:
				_brake(delta)
				if _state_time <= 0.0:
					_under()
			State.LINE_UP:
				_update_line_up(delta)
			State.PASS_WARN:
				_brake(delta)
				if _state_time <= 0.0:
					_start_pass()
			State.PASS:
				_update_pass(delta)
			State.SCARED:
				_brake(delta)
				if _state_time <= 0.0:
					_dive()
	_move(delta)
	_sync_layer()


func _process(delta: float) -> void:
	if is_dead():
		return
	_anim_time += delta
	_update_look(delta)


# --- what attacks and the map do to it (NelvarEnemy) ----------------------------

## Under the clouds (and halfway into a rise or a dive).
func is_hidden() -> bool:
	var elapsed := _state_length - _state_time
	match _state:
		State.DEEP, State.STALK, State.LINE_UP, State.PASS_WARN:
			return true
		State.RISE:
			return elapsed < rise_time * 0.5
		State.DIVE:
			return elapsed >= dive_time * 0.5
		State.PEEK:
			return elapsed < peek_time * 0.3 or elapsed > peek_time * 0.75
	return false


## It is always over the sky: the land's hazards never reach it.
func is_airborne() -> bool:
	return true


## Only on its pass along the edge.
func can_be_held() -> bool:
	return _state == State.PASS and not is_dead()


## Under the clouds nothing reaches it.
func _absorb(amount: float, _from: Vector2) -> float:
	return 0.0 if is_hidden() else amount


func _on_hurt() -> void:
	_kick(Vector2(-0.12, 0.14))


## A wave: away from the island (never toward the land), the volley lost, no shots for a
## while.
func _on_knockback() -> void:
	if is_hidden():
		_knockback_velocity = Vector2.ZERO
		return
	_knockback_velocity = _outward(_knockback_velocity)
	_scare()


func _on_hold() -> void:
	_swim_velocity = Vector2.ZERO


## Let go on its pass: it dives.
func _let_go() -> void:
	_kick(Vector2(-0.1, 0.12))
	if _state == State.PASS:
		_volleys = 0
		_dive()


## The state it is in (tests, the console).
func state() -> State:
	return _state


## The pass it is lining up for or on (empty: none).
func pass_path() -> PackedVector2Array:
	return _pass_path


## Where it means to stand (Vector2.INF: no spot).
func target() -> Vector2:
	return _target


## Its body's height over its point now.
func height() -> float:
	var progress := clampf(1.0 - _state_time / maxf(_state_length, 0.001), 0.0, 1.0)
	match _state:
		State.RISE:
			return hover_height * (1.0 - (1.0 - progress) * (1.0 - progress))
		State.CHARGE, State.VOLLEY, State.HOVER, State.SCARED:
			return hover_height
		State.DIVE:
			return hover_height * (1.0 - progress * progress)
		State.PASS:
			return pass_height
		State.PEEK:
			return hover_height * 0.7 * sin(PI * progress)
	return 0.0


# --- states ---------------------------------------------------------------------

func _enter(state_to: State, time: float = 0.0) -> void:
	_state = state_to
	_state_time = time
	_state_length = time


## On the Enemies layer only over the clouds. Hit from a physics signal: layers deferred.
func _sync_layer() -> void:
	var exposed := not is_hidden() and not is_dead()
	if exposed != _exposed:
		_exposed = exposed
		set_deferred("collision_layer", LAYER_ENEMIES if exposed else 0)


func _brake(delta: float) -> void:
	_swim_velocity = _swim_velocity.move_toward(Vector2.ZERO, acceleration * delta)


## The player at the edge: alive and near a brink (anywhere without a map).
func _engaged() -> bool:
	if not _player_alive():
		return false
	return ground == null or _edge != Vector2.INF


func _find_edge() -> Vector2:
	if ground == null or not _player_alive():
		return Vector2.INF
	return ground.nearest_drop(_player.global_position, engage_edge)


func _update_deep(delta: float) -> void:
	if _engaged():
		_retarget_left = 0.0
		_enter(State.STALK)
		return
	_retarget_left -= delta
	if _retarget_left <= 0.0:
		_retarget_left = retarget_time
		_target = _drift_point()
	if _target != Vector2.INF:
		_swim_toward(_target, drift_speed, delta)
	else:
		_brake(delta)
	_peek_left -= delta
	if _peek_left <= 0.0 and _can_surface_here():
		_peek_left = randf_range(peek_gap.x, peek_gap.y)
		_swim_velocity = Vector2.ZERO
		wake.ring(global_position, peek_time * 0.5, true, 0.8)
		_enter(State.PEEK, peek_time)


## Off the shore nearest the player, hold_distance out; INF: none near (or no map).
func _drift_point() -> Vector2:
	if ground == null or not _player_alive():
		return Vector2.INF
	var player_at := _player.global_position
	var shore := ground.nearest_drop(player_at, 1500.0)
	if shore == Vector2.INF or shore.distance_squared_to(player_at) < 1.0:
		return Vector2.INF
	var spot := shore + (shore - player_at).normalized() * hold_distance
	var gap := ground.sky_gap(spot, hold_range.y)
	return spot if gap >= hold_range.x else Vector2.INF


func _update_stalk(delta: float) -> void:
	if not _engaged():
		_enter(State.DEEP)
		return
	_retarget_left -= delta
	if _retarget_left <= 0.0 or _player.global_position.distance_to(_target_for) > retarget_move \
			or (_target != Vector2.INF and not _spot_clear(_target)):
		_retarget_left = retarget_time
		_target_for = _player.global_position
		_target = _hold_point()
	if _target == Vector2.INF:
		_brake(delta)
		return
	_swim_toward(_target, swim_speed, delta)
	if global_position.distance_to(_target) < arrive_distance and _volley_left <= 0.0 \
			and _calm_left <= 0.0 and _can_surface_here() and _in_view() and _pair_clear():
		_rise()


## Its spot: out from the brink nearest the player, turned and moved till it is far
## enough from every shore and from the player; INF: none.
func _hold_point() -> Vector2:
	var player_at := _player.global_position
	if ground == null:
		var away := global_position - player_at
		if away.length_squared() < 1.0:
			away = Vector2.LEFT
		return player_at + away.normalized() * (player_range.x + player_range.y) * 0.5
	if _edge == Vector2.INF:
		return Vector2.INF
	var out := _edge - player_at
	if out.length_squared() < 1.0:
		out = global_position - _edge
	if out.length_squared() < 1.0:
		return Vector2.INF
	var way := out.normalized()
	for distance: float in [hold_distance, hold_range.x + 20.0, hold_range.y - 20.0]:
		for turn in HOLD_TURNS:
			var spot := _edge + way.rotated(turn) * distance
			if _good_spot(spot, player_at):
				return spot
	return Vector2.INF


func _good_spot(spot: Vector2, player_at: Vector2) -> bool:
	var gap := ground.sky_gap(spot, hold_range.y + 1.0)
	if gap < hold_range.x or gap > hold_range.y:
		return false
	var reach := spot.distance_to(player_at)
	return reach >= player_range.x and reach <= player_range.y and _spot_clear(spot)


## No other ray stands (or means to) within pair_distance of the spot.
func _spot_clear(spot: Vector2) -> bool:
	for other in _pod:
		if other == self or other.is_dead():
			continue
		var theirs := other._target if other._target != Vector2.INF else other.global_position
		if theirs.distance_to(spot) < pair_distance:
			return false
	return true


## No other ray has risen within pair_gap.
func _pair_clear() -> bool:
	var gap := ceili(pair_gap * Engine.physics_ticks_per_second)
	for other in _pod:
		if other != self and not other.is_dead() and Engine.get_physics_frames() - other._rose_frame < gap:
			return false
	return true


## Open sky under it, far enough from the land (anywhere without a map).
func _can_surface_here() -> bool:
	return ground == null or ground.sky_gap(global_position, hold_range.x) >= hold_range.x


## Well inside the camera's view: it never shoots from off screen.
func _in_view() -> bool:
	var view := NelvarViewRect.of(get_viewport(), -view_margin)
	return view.has_point(global_position + Vector2(0.0, -hover_height))


func _swim_toward(to: Vector2, speed: float, delta: float) -> void:
	var off := to - global_position
	var wanted := Vector2.ZERO
	var distance := off.length()
	if distance > 4.0:
		wanted = off / distance * minf(speed, distance * 3.0)
	_swim_velocity = _swim_velocity.move_toward(wanted, acceleration * delta)


func _move(delta: float) -> void:
	if _state == State.PASS:
		_knockback_velocity = Vector2.ZERO
		return
	global_position += (_swim_velocity + _knockback_velocity) * delta
	_settle_knockback(delta)


## The clouds part and it comes up.
func _rise() -> void:
	_rose_frame = Engine.get_physics_frames()
	_swim_velocity = Vector2.ZERO
	_aim()
	wake.ring(global_position, rise_time, true)
	NelvarOneShotSound.play(get_parent(), rise_stream, global_position, -4.0, randf_range(0.95, 1.05), 0.0)
	_kick(Vector2(-0.1, 0.12))
	_enter(State.RISE, rise_time)


func _charge() -> void:
	_kick(Vector2(0.12, -0.1))
	if charge_sound.stream != null:
		charge_sound.volume_db = -4.0
		charge_sound.play()
	_enter(State.CHARGE, charge_time)


## Faces the player.
func _aim() -> void:
	if _player_alive() and _player.global_position.distance_squared_to(global_position) > 1.0:
		_heading = (_player.global_position - global_position).normalized()


func _update_volley(delta: float) -> void:
	_brake(delta)
	_aim()
	_shot_left -= delta
	if _shot_left > 0.0 or _shots_left <= 0:
		return
	_fire()
	_shots_left -= 1
	_shot_left = bolt_gap
	if _shots_left <= 0:
		_volleys += 1
		_volley_left = randf_range(volley_gap.x, volley_gap.y)
		_enter(State.HOVER, hover_time)


## A clot straight at where the player is now; on a late map the volley's last one at
## where they will be (lead_target()), bigger, its aim crossed on the ground.
func _fire() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var bolt := BOLT_SCENE.instantiate() as NelvarCloudBolt
	bolt.speed = bolt_speed
	bolt.max_distance = bolt_range
	bolt.radius = bolt_radius
	bolt.damage = bolt_damage
	bolt.deflected_damage = deflected_damage
	bolt.float_height = hover_height
	var way := _heading
	if _shots_left == 1 and is_late() and _player_alive():
		var aim := lead_target()
		way = (aim - global_position).normalized()
		bolt.lead = true
		bolt.mark_at = aim
		bolt.radius = bolt_radius * lead_radius_scale
	parent.add_child(bolt)
	bolt.launch(global_position, way)
	_recoil = -_heading * 2.0
	_kick(Vector2(-0.15, 0.12))
	NelvarOneShotSound.play(parent, shot_stream, global_position, -3.0, randf_range(0.95, 1.08), 0.0)


## Where the player will be in lead_time at their present velocity; the player themself
## when that is nearer to the ray than lead_min_distance.
func lead_target() -> Vector2:
	var at := _player.global_position
	var body := _player as CharacterBody2D
	var ahead := at + (body.velocity * lead_time if body != null else Vector2.ZERO)
	if ahead.distance_to(global_position) < lead_min_distance:
		return at
	return ahead


func _dive() -> void:
	_fade_out(charge_sound, 0.08)
	wake.ring(global_position, dive_time + 0.2, false)
	_enter(State.DIVE, dive_time)


## Under again: after volleys enough, it lines up for a pass along the edge.
func _under() -> void:
	if not _engaged():
		_enter(State.DEEP)
		return
	_retarget_left = 0.0
	if _volleys >= volleys_before_pass:
		if _plan_pass():
			_enter(State.LINE_UP, line_up_time)
			return
		_volleys = 0
	_enter(State.STALK)


func _scare() -> void:
	_cancel_attack()
	_calm_left = scare_time
	_swim_velocity = Vector2.ZERO
	_kick(Vector2(0.25, -0.25))
	_enter(State.SCARED, tumble_time)


## A push toward the land is turned straight out from the nearest shore.
func _outward(push: Vector2) -> Vector2:
	if ground == null:
		return push
	var shore := ground.nearest_drop(global_position, 600.0)
	if shore == Vector2.INF:
		return push
	var out := global_position - shore
	if ground.sky_gap(global_position, 1.0) <= 0.0:
		out = -out
	if out.length_squared() < 0.01 or push.dot(out) >= 0.0:
		return push
	return out.normalized() * push.length()


func _cancel_attack() -> void:
	_fade_out(charge_sound, 0.08)
	_fade_out(pass_sound, 0.1)
	_shots_left = 0
	wake.clear_stripe()


# --- the pass -------------------------------------------------------------------

## A path pass_offset out along the brink nearest the player, from the side the ray is
## on past them: every point of it over the sky and within pass_corridor of the shore,
## cut short where the shore will not have it. False when none will do.
func _plan_pass() -> bool:
	_pass_path = PackedVector2Array()
	if ground == null or not _player_alive() or _edge == Vector2.INF:
		return false
	var out := _edge - _player.global_position
	if out.length_squared() < 1.0:
		return false
	var start := _edge + out.normalized() * pass_offset
	if not _pass_spot_ok(start):
		return false
	var along := out.normalized().orthogonal()
	if (global_position - _edge).dot(along) < 0.0:
		along = -along
	var near := _walk_edge(start, along, pass_length * 0.5)
	var far := _walk_edge(start, -along, pass_length * 0.5)
	var path := PackedVector2Array()
	for i in range(near.size() - 1, -1, -1):
		path.append(near[i])
	path.append(start)
	path.append_array(far)
	var lengths := PackedFloat32Array([0.0])
	for i in range(1, path.size()):
		lengths.append(lengths[i - 1] + path[i - 1].distance_to(path[i]))
	if lengths[lengths.size() - 1] < pass_min:
		return false
	_pass_path = path
	_pass_lengths = lengths
	return true


## Points pass_offset off the shore, PASS_STEP apart, from `from` going `way` for
## `length`, ending early where the shore turns away or the sky ends.
func _walk_edge(from: Vector2, way: Vector2, length: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var at := from
	var dir := way
	var walked := 0.0
	while walked < length - 0.5:
		var step := minf(PASS_STEP, length - walked)
		var next := at + dir * step
		var shore := ground.nearest_drop(next, pass_corridor * 2.0)
		if shore == Vector2.INF:
			break
		var away := next - shore
		if ground.sky_gap(next, 1.0) <= 0.0:
			away = -away
		if away.length_squared() < 0.01:
			break
		next = shore + away.normalized() * pass_offset
		if not _pass_spot_ok(next) or next.distance_to(at) < step * 0.3 or (next - at).dot(dir) <= 0.0:
			break
		dir = (next - at).normalized()
		walked += at.distance_to(next)
		at = next
		points.append(next)
	return points


## The pass's path as the strip shows it: where the shore faces down the screen, its
## cliff hangs over the clouds there, so the strip goes below it.
func _stripe_points() -> PackedVector2Array:
	var points := PackedVector2Array()
	for point in _pass_path:
		var shore := ground.nearest_drop(point, pass_corridor * 2.0)
		var out := (point - shore).normalized() if shore != Vector2.INF else Vector2.ZERO
		points.append(point + Vector2(0.0, maxf(out.y, 0.0) * cliff_cover))
	return points


func _pass_spot_ok(point: Vector2) -> bool:
	var gap := ground.sky_gap(point, pass_corridor)
	return gap > 0.0 and gap < pass_corridor


func _update_line_up(delta: float) -> void:
	if not _engaged() or _pass_path.is_empty() or _state_time <= 0.0:
		_pass_path = PackedVector2Array()
		_volleys = 0
		_enter(State.STALK if _engaged() else State.DEEP)
		return
	var start := _pass_path[0]
	_swim_toward(start, swim_speed, delta)
	if global_position.distance_to(start) < arrive_distance:
		_swim_velocity = Vector2.ZERO
		global_position = start
		_heading = (_pass_path[1] - _pass_path[0]).normalized()
		wake.stripe(_stripe_points(), pass_warn_time)
		if pass_sound.stream != null:
			pass_sound.volume_db = -4.0
			pass_sound.play()
		_enter(State.PASS_WARN, pass_warn_time)


func _start_pass() -> void:
	_pass_at = 0.0
	_rose_frame = Engine.get_physics_frames()
	wake.ring(global_position, 0.4, true, 0.7)
	_kick(Vector2(-0.12, 0.12))
	var length := _pass_lengths[_pass_lengths.size() - 1]
	_enter(State.PASS, length / maxf(pass_speed, 1.0))


func _update_pass(delta: float) -> void:
	_pass_at += pass_speed * delta
	var last := _pass_path.size() - 1
	if _pass_at >= _pass_lengths[last]:
		global_position = _pass_path[last]
		_volleys = 0
		_dive()
		return
	var i := _pass_lengths.bsearch(_pass_at, true) - 1
	i = clampi(i, 0, last - 1)
	var a := _pass_path[i]
	var b := _pass_path[i + 1]
	var span := maxf(_pass_lengths[i + 1] - _pass_lengths[i], 0.001)
	global_position = a.lerp(b, (_pass_at - _pass_lengths[i]) / span)
	_heading = (b - a).normalized()


# --- look -----------------------------------------------------------------------

func _update_look(delta: float) -> void:
	_spring(delta, 170.0, 11.0)
	if _swim_velocity.length() > 20.0 and _state != State.CHARGE and _state != State.VOLLEY:
		_heading = _swim_velocity.normalized()
	_recoil = _recoil.move_toward(Vector2.ZERO, 12.0 * delta)
	var lift := height()
	var beat := int((_anim_time + _phase) * wing_rate) % 4
	var pose: int = [Pose.GLIDE_0, Pose.GLIDE_1, Pose.GLIDE_2, Pose.GLIDE_3][beat]
	var progress := clampf(1.0 - _state_time / maxf(_state_length, 0.001), 0.0, 1.0)
	var shine := 1.0
	match _state:
		State.RISE:
			pose = Pose.RISE_0 if int(_anim_time * 8.0) % 2 == 0 else Pose.RISE_1
			shine = lerpf(dim, bright, progress)
		State.CHARGE:
			pose = Pose.CHARGE_0 if progress < 0.5 or int(_anim_time * 12.0) % 2 == 0 else Pose.CHARGE_1
			shine = bright
		State.VOLLEY:
			pose = Pose.SHOT if bolt_gap - _shot_left < 0.12 else Pose.GLIDE_1
			shine = bright
		State.HOVER:
			shine = lerpf(bright, 0.9, progress)
		State.DIVE:
			pose = Pose.RISE_1
			shine = lerpf(0.9, dim, progress)
		State.PEEK:
			pose = Pose.RISE_0 if progress < 0.3 or progress > 0.7 else pose
			shine = dim + (1.0 - dim) * sin(PI * progress)
		State.PASS:
			var right := _land_on_right()
			var flap := int(_anim_time * 10.0) % 2
			pose = (Pose.PASS_0 + flap) if right else (Pose.PASS_2 + flap)
		State.SCARED:
			pose = [Pose.TUMBLE_0, Pose.TUMBLE_1, Pose.TUMBLE_2][int(_anim_time * 12.0) % 3]
	if _hold_left > 0.0:
		pose = (Pose.PASS_0 if _land_on_right() else Pose.PASS_2) + int(_anim_time * 20.0) % 2
	var sector := sector_of(_heading)
	if pose != _pose or sector != _sector:
		_pose = pose
		_sector = sector
		body.texture = NelvarCloudRayArt.body(self, pose, sector)
		shadow_sprite.texture = NelvarCloudRayArt.shadow(self, sector)
	var shown := lift > 1.0 or (_state == State.RISE)
	body.visible = shown
	body.modulate = Color(shine, shine, shine)
	visual.position = (_recoil * pixel_size).round() + Vector2(0.0, -roundf(lift / pixel_size) * pixel_size)
	visual.scale = (Vector2.ONE + _pulse) * _appear
	shadow_sprite.visible = lift > 2.0
	shadow_sprite.position = (SHADOW_FALL * lift / pixel_size).round() * pixel_size
	shadow_sprite.modulate.a = clampf(lift / maxf(hover_height, 1.0), 0.3, 1.0)
	collision_shape.rotation = _heading.angle()
	var moving := is_hidden() and _swim_velocity.length() > 30.0
	wake.follow(global_position, _heading, _swim_velocity.length(), moving)


## The heading's sector of the art: 0 is +x (right), going round clockwise on screen.
static func sector_of(heading: Vector2) -> int:
	var seen := Vector2(heading.x, heading.y / NelvarCloudRayArt.SQUASH)
	return posmod(roundi(seen.angle() / (TAU / SECTORS)), SECTORS)


## On its pass, the land is on its right (its +y side as it goes).
## Every look (NelvarEnemy).
func ask_looks() -> void:
	for sector in SECTORS:
		NelvarCloudRayArt.shadow(self, sector)
	for pose: int in Pose.values():
		for sector in SECTORS:
			NelvarCloudRayArt.body(self, pose, sector)


func _land_on_right() -> bool:
	if ground == null:
		return true
	var right := global_position - _heading.orthogonal() * pass_offset * 1.5
	return ground.sky_gap(right, 1.0) <= 0.0


func _appear_over(duration: float) -> void:
	super(duration)
	if is_node_ready():
		wake.ring(global_position, maxf(duration, 0.4), true, 0.8)


func _break_off() -> void:
	_cancel_attack()


## It falls and comes apart into puffs of cloud.
func _on_death() -> void:
	_swim_velocity = Vector2.ZERO
	var lift := height()
	var at := global_position + Vector2(0.0, -lift)
	var colors := [cloud_color, body_color, cloud_shade, belly_color, wing_shade]
	for i in 22:
		var out := Vector2.from_angle(randf() * TAU)
		_dust.emit(at + out * randf_range(2.0, 22.0) * Vector2(1.0, 0.6),
			out * randf_range(25.0, 80.0) + Vector2(0.0, 10.0), colors[i % colors.size()],
			randf_range(0.6, 1.1), 2 if i % 3 == 0 else 1, -20.0)
	wake.ring(global_position, death_duration + 0.2, true)
	_set_dying_pose()
	var tween := create_tween().set_parallel(true)
	tween.tween_property(visual, "position:y", 0.0, death_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(visual, "modulate:a", 0.0, death_duration)
	tween.tween_property(shadow_sprite, "modulate:a", 0.0, death_duration)
	tween.chain().tween_callback(_finish_death)


func _set_dying_pose() -> void:
	body.visible = true
	body.texture = NelvarCloudRayArt.body(self, Pose.TUMBLE_1, sector_of(_heading))


func _finish_death() -> void:
	if _leave_behind(_dust):
		_dust.release()
	if _leave_behind(wake):
		wake.release()
	queue_free()
