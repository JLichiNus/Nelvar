class_name NelvarSkyJelly
extends NelvarMiniBoss
## Небесная медуза: the air islands' mini-boss (GDD §4.17, ENEMIES.md «Небесная медуза»). A
## huge pale pink dome, half see-through and pearly (~92 art pixels across, a quarter of the
## screen), hanging over the clearing of the farthest large island; under it its tentacles drag
## over the grass, and its shadow lies there. The shadow is where it is (global_position): the
## dome is height() over it (body_position()), the hurtbox with it. Nothing on the ground holds
## it (no collider, is_airborne()): it flies over trees, rocks, the brinks and the sky. Touching
## it is safe; only its lash, its drops and their puddles hurt.
##
## 1. Its gas is the fight. Four gas bubbles on its dome hold it up: rise_height with all four
##    lit, step_height lower for every one out. Flying it takes no harm at all (a hit only
##    glints off the dome and wakes it); over overhead_height blows at arm's length do not even
##    reach it (is_overhead()). In its fight it lets its bubbles go itself, one at a time, at
##    the player (NelvarJellyOrb: it flies after them till it is killed); the next one goes
##    orb_gap (phase 2 orb_gap_2) after the last one is gone. With the last one let go and gone
##    (killed, or burst on the player) the gas is out (SINK): it settles to low_height and lies
##    there (LOW), then swells up again (SWELL:
##    the bubbles light one by one, the first swell_low seconds still low). Only so deflated
##    is it hurt (is_deflated()), and then by every blow.
## 2. In its lair (GRAZE) it drifts over its clearing and now and then sifts through a bush
##    near it with a few tentacles (the bush rustles); its hum is heard from far off and its
##    trailing tentacles leave pale furrows on the grass (NelvarJellyLair). The player within
##    notice_range in sight, or a hit, wakes it (WAKE).
## 3. In the fight (FIGHT) it keeps 200–300 from the player over the island it holds, at least
##    shore_keep in from its shore; the player gone to another island for leave_time, it flies
##    after them (over the sky too, no attacks on the way) and holds that one. It picks, in this
##    order: the grab, the rain, the lash; attack_gap between two. Over the sky it attacks not.
## 4. Lash (LIFT → LASH): a tentacle rises over the dome; a strip (NelvarJellyLashMark) runs
##    from its shadow toward the player, turning after them slowly, and locks before the blow;
##    it hurts the player on the ground on it and the enemies on foot.
## 5. Stinging rain (SQUEEZE → RAIN): the dome squeezes, circles show on the ground
##    (NelvarJellyDropMark: some round the player, the rest round it), each drop falls into its
##    own and leaves a burning puddle (NelvarStingPuddle). It stays up: the rain spends no gas.
## 6. Grab (HOVER → GRAB → CARRY), rare: a tentacle hangs over the player, a ring round them
##    crawls after them slower than a step and locks, an arrow from it shows where they will be
##    thrown (toward the nearest brink, fixed from the start). Taken up (NelvarPlayer.grab), the
##    player is carried throw_distance that way and let go unhurt: near a brink that is over the
##    sky, a fall. Three hits, compression or its death let go early.
## 7. Compression takes it only deflated (can_be_held()): flying it slips out of it. Held, it
##    stays where it lies and its attack is broken off (the player let go). A push carries it off (light: knockback_scale) and breaks off a lift, a
##    squeeze or a hover (then steady for steady_time); pushed off over the sky it flies back to
##    the land (RETURN), not sinking under sky_floor, not attacking.
## 8. Phase 2 «Треснувший купол» (half its health): CRACK: its dome cracks, three tentacles tear
##    off and crawl at the player themselves (NelvarJellyTentacle); then it no longer holds an
##    island but swims after the player (FOLLOW), dropping a drop behind it every trail_every,
##    it lets its bubbles go sooner one after another, its rain comes sooner.
##
## On the map: NelvarIslandsMain puts it over its lair (lair_clearing) with the islands' ground,
## the lair's furrows (furrows) and the bushes round it (bushes).

signal orb_launched(lit: int)

const CANVAS := Vector2i(108, 80)
const PIVOT := Vector2(54.0, 53.0)
const BUBBLES := 4
const ROPES := 8
## The rope that lashes and the one that grabs.
const LASH_ROPE := 0
const GRAB_ROPE := 4
const TENTACLE_SCENE := preload("res://enemies/sky_jelly/jelly_tentacle.tscn")
const DUST_SCRIPT := preload("res://enemies/runner/runner_dust.gd")

enum State { GRAZE, WAKE, FIGHT, FOLLOW, LIFT, LASH, LASH_REST, SQUEEZE, RAIN, HOVER, GRAB, CARRY, MISS, SINK,
	LOW, SWELL, RETURN, CRACK }
enum Pose { PULSE_0, PULSE_1, PULSE_2, PULSE_3, SQUEEZE_0, SQUEEZE_1, SPENT, LOW, SWELL_0, SWELL_1, DEATH_0,
	DEATH_1, DEATH_2, DEATH_3 }
enum Bubble { LIT, EMPTY }

## States it moves in (the rest it hangs still).
const MOVING: Array[State] = [State.GRAZE, State.FIGHT, State.FOLLOW, State.RETURN, State.MISS]
## States the gas may run out in (its last orb gone): its fight and its attacks.
const SPENDING: Array[State] = [State.FIGHT, State.FOLLOW, State.LIFT, State.LASH, State.LASH_REST, State.SQUEEZE,
	State.RAIN, State.HOVER, State.GRAB, State.CARRY, State.MISS]
## Attacks being got ready: a push breaks them off.
const WINDUPS: Array[State] = [State.LIFT, State.SQUEEZE, State.HOVER]

@export_category("Body")
## The hurtbox: an ellipse this wide and tall round the dome, hurt_lift over its rim.
@export var hurt_size := Vector2(130.0, 80.0)
@export var hurt_lift: float = 48.0

@export_category("Gas")
@export var rise_height: float = 150.0
@export var step_height: float = 22.5
@export var low_height: float = 30.0
@export var overhead_height: float = 70.0
## Over the sky it does not sink under this.
@export var sky_floor: float = 100.0
@export var rise_rate: float = 120.0
@export var sink_rate: float = 200.0
@export var sink_time: float = 0.6
@export var low_time: float = 10.0
@export var swell_time: float = 1.5
@export var swell_low: float = 1.0
## A hit on it flying glints off the dome, at most once in this long.
@export var glint_every: float = 0.15

@export_category("Orbs")
## The first bubble goes this long after the fight begins or it has swelled up; the next one
## this long after the last one is gone (phase 2 orb_gap_2).
@export var orb_first: float = 2.0
@export var orb_gap: float = 1.5
@export var orb_gap_2: float = 0.8
@export var orb_speed: float = 130.0
## How fast it turns after the player (radians a second): a step aside makes it swing wide.
@export var orb_turn: float = 2.2
@export var orb_health: float = 15.0
@export var orb_damage: float = 18.0
@export var orb_radius: float = 12.0
@export var orb_float: float = 22.0

@export_category("Moving")
@export var graze_speed: float = 30.0
@export var pulse_time: float = 2.4
@export var sift_every := Vector2(6.0, 10.0)
@export var sift_time := Vector2(3.0, 5.0)
@export var sift_reach: float = 420.0
@export var hold_speed: float = 70.0
@export var keep_range := Vector2(200.0, 300.0)
@export var shore_keep: float = 120.0
@export var travel_speed: float = 160.0
@export var leave_time: float = 6.0
@export var follow_speed: float = 90.0
@export var follow_range := Vector2(120.0, 220.0)
@export var return_speed: float = 140.0
@export var acceleration: float = 240.0
@export var attack_gap: float = 0.6
@export var steady_time: float = 3.0
@export var wake_time: float = 1.0

