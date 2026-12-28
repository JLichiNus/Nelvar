class_name NelvarRhinoBeetle
extends NelvarMiniBoss
## Жук-носорог: the thicket's mini-boss (GDD §4.17, ENEMIES.md «Мини-боссы»). A great
## beetle, a quarter of the screen tall, slower than a walking player but vicious: it presses
## in close and attacks almost without a pause. Armoured in front: a hit from its front arc
## (armor_arc) passes at armor_scale, with a click of chitin and white sparks off its
## pronotum. It turns (turn_rate) slower than a player circling it at a run: that player sees its side.
##
## 1. In its lair (LAIR) it digs at the roots of its giant, moves on to another root and
##    digs again; it is heard off the screen (DigSound). The player near and in sight, a
##    hit begins the fight (NelvarMiniBoss). A squashed ant does not call it.
## 2. In the fight (FIGHT) it keeps keep_range and picks, in this order: the ram (the player
##    close in front), the clods back (the player behind it too long), the flight (phase 2,
##    the player far), the toss (the player at range in front). attack_gap between two.
## 3. Toss (DIG → TOSS). Its horn goes into the ground; where pebbles will fall shows on the
##    floor (NelvarRhinoClod), following the player and locking aim_lock_time before the
##    toss; a row across the line to the player (3, phase 2: 5). An acorn lying by its horn is
##    tossed instead, one, bigger.
## 4. Ram (BACKSTEP → RAM → RECOVER / STUCK). It steps back with a strip on the floor
##    (NelvarRamMark), locks it, dashes ram_distance; it hurts the player on the strip once and
##    stops at them (no push). Into a trunk: its horn sticks (STUCK).
## 5. Clods back (KICK_WINDUP → KICK). A cone behind it (NelvarKickMark), then a fan of earth.
## 6. Tilt (only when `flippable`; off on the map: it cannot be turned over): pushes and
##    compression into its side tilt it (`tilt`, decaying after a while); a full tilt throws
##    it on its back (FLIPPED): no armour, hits ×flipped_scale, then it rolls back (ROLL) and
##    is steady a while. Not flippable, a push from any side breaks off what it begins.
## 7. Phase 2 (half its health): ROAR, then faster, five pebbles, and the flight
##    (TAKEOFF → FLIGHT → LANDED) onto a marked circle (NelvarLandingMark). In the air it has
##    no armour; compression or a wave drops it (onto its back if `flippable`, else its feet).
## 8. Cannot reach the player for unreachable_time (any phase): it flies to them, no blow.
##
## Its body collides with the trunks (a circle); hits land on its capsule (NelvarEnemyHurtbox).
## On the map: NelvarThicketMain puts it in its lair and gives it `falling`, `puffballs` and
## the lair's spots.

const DUST_SCRIPT := preload("res://enemies/runner/runner_dust.gd")
## Art canvas in texels; PIVOT is the body's ground middle on it, at the Visual's origin.
const CANVAS := Vector2i(96, 96)
const PIVOT := Vector2(48.0, 54.0)
const DIRECTIONS := 16
const STEER_ANGLES: Array[float] = [0.0, 0.4, -0.4, 0.8, -0.8, 1.3, -1.3, 1.9, -1.9]
## The hurtbox's middle over the ground point (the body is drawn up off its feet).
const HURTBOX_LIFT := 18.0
## The walk: WALK_FRAMES poses (OPEN_* in the second phase), WALK_FPS a second.
const WALK_FRAMES := 6
const WALK_FPS := 8.0
## Standing it breathes: IDLE_0..2 and back (OPEN_IDLE_* in the second phase).
const BREATH: Array[int] = [0, 1, 2, 1]
const BREATH_FPS := 2.6
## How fast the drawn way follows the way it looks (radians a second): through every one of
## the DIRECTIONS on the way, never snapping across several.
const SHOWN_TURN_RATE := 13.0

enum State { LAIR, FIGHT, DIG, TOSS, BACKSTEP, RAM, RECOVER, STUCK, KICK_WINDUP, KICK, ROAR,
	TAKEOFF, FLIGHT, LANDED, FLIPPED, ROLL }
enum Pose { WALK_0, WALK_1, WALK_2, WALK_3, WALK_4, WALK_5, OPEN_0, OPEN_1, OPEN_2, OPEN_3,
	OPEN_4, OPEN_5, IDLE_0, IDLE_1, IDLE_2, OPEN_IDLE_0, OPEN_IDLE_1, OPEN_IDLE_2, DIG_0, DIG_1,
	TOSS, BACK, RAM, STUCK_0, STUCK_1, KICK_0, KICK_1, TILT_A, TILT_B, FLIPPED_0, FLIPPED_1, ROLL, ROAR, TAKEOFF, FLY_0, FLY_1,
	LANDED, DEATH }

@export_category("Body")
@export var body_radius: float = 46.0
## The capsule hits land on: its length along `facing` and its radius.
@export var hurtbox_length: float = 180.0
@export var hurtbox_radius: float = 44.0
## How far its horn reaches in front of the middle.
@export var horn_reach: float = 92.0
## A fall into water takes this share of its health; it climbs out on the nearest shore.
@export var water_share: float = 0.25

@export_category("Armor")
## Degrees either side of `facing` the armour covers, and what passes through it.
@export var armor_arc: float = 60.0
@export var armor_scale: float = 0.35
@export var flipped_scale: float = 1.5

@export_category("Movement")
@export var walk_speed: float = 220.0
@export var walk_speed_2: float = 280.0
@export var turn_rate: float = 2.0
@export var turn_rate_2: float = 2.33
@export var acceleration: float = 620.0
@export var keep_range := Vector2(110.0, 240.0)
## A step ahead must be this clear (its body's width) or it goes round.
@export var step_probe: float = 90.0
## No closer to the player in this long (and unhurt): it flies to them.
@export var unreachable_time: float = 9.0
@export var attack_gap: float = 0.3

@export_category("Toss")
@export var toss_range := Vector2(220.0, 520.0)
@export var toss_arc: float = 45.0
@export var toss_cooldown := Vector2(1.8, 2.7)
@export var dig_time: float = 1.35
@export var aim_lock_time: float = 0.45
@export var toss_flight: float = 1.2
@export var toss_height: float = 140.0
@export var toss_lead: float = 0.3
@export var pebble_spacing: float = 80.0
@export var pebbles: int = 5
@export var pebbles_2: int = 8
@export var pebble_radius: float = 28.0
@export var pebble_damage: float = 14.0
@export var acorn_reach: float = 90.0
@export var acorn_radius: float = 46.0
@export var acorn_damage: float = 18.0
@export var clod_enemy_damage: float = 17.0
@export var toss_hold: float = 0.75

@export_category("Ram")
@export var ram_range: float = 170.0
@export var ram_arc: float = 35.0
@export var ram_cooldown: float = 1.5
@export var backstep_time: float = 0.53
@export var backstep_distance: float = 20.0
@export var ram_lock_time: float = 0.23
@export var ram_distance: float = 220.0
@export var ram_speed: float = 633.0
@export var ram_length: float = 240.0
@export var ram_width: float = 100.0
## The strip stops this short of a trunk.
@export var ram_gap: float = 6.0
@export var ram_damage: float = 30.0
@export var ram_enemy_damage: float = 26.0
@export var ram_enemy_push: float = 420.0
@export var recover_time: float = 0.53
@export var stuck_time: float = 2.25

@export_category("Kick")
## The player's angle off `facing` counted as behind (degrees), how near, how long.
@export var behind_angle: float = 130.0
@export var kick_reach: float = 170.0
@export var kick_delay: float = 0.53
## Degrees inside behind_angle a player already behind still counts as behind (it turns).
@export var behind_hold: float = 30.0
@export var kick_cooldown: float = 1.8
@export var kick_windup: float = 0.9
@export var kick_lock_time: float = 0.3
@export var kick_radius: float = 180.0
@export var kick_half_angle: float = 35.0
@export var kick_damage: float = 12.0
@export var kick_enemy_damage: float = 9.0

