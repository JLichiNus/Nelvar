class_name NelvarPterodactyl
extends NelvarEnemy
## Птица (птеродактиль): the volcano's hunter from the sky, the first enemy that carries
## the player through the air. It flies high (its origin is its shadow on the ground, the
## body soar_height above it, the collider on the body) and nothing on the ground reaches
## it there: lava, geysers, other enemies.
##
## 1. Grab. It circles over the player (CIRCLE, 1.5–2.5 s: its shadow goes round them),
##    then freezes with its wings raised and screeches (STOOP, 0.8 s): its shadow slides
##    onto the player, darkening, with the ring of the grab round it; the ring follows the
##    player slower than a step and locks before the dive. Whoever is in the ring as it
##    dives (SWOOP) is taken up (NelvarPlayer.grab), carried a little way and dropped
##    (CARRY: under a second from the grab to the landing), hurt by the fall. It only
##    grabs where the whole way it would carry the player is firm ground
##    (NelvarGround.is_firm_drop): every drop, the planned one or an early one, is onto
##    rock or a steady floe, never into the lava. Only its death opens the claws early. A
##    dive that misses leaves it on the ground for a moment, flapping (MISS): anything
##    reaches it there.
## 2. Bite. From further off it comes down low (PASS_DESCEND, 0.6 s) with a lane on the
##    ground from it through the player; the lane turns after the player slowly and locks;
##    it flies along it (PASS) and bites whoever is in it on the ground. Pulling up after
##    the pass it is low and slow.
## 3. Rest. Now and then it lands on firm ground in view (rock of the rim, a steady floe)
##    and runs about on two legs (REST): it does not attack, and everything reaches it.
##    A Fire Shark hunts it there (NelvarShark._hunt). Pushed into the lava it is burnt
##    and takes off at once: a flier does not drown.
##
## Up in the air nothing reaches it (is_hidden(): off the Enemies layer, compression does
## not pick it, no hit, push or hold takes): only low (on the ground, at the bottom of a
## dive or a missed one, on the pass; reach_height) is it hit, pushed and held.
##
## A wave low in the descent sends it tumbling and the attack is lost; compression breaks
## an attack off and holds it where it is.
## 4. Rock (late maps, is_late()). Now and then, circling, it hangs low over the player and
##    cries (ROCK): the shadow of a rock grows on the ground under the player, following
##    them slower than a step; then it lets go a burning rock (NelvarMagmaSpit, the Fire
##    Shark's clot) that falls rock_fall_time onto where the shadow locked and splashes lava
##    there like a Fire Hopper's (the crater's blot; with no crater, a hit of its own).
##    Hanging low it is in reach: a wave sends it tumbling, compression calls the rock off.
## Before it notices the player it soars in wide circles and rests now and then.

enum State {
	IDLE, CHASE, CIRCLE, STOOP, SWOOP, CARRY, MISS, CLIMB,
	PASS_DESCEND, PASS, PULL_UP, PERCH, LAND, REST, TAKEOFF, TUMBLE, ROCK,
}
enum Pose {
	GLIDE, GLIDE_L, GLIDE_R, FLAP_0, FLAP_1, FLAP_2, FLAP_3, FLAP_4, FLAP_5, STOOP,
	CARRY_0, CARRY_1, CARRY_2, CARRY_3, PASS, TUMBLE, RUN_0, RUN_1, STAND, PECK, LAND, TAKEOFF, DEATH,
}

const DUST_SCRIPT := preload("res://enemies/runner/runner_dust.gd")
const ROCK_SCENE := preload("res://enemies/shark/magma_spit.tscn")
## Art canvas in texels; PIVOT is the body's middle on it, at the Visual's origin.
const CANVAS := Vector2i(58, 52)
const PIVOT := Vector2(29.0, 26.0)
## How fast it turns to the way it goes (radians a second, on the art's ground plane).
const TURN_RATE := 7.0
## On the ground the feet are this far under the body's middle (texels of the art).
const FEET_TEXELS := 8.0
## The wingbeat in order and the body rising on the stroke down and sinking on the way up
## (texels); the heavier beat with the player held (the body kept still, as the player hangs
## from it).
const FLAPS: Array[Pose] = [Pose.FLAP_0, Pose.FLAP_1, Pose.FLAP_2, Pose.FLAP_3, Pose.FLAP_4, Pose.FLAP_5]
const FLAP_HEAVE: Array[float] = [0.5, 0.0, -0.5, -1.0, -0.5, 0.0]
const CARRIES: Array[Pose] = [Pose.CARRY_0, Pose.CARRY_1, Pose.CARRY_2, Pose.CARRY_3]
## Soaring it banks, level between: poses in order and how many a second.
const GLIDES: Array[Pose] = [Pose.GLIDE, Pose.GLIDE_L, Pose.GLIDE, Pose.GLIDE_R]
const GLIDE_RATE := 2.2
const LAYER_WORLD := 1
const LAYER_ENEMIES := 8
## The way it would carry the player is probed this often along it.
const PATH_STEP := 16.0
## Turns from the dive's direction tried, in turn, for a firm way to carry.
const CARRY_TURNS: Array[float] = [0.0, PI / 4.0, -PI / 4.0, PI / 2.0, -PI / 2.0, PI]
## Rest spots are looked for this many ways round, at three distances.
const REST_DIRECTIONS := 16
## Turns tried to keep a run on firm ground.
const RUN_TURNS: Array[float] = [0.6, -0.6, 1.2, -1.2, 1.9, -1.9, PI]
## States an attack is being got ready or made in: another one waits.
const ATTACK_STATES: Array[State] = [State.STOOP, State.SWOOP, State.CARRY, State.PASS_DESCEND, State.PASS, State.ROCK]

@export_category("Flight")
@export var fly_speed: float = 280.0
@export var acceleration: float = 900.0
## The body's height over its shadow: hunting, and soaring before it has seen the player.
@export var soar_height: float = 80.0
@export var idle_height: float = 100.0
## How fast it climbs or sinks to the height it wants (world units a second).
@export var climb_rate: float = 130.0
## Attacks reach it only with the body this low over its shadow (on the ground it is
## ground_lift(); the pass and the dive go lower).
@export var reach_height: float = 32.0
## Other Pterodactyls closer than this push it aside.
@export var separation_radius: float = 140.0
## Hunting it keeps about this far from the player till an attack is ready.
@export var orbit_distance: float = 220.0
## Wing beats a second while it flaps.
@export var flap_rate: float = 7.0

@export_category("Noticing")
@export var notice_range: float = 600.0
@export var forget_range: float = 1100.0
@export var first_delay := Vector2(1.0, 2.0)