@export_category("Lash")
@export var lash_range: float = 380.0
@export var lash_cooldown := Vector2(2.5, 3.5)
@export var lift_time: float = 0.9
@export var lash_lock: float = 0.3
@export var lash_turn: float = 1.5
@export var lash_length: float = 380.0
@export var lash_width: float = 44.0
@export var lash_time: float = 0.15
@export var lash_rest: float = 0.5
@export var lash_damage: float = 30.0
@export var lash_enemy_damage: float = 20.0

@export_category("Rain")
@export var rain_range: float = 450.0
@export var rain_cooldown := Vector2(10.0, 14.0)
@export var rain_cooldown_2 := Vector2(8.0, 11.0)
@export var squeeze_time: float = 1.0
@export var rain_time: float = 0.4
@export var drops: int = 10
@export var drops_near: int = 4
@export var near_reach: float = 120.0
@export var far_reach := Vector2(140.0, 380.0)
@export var drop_radius: float = 34.0
@export var drop_lock: float = 0.3
@export var drop_damage: float = 14.0
@export var puddle_life: float = 4.0
@export var puddle_burn: float = 4.0
@export var puddle_tick: float = 1.0

@export_category("Grab")
@export var grab_range: float = 320.0
@export var grab_cooldown := Vector2(16.0, 22.0)
## Not in the fight's first seconds.
@export var grab_first: float = 12.0
@export var hover_time: float = 1.0
@export var ring_radius: float = 56.0
@export var ring_speed: float = 180.0
@export var ring_lock: float = 0.35
@export var grab_time: float = 0.15
@export var carry_height: float = 60.0
@export var carry_lift_time: float = 0.35
@export var carry_time: float = 0.8
@export var throw_distance: float = 200.0
@export var edge_reach: float = 600.0
@export var drop_fall: float = 0.2
@export var release_hits: int = 3
@export var miss_time: float = 1.0

@export_category("Phase 2")
@export var crack_time: float = 1.6
@export var torn: int = 3
@export var trail_every: float = 0.7
@export var trail_lead: float = 0.8
@export var trail_life: float = 3.0
@export var trail_back: float = 70.0

@export_category("Visual")
@export_range(1, 8, 1) var pixel_size: int = 3
@export var flesh_light := Color8(252, 226, 236)
@export var flesh_color := Color8(244, 196, 214)
@export var flesh_shade := Color8(196, 134, 168)
@export var pearl_a := Color8(250, 238, 246)
@export var pearl_b := Color8(206, 222, 250)
@export var fold_color := Color8(150, 70, 112)
@export var bubble_lit := Color8(255, 230, 150)
@export var bubble_dim := Color8(176, 136, 158)
@export var bubble_glow := Color(1.0, 0.93, 0.68, 0.35)
@export var tentacle_color := Color8(236, 170, 200)
@export var tentacle_tip := Color8(255, 214, 232)
@export var outline_color := Color8(110, 50, 86)
@export var shadow_color := Color(0.06, 0.1, 0.16, 0.32)
@export var mark_color := Color(1.0, 0.8, 0.92, 0.9)
@export var mark_lock_color := Color(1.0, 1.0, 1.0, 1.0)
@export var mark_dark := Color(0.2, 0.04, 0.12, 0.75)
@export var puddle_color := Color(0.94, 0.55, 0.74, 0.78)
@export var dust_color := Color(0.84, 0.92, 0.8, 0.8)

@export_category("Sound")
@export var hum_stream: AudioStream
@export var sift_stream: AudioStream
@export var wake_stream: AudioStream
@export var pulse_stream: AudioStream
@export var lift_stream: AudioStream
@export var lash_stream: AudioStream
@export var squeeze_stream: AudioStream
@export var drip_stream: AudioStream
@export var hover_stream: AudioStream
@export var grab_stream: AudioStream
@export var throw_stream: AudioStream
@export var pop_stream: AudioStream
@export var bubble_stream: AudioStream
@export var sink_stream: AudioStream
@export var swell_stream: AudioStream
@export var crack_stream: AudioStream

## Its lair (NelvarIslandsMain): the clearing's middle (INF: none, the console, a test: it
## comes in its fight), how far the clearing goes; the furrows' keeper (NelvarJellyLair:
## trace(), lift(), line()) and the bushes round it (NelvarProp: rustle()).
var lair_clearing := Vector2.INF
var lair_radius: float = 240.0
var furrows: Object
var bushes: Array[Node2D] = []

var _state := State.FIGHT
var _state_time := 0.0
var _state_length := 0.0
var _vel := Vector2.ZERO
var _height := 150.0
var _bubbles: Array[Bubble] = []
## The bubble let go and flying (null: none); till the next one goes.
var _orb: NelvarJellyOrb
var _orb_left := 0.0
var _lash_cooldown_left := 0.0
var _rain_cooldown_left := 0.0
var _grab_cooldown_left := 0.0
var _gap_left := 0.0
var _steady_left := 0.0
var _fight_time := 0.0
var _glint_left := 0.0
## The island it holds (-1 off the land, 0 the land itself where the ground has no islands),
## where it came in (the middle it holds round without islands), how long the player has been
## off its island, and whether it is flying to theirs.
var _home := 0
var _anchor := Vector2.ZERO
var _away := 0.0
var _travelling := false
## Grazing: where it drifts to; the bush it sifts (its ground point, its node or null).
var _wander := Vector2.INF
var _sift_left := 0.0
var _sifting := false
var _sift_spot := Vector2.INF
var _sift_bush: Node2D
var _rustle_left := 0.0
## The lash's way; the grab's ring, the way of the throw, carrying from, to, hits taken.
var _lash_way := Vector2.RIGHT
var _ring := Vector2.ZERO
var _throw_way := Vector2.RIGHT
var _carry_from := Vector2.ZERO
var _carry_to := Vector2.ZERO
var _carrying := false
var _carry_hits := 0
var _carry_lift := 0.0
## Pushed over the sky: the land it flies back to.
var _return_to := Vector2.INF
## Drops on their way: [mark, damage, puddle life, from the rain].
var _drops: Array[Array] = []
var _trail_left := 0.0
var _crack_pending := false
var _tentacles: Array[NelvarJellyTentacle] = []
var _anim_time := 0.0
var _pulse_beat := -1
var _pose := Pose.PULSE_0
var _phase_line := ""
var _look: NelvarSkyJellyArt.Look
var _ropes: NelvarJellyTentacles
var _rope_rest: Array[Vector2] = []
var _lash_mark: NelvarJellyLashMark
var _grab_mark: NelvarJellyGrabMark
var _hurtbox: NelvarEnemyHurtbox
var _hurt_shape: CollisionShape2D
var _bubble_view: BubbleView
var _dust: NelvarRunnerDust

@onready var shadow_sprite: Sprite2D = $Shadow/Sprite
@onready var body: Sprite2D = $Visual/Body
@onready var crack_sprite: Sprite2D = $Visual/Cracks
@onready var sheen_sprite: Sprite2D = $Visual/Sheen
@onready var hum_sound: AudioStreamPlayer2D = $HumSound