@export_category("Tilt")
## Pushes, compression and acorns can tilt it and throw it on its back; off, they cannot,
## and dropped out of the air it lands on its feet.
@export var flippable: bool = false
## A push from its side (strength of a first-level wave) tilts it this much; compression
## from the side flips it at once (tilt_full).
@export var tilt_per_wave: float = 70.0
@export var wave_force: float = 550.0
@export var tilt_full: float = 100.0
@export var tilt_rest: float = 3.0
@export var tilt_decay: float = 10.0
@export var acorn_tilt: float = 40.0
## Degrees off `facing` that count as its side.
@export var side_arc := Vector2(50.0, 130.0)
@export var flipped_time: float = 3.0
@export var roll_time: float = 0.9
@export var steady_time: float = 6.0

@export_category("Flight")
@export var flight_range := Vector2(250.0, 650.0)
@export var flight_cooldown := Vector2(5.25, 7.5)
## Since the last flight, before it flies after a player it cannot walk to.
@export var flight_retry: float = 2.25
@export var takeoff_time: float = 0.75
@export var flight_time_max: float = 1.8
@export var flight_speed: float = 500.0
@export var flight_height: float = 90.0
@export var landing_radius: float = 100.0
@export var landing_follow: float = 173.0
@export var landing_lock_time: float = 0.75
@export var landing_damage: float = 26.0
@export var landing_enemy_damage: float = 26.0
@export var landing_push: float = 380.0
@export var landed_time: float = 0.9
## Dropped from the air onto its back: what the fall takes of its health.
@export var drop_damage: float = 100.0
@export var roar_time: float = 1.8

@export_category("Lair")
## Digs this long at a root, then walks to another one.
@export var lair_dig := Vector2(7.5, 13.5)
@export var lair_walk_speed: float = 27.0

@export_category("Visual")
@export_range(1, 8, 1) var pixel_size: int = 3
@export var outline_color := Color("120d0a")
@export var elytra_dark := Color(0.43, 0.34, 0.15)
@export var elytra_color := Color8(181, 154, 82)
@export var elytra_light := Color(0.86, 0.78, 0.5)
@export var elytra_spot := Color(0.27, 0.2, 0.1)
@export var armor_dark := Color(0.06, 0.05, 0.06)
@export var armor_color := Color8(29, 26, 28)
@export var armor_shine := Color8(140, 155, 176)
@export var horn_tip := Color(0.48, 0.36, 0.26)
@export var belly_dark := Color(0.48, 0.27, 0.15)
@export var belly_color := Color8(196, 122, 74)
@export var wing_color := Color(0.72, 0.58, 0.42, 0.62)
@export var leg_color := Color(0.1, 0.08, 0.08)
@export var eye_color := Color(0.25, 0.05, 0.04)
@export var shadow_color := Color(0.0, 0.0, 0.0, 0.32)
@export var dirt_color := Color(0.38, 0.28, 0.18)
@export var dirt_light := Color(0.55, 0.42, 0.28)
@export var spark_color := Color(1.0, 1.0, 0.95)
@export var star_color := Color(1.0, 0.9, 0.5)
@export var mark_color := Color(1.0, 0.94, 0.78, 0.9)
@export var mark_lock_color := Color(1.0, 1.0, 1.0, 1.0)
@export var mark_dark := Color(0.08, 0.05, 0.02, 0.75)

@export_category("Sound")
@export var step_stream: AudioStream
@export var clack_stream: AudioStream
@export var dig_stream: AudioStream
@export var toss_stream: AudioStream
@export var pebble_stream: AudioStream
@export var acorn_stream: AudioStream
@export var scrape_stream: AudioStream
@export var ram_stream: AudioStream
@export var thunk_stream: AudioStream
@export var creak_stream: AudioStream
@export var flip_stream: AudioStream
@export var flail_stream: AudioStream
@export var roll_stream: AudioStream
@export var roar_stream: AudioStream
@export var buzz_stream: AudioStream
@export var land_stream: AudioStream
@export var step_gap: float = 0.5
## The camera shakes with its steps while the player is this near.
@export var shake_range: float = 300.0

## The map's (null in a test or from the console): acorns to toss, puffballs to burst.
var falling: NelvarFalling
var puffballs: NelvarPuffballs
## Where it digs in its lair (the roots of its giant), and the way to the trunk from each;
## empty: it digs where it stands.
var lair_spots := PackedVector2Array()
var lair_faces := PackedVector2Array()

var _state := State.LAIR
var _state_time := 0.0
## The way it looks, radians (screen: 0 right, PI/2 down).
var _facing := PI * 0.5
## The way it is drawn looking: follows _facing at SHOWN_TURN_RATE.
var _shown_facing := PI * 0.5
var _move_velocity := Vector2.ZERO
var _side := 1.0
var _toss_cooldown_left := 0.0
var _ram_cooldown_left := 0.0
var _kick_cooldown_left := 0.0
var _flight_cooldown_left := 0.0
var _gap_left := 0.0
var _since_flight := 100.0
var _behind_time := 0.0
## The dead end: the nearest it has come to the player lately, and how long since.
var _best_distance := INF
var _no_reach_time := 0.0
var _blocked_time := 0.0
## Tilt, 0..tilt_full, the side it leans to (1: its right side down), time since the last push.
var tilt := 0.0
var _tilt_side := 1.0
var _tilt_idle := 0.0
var _steady_left := 0.0
var _roar_pending := false
## The toss: its clods, whether the acorn is in them.
var _clods: Array[NelvarRhinoClod] = []
var _tossing_acorn := false
## The ram: its way, where it began, whether it hit the player, enemies it hit.
var _ram_dir := Vector2.RIGHT
var _ram_from := Vector2.ZERO
var _ram_room := 0.0
var _ram_struck := {}
var _ram_hit_player := false
var _ram_locked := false
## The kick's way.
var _kick_dir := Vector2.LEFT
var _kick_locked := false
## The flight: where from, where it lands, how long, whether it strikes, its height now.
var _flight_from := Vector2.ZERO
var _land_at := Vector2.ZERO
var _flight_time := 1.0
var _flight_attack := true
var _height := 0.0
## The lair: walking to the next spot, which.
var _lair_walking := false
var _lair_spot := 0
var _step_left := 0.0
var _anim_time := 0.0
var _phase_offset := 0.0
var _pose := -1
var _painted := -1
var _look: NelvarRhinoBeetleArt.Look
var _dust: NelvarRunnerDust
var _ram_mark: NelvarRamMark
var _kick_mark: NelvarKickMark
var _landing_mark: NelvarLandingMark
var _hurtbox: NelvarEnemyHurtbox
var _hurt_shape: CollisionShape2D
var _stars: Stars

@onready var shadow_sprite: Sprite2D = $Shadow/Sprite
@onready var body: Sprite2D = $Visual/Body
@onready var dig_sound: AudioStreamPlayer2D = $DigSound
@onready var buzz_sound: AudioStreamPlayer2D = $BuzzSound