@export_category("Grab")
## It starts circling with the player this near.
@export var grab_range: float = 200.0
@export var circle_time := Vector2(1.5, 2.5)
@export var circle_radius := Vector2(70.0, 90.0)
@export var circle_speed: float = 260.0
## The player further than this ends the circling.
@export var circle_leave: float = 260.0
## A firm way to carry is asked this often while it circles; with none it gives up after
## circle_give_up seconds of circling.
@export var circle_check: float = 0.2
@export var circle_give_up: float = 6.0
@export var stoop_time: float = 0.8
## The point of the dive follows the player this fast (slower than a step).
@export var stoop_follow: float = 220.0
## The point stops this long before the dive.
@export var aim_lock_time: float = 0.3
@export var swoop_time: float = 0.2
@export var swoop_height: float = 10.0
@export var grab_radius: float = 30.0
@export var carry_distance: float = 70.0
@export var carry_lift_time: float = 0.5
@export var carry_hover_time: float = 0.2
## How high the player's body is taken; the Pterodactyl's body is claw_height over it.
@export var carry_height: float = 56.0
@export var claw_height: float = 64.0
@export var drop_time: float = 0.25
## The fall's damage from carry_height up; less from lower, never under drop_damage_min.
@export var drop_damage: float = 12.0
@export var drop_damage_min: float = 3.0
@export var grab_cooldown := Vector2(5.0, 7.0)
@export var climb_time: float = 0.6
@export var miss_time: float = 0.7

@export_category("Bite")
@export var bite_range := Vector2(160.0, 320.0)
@export var descend_time: float = 0.6
@export var pass_height: float = 18.0
@export var pass_length: float = 360.0
@export var lane_width: float = 36.0
## How fast the lane turns after the player (radians a second): the balance of the dodge.
@export var lane_turn_speed: float = 1.0
@export var lane_lock_time: float = 0.25
@export var pass_speed: float = 600.0
@export var bite_damage: float = 10.0
@export var pull_up_time: float = 0.6
@export var pull_up_height: float = 40.0
@export var bite_cooldown := Vector2(3.0, 5.0)

@export_category("Rock (late maps)")
## Circling a player on foot for rock_after seconds, it drops a rock instead with this
## chance (once a circling), no oftener than rock_cooldown.
@export var rock_chance: float = 0.5
@export var rock_after: float = 0.6
@export var rock_cooldown := Vector2(8.0, 12.0)
## It hangs this long, the rock's shadow following the player at rock_follow (slower than
## a step); then lets go, and the rock falls rock_fall_time onto where the shadow locked.
@export var rock_aim_time: float = 0.9
@export var rock_follow: float = 200.0
@export var rock_fall_time: float = 0.4
## How low it hangs: in reach (reach_height) of a wave and compression.
@export var rock_hover_height: float = 30.0
## The splash's reach and its damage to a player on the ground in it.
@export var rock_radius: float = 30.0
@export var rock_damage: float = 10.0

@export_category("Rest")
## After this many attacks (a count in the range) it rests with rest_chance, no more often
## than rest_gap.
@export var rest_after := Vector2i(2, 3)
@export var rest_chance: float = 0.6
@export var rest_gap: float = 12.0
@export var rest_time := Vector2(3.0, 5.0)
## Where it lands, from the player.
@export var rest_range := Vector2(150.0, 280.0)
@export var run_speed: float = 200.0
@export var run_time := Vector2(0.4, 0.8)
@export var stand_time := Vector2(0.5, 1.0)
## The player this near makes it run away (it does not take off).
@export var shy_distance: float = 60.0
@export var land_time: float = 0.5
@export var takeoff_time: float = 0.5
## The first part of the takeoff, its feet still on the ground.
@export var takeoff_ground: float = 0.3
## Pushed into the lava: this much, and it takes off.
@export var lava_burn: float = 20.0

@export_category("Tumble")
@export var tumble_time: float = 0.8
@export var tumble_spin: float = 12.0

@export_category("Idle")
@export var idle_radius := Vector2(200.0, 300.0)
@export var idle_speed: float = 150.0
@export var idle_rest_gap := Vector2(10.0, 20.0)
@export var idle_rest_time := Vector2(4.0, 8.0)
## Before it has seen the player it rests this near itself.
@export var perch_search: float = 320.0
## Flying to a rest spot is given up after this long.
@export var perch_time: float = 5.0

@export_category("Visual")
@export_range(1, 8, 1) var pixel_size: int = 3
@export var outline_color := Color("1c1220")
## It is a bare skeleton: the bones lit and in shade, the holes in the skull dark.
@export var bone_color := Color("e8dcc2")
@export var bone_shade := Color("b0a088")
@export var bone_dark := Color("3e2e36")
## The ember deep in the eye socket.
@export var eye_color := Color("ff8a3a")
@export var claw_color := Color("5a4c48")
## The wings' torn membrane of dried skin: lit, in shade, and its underside in shade.
@export var membrane_light := Color("927470")
@export var membrane_color := Color("6c5456")
@export var membrane_dark := Color("4a383e")
@export var shadow_color := Color(0.05, 0.02, 0.04, 0.52)
## A thin light rim round the shadow, so it shows on dark rock.
@export var shadow_rim := Color(1.0, 0.86, 0.66, 0.2)
## The ring of the grab and the lane of the bite.
@export var mark_color := Color(1.0, 0.72, 0.42, 0.95)
@export var mark_lock_color := Color(1.0, 0.97, 0.86, 1.0)
@export var mark_dark := Color(0.1, 0.03, 0.05, 0.75)
@export var ash_color := Color(0.42, 0.38, 0.4, 0.85)

@export_category("Sound")
@export var flap_stream: AudioStream
@export var cry_stream: AudioStream
@export var screech_stream: AudioStream
@export var swoop_stream: AudioStream
@export var bite_stream: AudioStream
@export var step_stream: AudioStream
@export var cry_gap := Vector2(1.0, 1.8)

## Every Pterodactyl in the tree: kept apart, and one attack at a time.
static var _flock: Array[NelvarPterodactyl] = []

var _state := State.TAKEOFF
var _state_time := 0.0
var _state_length := 0.0
var _move_velocity := Vector2.ZERO
var _side := 1.0
var _phase := 0.0
var _anim_time := 0.0
var _facing := 1.0
## The body's height over the shadow, and where the body is off the shadow (the stoop).
var _height := 0.0
var _offset := Vector2.ZERO
var _grounded := true
## It has noticed the player.
var _alerted := false
var _home := Vector2.ZERO
var _grab_cooldown_left := 0.0
var _bite_cooldown_left := 0.0
var _attacks := 0
var _rest_after_now := 2
var _rest_gap_left := 0.0
var _idle_rest_left := 0.0
var _idle_angle := 0.0
var _idle_radius := 250.0
## Circling: the angle round the player, its radius, how long it has circled, and the
## firm end of the way it would carry the player (INF: none).
var _circle_angle := 0.0
var _circle_radius := 80.0
var _circled := 0.0
var _check_left := 0.0
var _carry_end := Vector2.INF
## The stoop: where the body hangs; the dive from there.
var _hover := Vector2.ZERO
var _swoop_from := Vector2.ZERO
var _locked := false
## Carrying: from and to, and whether the player is in its claws.
var _carry_from := Vector2.ZERO
var _carrying := false
var _carry_lift := 0.0
## The pass: the lane's start and direction; bitten yet.
var _lane_from := Vector2.ZERO
var _lane_dir := Vector2.RIGHT
var _bitten := false
## Resting: the spot it flies to, the run it is on.
var _rest_spot := Vector2.INF
var _land_from := 0.0
var _run_dir := Vector2.RIGHT
var _run_left := 0.0
var _stand_left := 0.0
var _quick_takeoff := false
var _spin := 0.0
var _spin_speed := 0.0
var _pose := -1
## The way it looks (NelvarPterodactylArt.heading_of), the art's direction for it, and
## where the body was the frame before (its way when nothing else gives one).
var _heading := 0.0
var _direction := -1
var _last_body := Vector2.INF
var _flap_sound_left := 0.0
var _cry_left := 0.0
var _step_left := 0.0
var _dust: NelvarRunnerDust
var _lane: NelvarGroundLane
var _circle_shape: CircleShape2D
## On the Enemies layer (not is_hidden()).
var _exposed := true
## The rock: its cooldown, asked once this circling, and its shadow on the ground.
var _rock_cooldown_left := 0.0
var _rock_asked := false
var _rock_shadow: RockShadow