## The gas bubbles on the dome: lit ones glow warm with a white glint and pulse, empty ones (let
## go) are a grey-pink ring.
class BubbleView extends Node2D:
	var points := PackedVector2Array()
	var states: Array = []
	var beat := 0.0
	var lit := Color.YELLOW
	var dim := Color.GRAY
	var glow := Color.WHITE
	var outline := Color.BLACK
	var texel := 3.0

	func _draw() -> void:
		var r := 4.0
		for i in points.size():
			var at := (points[i] / texel).floor() * texel
			var state: int = states[i] if i < states.size() else Bubble.LIT
			if state == Bubble.LIT:
				var swell := 1.0 + 0.12 * sin(beat + i * 1.1)
				_disc(at, (r + 3.0) * swell, glow)
				_disc(at, r + 1.0, outline)
				_disc(at, r, lit)
				_disc(at + Vector2(-texel, -texel), 1.0, Color.WHITE)
			else:
				_disc(at, r + 1.0, Color(outline, 0.7))
				_disc(at, r, Color(dim, 0.55))

	func _disc(at: Vector2, radius: float, color: Color) -> void:
		var n := ceili(radius)
		for y in range(-n, n + 1):
			for x in range(-n, n + 1):
				if x * x + y * y <= radius * radius:
					draw_rect(Rect2(at + Vector2(x, y) * texel, Vector2(texel, texel)), color)


func _ready() -> void:
	super()
	_anchor = global_position
	for i in BUBBLES:
		_bubbles.append(Bubble.LIT)
	_look = NelvarSkyJellyArt.look_of(self)
	NelvarSkyJellyArt.warm(_look)
	for node: Sprite2D in [body, crack_sprite, sheen_sprite]:
		node.scale = Vector2.ONE * pixel_size
		node.offset = Vector2(CANVAS) * 0.5 - PIVOT
	shadow_sprite.texture = NelvarEnemyArt.texture("jelly_shadow|%s" % shadow_color,
		NelvarEnemyArt.shadow.bind(Vector2(40.0, 13.0), shadow_color))
	shadow_sprite.scale = Vector2.ONE * pixel_size
	_bubble_view = BubbleView.new()
	_bubble_view.lit = bubble_lit
	_bubble_view.dim = bubble_dim
	_bubble_view.glow = bubble_glow
	_bubble_view.outline = outline_color
	_bubble_view.texel = pixel_size
	visual.add_child(_bubble_view)
	_hurtbox = NelvarEnemyHurtbox.new()
	_hurtbox.name = "Hurtbox"
	_hurtbox.enemy = self
	_hurt_shape = CollisionShape2D.new()
	var capsule := CapsuleShape2D.new()
	capsule.radius = hurt_size.y * 0.5
	capsule.height = hurt_size.x
	_hurt_shape.shape = capsule
	_hurt_shape.rotation = PI * 0.5
	_hurtbox.add_child(_hurt_shape)
	add_child(_hurtbox)
	collision_shape.disabled = true
	_ropes = NelvarJellyTentacles.new()
	_ropes.setup(ROPES)
	_ropes.color = tentacle_color
	_ropes.tip_color = tentacle_tip
	_ropes.outline = outline_color
	_ropes.glow_color = bubble_lit.lightened(0.3)
	add_child(_ropes)
	for i in ROPES:
		var a := lerpf(0.2, PI - 0.2, (i + 0.5) / ROPES)
		_rope_rest.append(Vector2(cos(a) * 95.0, sin(a) * 34.0 + 6.0))
	_lash_mark = NelvarJellyLashMark.new()
	_lash_mark.setup(self)
	_lash_mark.width = lash_width
	add_child(_lash_mark)
	_grab_mark = NelvarJellyGrabMark.new()
	_grab_mark.setup(self)
	_grab_mark.radius = ring_radius
	add_child(_grab_mark)
	_dust = DUST_SCRIPT.new()
	add_child(_dust)
	hum_sound.stream = hum_stream
	_home = _island_of(global_position)
	if lair_clearing.is_finite():
		_anchor = lair_clearing
		_enter(State.GRAZE)
		_sift_left = randf_range(sift_every.x * 0.5, sift_every.y)
	else:
		_enter(State.FIGHT)
	_height = rise_height
	_update_look(0.0)
	_place_ropes(0.0, true)
	_place_hurtbox()


func _enter_tree() -> void:
	if is_node_ready() and hum_sound.stream != null and not is_dead():
		hum_sound.play()


func warm_art() -> void:
	NelvarSkyJellyArt.warm(NelvarSkyJellyArt.look_of(self))


func is_warming() -> bool:
	return NelvarSkyJellyArt.is_warming()


func stop_warming() -> void:
	NelvarSkyJellyArt.stop_warming()


func _exit_tree() -> void:
	stop_warming()


func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_update_boss(delta)
	_lash_cooldown_left -= delta
	_rain_cooldown_left -= delta
	_grab_cooldown_left -= delta
	_gap_left -= delta
	_steady_left -= delta
	_glint_left -= delta
	if _fighting:
		_fight_time += delta
	_update_drops(delta)
	if _hold_left > 0.0:
		_vel = Vector2.ZERO
		if _count_hold(delta) and _crack_pending:
			_start_crack()
		_update_height(delta)
		_place_hurtbox()
		return
	_state_time -= delta
	if _orb_alive():
		_orb_left = _orb_gap()
	else:
		_orb_left -= delta
		if _lit() == 0 and _state in SPENDING and not _over_sky():
			_start_sink()
	match _state:
		State.GRAZE:
			_update_graze(delta)
		State.WAKE:
			_brake(delta)
			if _state_time <= 0.0:
				_back_to_fight()
		State.FIGHT, State.FOLLOW:
			_update_fight(delta)
		State.LIFT:
			_update_lift(delta)
		State.LASH:
			_brake(delta)
			if _state_time <= 0.0:
				_enter(State.LASH_REST, lash_rest)
		State.LASH_REST:
			_brake(delta)
			if _state_time <= 0.0:
				_lash_mark.clear()
				_back_to_fight()
		State.SQUEEZE:
			_brake(delta)
			if _state_time <= 0.0:
				_enter(State.RAIN, rain_time)
		State.RAIN:
			_brake(delta)
			if _state_time <= 0.0 and not _has_rain():
				_gap_left = attack_gap
				_back_to_fight()
		State.HOVER:
			_update_hover(delta)
		State.GRAB:
			_brake(delta)
			if _state_time <= 0.0:
				_grab()
		State.CARRY:
			_update_carry()
		State.MISS:
			_brake(delta)
			if _state_time <= 0.0:
				_back_to_fight()
		State.SINK:
			_brake(delta)
			if _state_time <= 0.0:
				_enter(State.LOW, low_time)
		State.LOW:
			_brake(delta)
			if _state_time <= 0.0:
				_start_swell()
		State.SWELL:
			_brake(delta)
			_update_swell()
		State.RETURN:
			_update_return(delta)
		State.CRACK:
			_brake(delta)
			if _state_time <= 0.0:
				if _lit() == 0 and not _orb_alive():
					_start_swell()
				else:
					_back_to_fight()
	if _state == State.CARRY:
		_knockback_velocity = Vector2.ZERO
	global_position += (_vel + _knockback_velocity) * delta
	_settle_knockback(delta)
	_update_height(delta)
	_place_hurtbox()


func _process(delta: float) -> void:
	if is_dead():
		return
	_anim_time += delta
	_update_look(delta)
	_place_ropes(delta, false)
	_update_sounds(delta)


# --- what it is --------------------------------------------------------------------

func state() -> State:
	return _state


## The rim of the dome, as a world point (the shadow is global_position).
func body_position() -> Vector2:
	return global_position + Vector2(0.0, -_height)


## The dome's rim over its shadow.
func height() -> float:
	return _height