## Stars circling over it while it lies on its back.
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
		for i in 4:
			var a := _age * 4.0 + TAU * i / 4.0
			var at := (Vector2(cos(a) * 34.0, sin(a) * 9.0) / texel).floor() * texel
			for offset: Vector2 in [Vector2.ZERO, Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
				var tint := color if offset == Vector2.ZERO else Color(color, 0.7)
				draw_rect(Rect2(at + offset * texel + Vector2(0, texel), Vector2.ONE * texel), dark)
				draw_rect(Rect2(at + offset * texel, Vector2.ONE * texel), tint)


func _ready() -> void:
	super()
	_side = 1.0 if randf() < 0.5 else -1.0
	_phase_offset = randf() * TAU
	if not lair_faces.is_empty():
		_facing = lair_faces[0].angle()
	_shown_facing = _facing
	_look = NelvarRhinoBeetleArt.look_of(self)
	body.scale = Vector2.ONE * pixel_size
	body.offset = Vector2(CANVAS) * 0.5 - PIVOT
	shadow_sprite.texture = NelvarEnemyArt.texture("rhino_shadow|%s" % shadow_color,
		NelvarEnemyArt.shadow.bind(Vector2(24.0, 14.0), shadow_color))
	shadow_sprite.scale = Vector2.ONE * pixel_size
	dig_sound.stream = dig_stream
	buzz_sound.stream = buzz_stream
	_hurtbox = NelvarEnemyHurtbox.new()
	_hurtbox.name = "Hurtbox"
	_hurtbox.enemy = self
	_hurt_shape = CollisionShape2D.new()
	var capsule := CapsuleShape2D.new()
	capsule.radius = hurtbox_radius
	capsule.height = hurtbox_length
	_hurt_shape.shape = capsule
	_hurtbox.add_child(_hurt_shape)
	add_child(_hurtbox)
	(collision_shape.shape as CircleShape2D).radius = body_radius
	_ram_mark = NelvarRamMark.new()
	_ram_mark.setup(self)
	_ram_mark.width = ram_width
	add_child(_ram_mark)
	_kick_mark = NelvarKickMark.new()
	_kick_mark.setup(self)
	_kick_mark.radius = kick_radius
	_kick_mark.half_angle = deg_to_rad(kick_half_angle)
	add_child(_kick_mark)
	_landing_mark = NelvarLandingMark.new()
	_landing_mark.setup(self)
	_landing_mark.radius = landing_radius
	add_child(_landing_mark)
	_dust = DUST_SCRIPT.new()
	add_child(_dust)
	_stars = Stars.new()
	_stars.color = star_color
	_stars.dark = mark_dark
	_stars.position = Vector2(0.0, -30.0 * pixel_size * 0.5)
	visual.add_child(_stars)
	_toss_cooldown_left = randf_range(1.2, 2.4)
	_enter(State.LAIR, randf_range(lair_dig.x, lair_dig.y))
	NelvarRhinoBeetleArt.warm(_look)
	_place_hurtbox()
	_update_look(0.0)


## Back in a tree (a preview's map made the one played): the art warms on.
func _enter_tree() -> void:
	if is_node_ready():
		NelvarRhinoBeetleArt.warm(_look)


func warm_art() -> void:
	NelvarRhinoBeetleArt.warm(NelvarRhinoBeetleArt.look_of(self))


func is_warming() -> bool:
	return NelvarRhinoBeetleArt.is_warming()


func stop_warming() -> void:
	NelvarRhinoBeetleArt.stop_warming()


func _exit_tree() -> void:
	stop_warming()


func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_update_boss(delta)
	_toss_cooldown_left -= delta
	_ram_cooldown_left -= delta
	_kick_cooldown_left -= delta
	_flight_cooldown_left -= delta
	_gap_left -= delta
	_steady_left -= delta
	_since_flight += delta
	_update_tilt(delta)
	if _hold_left > 0.0:
		_move_velocity = Vector2.ZERO
		_count_hold(delta)
		# On its back the time counts from the release.
		if _state == State.FLIPPED:
			_state_time = flipped_time
	else:
		_state_time -= delta
		match _state:
			State.LAIR:
				_update_lair(delta)
			State.FIGHT:
				_update_fight(delta)
			State.DIG:
				_update_dig(delta)
			State.TOSS, State.RECOVER, State.KICK, State.LANDED:
				_brake(delta)
				if _state_time <= 0.0:
					_back_to_fight()
			State.BACKSTEP:
				_update_backstep(delta)
			State.RAM:
				_update_ram(delta)
				return
			State.STUCK:
				_move_velocity = Vector2.ZERO
				if int(_state_time * 8.0) != int((_state_time + delta) * 8.0):
					_bark()
				if _state_time <= 0.0:
					_back_to_fight()
			State.KICK_WINDUP:
				_update_kick_windup(delta)
			State.ROAR:
				_brake(delta)
				if _state_time <= 0.0:
					_fade_out(buzz_sound, 0.3)
					_back_to_fight()
			State.TAKEOFF:
				_update_takeoff(delta)
			State.FLIGHT:
				_update_flight(delta)
				return
			State.FLIPPED:
				_move_velocity = Vector2.ZERO
				if _state_time <= 0.0:
					_enter(State.ROLL, roll_time)
					NelvarOneShotSound.play(get_parent(), roll_stream, global_position, -2.0, 1.0, 0.0)
					_dirt(global_position, 10, 70.0)
			State.ROLL:
				_move_velocity = Vector2.ZERO
				if _state_time <= 0.0:
					_stand_up()
	velocity = _move_velocity + _knockback_velocity
	move_and_slide()
	_settle_knockback(delta)
	_place_hurtbox()


func _process(delta: float) -> void:
	if is_dead():
		return
	_anim_time += delta
	_update_look(delta)
	_update_steps(delta)


# --- what it is --------------------------------------------------------------------

## The way it looks.
func facing() -> Vector2:
	return Vector2.from_angle(_facing)


## Where its horn is.
func horn_point() -> Vector2:
	return global_position + facing() * horn_reach


func state() -> State:
	return _state


func is_flipped() -> bool:
	return _state == State.FLIPPED or _state == State.ROLL


## In the air: the hazards on the ground do not reach it.
func is_airborne() -> bool:
	return _state == State.FLIGHT


## Its elytra are open (taking off, flying): no armour.
func _armorless() -> bool:
	return _state == State.TAKEOFF or _state == State.FLIGHT or is_flipped()


## The point lies in its armoured front arc.
func in_front(point: Vector2) -> bool:
	var to := point - global_position
	if to.length_squared() < 1.0:
		return true
	return absf(facing().angle_to(to)) <= deg_to_rad(armor_arc)


## A hit from `from` is taken by the armour (the LMB shot stops on it, as on a wall).
func guards_from(from: Vector2) -> bool:
	return from.is_finite() and not _armorless() and not is_dead() and in_front(from)


## Not caught by a web: it tears through.
func can_be_snared() -> bool:
	return false


## The clods it is aiming or the last it tossed (tests).
func clods() -> Array[NelvarRhinoClod]:
	return _clods


func ram_mark() -> NelvarRamMark:
	return _ram_mark


func kick_mark() -> NelvarKickMark:
	return _kick_mark


func landing_mark() -> NelvarLandingMark:
	return _landing_mark


func landing_point() -> Vector2:
	return _land_at


func _walk_speed() -> float:
	return walk_speed_2 if phase >= 1 else walk_speed


func _turn_rate() -> float:
	return turn_rate_2 if phase >= 1 else turn_rate


## 0 in front, 1 at its side, 2 behind (side_arc), for a point.
func _quarter(point: Vector2) -> int:
	var to := point - global_position
	if to.length_squared() < 1.0:
		return 0
	var off := rad_to_deg(absf(facing().angle_to(to)))
	if off < side_arc.x:
		return 0
	return 1 if off <= side_arc.y else 2


## 1 when `point` is on its left (a push from there tips it to its right), else -1.
func _tip_from(point: Vector2) -> float:
	var to := point - global_position
	return 1.0 if facing().cross(to) < 0.0 else -1.0


# --- what attacks do to it -----------------------------------------------------------

func _absorb(amount: float, from: Vector2) -> float:
	if is_flipped():
		return amount * flipped_scale
	if _armorless():
		return amount
	var at := from
	# A blow with no point (the Devourer's claws) comes from the player beside it;
	# compression and a fall come from every side.
	if not at.is_finite() and _hold_left <= 0.0 and _player_alive() \
			and _player.global_position.distance_to(global_position) < hurtbox_length:
		at = _player.global_position
	if at.is_finite() and in_front(at):
		_clack(at)
		return amount * armor_scale
	return amount


func _on_boss_hurt() -> void:
	_kick(Vector2(0.03, -0.03))
	_no_reach_time = 0.0
	_best_distance = INF


## A push: from the side it tilts it, from the front or behind it breaks off what it
## began; in the air it drops it.
func apply_knockback(force: Vector2) -> void:
	if is_dead():
		return
	if force.length() > 1.0:
		_pushed(global_position - force.normalized() * 80.0, force.length())
	super(force)


## The Air Wanderer's wave: as a push, but from the front or behind it breaks off nothing.
func wind_push(force: Vector2) -> void:
	if is_dead():
		return
	if force.length() > 1.0:
		_pushed(global_position - force.normalized() * 80.0, force.length(), false)
	super(force)


func _pushed(from: Vector2, strength: float, disrupts := true) -> void:
	begin_fight()
	if _state == State.TAKEOFF or _state == State.FLIGHT:
		_knock_down()
		return
	if is_flipped() or _state == State.LAIR:
		return
	if flippable and _quarter(from) == 1:
		_add_tilt(minf(tilt_per_wave * strength / maxf(wave_force, 1.0), tilt_per_wave), _tip_from(from))
	elif disrupts:
		_disrupt()


## Compression: from the side it throws it on its back, from the front or behind it holds
## it and breaks off what it began; in the air it drops it. On its back it holds it there.
func _on_hold() -> void:
	begin_fight()
	if _state == State.TAKEOFF or _state == State.FLIGHT:
		_knock_down()
		return
	if is_flipped():
		return
	var from := _hold_from()
	var side := flippable and _quarter(from) == 1
	if side and _steady_left <= 0.0:
		_tilt_side = _tip_from(from)
		_flip()
		return
	if not side:
		_disrupt()
	_cancel_attack()
	if _state != State.ROAR:
		_back_to_fight()


## The Air Wanderer's compression: it drops it out of the air and from the side throws it on
## its back, but neither holds it nor breaks off anything else.
func wind_hold(_duration: float) -> void:
	if is_dead():
		return
	begin_fight()
	if _state == State.TAKEOFF or _state == State.FLIGHT:
		_knock_down()
		return
	var from := _hold_from()
	if flippable and _quarter(from) == 1 and not is_flipped() and _steady_left <= 0.0:
		_tilt_side = _tip_from(from)
		_flip()


## Where compression squeezes it from: the player.
func _hold_from() -> Vector2:
	return _player.global_position if _player_alive() else global_position + facing() * 100.0


## An acorn from the oaks struck it (NelvarFalling): from the side it tilts it.
func struck_from_above(center: Vector2) -> void:
	if is_dead() or not flippable or is_flipped() or _state == State.FLIGHT:
		return
	if _quarter(center) == 1:
		_add_tilt(acorn_tilt, _tip_from(center))


## Into the water (it is hardly ever pushed there): it loses water_share of its health and
## climbs out on the nearest shore. It never drowns.
func fall() -> void:
	if is_dead():
		return
	take_damage(max_health * water_share)
	if is_dead():
		return
	global_position = _nearest_shore(global_position)
	_knockback_velocity = Vector2.ZERO
	_cancel_attack()
	if _state != State.LAIR and not is_flipped():
		_back_to_fight()


func _nearest_shore(from: Vector2) -> Vector2:
	if ground == null:
		return from
	for ring in range(1, 40):
		for i in 16:
			var at := from + Vector2.from_angle(TAU * i / 16.0) * ring * 24.0
			if _fits_at(at):
				return at
	return from


## Its body can stand at the point: firm ground, no trunk.
func _fits_at(point: Vector2) -> bool:
	if ground != null:
		for i in 8:
			if not ground.is_walkable(point + Vector2.from_angle(TAU * i / 8.0) * body_radius * 0.7):
				return false
		if not ground.is_walkable(point):
			return false
	var query := PhysicsShapeQueryParameters2D.new()
	var circle := CircleShape2D.new()
	circle.radius = body_radius
	query.shape = circle
	query.transform = Transform2D(0.0, point)
	query.collision_mask = NelvarObstacle.WORLD_LAYER
	query.collide_with_areas = false
	return get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


# --- tilt and the back ---------------------------------------------------------------

func _add_tilt(amount: float, side: float) -> void:
	if _steady_left > 0.0 or amount <= 0.0:
		return
	tilt += amount
	_tilt_side = side
	_tilt_idle = 0.0
	NelvarOneShotSound.play(get_parent(), creak_stream, global_position, -4.0, lerpf(0.8, 1.3, tilt / tilt_full), 0.0)
	if tilt >= tilt_full - 0.001:
		_flip()


func _update_tilt(delta: float) -> void:
	_tilt_idle += delta
	if _tilt_idle > tilt_rest:
		tilt = maxf(tilt - tilt_decay * delta, 0.0)


## Onto its back: no armour, hits pass ×flipped_scale, it flails flipped_time.
func _flip() -> void:
	_cancel_attack()
	_fade_out(buzz_sound, 0.1)
	tilt = 0.0
	_enter(State.FLIPPED, flipped_time)
	_move_velocity = Vector2.ZERO
	_kick(Vector2(0.12, -0.12))
	NelvarOneShotSound.play(get_parent(), flip_stream, global_position, 0.0, 1.0, 0.0)
	NelvarOneShotSound.play(get_parent(), flail_stream, global_position, -6.0, 1.0, 0.0)
	_quake(6.0, 0.3)
	_dirt(global_position, 14, 90.0)


## Back on its feet, facing the player within 40°, steady a while.
func _stand_up() -> void:
	_steady_left = steady_time
	tilt = 0.0
	if _player_alive():
		_facing = (_player.global_position - global_position).angle() + deg_to_rad(randf_range(-40.0, 40.0))
	_back_to_fight()


## Dropped out of the air (compression, a wave): it falls where it is, onto its back
## (`flippable`) or onto its feet, a moment stunned (LANDED).
func _knock_down() -> void:
	var at := global_position if _fits_at(global_position) else _nearest_shore(global_position)
	global_position = at
	_height = 0.0
	_landing_mark.clear()
	_since_flight = 0.0
	_dirt(at, 16, 110.0)
	NelvarOneShotSound.play(get_parent(), land_stream, at, 0.0, 0.9, 0.0)
	take_damage(drop_damage)
	if is_dead():
		return
	if flippable:
		_flip()
		return
	_cancel_attack()
	_fade_out(buzz_sound, 0.1)
	_move_velocity = Vector2.ZERO
	_enter(State.LANDED, landed_time)
	_quake(6.0, 0.3)


# --- the lair ---------------------------------------------------------------------

## Digs at a root of its giant, then walks to another; quietly heard off the screen.
func _update_lair(delta: float) -> void:
	if _lair_walking:
		var to := lair_spots[_lair_spot] - global_position if not lair_spots.is_empty() else Vector2.ZERO
		if to.length() < 8.0:
			_lair_walking = false
			_enter(State.LAIR, randf_range(lair_dig.x, lair_dig.y))
			return
		_turn_toward(to.angle(), _turn_rate(), delta)
		if absf(angle_difference(_facing, to.angle())) < 0.5:
			_move_velocity = _move_velocity.move_toward(to.normalized() * lair_walk_speed, acceleration * delta)
		else:
			_brake(delta)
		return
	_brake(delta)
	if not lair_faces.is_empty():
		_turn_toward(lair_faces[_lair_spot].angle(), _turn_rate() * 0.5, delta)
	if not dig_sound.playing and dig_sound.stream != null:
		dig_sound.volume_db = -8.0
		dig_sound.play()
	if randf() < delta * 8.0:
		_dirt(horn_point(), 1, 50.0)
	if _state_time <= 0.0:
		if lair_spots.size() > 1:
			var next := randi_range(0, lair_spots.size() - 2)
			_lair_spot = next if next < _lair_spot else next + 1
			_lair_walking = true
		else:
			_enter(State.LAIR, randf_range(lair_dig.x, lair_dig.y))


func _on_fight_begun() -> void:
	_fade_out(dig_sound, 0.3)
	_lair_walking = false
	_gap_left = maxf(_gap_left, 0.6)
	_no_reach_time = 0.0
	_best_distance = INF
	if _state == State.LAIR:
		_enter(State.FIGHT)


# --- the fight --------------------------------------------------------------------

## Back to the fight after an attack; a phase that came meanwhile (on its back, in the air)
## roars now.
func _back_to_fight() -> void:
	_enter(State.FIGHT)
	_gap_left = maxf(_gap_left, attack_gap)
	if _roar_pending:
		_roar_pending = false
		_start_roar()


func _update_fight(delta: float) -> void:
	if not _player_alive():
		_brake(delta)
		return
	var player := _player as NelvarPlayer
	var to := _player.global_position - global_position
	var distance := to.length()
	var grounded := player == null or (not player.is_airborne() and not player.is_falling())
	_turn_toward(to.angle(), _turn_rate(), delta)
	var off := rad_to_deg(absf(facing().angle_to(to)))
	# Once behind, they stay behind a while as it turns (behind_hold): a player standing at
	# its back is kicked, not only one who circles.
	var behind := off > behind_angle or (_behind_time > 0.0 and off > behind_angle - behind_hold)
	_behind_time = _behind_time + delta if behind and distance < kick_reach and grounded else 0.0
	if _gap_left <= 0.0:
		if _ram_cooldown_left <= 0.0 and grounded and distance < ram_range and off < ram_arc:
			if _start_backstep():
				return
		if _kick_cooldown_left <= 0.0 and _behind_time >= kick_delay:
			_start_kick(to)
			return
		if phase >= 1 and _flight_cooldown_left <= 0.0 and distance >= flight_range.x and distance <= flight_range.y:
			_start_takeoff(true)
			return
		if _toss_cooldown_left <= 0.0 and distance >= toss_range.x and distance <= toss_range.y \
				and off <= toss_arc and (player == null or player.can_see(global_position)):
			_start_dig()
			return
	# It cannot get to them: in phase 2 it flies after them soon, otherwise after a long while.
	if distance > keep_range.y + 40.0:
		if distance < _best_distance - 30.0:
			_best_distance = distance
			_no_reach_time = 0.0
		else:
			_no_reach_time += delta
	else:
		_best_distance = INF
		_no_reach_time = 0.0
	if _no_reach_time >= unreachable_time or (phase >= 1 and _blocked_time > 1.0 and _since_flight >= flight_retry):
		_start_takeoff(phase >= 1)
		return
	if distance > keep_range.y:
		_walk(to / distance, _walk_speed(), delta)
	elif distance < keep_range.x * 0.75:
		_walk(-to / maxf(distance, 0.01), _walk_speed() * 0.5, delta, false)
	else:
		_brake(delta)
		_blocked_time = 0.0


func _walk(direction: Vector2, speed: float, delta: float, track := true) -> void:
	var way := _steer(direction)
	if track:
		_blocked_time = _blocked_time + delta if way == Vector2.ZERO else 0.0
	_move_velocity = _move_velocity.move_toward(way * speed, acceleration * delta)


## The first of STEER_ANGLES off `direction` with floor and no trunk a probe ahead; none: it
## stands (and tosses from where it is).
func _steer(direction: Vector2) -> Vector2:
	for angle in STEER_ANGLES:
		var candidate := direction.rotated(angle * _side)
		if _clear_step(candidate):
			return candidate
	return Vector2.ZERO


func _clear_step(direction: Vector2) -> bool:
	if ground != null:
		for k in [0.5, 1.0]:
			if not ground.is_walkable(global_position + direction * (body_radius + step_probe * k)):
				return false
	return not test_move(global_transform, direction * step_probe * 0.6)


func _enter(to: State, time: float = 0.0) -> void:
	_state = to
	_state_time = time


func _brake(delta: float) -> void:
	_move_velocity = _move_velocity.move_toward(Vector2.ZERO, acceleration * 2.0 * delta)


func _turn_toward(angle: float, rate: float, delta: float) -> void:
	_facing = rotate_toward(_facing, angle, rate * delta)


## A push or a hold from the front or behind: the dig, the step back and the kick's windup
## are lost, their marks go and their cooldowns start over.
func _disrupt() -> void:
	match _state:
		State.DIG:
			_toss_cooldown_left = randf_range(toss_cooldown.x, toss_cooldown.y)
		State.BACKSTEP:
			_ram_cooldown_left = ram_cooldown
		State.KICK_WINDUP:
			_kick_cooldown_left = kick_cooldown
		_:
			return
	_cancel_attack()
	_kick(Vector2(0.06, -0.06))
	_back_to_fight()


## The marks of what it began go (what flies already lands on its own).
func _cancel_attack() -> void:
	for clod in _clods:
		if is_instance_valid(clod) and not clod.is_flying():
			clod.queue_free()
	_clods.assign(_clods.filter(func(clod: Variant) -> bool: return is_instance_valid(clod) and (clod as NelvarRhinoClod).is_flying()))
	_ram_mark.clear()
	_kick_mark.clear()
	if _state != State.FLIGHT:
		_landing_mark.clear()
	_fade_out(dig_sound, 0.1)


# --- toss -------------------------------------------------------------------------

func _start_dig() -> void:
	_enter(State.DIG, dig_time)
	_move_velocity = Vector2.ZERO
	_clods.clear()
	_tossing_acorn = falling != null and falling.take_acorn(horn_point(), acorn_reach)
	var count := 1 if _tossing_acorn else (pebbles_2 if phase >= 1 else pebbles)
	for i in count:
		var clod := NelvarRhinoClod.new()
		clod.acorn = _tossing_acorn
		clod.radius = acorn_radius if _tossing_acorn else pebble_radius
		clod.damage = acorn_damage if _tossing_acorn else pebble_damage
		clod.enemy_damage = clod_enemy_damage
		clod.ring_color = mark_color
		clod.lock_color = mark_lock_color
		clod.dark = mark_dark
		clod.thud = acorn_stream if _tossing_acorn else pebble_stream
		clod.puffballs = puffballs
		clod.falling = falling
		clod.thrower = self
		get_parent().add_child(clod)
		_clods.append(clod)
	_aim_clods()
	if dig_sound.stream != null:
		dig_sound.volume_db = -2.0
		dig_sound.play()
	_kick(Vector2(-0.04, 0.06))


func _update_dig(delta: float) -> void:
	_move_velocity = Vector2.ZERO
	var locked := _state_time <= aim_lock_time
	if not locked:
		if _player_alive():
			_turn_toward((_player.global_position - global_position).angle(), _turn_rate() * 0.5, delta)
		_aim_clods()
	elif not _clods.is_empty() and not _clods[0].is_locked():
		for clod in _clods:
			clod.lock()
	if randf() < delta * 14.0:
		_dirt(horn_point(), 1, 60.0)
	if _state_time <= 0.0:
		_toss()


## The clods' points: the first where the player will be, the rest across the line to them.
func _aim_clods() -> void:
	if not _player_alive() or _clods.is_empty():
		return
	var lead := _player.global_position
	var player := _player as NelvarPlayer
	if player != null:
		lead += player.velocity * toss_lead
	var line := (lead - global_position).normalized()
	var across := line.orthogonal()
	for i in _clods.size():
		var k := ceili(i / 2.0) * (1 if i % 2 == 1 else -1)
		_clods[i].aim(_landing_spot(lead + across * pebble_spacing * k))


## A point off the water and the trunks, moved toward it until it is free (or its own spot).
func _landing_spot(point: Vector2) -> Vector2:
	var at := point
	var back := (global_position - point)
	var steps := int(back.length() / 16.0)
	for i in steps:
		if _free_point(at):
			return at
		at += back.normalized() * 16.0
	return point


func _free_point(point: Vector2) -> bool:
	if ground != null and not ground.is_walkable(point):
		return false
	var query := PhysicsPointQueryParameters2D.new()
	query.position = point
	query.collision_mask = NelvarObstacle.WORLD_LAYER
	return get_world_2d().direct_space_state.intersect_point(query, 1).is_empty()


func _toss() -> void:
	_enter(State.TOSS, toss_hold)
	_toss_cooldown_left = toss_hold + randf_range(toss_cooldown.x, toss_cooldown.y)
	_fade_out(dig_sound, 0.1)
	NelvarOneShotSound.play(get_parent(), toss_stream, global_position, -2.0, 1.0, 0.0)
	var from := horn_point() + Vector2(0.0, -30.0)
	for clod in _clods:
		if is_instance_valid(clod):
			clod.launch(from, toss_flight, toss_height)
	_dirt(horn_point(), 10, 120.0)
	_kick(Vector2(0.05, -0.08))


# --- ram -------------------------------------------------------------------------

## Steps back with its strip on the floor; false (and no ram) with a trunk right ahead.
func _start_backstep() -> bool:
	_ram_room = _ram_reach(horn_point(), facing())
	if _ram_room < ram_length * 0.4:
		_ram_cooldown_left = 0.5
		return false
	_enter(State.BACKSTEP, backstep_time)
	_ram_locked = false
	_move_velocity = -facing() * backstep_distance / maxf(backstep_time, 0.01)
	NelvarOneShotSound.play(get_parent(), scrape_stream, global_position, -3.0, 0.9, 0.0)
	_ram_mark.aim(horn_point(), facing(), _ram_room, 0.0, false)
	return true


func _update_backstep(delta: float) -> void:
	_move_velocity = -facing() * backstep_distance / maxf(backstep_time, 0.01)
	var locked := _state_time <= ram_lock_time
	if not locked and _player_alive():
		_turn_toward((_player.global_position - global_position).angle(), _turn_rate(), delta)
	if locked and not _ram_locked:
		_ram_locked = true
	_ram_room = _ram_reach(horn_point(), facing()) if not _ram_locked else _ram_room
	_ram_mark.aim(horn_point(), facing(), _ram_room, 1.0 - _state_time / maxf(backstep_time, 0.01), _ram_locked)
	if randf() < delta * 10.0:
		_dirt(global_position - facing() * 60.0, 1, 50.0)
	if _state_time <= 0.0:
		_ram()


## How far the strip from `from` along `way` may run: ram_length, ram_gap short of a trunk.
func _ram_reach(from: Vector2, way: Vector2) -> float:
	var free := ram_length
	var space := get_world_2d().direct_space_state
	for offset in [0.0, ram_width * 0.4, -ram_width * 0.4]:
		var start: Vector2 = from + way.orthogonal() * offset - way * 20.0
		var query := PhysicsRayQueryParameters2D.create(start, start + way * (ram_length + 20.0), NelvarObstacle.WORLD_LAYER)
		query.hit_from_inside = true
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			free = minf(free, start.distance_to(hit.position) - 20.0 - ram_gap)
	if ground != null:
		var d := 12.0
		while d <= free:
			if not ground.is_walkable(from + way * d):
				return maxf(d - 12.0, 0.0)
			d += 12.0
	return maxf(free, 0.0)


func _ram() -> void:
	_enter(State.RAM, ram_distance / maxf(ram_speed, 1.0) + 0.05)
	_ram_cooldown_left = ram_cooldown
	_ram_dir = facing()
	_ram_from = global_position
	_ram_struck.clear()
	_ram_hit_player = false
	_ram_mark.strike()
	NelvarOneShotSound.play(get_parent(), ram_stream, global_position, 0.0, 1.0, 0.0)
	_quake(4.0, 0.25)
	_kick(Vector2(0.08, -0.05))


func _update_ram(delta: float) -> void:
	_move_velocity = _ram_dir * ram_speed
	velocity = _move_velocity
	var travelled := _ram_from.distance_to(global_position)
	var step := minf(ram_speed * delta, ram_distance - travelled)
	if step <= 0.0:
		_end_ram()
		return
	velocity = _ram_dir * step / delta
	move_and_slide()
	_place_hurtbox()
	if randf() < delta * 20.0:
		_dirt(global_position - _ram_dir * 50.0, 1, 80.0)
	_ram_strike_enemies()
	if _ram_strike_player():
		return
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var other := hit.get_collider() as CollisionObject2D
		if other != null and other.collision_layer & NelvarObstacle.WORLD_LAYER != 0 \
				and other.collision_layer & NelvarGround.EDGE_LAYER == 0 and hit.get_normal().dot(_ram_dir) < -0.5:
			_stick()
			return
	if _state_time <= 0.0:
		_end_ram()


## The player on the strip, its front reaching them: hurt once, and it stops at them.
func _ram_strike_player() -> bool:
	var player := _player as NelvarPlayer
	if _ram_hit_player or player == null or not _player_alive() or player.is_airborne() or player.is_falling():
		return false
	var rel := player.global_position - global_position
	var along := rel.dot(_ram_dir)
	var across := absf(rel.dot(_ram_dir.orthogonal()))
	if across > ram_width * 0.5 + NelvarPlayer.BODY_RADIUS or along < 0.0 \
			or along > horn_reach + NelvarPlayer.BODY_RADIUS:
		return false
	_ram_hit_player = true
	player.take_damage(ram_damage, global_position)
	_end_ram()
	return true


func _ram_strike_enemies() -> void:
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if enemy == self or _ram_struck.has(enemy.get_instance_id()):
			continue
		var rel := enemy.global_position - global_position
		if rel.dot(_ram_dir) > 0.0 and rel.length() < horn_reach + 20.0 \
				and absf(rel.dot(_ram_dir.orthogonal())) < ram_width * 0.5 + 16.0:
			_ram_struck[enemy.get_instance_id()] = true
			enemy.take_damage(ram_enemy_damage, global_position)
			var aside := _ram_dir.orthogonal() * signf(rel.dot(_ram_dir.orthogonal()) + 0.01)
			enemy.apply_knockback((aside + _ram_dir * 0.4).normalized() * ram_enemy_push)


func _end_ram() -> void:
	_move_velocity = Vector2.ZERO
	velocity = Vector2.ZERO
	_ram_mark.clear()
	_enter(State.RECOVER, recover_time)


## Its horn stuck in a trunk: bark falls, it jerks to get free.
func _stick() -> void:
	_move_velocity = Vector2.ZERO
	velocity = Vector2.ZERO
	_ram_mark.clear()
	_enter(State.STUCK, stuck_time)
	NelvarOneShotSound.play(get_parent(), thunk_stream, global_position, 0.0, 1.0, 0.0)
	_quake(6.0, 0.3)
	for i in 6:
		_bark()


func _bark() -> void:
	var at := horn_point() + Vector2(randf_range(-20.0, 20.0), -randf_range(30.0, 70.0))
	_dust.emit(at, Vector2(randf_range(-40.0, 40.0), randf_range(-20.0, 20.0)), dirt_light if randf() < 0.5 else dirt_color,
		randf_range(0.5, 0.9), 1 + randi() % 2, -120.0)


# --- clods back ---------------------------------------------------------------------

func _start_kick(to: Vector2) -> void:
	_enter(State.KICK_WINDUP, kick_windup)
	_move_velocity = Vector2.ZERO
	_kick_locked = false
	_kick_dir = _kick_way(to)
	_behind_time = 0.0
	NelvarOneShotSound.play(get_parent(), scrape_stream, global_position, -3.0, 1.3, 0.0)
	_kick_mark.aim(global_position, _kick_dir, 0.0, false)


## Back toward the player, no further than its back's arc from straight behind.
func _kick_way(to: Vector2) -> Vector2:
	var back := -facing()
	var limit := deg_to_rad(180.0 - behind_angle + 10.0)
	var off := clampf(back.angle_to(to), -limit, limit)
	return back.rotated(off)


func _update_kick_windup(delta: float) -> void:
	_brake(delta)
	var locked := _state_time <= kick_lock_time
	if not locked and _player_alive():
		_kick_dir = _kick_way(_player.global_position - global_position)
	_kick_locked = locked
	_kick_mark.aim(global_position, _kick_dir, 1.0 - _state_time / maxf(kick_windup, 0.01), locked)
	if randf() < delta * 18.0:
		_dirt(global_position - facing() * 60.0, 1, 70.0)
	if _state_time <= 0.0:
		_kick_back()


## A body of `radius` at the point is in the kick's cone.
func in_kick_cone(point: Vector2, radius: float) -> bool:
	var to := point - global_position
	var distance := to.length()
	if distance > kick_radius + radius:
		return false
	if distance <= radius + 4.0:
		return true
	return absf(_kick_dir.angle_to(to)) <= deg_to_rad(kick_half_angle) + asin(minf(radius / distance, 1.0))


func _kick_back() -> void:
	_enter(State.KICK, 0.45)
	_kick_cooldown_left = kick_cooldown
	_kick_mark.strike()
	NelvarOneShotSound.play(get_parent(), toss_stream, global_position, -3.0, 0.8, 0.0)
	for i in 14:
		var way := _kick_dir.rotated(randf_range(-0.6, 0.6))
		_dust.emit(global_position - facing() * 50.0 + way * randf_range(10.0, 40.0), way * randf_range(160.0, 320.0),
			dirt_color if i % 3 else dirt_light, randf_range(0.5, 1.0), 1 + i % 2, -40.0)
	var player := _player as NelvarPlayer
	if player != null and _player_alive() and not player.is_airborne() and not player.is_falling() \
			and in_kick_cone(player.global_position, NelvarPlayer.BODY_RADIUS):
		player.take_damage(kick_damage, global_position)
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if enemy != self and in_kick_cone(enemy.global_position, 12.0):
			enemy.take_damage(kick_enemy_damage, global_position)


# --- phase 2 -------------------------------------------------------------------------

func _enter_phase(index: int) -> void:
	if index < 1:
		return
	if is_flipped() or _state == State.TAKEOFF or _state == State.FLIGHT:
		_roar_pending = true
		return
	_start_roar()


## It rears up, its elytra open and shut, it buzzes; then it fights faster and flies.
func _start_roar() -> void:
	_cancel_attack()
	_height = 0.0
	_enter(State.ROAR, roar_time)
	_move_velocity = Vector2.ZERO
	_flight_cooldown_left = maxf(_flight_cooldown_left, roar_time + 1.0)
	NelvarOneShotSound.play(get_parent(), roar_stream, global_position, 0.0, 1.0, 0.0)
	if buzz_sound.stream != null:
		buzz_sound.volume_db = -4.0
		buzz_sound.play()
	_dirt(global_position, 18, 90.0)
	_quake(4.0, 0.6)


# --- flight ------------------------------------------------------------------------

## Its elytra open and it rises; `attack`: it lands on the player with a blow, else only near
## them (to get out of a dead end).
func _start_takeoff(attack: bool) -> void:
	_cancel_attack()
	_enter(State.TAKEOFF, takeoff_time)
	_flight_attack = attack
	_flight_cooldown_left = randf_range(flight_cooldown.x, flight_cooldown.y)
	_no_reach_time = 0.0
	_best_distance = INF
	_blocked_time = 0.0
	_move_velocity = Vector2.ZERO
	if buzz_sound.stream != null:
		buzz_sound.volume_db = 0.0
		buzz_sound.play()
	_dirt(global_position, 12, 80.0)


func _update_takeoff(delta: float) -> void:
	_brake(delta)
	_height = 20.0 * (1.0 - _state_time / maxf(takeoff_time, 0.01))
	if _state_time <= 0.0:
		_fly()


func _fly() -> void:
	_flight_from = global_position
	_land_at = _landing_goal()
	_flight_time = clampf(_flight_from.distance_to(_land_at) / maxf(flight_speed, 1.0), 1.05, flight_time_max)
	_enter(State.FLIGHT, _flight_time)
	_landing_mark.ringed = _flight_attack
	_landing_mark.aim(_land_at, 0.0, false)
	_since_flight = 0.0


## Where it means to land now: on the player for a blow; for a dead end, short of them.
func _landing_goal() -> Vector2:
	if not _player_alive():
		return global_position
	var goal := _player.global_position
	if not _flight_attack:
		goal += (global_position - goal).normalized() * (landing_radius + 60.0)
	return _landing_spot_for_body(goal)


func _landing_spot_for_body(point: Vector2) -> Vector2:
	var at := point
	var back := global_position - point
	var steps := int(back.length() / 20.0)
	for i in steps:
		if _fits_at(at):
			return at
		at += back.normalized() * 20.0
	return global_position


func _update_flight(delta: float) -> void:
	var locked := _state_time <= landing_lock_time
	if not locked:
		var goal := _landing_goal()
		_land_at = _land_at.move_toward(goal, landing_follow * delta)
		if not _fits_at(_land_at):
			_land_at = _landing_spot_for_body(_land_at)
	var t := clampf(1.0 - _state_time / maxf(_flight_time, 0.01), 0.0, 1.0)
	global_position = _flight_from.lerp(_land_at, smoothstep(0.0, 1.0, t))
	_height = flight_height * sin(PI * t) + 20.0 * (1.0 - t)
	_turn_toward((_land_at - _flight_from).angle(), 4.0, delta)
	_landing_mark.aim(_land_at, t, locked)
	_place_hurtbox()
	if _state_time <= 0.0:
		_land()


func _land() -> void:
	global_position = _land_at
	_height = 0.0
	_enter(State.LANDED, landed_time)
	_fade_out(buzz_sound, 0.25)
	NelvarOneShotSound.play(get_parent(), land_stream, _land_at, 0.0, 1.0, 0.0)
	_quake(7.0, 0.35)
	for i in 20:
		var way := Vector2.from_angle(TAU * i / 20.0)
		_dust.emit(_land_at + way * 40.0, way * randf_range(120.0, 220.0), dirt_light if i % 2 else dirt_color,
			randf_range(0.4, 0.7), 2, 10.0)
	if not _flight_attack:
		_landing_mark.clear()
		return
	_landing_mark.strike()
	var player := _player as NelvarPlayer
	if player != null and _player_alive() and not player.is_airborne() and not player.is_falling() \
			and player.global_position.distance_to(_land_at) < landing_radius + NelvarPlayer.BODY_RADIUS:
		player.take_damage(landing_damage, _land_at)
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if enemy == self:
			continue
		var rel := enemy.global_position - _land_at
		if rel.length() < landing_radius + 12.0:
			enemy.take_damage(landing_enemy_damage, _land_at)
			enemy.apply_knockback(rel.normalized() * landing_push if rel.length() > 1.0 else Vector2.DOWN * landing_push)


# --- the hurtbox, the look, the sound -----------------------------------------------------

## The capsule along its way (16 steps, as it is drawn), lifted with it in the air.
func _place_hurtbox() -> void:
	if _hurtbox == null:
		return
	var step := roundi(_facing / (TAU / DIRECTIONS))
	_hurtbox.rotation = step * TAU / DIRECTIONS + PI * 0.5
	_hurtbox.position = Vector2(0.0, -HURTBOX_LIFT - _height)


func _pose_now() -> int:
	var walking := _move_velocity.length() > 12.0
	var step := int(_anim_time * WALK_FPS + _phase_offset) % WALK_FRAMES
	var opened := phase >= 1
	match _state:
		State.LAIR:
			if _lair_walking:
				return Pose.WALK_0 + step
			return Pose.DIG_0 + int(_anim_time * 5.0) % 2
		State.DIG:
			return Pose.DIG_0 + int(_anim_time * 7.0) % 2
		State.TOSS:
			return Pose.TOSS
		State.BACKSTEP:
			return Pose.BACK
		State.RAM, State.RECOVER:
			return Pose.RAM
		State.STUCK:
			return Pose.STUCK_0 + int(_anim_time * 8.0) % 2
		State.KICK_WINDUP:
			return Pose.KICK_0 + int(_anim_time * 10.0) % 2
		State.KICK:
			return Pose.KICK_1
		State.ROAR:
			var t := 1.0 - _state_time / maxf(roar_time, 0.01)
			return Pose.ROAR if t > 0.15 and t < 0.8 else Pose.OPEN_0
		State.TAKEOFF:
			return Pose.TAKEOFF if int(_anim_time * 18.0) % 2 == 0 else Pose.FLY_1
		State.FLIGHT:
			return Pose.FLY_0 + int(_anim_time * 22.0) % 2
		State.LANDED:
			return Pose.LANDED
		State.FLIPPED:
			return Pose.FLIPPED_0 + int(_anim_time * 6.0) % 2
		State.ROLL:
			return Pose.ROLL
	if _hold_left > 0.0:
		return Pose.OPEN_0 if opened else Pose.WALK_0
	if tilt >= 30.0:
		return Pose.TILT_A if _tilt_side > 0.0 else Pose.TILT_B
	if walking:
		return (Pose.OPEN_0 if opened else Pose.WALK_0) + step
	var breath := BREATH[int(_anim_time * BREATH_FPS + _phase_offset) % BREATH.size()]
	return (Pose.OPEN_IDLE_0 if opened else Pose.IDLE_0) + breath


func _update_look(delta: float) -> void:
	_spring(delta, 120.0, 12.0)
	var pose := _pose_now()
	_shown_facing = rotate_toward(_shown_facing, _facing, SHOWN_TURN_RATE * delta)
	var way: Array = NelvarRhinoBeetleArt.direction_of(_shown_facing, DIRECTIONS)
	var painted: int = way[0]
	var flipped: bool = way[1]
	# A mirrored direction mirrors its handedness: the tilt leans the other way in it.
	if flipped and (pose == Pose.TILT_A or pose == Pose.TILT_B):
		pose = Pose.TILT_B if pose == Pose.TILT_A else Pose.TILT_A
	if pose != _pose or painted != _painted:
		_pose = pose
		_painted = painted
		body.texture = NelvarRhinoBeetleArt.texture(_look, pose, painted)
	body.flip_h = flipped
	var shake := 0.0
	if _state == State.STUCK or (_state == State.LAIR and not _lair_walking) or _state == State.DIG \
			or tilt >= 70.0 or _hold_left > 0.0:
		shake = 1.0 if int(_anim_time * 24.0) % 2 == 0 else -1.0
	var lean := 0.0
	if tilt >= 30.0 and _state == State.FIGHT:
		lean = (1.0 if tilt >= 70.0 else 0.5) * sin(_anim_time * 14.0)
	visual.position = (Vector2(shake * 0.5 + lean, -_height / pixel_size) * pixel_size).round()
	visual.scale = (Vector2.ONE + _pulse) * _appear
	shadow.scale = Vector2.ONE * _appear * lerpf(1.0, 0.6, clampf(_height / maxf(flight_height, 1.0), 0.0, 1.0))
	_stars.shown = _state == State.FLIPPED
	_stars.visible = _stars.shown
	_stars.set_process(_stars.shown)


func _update_steps(delta: float) -> void:
	if _move_velocity.length() < 12.0 or _state == State.FLIGHT or _state == State.RAM:
		return
	_step_left -= delta
	if _step_left > 0.0:
		return
	_step_left = step_gap
	NelvarOneShotSound.play(get_parent(), step_stream, global_position, -8.0, randf_range(0.9, 1.05), 0.0)
	if _player_alive() and _player.global_position.distance_to(global_position) < shake_range:
		_quake(1.5, 0.12)


## The armour took a hit: a click of chitin, white sparks off the rim of its pronotum.
func _clack(from: Vector2) -> void:
	NelvarOneShotSound.play(get_parent(), clack_stream, global_position, -3.0, randf_range(0.94, 1.06), 0.03)
	var rim := global_position + facing() * 45.0 + Vector2(0.0, -40.0)
	var back := (from - rim).normalized() if from.is_finite() else facing()
	for i in 4:
		var way := back.rotated(randf_range(-1.0, 1.0))
		_dust.emit(rim + way * randf_range(2.0, 10.0), way * randf_range(80.0, 170.0), spark_color,
			randf_range(0.15, 0.3), 1, -40.0)


func _dirt(at: Vector2, count: int, speed: float) -> void:
	for i in count:
		var way := Vector2.from_angle(randf() * TAU)
		_dust.emit(at + way * randf_range(4.0, 20.0), Vector2(way.x * speed, way.y * speed * 0.5 - speed * 0.4),
			dirt_color if i % 3 else dirt_light, randf_range(0.35, 0.7), 1 + i % 2, -90.0)


## Shakes the player's camera.
func _quake(strength: float, time: float) -> void:
	if _player_alive() and _player.has_method(&"shake_camera"):
		_player.call(&"shake_camera", strength, time)


# --- death -------------------------------------------------------------------------

func _break_off() -> void:
	_cancel_attack()
	_landing_mark.clear()
	_fade_out(buzz_sound, 0.2)
	_fade_out(dig_sound, 0.2)
	_hurtbox.set_deferred("monitorable", false)
	_hurtbox.set_deferred("collision_layer", 0)


## It rolls onto its back, its legs curl, it lies a while and crumbles to dust; its empty
## shell stays on the floor.
func _on_death() -> void:
	_move_velocity = Vector2.ZERO
	_height = 0.0
	_stars.shown = false
	_stars.visible = false
	_pose = Pose.DEATH
	var way: Array = NelvarRhinoBeetleArt.direction_of(_shown_facing, DIRECTIONS)
	body.texture = NelvarRhinoBeetleArt.texture(_look, Pose.DEATH, way[0])
	body.flip_h = way[1]
	visual.position = Vector2.ZERO
	set_process(false)
	_quake(6.0, 0.4)
	_dirt(global_position, 20, 110.0)
	var tween := create_tween()
	tween.tween_interval(maxf(death_duration - 0.6, 0.1))
	tween.tween_callback(_crumble)
	tween.tween_property(visual, "modulate:a", 0.0, 0.6)
	tween.parallel().tween_property(shadow, "modulate:a", 0.0, 0.6)
	tween.tween_callback(_finish_death)


func _crumble() -> void:
	for i in 26:
		var out := Vector2.from_angle(randf() * TAU)
		_dust.emit(global_position + Vector2(out.x * randf_range(4.0, 70.0), -randf_range(4.0, 50.0)),
			Vector2(out.x * randf_range(20.0, 70.0), randf_range(-40.0, 10.0)),
			dirt_color if i % 3 else elytra_dark, randf_range(0.6, 1.2), 2, 10.0)
	var shell := Sprite2D.new()
	shell.name = "RhinoShell"
	shell.texture = body.texture
	shell.flip_h = body.flip_h
	shell.scale = body.scale
	shell.offset = body.offset
	shell.modulate = Color(0.62, 0.58, 0.55)
	shell.z_index = -1
	var parent := get_parent()
	if parent != null:
		parent.add_child(shell)
		shell.global_position = global_position


func _finish_death() -> void:
	if _leave_behind(_dust):
		_dust.release()
	queue_free()