## The shadow of the rock it is about to drop: a dark spot growing on the ground with a
## smouldering rim, lighter once it locks.
class RockShadow extends Node2D:
	const TEXEL := NelvarPixelArt.FIGURE_TEXEL
	var radius := 30.0
	var progress := 0.0
	var dark := Color(0.1, 0.03, 0.05, 0.75)
	var rim := Color(1.0, 0.72, 0.42, 0.95)

	func _ready() -> void:
		z_index = -1
		top_level = true

	func _draw() -> void:
		var r := radius * lerpf(0.3, 1.0, progress)
		draw_circle(Vector2.ZERO, r, Color(dark, dark.a * lerpf(0.35, 0.8, progress)))
		var steps := maxi(12, ceili(TAU * r / TEXEL))
		for i in steps:
			if i % 3 == 2:
				continue
			var at := Vector2.from_angle(TAU * i / steps) * r
			var cell := ((global_position + at) / TEXEL).floor() * TEXEL - global_position
			draw_rect(Rect2(cell, Vector2(TEXEL, TEXEL)), Color(rim, rim.a * lerpf(0.4, 1.0, progress)))

@onready var body: Sprite2D = $Visual/Body
@onready var shadow_mark: NelvarPterodactylShadow = $Shadow


func _ready() -> void:
	super()
	_side = 1.0 if randf() < 0.5 else -1.0
	_phase = randf() * TAU
	_home = global_position
	_facing = _side
	_heading = 0.0 if _side > 0.0 else PI
	_idle_angle = randf() * TAU
	_idle_radius = randf_range(idle_radius.x, idle_radius.y)
	_grab_cooldown_left = randf_range(first_delay.x, first_delay.y)
	_bite_cooldown_left = randf_range(first_delay.x, first_delay.y)
	_idle_rest_left = randf_range(idle_rest_gap.x, idle_rest_gap.y)
	_rest_after_now = randi_range(rest_after.x, rest_after.y)
	_rest_gap_left = rest_gap * 0.5
	_rock_cooldown_left = randf_range(rock_cooldown.x, rock_cooldown.y) * 0.3
	body.scale = Vector2.ONE * pixel_size
	body.offset = Vector2(CANVAS) * 0.5 - PIVOT
	# Its own shape: the radius changes between the air and the ground.
	_circle_shape = (collision_shape.shape as CircleShape2D).duplicate()
	collision_shape.shape = _circle_shape
	shadow_mark.setup(self)
	_lane = NelvarGroundLane.new()
	_lane.configure(lane_width * 0.5, mark_color, mark_lock_color, mark_dark)
	add_child(_lane)
	_dust = DUST_SCRIPT.new()
	add_child(_dust)
	_seek_player()
	# It comes on the ground and takes off at once.
	_height = ground_lift()
	_set_grounded(true)
	_enter(State.TAKEOFF, takeoff_time)
	_place_collider()
	_set_pose(Pose.STAND)


func _enter_tree() -> void:
	_flock.append(self)


func _exit_tree() -> void:
	_flock.erase(self)
	_clear_rock_shadow()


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
		_grab_cooldown_left -= delta
		_bite_cooldown_left -= delta
		_rest_gap_left -= delta
		_rock_cooldown_left -= delta
		match _state:
			State.IDLE:
				_update_idle(delta)
			State.CHASE:
				_update_chase(delta)
			State.CIRCLE:
				_update_circle(delta)
			State.STOOP:
				_update_stoop(delta)
			State.SWOOP:
				_update_swoop()
			State.CARRY:
				_update_carry()
			State.MISS:
				_brake(delta, 500.0)
				if _state_time <= 0.0:
					_climb()
			State.CLIMB:
				_update_climb(delta)
			State.PASS_DESCEND:
				_update_descend(delta)
			State.PASS:
				_update_pass()
			State.PULL_UP:
				_update_pull_up(delta)
			State.PERCH:
				_update_perch(delta)
			State.LAND:
				_update_land(delta)
			State.REST:
				_update_rest(delta)
			State.TAKEOFF:
				_update_takeoff(delta)
			State.ROCK:
				_update_rock(delta)
			State.TUMBLE:
				_brake(delta, 300.0)
				_height = move_toward(_height, soar_height * 0.75, climb_rate * delta)
				if _state_time <= 0.0:
					_enter(State.CHASE)
	velocity = _move_velocity + _knockback_velocity
	move_and_slide()
	_settle_knockback(delta)
	_place_collider()
	_sync_layers()


func _process(delta: float) -> void:
	if is_dead():
		return
	_anim_time += delta
	_update_look(delta)
	_update_sounds(delta)


# --- what attacks and the map do to it (NelvarEnemy) ----------------------------

## In the air the map's hazards do not reach it; on the ground (resting, landing, the
## first steps of a takeoff) they do.
func is_airborne() -> bool:
	return not _grounded


## On the ground and not about to leave it: a Fire Shark's prey.
func is_resting() -> bool:
	return not is_dead() and _state == State.REST


## Pushed off firm ground: into the lava it is burnt and takes off with a burst of
## sparks; off the summit's edge it just takes off.
func fall() -> void:
	if is_dead() or not _grounded:
		return
	if ground != null and ground.swim_depth(global_position) > 0.0:
		for i in 14:
			var way := Vector2.from_angle(randf() * TAU)
			_dust.emit(global_position + way * 6.0, way * randf_range(50.0, 130.0) + Vector2(0.0, -80.0),
				[Color("ffb347"), Color("ffe08a"), Color("ff6a2a")][i % 3], randf_range(0.3, 0.6), 1, -160.0)
		take_damage(lava_burn)
		if is_dead():
			return
	_take_off(true)


## Bitten by a Fire Shark (or startled some other way): up it goes, crying.
func startle() -> void:
	if is_dead() or not _grounded:
		return
	NelvarOneShotSound.play(get_parent(), cry_stream, global_position, -2.0, randf_range(1.1, 1.2), 0.0)
	_alerted = _alerted or _player_alive()
	_take_off(true)