## Up on its gas: blows at arm's length do not reach it.
func is_overhead() -> bool:
	return _height > overhead_height


## Its gas out, down low: the only time a hit harms it (settling, lying, the first swell_low
## seconds of its swell).
func is_deflated() -> bool:
	match _state:
		State.SINK, State.LOW:
			return true
		State.SWELL:
			return _state_length - _state_time < swell_low
	return false


## Lit bubbles.
func lit() -> int:
	return _lit()


## The bubbles' states (Bubble).
func bubbles() -> Array[Bubble]:
	return _bubbles


## The height its gas holds it at now (what it rises or sinks to).
func target_height() -> float:
	return _target_height()


## The world points of its bubbles now.
func bubble_points() -> PackedVector2Array:
	var points := NelvarSkyJellyArt.bubble_points(_pose)
	for i in points.size():
		points[i] = body_position() + points[i] * pixel_size
	return points


func lash_mark() -> NelvarJellyLashMark:
	return _lash_mark


func grab_mark() -> NelvarJellyGrabMark:
	return _grab_mark


## The drops' marks on their way.
func drop_marks() -> Array[NelvarJellyDropMark]:
	var marks: Array[NelvarJellyDropMark] = []
	for drop in _drops:
		marks.append(drop[0])
	return marks


## The tentacles torn off in phase 2 (living or not).
func torn_tentacles() -> Array[NelvarJellyTentacle]:
	return _tentacles


## Where a player grabbed now would be thrown to.
func throw_point() -> Vector2:
	return _carry_to


func is_airborne() -> bool:
	return true


func can_be_snared() -> bool:
	return false


## Compression takes it only deflated: flying, it slips out.
func can_be_held() -> bool:
	return super() and not is_dead() and is_deflated()


func apply_hold(duration: float) -> void:
	if can_be_held():
		super(duration)


## It flies: a fall does nothing to it.
func fall() -> void:
	pass


func _enter(to: State, time: float = 0.0) -> void:
	_state = to
	_state_time = time
	_state_length = time
	_refresh_phase_line()


func _progress() -> float:
	return clampf(1.0 - _state_time / maxf(_state_length, 0.001), 0.0, 1.0)


func _back_to_fight() -> void:
	_enter(State.FOLLOW if phase >= 1 else State.FIGHT)


func _lit() -> int:
	return _bubbles.count(Bubble.LIT)


func _player_node() -> NelvarPlayer:
	return _player as NelvarPlayer if _player_alive() else null


# --- the ground --------------------------------------------------------------------

## Over the sky round the islands (never where the map has no sky).
func _over_sky(point: Vector2 = Vector2.INF) -> bool:
	if ground == null:
		return false
	var at := global_position if not point.is_finite() else point
	return ground.sky_gap(at, 1.0) > 0.0


## The island at the point (its id; 0 the whole land where the ground has no islands), -1 off
## the land.
func _island_of(point: Vector2) -> int:
	if ground == null:
		return 0
	if ground.has_method(&"island_at"):
		return int(ground.call(&"island_at", point))
	return 0 if ground.is_walkable(point) else -1


## On the land, `radius` clear of its brinks.
func _firm(point: Vector2, radius: float) -> bool:
	if ground == null:
		return true
	if ground.has_method(&"is_firm"):
		return bool(ground.call(&"is_firm", point, radius))
	if not ground.is_walkable(point):
		return false
	for i in 8:
		if not ground.is_walkable(point + Vector2.from_angle(TAU * i / 8.0) * radius):
			return false
	return true


## The middle of the island it holds (where it came in without islands).
func _home_center() -> Vector2:
	if ground != null and _home >= 0 and ground.has_method(&"island_center"):
		return ground.call(&"island_center", _home)
	return _anchor


## The point on the island it holds nearest `want` that is shore_keep in from its shore,
## looked for on the line from the island's middle.
func _keep_on_home(want: Vector2) -> Vector2:
	if ground == null:
		return want
	if _island_of(want) == _home and _firm(want, shore_keep):
		return want
	var center := _home_center()
	var best := center
	var steps := 12
	for i in range(1, steps + 1):
		var at := center.lerp(want, float(i) / steps)
		if _island_of(at) == _home and _firm(at, shore_keep):
			best = at
	return best


## The nearest land to a point over the sky: past its brink, `inward` in.
func _land_near(point: Vector2, inward: float) -> Vector2:
	if ground == null or not _over_sky(point):
		return point
	var border := ground.nearest_drop(point, 3000.0)
	if not border.is_finite():
		return _anchor
	return border + (border - point).normalized() * inward


# --- moving -------------------------------------------------------------------------

func _steer(to: Vector2, speed: float, delta: float, stop_at: float = 8.0) -> void:
	var rel := to - global_position
	var want := Vector2.ZERO
	if rel.length() > stop_at:
		want = rel.normalized() * minf(speed, rel.length() * 2.0)
	_vel = _vel.move_toward(want, acceleration * delta)


func _brake(delta: float) -> void:
	_vel = _vel.move_toward(Vector2.ZERO, acceleration * delta)


func _update_graze(delta: float) -> void:
	var center := _anchor
	if _sifting:
		_steer(_sift_spot, graze_speed * 1.5, delta)
		_sift_left -= delta
		_rustle_left -= delta
		if _rustle_left <= 0.0 and global_position.distance_to(_sift_spot) < 40.0:
			_rustle_left = 0.7
			if is_instance_valid(_sift_bush) and _sift_bush.has_method(&"rustle"):
				_sift_bush.call(&"rustle", 0.8)
			_sound(sift_stream, -8.0, randf_range(0.9, 1.1))
		if _sift_left <= 0.0:
			_sifting = false
			_sift_left = randf_range(sift_every.x, sift_every.y)
		return
	if not _wander.is_finite() or global_position.distance_to(_wander) < 20.0:
		_wander = center + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * lair_radius * 0.8
	_steer(_wander, graze_speed, delta)
	_sift_left -= delta
	if _sift_left <= 0.0:
		_start_sift()


## It drifts to a bush near its clearing and sifts it with a few tentacles.
func _start_sift() -> void:
	_sift_left = randf_range(sift_every.x, sift_every.y)
	var spots: Array[Array] = []
	for bush in bushes:
		if is_instance_valid(bush) and bush.global_position.distance_to(_anchor) <= sift_reach:
			spots.append([bush.global_position, bush])
	if spots.is_empty() and ground != null:
		for at in ground.resting_spots(_anchor, sift_reach):
			spots.append([at, null])
	if spots.is_empty():
		return
	var pick: Array = spots[randi() % spots.size()]
	var bush_at: Vector2 = pick[0]
	_sift_bush = pick[1]
	# The shadow beside the bush, on the clearing's side: the tentacles reach it.
	var toward := (_anchor - bush_at)
	_sift_spot = bush_at + (toward.normalized() if toward.length_squared() > 1.0 else Vector2.UP) * 70.0
	_sifting = true
	_sift_left = randf_range(sift_time.x, sift_time.y)
	_rustle_left = 0.0


func _update_fight(delta: float) -> void:
	var player := _player_node()
	if player == null:
		_brake(delta)
		return
	if phase < 1 and _over_sky() and not _travelling:
		_return_to = Vector2.INF
		_enter(State.RETURN)
		return
	var at := player.global_position
	if phase >= 1:
		_steer(_keep_from(at, follow_range), follow_speed, delta)
		_update_trail(delta)
	else:
		_hold_island(at, delta)
	if _try_orb(player):
		return
	if _try_attack(player):
		return


## The point `range` from the player on its side of them.
func _keep_from(at: Vector2, range_: Vector2) -> Vector2:
	var rel := global_position - at
	var distance := rel.length()
	if distance < 1.0:
		rel = Vector2.UP
		distance = 1.0
	return at + rel / distance * clampf(distance, range_.x, range_.y)


## Phase 1: over the island it holds, 200–300 from the player; the player gone to another one
## for leave_time, it flies after them.
func _hold_island(at: Vector2, delta: float) -> void:
	var theirs := _island_of(at)
	if _travelling:
		_steer(_keep_on_home(_keep_from(at, keep_range)), travel_speed, delta)
		if _island_of(global_position) == _home and _firm(global_position, shore_keep * 0.5):
			_travelling = false
		return
	if theirs == _home:
		_away = 0.0
	else:
		_away += delta
		if _away >= leave_time and theirs >= 0:
			_away = 0.0
			_home = theirs
			_travelling = true
			return
	_steer(_keep_on_home(_keep_from(at, keep_range)), hold_speed, delta)


func _update_return(delta: float) -> void:
	if not _over_sky() and _firm(global_position, 40.0):
		_back_to_fight()
		return
	if _state_time <= 0.0 or not _return_to.is_finite():
		_state_time = 0.5
		_return_to = _land_near(global_position, shore_keep + 20.0)
	_steer(_return_to, return_speed, delta, 0.0)


# --- the gas -------------------------------------------------------------------------

func _target_height() -> float:
	var h := rise_height - step_height * (BUBBLES - _lit())
	match _state:
		State.GRAZE, State.WAKE:
			h = rise_height
		State.SINK, State.LOW:
			h = low_height
		State.SWELL:
			h = low_height if _state_length - _state_time < swell_low else rise_height
	h = maxf(h, low_height)
	if _over_sky():
		h = maxf(h, sky_floor)
	return h


func _update_height(delta: float) -> void:
	var target := _target_height()
	var rate := sink_rate if target < _height else rise_rate
	_height = move_toward(_height, target, rate * delta)


## The gas goes all at once: it settles low.
func _start_sink() -> void:
	_cancel_attack()
	for i in BUBBLES:
		_bubbles[i] = Bubble.EMPTY
	_vel = Vector2.ZERO
	_enter(State.SINK, sink_time)
	_sound(sink_stream, 0.0)
	_puff(global_position, 14)


func _start_swell() -> void:
	_enter(State.SWELL, swell_time)
	_sound(swell_stream, -2.0)


## The bubbles light one by one; at the end all four burn and it rises.
func _update_swell() -> void:
	var share := _progress()
	var lit_now := int(floorf(share * BUBBLES + 0.001))
	for i in mini(lit_now, BUBBLES):
		if _bubbles[i] != Bubble.LIT:
			_bubbles[i] = Bubble.LIT
			_refresh_phase_line()
	if _state_time <= 0.0:
		for i in BUBBLES:
			_bubbles[i] = Bubble.LIT
		_orb_left = maxf(_orb_left, orb_first)
		_refresh_phase_line()
		_back_to_fight()


# --- the orbs -----------------------------------------------------------------------

## The bubble it let go is still flying.
func _orb_alive() -> bool:
	return is_instance_valid(_orb) and not _orb.is_burst()


## The bubble it let go (null: none flying).
func orb() -> NelvarJellyOrb:
	return _orb if _orb_alive() else null


func _orb_gap() -> float:
	return orb_gap_2 if phase >= 1 else orb_gap


## In its fight, one at a time: the lit bubble nearest the player comes off the dome and flies
## after them. The last one let go, it sinks once that one is gone (_physics_process).
func _try_orb(player: NelvarPlayer) -> bool:
	if _orb_left > 0.0 or _orb_alive() or _over_sky() or _travelling or _lit() == 0:
		return false
	var points := bubble_points()
	var best := -1
	for i in BUBBLES:
		if _bubbles[i] == Bubble.LIT and (best < 0 \
				or points[i].distance_to(player.global_position) < points[best].distance_to(player.global_position)):
			best = i
	_bubbles[best] = Bubble.EMPTY
	_orb_left = _orb_gap()
	var at := Vector2(points[best].x, global_position.y + 8.0)
	_orb = NelvarJellyOrb.new()
	_orb.speed = orb_speed
	_orb.turn_rate = orb_turn
	_orb.health = orb_health
	_orb.damage = orb_damage
	_orb.radius = orb_radius
	_orb.float_height = orb_float
	_orb.lit = bubble_lit
	_orb.glow = bubble_glow
	_orb.outline = outline_color
	_orb.shadow_color = shadow_color
	_orb.texel = pixel_size
	_orb.pop_stream = pop_stream
	_orb.launch(at, at.y - points[best].y, player.global_position - at, player)
	get_parent().add_child(_orb)
	_sound(bubble_stream, 0.0, randf_range(0.95, 1.1))
	_kick(Vector2(0.06, -0.08))
	_refresh_phase_line()
	orb_launched.emit(_lit())
	return true


# --- hits -----------------------------------------------------------------------------

## Flying it takes nothing: the hit glints off the dome (and wakes it). Deflated, all of it.
func _absorb(amount: float, _from: Vector2) -> float:
	if is_deflated():
		return amount
	if amount > 0.0:
		begin_fight()
		_glint()
	return 0.0


func _glint() -> void:
	if _glint_left > 0.0 or get_parent() == null:
		return
	_glint_left = glint_every
	_kick(Vector2(0.02, -0.02))
	NelvarPixelBurst.spawn(get_parent(), body_position() + Vector2(randf_range(-30.0, 30.0), -40.0), pearl_a, 5,
		Vector2(40.0, 110.0), 0.35, 90.0, 120.0)


func _on_boss_hurt() -> void:
	_kick(Vector2(0.03, -0.03))
	if _state == State.CARRY and _carrying:
		_carry_hits += 1
		if _carry_hits >= release_hits:
			_let_go()
			_back_to_fight()


## A push carries it off; it breaks off a lift, a squeeze or a hover (then it is steady a
## while), not what is already under way. Carrying, it holds on.
func _on_knockback() -> void:
	begin_fight()
	if _state == State.CARRY:
		_knockback_velocity = Vector2.ZERO
		return
	_kick(Vector2(0.05, -0.04))
	if _state in WINDUPS and _steady_left <= 0.0:
		_cancel_attack()
		_steady_left = steady_time
		_gap_left = attack_gap
		_back_to_fight()


## The Air Wanderer's wave: it carries it off like any push (carrying, it holds on), but
## breaks off nothing. Its compression (base wind_hold()) only hurts it: it takes it only
## deflated, when there is no grab to let go.
func wind_push(force: Vector2) -> void:
	if is_dead() or _state == State.CARRY:
		return
	begin_fight()
	super(force)
	_kick(Vector2(0.05, -0.04))


## Compression (only deflated) holds it where it lies: its attack is broken off, the player let go.
func _on_hold() -> void:
	begin_fight()
	_vel = Vector2.ZERO
	match _state:
		State.CARRY, State.LIFT, State.LASH, State.LASH_REST, State.SQUEEZE, State.RAIN, State.HOVER, State.GRAB, \
				State.MISS:
			_cancel_attack()
			_back_to_fight()