## High in the air (over reach_height): no attack reaches it.
func is_hidden() -> bool:
	return not is_dead() and not _grounded and _height > reach_height


## Up there no push, hold or web takes it either, whatever finds it.
func apply_knockback(force: Vector2) -> void:
	if not is_hidden():
		super(force)


func apply_hold(duration: float) -> void:
	if not is_hidden():
		super(duration)


func can_be_snared() -> bool:
	return not is_hidden() and super()


## Up there no hit hurts it; a lethal one (the console) still kills.
func _absorb(amount: float, _from: Vector2) -> float:
	return 0.0 if is_hidden() and amount < LETHAL_DAMAGE else amount


func _on_hurt() -> void:
	_kick(Vector2(-0.14, 0.16))
	if not _alerted:
		_wake()


# A wave catches its open wings before an attack: it tumbles and the attack is lost. In
# the claws it holds on.
func _on_knockback() -> void:
	match _state:
		State.CARRY, State.SWOOP, State.PASS:
			_knockback_velocity = Vector2.ZERO
		State.STOOP, State.PASS_DESCEND, State.ROCK:
			_tumble()


# R compression (low): an attack being got ready is lost; it hangs where it is.
func _on_hold() -> void:
	_move_velocity = Vector2.ZERO
	match _state:
		State.STOOP, State.SWOOP:
			_cancel_stoop()
			_grab_cooldown_left = randf_range(grab_cooldown.x, grab_cooldown.y)
			_enter(State.CHASE)
		State.PASS_DESCEND, State.PASS:
			_lane.clear()
			_bite_cooldown_left = randf_range(bite_cooldown.x, bite_cooldown.y)
			_enter(State.CHASE)
		State.ROCK:
			_cancel_rock()
			_enter(State.CHASE)
		State.CIRCLE, State.TUMBLE, State.MISS, State.CLIMB, State.PULL_UP, State.PERCH:
			_enter(State.CHASE)


## The state it is in (tests and the console).
func state() -> State:
	return _state


## Where the body is, as a world point (the shadow is global_position).
func body_position() -> Vector2:
	return global_position + _offset + Vector2(0.0, -_height)


## The body's height over the shadow.
func height() -> float:
	return _height


## The body's middle over the feet on the ground.
func ground_lift() -> float:
	return FEET_TEXELS * pixel_size


## The pass's lane: its start and direction.
func lane() -> Array[Vector2]:
	return [_lane_from, _lane_dir]


## True while the ring of the grab is locked.
func is_locked() -> bool:
	return _locked


## Where it would drop the player now (Vector2.INF: nowhere firm; tests).
func carry_end() -> Vector2:
	return _carry_end


# --- states ---------------------------------------------------------------------

func _enter(state_to: State, time: float = 0.0) -> void:
	_state = state_to
	_state_time = time
	_state_length = time


func _progress() -> float:
	return clampf(1.0 - _state_time / maxf(_state_length, 0.001), 0.0, 1.0)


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


## The player has been seen (or it was hit): after them.
func _wake() -> void:
	_alerted = true
	if _state == State.IDLE or _state == State.PERCH:
		_enter(State.CHASE)
	elif _state == State.REST or _state == State.LAND:
		_take_off(false)


## Flying toward the world point `to` at up to `speed`, apart from the others.
func _fly_toward(to: Vector2, speed: float, delta: float) -> void:
	var way := to - global_position
	var distance := way.length()
	var wanted := Vector2.ZERO
	if distance > 2.0:
		wanted = way / distance * minf(speed, distance * 5.0)
	wanted += _separation() * fly_speed * 0.6
	_move_velocity = _move_velocity.move_toward(wanted, acceleration * delta)


func _separation() -> Vector2:
	var push := Vector2.ZERO
	var at := global_position
	for other in _flock:
		if other == self or other.is_dead():
			continue
		var away := at - other.global_position
		var distance := away.length()
		if distance > 0.01 and distance < separation_radius:
			push += away / distance * (1.0 - distance / separation_radius)
	return push


func _rise(target: float, delta: float) -> void:
	_height = move_toward(_height, target, climb_rate * delta)


func _update_idle(delta: float) -> void:
	if _noticed():
		_wake()
		return
	_rise(idle_height, delta)
	_idle_angle += idle_speed / maxf(_idle_radius, 1.0) * delta * _side
	_fly_toward(_home + Vector2.from_angle(_idle_angle) * _idle_radius, idle_speed, delta)
	_idle_rest_left -= delta
	if _idle_rest_left <= 0.0:
		_idle_rest_left = randf_range(idle_rest_gap.x, idle_rest_gap.y)
		var spot := _rest_spot_near(global_position, Vector2(60.0, perch_search))
		if spot != Vector2.INF:
			_perch_at(spot)


func _update_chase(delta: float) -> void:
	var player := _player_node()
	if player == null or player.global_position.distance_to(global_position) > forget_range:
		_go_idle()
		return
	_rise(soar_height, delta)
	var to := player.global_position - global_position
	var distance := to.length()
	if _free_to_attack(player):
		if _grab_cooldown_left <= 0.0 and distance < grab_range and player.is_grabbable():
			_start_circle(player)
			return
		if _bite_cooldown_left <= 0.0 and distance >= bite_range.x and distance <= bite_range.y \
				and _on_foot(player):
			_start_descend(player)
			return
	if _attacks >= _rest_after_now and _rest_gap_left <= 0.0:
		_attacks = 0
		_rest_after_now = randi_range(rest_after.x, rest_after.y)
		if randf() < rest_chance:
			var perch := _rest_spot_near(player.global_position, rest_range)
			if perch != Vector2.INF:
				_rest_gap_left = rest_gap
				_perch_at(perch)
				return
	# Till an attack is ready it keeps round the player at orbit_distance, drifting round.
	var away := -to / maxf(distance, 0.01) if distance > 0.01 else Vector2.RIGHT
	var spot := player.global_position + away.rotated(0.5 * _side) * orbit_distance
	if _grab_cooldown_left <= 0.0:
		spot = player.global_position + away * grab_range * 0.6
	_fly_toward(spot, fly_speed, delta)


## No other attack going on (its own or another Pterodactyl's), the player on the ground.
func _free_to_attack(player: NelvarPlayer) -> bool:
	if player.is_grabbed():
		return false
	for other in _flock:
		if other != self and not other.is_dead() and other._state in ATTACK_STATES:
			return false
	return true


## On its feet, where a dive or a bite reaches it.
func _on_foot(player: NelvarPlayer) -> bool:
	return player != null and not player.is_dead() and not player.is_airborne() and not player.is_falling()


func _go_idle() -> void:
	_alerted = false
	_home = global_position
	_enter(State.IDLE)


func _start_circle(player: NelvarPlayer) -> void:
	var from := global_position - player.global_position
	_circle_angle = from.angle() if from.length_squared() > 1.0 else randf() * TAU
	_circle_radius = randf_range(circle_radius.x, circle_radius.y)
	_circled = 0.0
	_check_left = 0.0
	_rock_asked = false
	_carry_end = Vector2.INF
	_cry_left = randf_range(0.2, 0.6)
	_enter(State.CIRCLE, randf_range(circle_time.x, circle_time.y))