## Whatever it was getting ready or doing is dropped: the marks go, the rain's drops do not
## fall, the player is let go; that attack waits its cooldown again.
func _cancel_attack() -> void:
	match _state:
		State.LIFT, State.LASH, State.LASH_REST:
			_lash_cooldown_left = randf_range(lash_cooldown.x, lash_cooldown.y)
		State.SQUEEZE, State.RAIN:
			_rain_cooldown_left = _rain_pause()
		State.HOVER, State.GRAB, State.CARRY:
			_grab_cooldown_left = randf_range(grab_cooldown.x, grab_cooldown.y)
	_lash_mark.clear()
	_grab_mark.clear()
	_let_go()
	for drop in _drops.duplicate():
		if drop[3]:
			(drop[0] as Node).queue_free()
			_drops.erase(drop)


func _rain_pause() -> float:
	var range_ := rain_cooldown_2 if phase >= 1 else rain_cooldown
	return randf_range(range_.x, range_.y)


# --- the fight begins -------------------------------------------------------------------

func _on_fight_begun() -> void:
	_fight_time = 0.0
	_gap_left = maxf(_gap_left, attack_gap)
	_orb_left = maxf(_orb_left, orb_first)
	_grab_cooldown_left = maxf(_grab_cooldown_left, 0.0)
	_sifting = false
	_home = _island_of(global_position)
	if _home < 0 and lair_clearing.is_finite():
		_home = _island_of(lair_clearing)
	if _home < 0 and _player_alive():
		_home = _island_of(_player.global_position)
	if _state == State.GRAZE:
		_enter(State.WAKE, wake_time)
		_sound(wake_stream, 0.0)
		_kick(Vector2(-0.08, 0.1))


## May it attack the player now: in this order the grab, the rain, the lash.
func _try_attack(player: NelvarPlayer) -> bool:
	if _gap_left > 0.0 or _over_sky() or _travelling:
		return false
	var distance := player.global_position.distance_to(global_position)
	var on_foot := not player.is_airborne() and not player.is_falling()
	if _grab_cooldown_left <= 0.0 and _fight_time >= grab_first and distance < grab_range and on_foot \
			and player.is_grabbable():
		_start_hover(player)
		return true
	if _rain_cooldown_left <= 0.0 and distance < rain_range:
		_start_squeeze(player)
		return true
	if _lash_cooldown_left <= 0.0 and distance < lash_range:
		_start_lift(player)
		return true
	return false


# --- the lash ---------------------------------------------------------------------------

func _start_lift(player: NelvarPlayer) -> void:
	_lash_way = (player.global_position - global_position).normalized()
	if _lash_way == Vector2.ZERO:
		_lash_way = Vector2.DOWN
	_enter(State.LIFT, lift_time)
	_lash_mark.aim(global_position, _lash_way, lash_length, 0.0, false)
	_sound(lift_stream, -2.0)


func _update_lift(delta: float) -> void:
	_brake(delta)
	var locked := _state_time <= lash_lock
	var player := _player_node()
	if not locked and player != null:
		var want := (player.global_position - global_position).angle()
		_lash_way = Vector2.from_angle(rotate_toward(_lash_way.angle(), want, lash_turn * delta))
	_lash_mark.aim(global_position, _lash_way, lash_length, _progress(), locked)
	if _state_time <= 0.0:
		_lash()


## The tentacle comes down along the strip: the player on the ground on it is hurt, and the
## enemies on foot.
func _lash() -> void:
	_lash_mark.strike()
	_sound(lash_stream, 0.0)
	_quake(2.5, 0.15)
	var from := _lash_mark.start()
	var to := from + _lash_mark.way() * _lash_mark.length()
	var player := _player_node()
	if player != null and not player.is_airborne() and not player.is_falling() \
			and _lash_mark.covers(player.global_position, NelvarPlayer.BODY_RADIUS):
		player.take_damage(lash_damage, global_position)
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if enemy != self and not enemy is NelvarJellyTentacle and _lash_mark.covers(enemy.global_position, 12.0):
			enemy.take_damage(lash_enemy_damage, global_position)
	for i in 6:
		_puff(from.lerp(to, randf()), 2)
	if furrows != null and furrows.has_method(&"line") and not _over_sky(to):
		furrows.call(&"line", from + _lash_mark.way() * 30.0, to)
	_lash_cooldown_left = randf_range(lash_cooldown.x, lash_cooldown.y)
	_gap_left = attack_gap
	_enter(State.LASH, lash_time)


# --- the rain -----------------------------------------------------------------------------

func _start_squeeze(player: NelvarPlayer) -> void:
	_enter(State.SQUEEZE, squeeze_time)
	_sound(squeeze_stream, -1.0)
	var points: Array[Vector2] = []
	for i in drops:
		var at := Vector2.INF
		for attempt in 6:
			var try: Vector2
			if i < drops_near:
				try = player.global_position + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * near_reach
			else:
				try = global_position + Vector2.from_angle(randf() * TAU) * randf_range(far_reach.x, far_reach.y)
			if not _over_sky(try) and (ground == null or ground.is_walkable(try)):
				at = try
				break
		if at.is_finite():
			points.append(at)
	points.shuffle()
	for i in points.size():
		_add_drop(points[i], squeeze_time + rain_time * float(i) / maxf(points.size(), 1.0), drop_damage, puddle_life,
			true)
	_rain_cooldown_left = _rain_pause()


func _add_drop(at: Vector2, lead: float, damage: float, life: float, rain: bool) -> void:
	var mark := NelvarJellyDropMark.new()
	mark.setup(self)
	mark.radius = drop_radius
	mark.drop_color = puddle_color.lightened(0.2)
	mark.drop_dark = outline_color
	add_child(mark)
	mark.place(at, lead, minf(drop_lock, lead))
	_drops.append([mark, damage, life, rain])


func _has_rain() -> bool:
	for drop in _drops:
		if drop[3]:
			return true
	return false


## The drops count down; each that lands hurts whoever is in its circle on the ground and
## leaves a puddle.
func _update_drops(delta: float) -> void:
	for drop in _drops.duplicate():
		var mark: NelvarJellyDropMark = drop[0]
		if not mark.tick(delta):
			continue
		_drops.erase(drop)
		_land_drop(mark.point(), drop[1], drop[2])
		mark.create_tween().tween_callback(mark.queue_free).set_delay(NelvarRhinoMark.STRIKE_TIME + 0.05)


func _land_drop(at: Vector2, damage: float, life: float) -> void:
	_sound(drip_stream, -4.0, randf_range(0.9, 1.15), at)
	var player := _player_node()
	if player != null and not player.is_airborne() and not player.is_falling() \
			and _in_ellipse(player.global_position, at, drop_radius + NelvarPlayer.BODY_RADIUS):
		player.take_damage(damage, at)
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if not enemy is NelvarJellyTentacle and _in_ellipse(enemy.global_position, at, drop_radius + 8.0):
			enemy.take_damage(damage, at)
	if get_parent() != null and (ground == null or ground.is_walkable(at)):
		NelvarStingPuddle.spawn(get_parent(), at, drop_radius, life, puddle_burn, puddle_tick)
	NelvarPixelBurst.spawn(get_parent(), at, puddle_color, 6, Vector2(40.0, 110.0), 0.4, 80.0, 260.0)


## The point is in the circle of `radius` round `at`, squashed on the ground (×0.7 across).
static func _in_ellipse(point: Vector2, at: Vector2, radius: float) -> bool:
	return ((point - at) / Vector2(radius, radius * 0.7)).length_squared() <= 1.0


# --- the grab -----------------------------------------------------------------------------