func _update_circle(delta: float) -> void:
	var player := _player_node()
	if player == null or player.global_position.distance_to(global_position) > circle_leave \
			or (player.is_airborne() and not player.is_grabbed()):
		_enter(State.CHASE)
		return
	_rise(soar_height, delta)
	_circled += delta
	_circle_angle += circle_speed / maxf(_circle_radius, 1.0) * delta * _side
	var spot := player.global_position + Vector2.from_angle(_circle_angle) * _circle_radius
	_fly_toward(spot, fly_speed * 1.6, delta)
	if not _rock_asked and _circled >= rock_after and _rock_cooldown_left <= 0.0 and is_late():
		_rock_asked = true
		if randf() < rock_chance and _on_foot(player) and _free_to_attack(player):
			_start_rock(player)
			return
	_check_left -= delta
	if _check_left <= 0.0:
		_check_left = circle_check
		_carry_end = _plan_carry(player.global_position, player.global_position - global_position)
	if _state_time > 0.0:
		return
	if _carry_end != Vector2.INF and player.is_grabbable() and _free_to_attack(player):
		_start_stoop(player)
	elif _circled > circle_give_up:
		_grab_cooldown_left = 1.5
		_enter(State.CHASE)


func _start_stoop(_player_at: NelvarPlayer) -> void:
	_hover = global_position
	_offset = Vector2.ZERO
	_locked = false
	_move_velocity = Vector2.ZERO
	_kick(Vector2(0.18, -0.2))
	NelvarOneShotSound.play(get_parent(), screech_stream, global_position, -1.0, randf_range(0.95, 1.05), 0.0)
	_enter(State.STOOP, stoop_time)


func _update_stoop(delta: float) -> void:
	_move_velocity = Vector2.ZERO
	_rise(soar_height, delta)
	var locked := _state_time <= aim_lock_time
	var player := _player_node()
	if not locked and player != null:
		global_position = global_position.move_toward(player.global_position, stoop_follow * delta)
	if locked and not _locked and player != null:
		_locked = true
		_carry_end = _plan_carry(global_position, global_position - _hover)
	_offset = _hover - global_position
	if absf(_offset.x) > 1.0:
		_facing = -signf(_offset.x)
	if _state_time <= 0.0:
		_swoop_from = _offset
		NelvarOneShotSound.play(get_parent(), swoop_stream, global_position, -2.0, randf_range(0.95, 1.05), 0.0)
		_enter(State.SWOOP, swoop_time)


func _update_swoop() -> void:
	_move_velocity = Vector2.ZERO
	var t := _progress()
	_offset = _swoop_from * (1.0 - t) * (1.0 - t)
	_height = lerpf(soar_height, swoop_height, t * t)
	if _state_time > 0.0:
		return
	_offset = Vector2.ZERO
	_height = swoop_height
	var player := _player_node()
	var way := -_swoop_from
	if way.length_squared() < 1.0:
		way = Vector2.RIGHT * _facing
	if player != null and player.global_position.distance_to(global_position) <= grab_radius \
			and player.is_grabbable():
		var end := _plan_carry(player.global_position, way)
		if end != Vector2.INF and player.grab(self):
			_start_carry(player, end)
			return
	_miss(way)


func _miss(way: Vector2) -> void:
	_locked = false
	_move_velocity = way.normalized() * 260.0
	_kick(Vector2(0.3, -0.25))
	for i in 8:
		var out := Vector2.from_angle(randf() * TAU)
		_dust.emit(global_position + out * randf_range(4.0, 14.0), out * randf_range(40.0, 110.0),
			Color(0.32, 0.26, 0.26, 0.75), randf_range(0.4, 0.7), 2, 20.0)
	_grab_cooldown_left = randf_range(grab_cooldown.x, grab_cooldown.y)
	_attacks += 1
	_enter(State.MISS, miss_time)


func _start_carry(player: NelvarPlayer, end: Vector2) -> void:
	_carrying = true
	_carry_lift = 0.0
	_carry_from = player.global_position
	_carry_end = end
	_locked = false
	z_index = 1
	_kick(Vector2(-0.2, 0.25))
	NelvarOneShotSound.play(get_parent(), flap_stream, global_position, 0.0, 0.9, 0.0)
	_enter(State.CARRY, carry_lift_time + carry_hover_time)


func _update_carry() -> void:
	_move_velocity = Vector2.ZERO
	var player := _player_node()
	if player == null or not player.is_grabbed():
		# Lost from the claws some other way (its death, a fall): nothing to carry.
		_carrying = false
		_climb()
		return
	var elapsed := _state_length - _state_time
	var t := clampf(elapsed / maxf(carry_lift_time, 0.001), 0.0, 1.0)
	var along := t * t * (3.0 - 2.0 * t)
	_carry_lift = carry_height * (1.0 - (1.0 - t) * (1.0 - t))
	var point := _carry_from.lerp(_carry_end, along)
	global_position = point
	_offset = Vector2.ZERO
	_height = _carry_lift + claw_height
	player.carry_to(point, _carry_lift)
	if _state_time <= 0.0:
		_drop()
		_climb()


## The claws open over the firm way: the player falls from where it is.
func _drop() -> void:
	z_index = 0
	if not _carrying:
		return
	_carrying = false
	_attacks += 1
	_grab_cooldown_left = randf_range(grab_cooldown.x, grab_cooldown.y)
	var player := _player as NelvarPlayer
	if is_instance_valid(player) and player.is_grabbed():
		var share := _carry_lift / maxf(carry_height, 0.001)
		player.release(drop_time, maxf(drop_damage_min, drop_damage * share))


func _climb() -> void:
	_offset = Vector2.ZERO
	_locked = false
	var away := Vector2.from_angle(randf() * TAU)
	if _player_alive():
		var from := global_position - _player.global_position
		if from.length_squared() > 1.0:
			away = from.normalized().rotated(0.9 * _side)
	_move_velocity = away * fly_speed * 0.7
	_enter(State.CLIMB, climb_time)


func _update_climb(delta: float) -> void:
	_height = move_toward(_height, soar_height, maxf(climb_rate, (soar_height - swoop_height) / maxf(climb_time, 0.01)) * delta)
	if _state_time <= 0.0:
		_enter(State.CHASE if _alerted else State.IDLE)


func _cancel_stoop() -> void:
	# The body is where it hung: the shadow goes back under it.
	global_position += _offset
	_offset = Vector2.ZERO
	_locked = false


# --- the rock (late maps) -------------------------------------------------------

## It stops and cries; the rock's shadow appears under the player.
func _start_rock(player: NelvarPlayer) -> void:
	_move_velocity = Vector2.ZERO
	_clear_rock_shadow()
	_rock_shadow = RockShadow.new()
	_rock_shadow.radius = rock_radius
	_rock_shadow.dark = mark_dark
	_rock_shadow.rim = mark_color
	add_child(_rock_shadow)
	_rock_shadow.global_position = player.global_position
	_kick(Vector2(0.18, -0.2))
	NelvarOneShotSound.play(get_parent(), cry_stream, global_position, -1.0, randf_range(0.85, 0.95), 0.0)
	_enter(State.ROCK, rock_aim_time)


## Hanging low, the shadow growing after the player; at the end the rock goes.
func _update_rock(delta: float) -> void:
	_brake(delta, 1400.0)
	_height = move_toward(_height, rock_hover_height, maxf(climb_rate, 160.0) * delta)
	var player := _player_node()
	if not is_instance_valid(_rock_shadow):
		_climb()
		return
	if player != null:
		_rock_shadow.global_position = _rock_shadow.global_position.move_toward(
			player.global_position, rock_follow * delta)
		if absf(player.global_position.x - global_position.x) > 1.0:
			_facing = signf(player.global_position.x - global_position.x)
	_rock_shadow.progress = _progress()
	_rock_shadow.queue_redraw()
	if _state_time > 0.0:
		return
	_drop_rock(_rock_shadow.global_position)
	_clear_rock_shadow()
	_attacks += 1
	_rock_cooldown_left = randf_range(rock_cooldown.x, rock_cooldown.y)
	_climb()


## The burning rock from its claws onto `point`: the volcano's blot of lava there.
func _drop_rock(point: Vector2) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var rock := ROCK_SCENE.instantiate() as NelvarMagmaSpit
	rock.radius = rock_radius
	rock.damage = rock_damage
	parent.add_child(rock)
	rock.launch(global_position, point, rock_fall_time, 8.0, _height, ground)
	NelvarOneShotSound.play(parent, swoop_stream, global_position, -4.0, randf_range(1.15, 1.25), 0.0)


## The rock is called off (a wave, compression, its death): no rock, the cooldown again.
func _cancel_rock() -> void:
	_clear_rock_shadow()
	_rock_cooldown_left = randf_range(rock_cooldown.x, rock_cooldown.y)


func _clear_rock_shadow() -> void:
	if is_instance_valid(_rock_shadow):
		_rock_shadow.queue_free()
	_rock_shadow = null


# --- the bite on the pass -------------------------------------------------------

func _start_descend(player: NelvarPlayer) -> void:
	_lane_from = global_position
	_lane_dir = (player.global_position - global_position).normalized()
	_kick(Vector2(0.15, -0.1))
	NelvarOneShotSound.play(get_parent(), cry_stream, global_position, -3.0, randf_range(1.05, 1.15), 0.0)
	_enter(State.PASS_DESCEND, descend_time)


func _update_descend(delta: float) -> void:
	_brake(delta, 1400.0)
	var player := _player_node()
	if player == null or not _on_foot(player):
		_lane.clear()
		_bite_cooldown_left = randf_range(bite_cooldown.x, bite_cooldown.y) * 0.5
		_climb()
		return
	var t := _progress()
	_height = lerpf(soar_height, pass_height, t)
	_lane_from = global_position
	var locked := _state_time <= lane_lock_time
	if not locked:
		var wanted := (player.global_position - global_position).angle()
		_lane_dir = Vector2.from_angle(rotate_toward(_lane_dir.angle(), wanted, lane_turn_speed * delta))
	if absf(_lane_dir.x) > 0.1:
		_facing = signf(_lane_dir.x)
	_lane.show_lane(_lane_from, _lane_dir, pass_length, t, locked)
	if _state_time <= 0.0:
		_bitten = false
		_move_velocity = Vector2.ZERO
		NelvarOneShotSound.play(get_parent(), swoop_stream, global_position, -1.0, randf_range(1.05, 1.15), 0.0)
		_enter(State.PASS, pass_length / maxf(pass_speed, 1.0))


func _update_pass() -> void:
	_move_velocity = Vector2.ZERO
	_height = pass_height
	var before := global_position
	global_position = _lane_from + _lane_dir * pass_length * _progress()
	var player := _player_node()
	if not _bitten and player != null and _on_foot(player):
		var closest := Geometry2D.get_closest_point_to_segment(player.global_position, before, global_position)
		if closest.distance_to(player.global_position) < lane_width * 0.5 + NelvarPlayer.BODY_RADIUS:
			_bitten = true
			player.take_damage(bite_damage, global_position)
			NelvarOneShotSound.play(get_parent(), bite_stream, global_position, -1.0, randf_range(0.95, 1.05), 0.0)
			_kick(Vector2(0.2, -0.2))
	_lane.fade(_progress())
	if _state_time <= 0.0:
		_lane.clear()
		_attacks += 1
		_bite_cooldown_left = randf_range(bite_cooldown.x, bite_cooldown.y)
		_move_velocity = _lane_dir * pass_speed * 0.4
		_enter(State.PULL_UP, pull_up_time)


func _update_pull_up(delta: float) -> void:
	_brake(delta, 300.0)
	_height = lerpf(pass_height, pull_up_height, _progress())
	if _state_time <= 0.0:
		_enter(State.CHASE if _alerted else State.IDLE)


# --- resting ----------------------------------------------------------------------

## A firm spot `distances` (from, to) away from `around`, nearest to itself, or Vector2.INF.
func _rest_spot_near(around: Vector2, distances: Vector2) -> Vector2:
	var best := Vector2.INF
	var best_distance := INF
	var turn := randf() * TAU
	for ring in 3:
		var radius := lerpf(distances.x, distances.y, (ring + 0.5) / 3.0)
		for i in REST_DIRECTIONS:
			var spot := around + Vector2.from_angle(turn + TAU * i / REST_DIRECTIONS) * radius
			if not _firm(spot, 12.0):
				continue
			var distance := spot.distance_squared_to(global_position)
			if distance < best_distance:
				best_distance = distance
				best = spot
	return best


func _firm(point: Vector2, radius: float) -> bool:
	return ground == null or ground.is_firm_drop(point, radius)


func _perch_at(spot: Vector2) -> void:
	_rest_spot = spot
	_enter(State.PERCH, perch_time)


func _update_perch(delta: float) -> void:
	if not _alerted and _noticed():
		_wake()
		return
	_rise(soar_height if _alerted else idle_height, delta)
	_fly_toward(_rest_spot, fly_speed if _alerted else idle_speed * 1.5, delta)
	if global_position.distance_to(_rest_spot) < 8.0:
		if not _firm(_rest_spot, 12.0):
			# The floe drifted off, a splash came over: another time.
			_enter(State.CHASE if _alerted else State.IDLE)
			return
		_move_velocity = Vector2.ZERO
		_set_grounded(true)
		_land_from = _height
		_enter(State.LAND, land_time)
		return
	if _state_time <= 0.0:
		_enter(State.CHASE if _alerted else State.IDLE)