func _start_hover(player: NelvarPlayer) -> void:
	_ring = player.global_position
	var border := ground.nearest_drop(_ring, edge_reach) if ground != null else Vector2.INF
	if border.is_finite() and border.distance_to(_ring) > 1.0:
		_throw_way = (border - _ring).normalized()
	else:
		_throw_way = (_ring - global_position).normalized()
		if _throw_way == Vector2.ZERO:
			_throw_way = Vector2.RIGHT
	_enter(State.HOVER, hover_time)
	_grab_mark.aim(_ring, _throw_way, 0.0, false)
	_sound(hover_stream, -2.0)


func _update_hover(delta: float) -> void:
	_brake(delta)
	var locked := _state_time <= ring_lock
	var player := _player_node()
	if not locked and player != null:
		_ring = _ring.move_toward(player.global_position, ring_speed * delta)
	_grab_mark.aim(_ring, _throw_way, _progress(), locked)
	if _state_time <= 0.0:
		_enter(State.GRAB, grab_time)


## The tentacle comes down on the ring: whoever is in it is taken up, else it slaps the grass.
func _grab() -> void:
	_grab_mark.strike()
	_grab_cooldown_left = randf_range(grab_cooldown.x, grab_cooldown.y)
	_gap_left = attack_gap
	var player := _player_node()
	if player != null and player.is_grabbable() \
			and _in_ellipse(player.global_position, _ring, ring_radius + NelvarPlayer.BODY_RADIUS) \
			and player.grab(self):
		_carrying = true
		_carry_hits = 0
		_carry_lift = 0.0
		_carry_from = player.global_position
		_carry_to = _carry_from + _throw_way * throw_distance
		_sound(grab_stream, 0.0)
		_enter(State.CARRY, carry_time)
		return
	_sound(lash_stream, -4.0, 0.8)
	_puff(_ring, 8)
	_enter(State.MISS, miss_time)


func _update_carry() -> void:
	_vel = Vector2.ZERO
	var player := _player as NelvarPlayer
	if not _carrying or not is_instance_valid(player) or not player.is_grabbed():
		_carrying = false
		_back_to_fight()
		return
	var elapsed := _state_length - _state_time
	var point := _carry_from
	if elapsed < carry_lift_time:
		var t := elapsed / maxf(carry_lift_time, 0.001)
		_carry_lift = carry_height * (1.0 - (1.0 - t) * (1.0 - t))
	else:
		var t := clampf((elapsed - carry_lift_time) / maxf(carry_time - carry_lift_time, 0.001), 0.0, 1.0)
		var along := t * t * (3.0 - 2.0 * t)
		point = _carry_from.lerp(_carry_to, along)
		_carry_lift = carry_height + sin(PI * along) * carry_height * 0.5
	player.carry_to(point, _carry_lift)
	if _state_time <= 0.0:
		_sound(throw_stream, 0.0)
		_let_go()
		_back_to_fight()


## The tentacle lets go: the player falls from where they are, unhurt by it.
func _let_go() -> void:
	if not _carrying:
		return
	_carrying = false
	var player := _player as NelvarPlayer
	if is_instance_valid(player) and player.is_grabbed():
		player.release(drop_fall, 0.0)


# --- phase 2 ------------------------------------------------------------------------------

func _enter_phase(index: int) -> void:
	if index < 1:
		return
	if _state == State.CARRY or _hold_left > 0.0:
		_crack_pending = true
		return
	_start_crack()


## Its dome cracks: three tentacles tear off and fall on the grass by it.
func _start_crack() -> void:
	_crack_pending = false
	_cancel_attack()
	_vel = Vector2.ZERO
	_enter(State.CRACK, crack_time)
	_sound(crack_stream, 0.0)
	_quake(5.0, 0.6)
	_rain_cooldown_left = minf(_rain_cooldown_left, _rain_pause())
	var parent := get_parent()
	if parent == null:
		return
	for i in torn:
		var rope := _ropes.ropes[ROPES - 1 - i * 2]
		rope.shown = false
		var at := _land_near(global_position + _rope_rest[ROPES - 1 - i * 2] * 0.9, 60.0)
		var tentacle := TENTACLE_SCENE.instantiate() as NelvarJellyTentacle
		tentacle.ground = ground
		tentacle.location_number = map_number()
		tentacle.position = (parent as Node2D).to_local(at) if parent is Node2D else at
		parent.add_child(tentacle)
		_tentacles.append(tentacle)
		_puff(at, 8)


## Phase 2: a drop falls behind it now and then, where it has been.
func _update_trail(delta: float) -> void:
	_trail_left -= delta
	if _trail_left > 0.0:
		return
	_trail_left = trail_every
	var way := _vel if _vel.length() > 20.0 else Vector2.ZERO
	if way == Vector2.ZERO:
		return
	var at := global_position - way.normalized() * trail_back
	if _over_sky(at) or (ground != null and not ground.is_walkable(at)):
		return
	_add_drop(at, trail_lead, drop_damage, trail_life, false)


func _phase_name() -> String:
	var base_name := super()
	if _state in [State.SINK, State.LOW] or (_lit() == 0 and not _orb_alive()):
		return "%s · сдулась" % base_name
	return "%s · %d" % [base_name, _lit()]


func _refresh_phase_line() -> void:
	if not is_node_ready():
		return
	var line := _phase_name()
	if line == _phase_line:
		return
	_phase_line = line
	if hud != null and _bar_up:
		hud.set_phase_line(line)


# --- the look -----------------------------------------------------------------------------

func _place_hurtbox() -> void:
	if _hurtbox != null:
		_hurtbox.position = Vector2(0.0, -_height - hurt_lift)


func _pose_now() -> Pose:
	var beat := int(fmod(_anim_time, pulse_time) / pulse_time * 4.0) % 4
	if _hold_left > 0.0:
		return Pose.LOW if _height < overhead_height else Pose.SQUEEZE_1
	match _state:
		State.SQUEEZE:
			return Pose.SQUEEZE_0 if _progress() < 0.4 else Pose.SQUEEZE_1
		State.RAIN:
			return Pose.SQUEEZE_1
		State.SINK:
			return Pose.SPENT if _progress() < 0.5 else Pose.LOW
		State.LOW:
			return Pose.LOW
		State.SWELL:
			return Pose.SWELL_0 if _progress() < 0.5 else Pose.SWELL_1
		State.WAKE:
			return Pose.SWELL_1 if _progress() < 0.5 else Pose.PULSE_0
		State.CRACK:
			return Pose.PULSE_2
	return [Pose.PULSE_0, Pose.PULSE_1, Pose.PULSE_2, Pose.PULSE_3][beat]


func _update_look(delta: float) -> void:
	_spring(delta, 60.0, 8.0)
	var pose := _pose_now()
	if pose != _pose or body.texture == null:
		_pose = pose
		body.texture = NelvarSkyJellyArt.body(_look, pose)
		crack_sprite.texture = NelvarSkyJellyArt.cracks(_look, pose)
	var frame := int(_anim_time * 4.0)
	sheen_sprite.texture = NelvarSkyJellyArt.sheen(_look, _pose, frame)
	sheen_sprite.modulate = pearl_a.lerp(pearl_b, 0.5 + 0.5 * sin(_anim_time * 0.9))
	crack_sprite.visible = phase >= 1
	var high := _height > overhead_height
	visual.z_index = 2 if high else 0
	_ropes.z_index = 1 if high else 0
	visual.position = (Vector2(0.0, -_height) / pixel_size).round() * pixel_size
	visual.scale = (Vector2.ONE + _pulse) * _appear
	var share := clampf(_height / maxf(rise_height, 1.0), 0.0, 1.0)
	shadow.scale = Vector2.ONE * lerpf(0.75, 1.15, share) * _appear
	shadow.modulate.a = lerpf(1.35, 0.7, share)
	_bubble_view.points = NelvarSkyJellyArt.bubble_points(_pose)
	for i in _bubble_view.points.size():
		_bubble_view.points[i] *= pixel_size
	_bubble_view.states = _bubbles
	_bubble_view.beat = _anim_time * 4.0
	_bubble_view.queue_redraw()