func _update_land(delta: float) -> void:
	_brake(delta, 2000.0)
	var t := _progress()
	_height = lerpf(_land_from, ground_lift(), 1.0 - (1.0 - t) * (1.0 - t))
	if _state_time > 0.0:
		return
	_height = ground_lift()
	for i in 6:
		_dust.emit(global_position + Vector2(randf_range(-14, 14), 0.0), Vector2(randf_range(-50, 50), randf_range(-30, -5)),
			Color(0.3, 0.25, 0.24, 0.7), randf_range(0.4, 0.7), 2, 20.0)
	_run_left = 0.0
	_stand_left = randf_range(stand_time.x, stand_time.y)
	_enter(State.REST, randf_range(rest_time.x, rest_time.y) if _alerted
		else randf_range(idle_rest_time.x, idle_rest_time.y))


func _update_rest(delta: float) -> void:
	if not _alerted and _noticed():
		_wake()
		return
	_height = ground_lift()
	var player := _player_node()
	var shy := player != null and player.global_position.distance_to(global_position) < shy_distance
	if shy and _run_left <= 0.0:
		var away := global_position - player.global_position
		_start_run(away.normalized() if away.length_squared() > 0.01 else Vector2.RIGHT)
	if _run_left > 0.0:
		_run_left -= delta
		var ahead := global_position + _run_dir * 20.0
		if not _firm(ahead, 12.0) or test_move(global_transform, _run_dir * 12.0):
			var turned := _turn_run(_run_dir)
			if turned == Vector2.ZERO:
				_run_left = 0.0
			else:
				_run_dir = turned
		if absf(_run_dir.x) > 0.1:
			_facing = signf(_run_dir.x)
		_move_velocity = _run_dir * run_speed if _run_left > 0.0 else Vector2.ZERO
		if _run_left <= 0.0:
			_stand_left = randf_range(stand_time.x, stand_time.y)
	else:
		_move_velocity = Vector2.ZERO
		_stand_left -= delta
		if _stand_left <= 0.0:
			_start_run(Vector2.from_angle(randf() * TAU))
	if _state_time <= 0.0:
		_take_off(false)


func _start_run(way: Vector2) -> void:
	_run_dir = way
	_run_left = randf_range(run_time.x, run_time.y)


## A way on from `way` that stays on firm ground, or ZERO.
func _turn_run(way: Vector2) -> Vector2:
	for turn in RUN_TURNS:
		var candidate := way.rotated(turn * _side)
		if _firm(global_position + candidate * 20.0, 12.0) and not test_move(global_transform, candidate * 12.0):
			return candidate
	return Vector2.ZERO


## Up into the air: with a run-up, or (`quick`: out of the lava, bitten) at once.
func _take_off(quick: bool) -> void:
	_quick_takeoff = quick
	_move_velocity = (_run_dir if _state == State.REST else Vector2.RIGHT * _facing) * (0.0 if quick else run_speed * 0.6)
	_kick(Vector2(0.2, -0.2))
	if quick:
		_set_grounded(false)
		_move_velocity = Vector2.from_angle(randf() * TAU) * fly_speed * 0.5
	_enter(State.TAKEOFF, takeoff_time)


func _update_takeoff(delta: float) -> void:
	var elapsed := _state_length - _state_time
	if _grounded and elapsed >= takeoff_ground:
		_set_grounded(false)
	if _grounded:
		_brake(delta, 200.0)
	else:
		_brake(delta, 400.0)
	var target := soar_height if _alerted else idle_height
	var t := _progress()
	_height = lerpf(ground_lift(), target, t * t) if not _quick_takeoff else move_toward(_height, target, 220.0 * delta)
	if _state_time <= 0.0:
		_quick_takeoff = false
		_enter(State.CHASE if _alerted else State.IDLE)
		if not _alerted:
			_home = global_position


func _set_grounded(on: bool) -> void:
	_grounded = on
	collision_mask = (LAYER_WORLD | NelvarGround.EDGE_LAYER) if on else 0


func _tumble() -> void:
	if _state == State.STOOP:
		_cancel_stoop()
		_grab_cooldown_left = randf_range(grab_cooldown.x, grab_cooldown.y)
	elif _state == State.ROCK:
		_cancel_rock()
	else:
		_lane.clear()
		_bite_cooldown_left = randf_range(bite_cooldown.x, bite_cooldown.y)
	_move_velocity = Vector2.ZERO
	_spin_speed = tumble_spin * (1.0 if _knockback_velocity.x >= 0.0 else -1.0)
	_kick(Vector2(0.25, -0.25))
	NelvarOneShotSound.play(get_parent(), cry_stream, global_position, -3.0, randf_range(1.2, 1.3), 0.0)
	_enter(State.TUMBLE, tumble_time)


## Where carrying a player at `from` along `way` ends on firm ground the whole way: the
## way first, then turned off it, then (none of them firm) the spot itself if it is firm.
## Vector2.INF: no grab here.
func _plan_carry(from: Vector2, way: Vector2) -> Vector2:
	var dir := way.normalized() if way.length_squared() > 0.01 else Vector2.RIGHT * _facing
	for turn in CARRY_TURNS:
		var end := from + dir.rotated(turn * _side) * carry_distance
		if _firm_way(from, end):
			return end
	return from if _firm(from, NelvarPlayer.BODY_RADIUS) else Vector2.INF


func _firm_way(from: Vector2, to: Vector2) -> bool:
	if ground == null:
		return true
	var length := from.distance_to(to)
	var steps := maxi(1, ceili(length / PATH_STEP))
	for i in steps + 1:
		if not ground.is_firm_drop(from.lerp(to, float(i) / steps), NelvarPlayer.BODY_RADIUS):
			return false
	return true


## Off the Enemies layer while hidden (hits come from physics signals: deferred).
func _sync_layers() -> void:
	var exposed := not is_hidden() and not is_dead()
	if exposed == _exposed:
		return
	_exposed = exposed
	set_deferred("collision_layer", LAYER_ENEMIES if exposed else 0)


func _place_collider() -> void:
	if _grounded:
		_circle_shape.radius = 12.0
		collision_shape.position = Vector2(0.0, -8.0)
	else:
		_circle_shape.radius = 14.0
		collision_shape.position = _offset + Vector2(0.0, -_height)


# --- look -----------------------------------------------------------------------

func _update_look(delta: float) -> void:
	_spring(delta, 160.0, 11.0)
	# flap_rate is beats of the old four-frame cycle a second: the wingbeat keeps its pace.
	var beat := int((_anim_time + _phase) * flap_rate * FLAPS.size() / 4.0) % FLAPS.size()
	var pose := Pose.GLIDE
	var bob := 0.0
	var span := 1.0
	match _state:
		State.IDLE, State.CHASE, State.CIRCLE, State.PERCH:
			# Mostly gliding, banking now one way now the other, a few beats now and then.
			var glide := fmod(_anim_time + _phase, 2.4) > 1.1
			if glide:
				pose = GLIDES[int((_anim_time + _phase) * GLIDE_RATE) % GLIDES.size()]
			else:
				pose = FLAPS[beat]
				bob = FLAP_HEAVE[beat]
			bob += sin((_anim_time + _phase) * 2.0)
			if absf(_move_velocity.x) > 20.0:
				_facing = signf(_move_velocity.x)
		State.CLIMB, State.PULL_UP, State.MISS:
			pose = FLAPS[beat]
			bob = FLAP_HEAVE[beat]
		State.ROCK:
			# Hanging: quick beats on the spot.
			var quick := int((_anim_time + _phase) * flap_rate * 1.5 * FLAPS.size() / 4.0) % FLAPS.size()
			pose = FLAPS[quick]
			bob = FLAP_HEAVE[quick]
			if absf(_move_velocity.x) > 20.0:
				_facing = signf(_move_velocity.x)
		State.STOOP, State.SWOOP:
			pose = Pose.STOOP
			span = 0.75
		State.CARRY:
			var heavy := int(_anim_time * flap_rate * 1.4 * CARRIES.size() / 2.0) % CARRIES.size()
			pose = CARRIES[heavy]
		State.PASS_DESCEND, State.PASS:
			pose = Pose.PASS
		State.TUMBLE:
			pose = Pose.TUMBLE
		State.LAND:
			pose = Pose.LAND
			span = 0.6
		State.TAKEOFF:
			pose = Pose.TAKEOFF if not _grounded or _quick_takeoff else Pose.RUN_0
			span = 0.6
		State.REST:
			span = 0.35
			if _run_left > 0.0:
				pose = [Pose.RUN_0, Pose.RUN_1][int(_anim_time * 10.0) % 2]
			else:
				pose = Pose.PECK if fmod(_anim_time + _phase, 1.0) < 0.35 else Pose.STAND
	if _hold_left > 0.0:
		pose = Pose.TUMBLE if not _grounded else Pose.STAND
		span = 0.8 if not _grounded else 0.35
	_turn(delta)
	_set_pose(pose)
	if _state == State.TUMBLE:
		_spin += _spin_speed * delta
		_spin_speed = move_toward(_spin_speed, 0.0, tumble_spin * delta)
	else:
		_spin = move_toward(_spin, roundf(_spin / TAU) * TAU, 20.0 * delta)
	var shake := 0.0
	if _state == State.STOOP and _state_time <= aim_lock_time:
		shake = 1.0 if int(_anim_time * 30.0) % 2 == 0 else -1.0
	visual.position = (_offset + Vector2(shake * pixel_size, -_height + bob * pixel_size)).round()
	visual.rotation = _spin
	visual.scale = Vector2(_facing, 1.0) * (Vector2.ONE + _pulse) * _appear
	var stoop := 0.0
	if _state == State.STOOP:
		stoop = _progress()
	elif _state == State.SWOOP:
		stoop = 1.0
	shadow_mark.show_shadow(_height if not _grounded or _state != State.REST else 0.0, span * _appear, stoop,
		_state == State.STOOP, _locked, _progress() if _state == State.STOOP else 0.0, _heading)


## Turns to the way it goes: the dive in the stoop, the lane in the pass, the way it
## carries, the run on the ground; else the way the body moves.
func _turn(delta: float) -> void:
	var at := global_position + _offset
	var way := Vector2.ZERO
	match _state:
		State.STOOP:
			way = -_offset if _offset.length_squared() > 16.0 else Vector2.ZERO
		State.SWOOP:
			way = -_swoop_from
		State.PASS_DESCEND, State.PASS:
			way = _lane_dir
		State.CARRY:
			way = _carry_end - _carry_from
		State.REST:
			way = _run_dir if _run_left > 0.0 else Vector2.ZERO
		_:
			if _last_body != Vector2.INF and at.distance_to(_last_body) > 30.0 * delta:
				way = at - _last_body
	_last_body = at
	if way.length_squared() > 0.0001:
		_heading = rotate_toward(_heading, NelvarPterodactylArt.heading_of(way), TURN_RATE * delta)


## Every look (NelvarEnemy).
func ask_looks() -> void:
	for pose: Pose in Pose.values():
		for direction in NelvarPterodactylArt.DIRECTIONS:
			NelvarPterodactylArt.body(self, pose, direction)


func _set_pose(pose: Pose) -> void:
	var direction := NelvarPterodactylArt.direction_of(_heading, _facing)
	if pose == _pose and direction == _direction:
		return
	_pose = pose
	_direction = direction
	body.texture = NelvarPterodactylArt.body(self, pose, direction)


func _update_sounds(delta: float) -> void:
	var flapping := _state in [State.CLIMB, State.CARRY, State.MISS, State.PULL_UP, State.TAKEOFF] \
		or (_pose in FLAPS and not _grounded)
	_flap_sound_left -= delta
	if flapping and _flap_sound_left <= 0.0 and not (_state == State.TAKEOFF and _grounded):
		_flap_sound_left = 0.45 if _state == State.CARRY else 0.6
		NelvarOneShotSound.play(get_parent(), flap_stream, global_position + _offset,
			-2.0 if _state == State.CARRY else -7.0, randf_range(0.9, 1.05), 0.0)
	if _state == State.CIRCLE:
		_cry_left -= delta
		if _cry_left <= 0.0:
			_cry_left = randf_range(cry_gap.x, cry_gap.y)
			NelvarOneShotSound.play(get_parent(), cry_stream, global_position, -10.0, randf_range(0.95, 1.05), 0.0)
	if _state == State.REST and _run_left > 0.0:
		_step_left -= delta
		if _step_left <= 0.0:
			_step_left = 0.13
			NelvarOneShotSound.play(get_parent(), step_stream, global_position, -12.0, randf_range(0.9, 1.1), 0.0)


func _break_off() -> void:
	_drop()
	_lane.clear()
	if _state == State.ROCK:
		_cancel_rock()
		_enter(State.CHASE)
	_locked = false


# It falls, tumbling, and crumbles to ash on the ground; over the lava, into it in sparks.
func _on_death() -> void:
	_clear_rock_shadow()
	_move_velocity = Vector2.ZERO
	_offset = Vector2.ZERO
	_set_pose(Pose.DEATH)
	shadow_mark.show_shadow(0.0, 0.4, 0.0, false, false, 0.0, _heading)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(visual, "position:y", -ground_lift() * 0.6, death_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(visual, "rotation", visual.rotation + 2.4 * _facing, death_duration)
	tween.tween_property(shadow_mark, "modulate:a", 0.0, death_duration)
	tween.chain().tween_callback(_crumble)


func _crumble() -> void:
	var in_lava := ground != null and ground.swim_depth(global_position) > 0.0
	var colors := [ash_color, bone_color, bone_shade, bone_color] if not in_lava \
		else [Color("ffb347"), Color("ffe08a"), Color("ff6a2a"), ash_color]
	for i in 22:
		var out := Vector2.from_angle(randf() * TAU)
		_dust.emit(global_position + out * randf_range(2.0, 18.0) + Vector2(0.0, -10.0),
			out * randf_range(30.0, 100.0) + Vector2(0.0, -30.0), colors[i % colors.size()],
			randf_range(0.6, 1.1), 1 + i % 2, 25.0 if not in_lava else -60.0)
	visual.visible = false
	if _leave_behind(_dust):
		_dust.release()
	queue_free()