## The ropes: roots along the front of the rim; tips dragging after the shadow over the
## ground (over the sky they hang into the clouds), the lashing one raised and then along its
## strip, the grabbing one over the ring and then holding the player, a few on the bush it
## sifts. Dragging tips leave furrows.
func _place_ropes(delta: float, snap: bool) -> void:
	var roots := NelvarSkyJellyArt.rim_points(_pose, ROPES)
	var rim := visual.global_position
	var spread := 1.0
	if _state in [State.LOW, State.SINK] or (_hold_left > 0.0 and _height < overhead_height):
		spread = 1.35
	var follow := 1.0 if snap else minf(1.0, delta * 2.5)
	var over_sky := _over_sky()
	var player := _player as NelvarPlayer
	for i in ROPES:
		var rope := _ropes.ropes[i]
		rope.root = rim + roots[i] * pixel_size * visual.scale
		rope.bend = Vector2.INF
		rope.glow = 0.0
		rope.sway = 1.0
		var target := global_position + _rope_rest[i] * spread
		var lift := -40.0 if over_sky else 0.0
		if i == LASH_ROPE and _state == State.LIFT:
			target = global_position + _lash_way * 30.0
			lift = _height + 40.0 + 20.0 * _progress()
			rope.glow = _progress()
		elif i == LASH_ROPE and (_state == State.LASH or _state == State.LASH_REST):
			target = _lash_mark.start() + _lash_mark.way() * _lash_mark.length()
			rope.bend = _lash_mark.start() + _lash_mark.way() * 40.0
			lift = 0.0
			rope.sway = 0.2
			follow = 1.0
		elif i == GRAB_ROPE and _state == State.HOVER:
			target = _ring
			lift = 80.0
			rope.glow = _progress() * 0.5
		elif i == GRAB_ROPE and (_state == State.GRAB or _state == State.MISS):
			target = _ring
			lift = 4.0
		elif i == GRAB_ROPE and _state == State.CARRY and is_instance_valid(player):
			target = player.global_position
			lift = player.grab_height() + 22.0
			rope.sway = 0.3
		elif _sifting and i in [2, 3, 5] and _sift_spot.is_finite():
			var bush := _sift_bush.global_position if is_instance_valid(_sift_bush) else _sift_spot
			target = bush + Vector2(float(i - 3) * 12.0, -4.0)
			lift = 6.0 + 6.0 * sin(_anim_time * 5.0 + i)
		var hard := i == LASH_ROPE and _state in [State.LIFT, State.LASH, State.LASH_REST] \
			or i == GRAB_ROPE and _state in [State.HOVER, State.GRAB, State.CARRY]
		var keep := follow if not hard else minf(1.0, delta * 14.0 + (1.0 if snap else 0.0))
		if i == LASH_ROPE and _state == State.LASH:
			keep = 1.0
		rope.tip = rope.tip.lerp(target, keep) if not snap else target
		rope.lift = lerpf(rope.lift, lift, keep) if not snap else lift
		if furrows != null and not snap and rope.shown:
			var key := get_instance_id() * 16 + i
			if rope.lift < 3.0 and rope.lift > -1.0 and not over_sky and not hard:
				furrows.call(&"trace", key, rope.tip)
			else:
				furrows.call(&"lift", key)
	_ropes.time = _anim_time


func _update_sounds(_delta: float) -> void:
	var beat := int(_anim_time / pulse_time)
	if beat != _pulse_beat:
		_pulse_beat = beat
		if _player_alive() and _player.global_position.distance_to(global_position) < 700.0:
			_sound(pulse_stream, -12.0, randf_range(0.95, 1.05))
	hum_sound.volume_db = -4.0 if _fighting else -8.0


func _sound(stream: AudioStream, volume: float, pitch: float = 1.0, at: Vector2 = Vector2.INF) -> void:
	NelvarOneShotSound.play(get_parent(), stream, global_position if not at.is_finite() else at, volume, pitch, 0.0)


func _puff(at: Vector2, count: int) -> void:
	for i in count:
		var way := Vector2.from_angle(randf() * TAU)
		_dust.emit(at + way * randf_range(4.0, 30.0), Vector2(way.x * 70.0, way.y * 30.0 - 30.0), dust_color,
			randf_range(0.4, 0.8), 1 + i % 2, 20.0)


func _quake(strength: float, time: float) -> void:
	if _player_alive() and _player.has_method(&"shake_camera") \
			and _player.global_position.distance_to(global_position) < 900.0:
		_player.call(&"shake_camera", strength, time)


# --- death ---------------------------------------------------------------------------------

func _break_off() -> void:
	_cancel_attack()
	for drop in _drops:
		(drop[0] as Node).queue_free()
	_drops.clear()
	if _orb_alive():
		_orb.pop()
	_fade_out(hum_sound, 0.5)
	_hurtbox.set_deferred("monitorable", false)
	_hurtbox.set_deferred("collision_layer", 0)
	for tentacle in _tentacles:
		if is_instance_valid(tentacle) and not tentacle.is_dead():
			tentacle.take_damage(LETHAL_DAMAGE)


## It deflates, settles onto the grass and spreads in a pink pool, its bubbles going out one by
## one; the pool fades. Over the sky it sinks into the clouds.
func _on_death() -> void:
	_vel = Vector2.ZERO
	set_process(false)
	_quake(4.0, 0.5)
	var over_sky := _over_sky()
	var tween := create_tween()
	var step := death_duration / 4.0
	for i in 4:
		tween.tween_callback(_show_pose.bind(Pose.DEATH_0 + i))
		tween.parallel().tween_method(_sink_dead, _height * (1.0 - i / 4.0), _height * (1.0 - (i + 1) / 4.0), step)
		tween.parallel().tween_callback(_dim_bubble.bind(i)).set_delay(step * 0.5)
	if over_sky:
		tween.tween_property(visual, "position:y", visual.position.y + 200.0, 1.2)
		tween.parallel().tween_property(self, "modulate:a", 0.0, 1.2)
	else:
		tween.tween_property(self, "modulate:a", 0.0, 4.0)
	tween.tween_callback(_finish_death)


func _show_pose(pose: int) -> void:
	_pose = pose as Pose
	body.texture = NelvarSkyJellyArt.body(_look, pose)
	crack_sprite.texture = NelvarSkyJellyArt.cracks(_look, pose)
	sheen_sprite.visible = false
	_bubble_view.points = NelvarSkyJellyArt.bubble_points(pose)
	for i in _bubble_view.points.size():
		_bubble_view.points[i] *= pixel_size
	_bubble_view.queue_redraw()
	_place_ropes(0.0, true)
	for rope in _ropes.ropes:
		rope.sway = 0.0
	_ropes.queue_redraw()


func _sink_dead(h: float) -> void:
	_height = h
	visual.position = (Vector2(0.0, -_height) / pixel_size).round() * pixel_size
	visual.z_index = 0
	_ropes.z_index = 0


func _dim_bubble(i: int) -> void:
	if i < _bubbles.size():
		_bubbles[i] = Bubble.EMPTY
	_bubble_view.states = _bubbles
	_bubble_view.queue_redraw()


func _finish_death() -> void:
	if _leave_behind(_dust):
		_dust.release()
	queue_free()
