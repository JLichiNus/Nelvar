class_name NelvarFireGiant
extends NelvarMiniBoss
## Огненный гигант: the volcano's mini-boss (GDD §4.17, ENEMIES.md «Огненный гигант»). A giant
## of red-hot boulders held together by magma, a third of the screen tall and slow (a step of
## walk_speed, the player runs at 300). Open from every side: no armour. Touching it is safe;
## only its attacks hurt.
##
## 1. Heat (`heat`, 0..heat_max) is the fight. Its big attacks spend it (the wave, the fists,
##    the throw), and every hurt_share of its health lost takes hurt_heat. Hot, its seams
##    burn, it leaves blots of lava behind (every second step) and has every attack. At 0 it
##    cools (COOLING): its seams go grey from the top down. Cooled (COOLED, cooled_time) it
##    takes cooled_scale, stands where it is and strikes with its fists only, its seams
##    lighting again from the feet up; compression holds the time. Then it bursts with steam
##    (STEAM: its seams flash white over steam_warn, a ring shows), bakes a lost boulder anew
##    and is hot again.
## 2. In its lair (HEAP) it lies as a heap of glowing boulders by the lava, now and then rising
##    half up to pour lava over itself (SCOOP); its rumble is heard off the screen. The player
##    near and in sight, or a hit, wakes it (WAKE); the first hit on the heap is doubled.
## 3. In the fight (FIGHT) it keeps keep_range and picks, in this order: the fists (the player
##    close in front), the wave (the player at mid range; hot), the volley (mid to far, seen;
##    hot), the throw (the player far, or where it cannot walk; hot), pulling a thrown boulder
##    back (hot). attack_gap between two.
## 4. Fists (FISTS_UP → FISTS_STUCK). Both fists over its head, two circles before it
##    (NelvarFistMark) turning with it and locking; the blow; lava comes out between them.
##    Hot, the circles are bigger (fist_hot_radius) and, the player still near, a second
##    blow follows at once (fist_combo, a short windup); the last blow sticks in the rock.
## 4a. Volley (VOLLEY_WINDUP → VOLLEY). It breaks a lump off its shoulder and throws a fan of
##    red-hot shards (NelvarGiantShard): the middle one on the player, each with a fixed
##    circle; landing they hurt and leave small blots of lava. Five, in phase 2 seven.
## 5. Wave (WAVE_SETUP → WAVE_WINDUP → WAVE). It steps where the lava is behind the player
##    (NelvarGround.nearest_drop), winds up with a strip on the floor (NelvarWaveMark) and
##    sends a roll of red-hot rubble along it: whoever is in it is hurt and shoved.
## 6. Throw (THROW_WINDUP → THROW). It has 4 boulders to throw (slots; none drawn on its
##    body: one shows in its fist as it winds up) and throws one at a circle following the player (NelvarGiantBoulder). The boulder lies hot,
##    and later rolls back to it along a thread of magma (PULL), hurting whoever is in the
##    way. A boulder broken or pushed into the lava is lost and hurts the giant; every burst
##    of steam after cooling bakes a lost one anew.
## 7. Phase 2 «Извержение» (half its health): ERUPT, then it wades the lava as shallows, the
##    last blow of its fists sends three cracks of lava ahead (NelvarLavaSplashes.add_crack)
##    and a ring of shock running outward (NelvarShockMark), it throws two boulders and
##    seven shards.
## 8. Cannot reach the player for unreachable_time: a heavy leap to them (LEAP), no blow.
## 9. Lava does not burn it nor drown it (fall()): in phase 1 it walks out to the shore.
##
## On the map: NelvarCraterMain puts it in its lair (lair_rest, lair_face) with the map's
## ground; its blots go through the ground's landing host (NelvarLavaSplashes).

const DUST_SCRIPT := preload("res://enemies/runner/runner_dust.gd")
const BOULDER_SCENE := preload("res://enemies/fire_giant/giant_boulder.tscn")
const SHARD_SCRIPT := preload("res://enemies/fire_giant/giant_shard.gd")
const SHADER := preload("res://enemies/fire_giant/fire_giant.gdshader")
## Art canvas in texels; PIVOT is its feet's middle on it, at the Visual's origin.
const CANVAS := Vector2i(112, 128)
const PIVOT := Vector2(56.0, 112.0)
const DIRECTIONS := 16
const STEER_ANGLES: Array[float] = [0.0, 0.4, -0.4, 0.8, -0.8, 1.3, -1.3, 1.9, -1.9]
## The hurtbox's middle over the feet (the body is drawn up off them).
const HURTBOX_LIFT := 95.0
## Boulders on its shoulders and back.
const SLOTS := 4
## Its trail of blots: their group and how many at once (NelvarLavaSplashes.add_blot).
const TRAIL_GROUP := &"giant_trail"
const MAX_TRAIL_BLOTS := 6

enum State { HEAP, SCOOP, WAKE, FIGHT, FISTS_UP, FISTS_STUCK, WAVE_SETUP, WAVE_WINDUP, WAVE,
	THROW_WINDUP, THROW, PULL, COOLING, COOLED, STEAM, STAGGER, ERUPT,
	LEAP_CROUCH, LEAP, LEAP_LAND, VOLLEY_WINDUP, VOLLEY }
enum Pose { HEAP_0, HEAP_1, RISE_HALF, SCOOP, WAKE_0, WAKE_1, WAKE_2, STAND, STAND_1, STAND_2,
	WALK_0, WALK_1, WALK_2, WALK_3, WALK_4, WALK_5, WALK_6, WALK_7, FISTS_UP, FISTS_DOWN_0,
	FISTS_DOWN_1, WAVE_BACK, WAVE_SWEEP, THROW_UP, THROW, PULL, STAGGER, ERUPT, CROUCH, AIR, LAND, DEATH_0, DEATH_1, DEATH_2 }

@export_category("Body")
@export var body_radius: float = 56.0
@export var hurtbox_radius: float = 80.0
@export var wake_time: float = 1.5

@export_category("Heat")
@export var heat_max: float = 100.0
@export var wave_heat: float = 35.0
@export var fist_heat: float = 20.0
@export var throw_heat: float = 20.0
## Every hurt_share of its health lost takes hurt_heat.
@export var hurt_heat: float = 10.0
@export var hurt_share: float = 0.05
@export var cooling_time: float = 0.8
@export var cooled_scale: float = 1.5
## Cooled this long (after cooling_time), then it bursts with steam and is hot again.
@export var cooled_time: float = 5.0
@export var stagger_time: float = 1.0
## After a push broke something off, pushes break nothing for this long.
@export var steady_time: float = 6.0
@export var steam_warn: float = 0.6
@export var steam_radius: float = 130.0
@export var steam_damage: float = 6.0
@export var steam_enemy_damage: float = 10.0
@export var steam_push: float = 360.0
## Its trail while hot: a blot every trail_every steps, no sooner than trail_gap.
@export var trail_every: int = 2
@export var trail_gap: float = 0.8
@export var trail_radius: float = 26.0
@export var trail_warn: float = 0.35

@export_category("Movement")
@export var walk_speed: float = 105.0
@export var walk_speed_2: float = 120.0
@export var lava_speed: float = 95.0
@export var turn_rate: float = 2.4
@export var acceleration: float = 500.0
@export var keep_range := Vector2(120.0, 260.0)
## A step ahead must be this clear; lava narrower than step_over is stepped over.
@export var step_probe: float = 70.0
@export var step_over: float = 40.0
## No closer to the player in this long (and unhurt): it leaps to them.
@export var unreachable_time: float = 15.0
@export var attack_gap: float = 0.5

@export_category("Fists")
@export var fist_range: float = 150.0
@export var fist_arc: float = 50.0
@export var fist_cooldown: float = 1.4
@export var fist_windup: float = 0.6
@export var fist_lock_time: float = 0.25
@export var fist_radius: float = 50.0
## The circles while it is hot (cooled: fist_radius); fist_apart grows with them.
@export var fist_hot_radius: float = 62.0
@export var fist_reach: float = 120.0
@export var fist_apart: float = 42.0
@export var fist_damage: float = 50.0
@export var fist_enemy_damage: float = 30.0
@export var fist_push: float = 380.0
@export var fist_stuck: float = 0.7
## Hot, it strikes fist_combo times in a row while the player is within fist_again_reach:
## fist_recover with its fists down, then fist_again_windup (locked for the last
## fist_again_lock) for the next blow. Only the last blow sticks, spends heat, opens cracks.
@export var fist_combo: int = 2
@export var fist_again_reach: float = 230.0
@export var fist_recover: float = 0.25
@export var fist_again_windup: float = 0.5
@export var fist_again_lock: float = 0.15
@export var fist_lava_radius: float = 34.0
@export var fist_lava_warn: float = 0.9

@export_category("Wave")
@export var wave_range := Vector2(150.0, 420.0)
@export var wave_cooldown := Vector2(5.5, 7.5)
## Where it stands to have the lava behind the player: this far from them, looking for lava
## this near them, at most wave_setup_time on the way.
@export var wave_stand: float = 240.0
@export var wave_drop_reach: float = 260.0
@export var wave_setup_time: float = 2.0
@export var wave_windup: float = 0.8
@export var wave_lock_time: float = 0.3
@export var wave_turn: float = 1.2
@export var wave_width: float = 84.0
@export var wave_beyond: float = 120.0
@export var wave_speed: float = 900.0
@export var wave_damage: float = 25.0
## The shove's distance and time (NelvarPlayer.shove: the push dies down evenly).
@export var wave_shove: float = 110.0
@export var wave_shove_time: float = 0.35
@export var wave_enemy_damage: float = 15.0
@export var wave_enemy_push: float = 500.0

@export_category("Throw")
@export var throw_range := Vector2(380.0, 800.0)
@export var throw_cooldown := Vector2(4.0, 5.5)
## The player where it cannot walk this long: it throws sooner (any range to throw_range.y).
@export var throw_early: float = 2.0
@export var throw_windup: float = 0.7
@export var throw_hold: float = 0.5
@export var throw_flight: float = 0.75
@export var throw_height: float = 160.0
@export var throw_lock_time: float = 0.3
@export var throw_radius: float = 60.0
@export var throw_follow: float = 260.0
@export var throw_lead: float = 0.5
@export var throw_apart: float = 140.0
@export var throw_damage: float = 40.0
@export var throw_enemy_damage: float = 30.0
## At most this many boulders off its body at once.
@export var boulders_out: int = 2
@export var boulder_health: float = 300.0
## A boulder broken or pushed into the lava takes this share of its health.
@export var boulder_share: float = 0.03
@export var boulder_rest: float = 4.0
@export var boulder_thread: float = 0.7
@export var boulder_roll: float = 520.0
@export var boulder_damage: float = 30.0
@export var boulder_crumble: float = 12.0

@export_category("Volley")
## The volley of shards: the player in volley_range (and seen), hot; volley_count shards in a
## fan of ±volley_spread degrees (phase 2: _2), the middle one on the player, the others
## scattered ±volley_scatter along their line; from the middle outward volley_gap apart.
@export var volley_range := Vector2(240.0, 650.0)
@export var volley_cooldown := Vector2(6.0, 8.0)
@export var volley_heat: float = 15.0
@export var volley_windup: float = 0.6
@export var volley_hold: float = 0.4
@export var volley_count: int = 5
@export var volley_count_2: int = 7
@export var volley_spread: float = 28.0
@export var volley_spread_2: float = 40.0
@export var volley_scatter: float = 45.0
@export var volley_gap: float = 0.08
@export var shard_flight: float = 0.8
@export var shard_height: float = 110.0
@export var shard_radius: float = 38.0
@export var shard_damage: float = 15.0
@export var shard_enemy_damage: float = 15.0
@export var shard_lava_radius: float = 20.0
@export var shard_lava_warn: float = 0.3

@export_category("Eruption")
@export var erupt_time: float = 1.5
@export var crack_count: int = 3
@export var crack_spread: float = 25.0
@export var crack_length: float = 280.0
@export var crack_width: float = 26.0
@export var crack_warn: float = 0.7
@export var crack_damage: float = 15.0
## The ring of shock from its fists' last blow (phase 2): it runs out from the fists'
## circle at ring_speed to ring_reach; on the ground in its band of ring_width the player
## is hurt and shoved out (once), the enemies hurt and thrown.
@export var ring_speed: float = 420.0
@export var ring_reach: float = 320.0
@export var ring_width: float = 28.0
@export var ring_damage: float = 15.0
@export var ring_shove: float = 70.0
@export var ring_enemy_damage: float = 10.0
@export var ring_enemy_push: float = 300.0

@export_category("Leap")
@export var leap_crouch: float = 0.8
@export var leap_time_max: float = 1.2
@export var leap_speed: float = 700.0
@export var leap_height: float = 120.0
@export var leap_radius: float = 110.0
@export var leap_follow: float = 260.0
@export var leap_lock_time: float = 0.5
@export var leap_push: float = 380.0
@export var leap_land_time: float = 0.8

@export_category("Lair")
## Lying in its lair it pours lava over itself this often.
@export var scoop_every := Vector2(10.0, 15.0)
@export var scoop_rise: float = 1.0
@export var scoop_time: float = 2.5

@export_category("Visual")
@export_range(1, 8, 1) var pixel_size: int = 3
@export var outline_color := Color("0d0706")
@export var rock_dark := Color8(38, 26, 24)
@export var rock_color := Color8(74, 56, 50)
@export var rock_light := Color8(124, 108, 98)
@export var rock_ash := Color8(176, 166, 154)
@export var seam_hot := Color8(255, 118, 24)
@export var seam_bright := Color8(255, 222, 96)
@export var seam_cool := Color8(96, 90, 86)
@export var seam_flash := Color(1.0, 1.0, 0.94)
@export var core_color := Color8(255, 246, 176)
@export var lava_color := Color8(255, 140, 30)
@export var shadow_color := Color(0.0, 0.0, 0.0, 0.34)
@export var dust_color := Color(0.33, 0.28, 0.26)
@export var dust_light := Color(0.52, 0.47, 0.44)
@export var spark_color := Color(1.0, 0.7, 0.25)
@export var steam_color := Color(0.86, 0.84, 0.82)
@export var mark_color := Color(1.0, 0.86, 0.62, 0.9)
@export var mark_lock_color := Color(1.0, 1.0, 1.0, 1.0)
@export var mark_dark := Color(0.08, 0.03, 0.01, 0.78)

@export_category("Sound")
@export var step_stream: AudioStream
@export var rumble_stream: AudioStream
@export var rise_stream: AudioStream
@export var hiss_stream: AudioStream
@export var steam_stream: AudioStream
@export var cool_stream: AudioStream
@export var raise_stream: AudioStream
@export var slam_stream: AudioStream
@export var crack_stream: AudioStream
@export var wave_windup_stream: AudioStream
@export var wave_stream: AudioStream
@export var tear_stream: AudioStream
@export var throw_stream: AudioStream
@export var boulder_land_stream: AudioStream
@export var boulder_hum_stream: AudioStream
@export var boulder_roll_stream: AudioStream
@export var boulder_break_stream: AudioStream
@export var boulder_sink_stream: AudioStream
@export var roar_stream: AudioStream
@export var crouch_stream: AudioStream
@export var land_stream: AudioStream
@export var step_gap: float = 0.6
## The camera shakes with its steps while the player is this near.
@export var shake_range: float = 300.0

## Where it lies in its lair and the way it faces there (into the lava); INF: where it was put.
var lair_rest := Vector2.INF
var lair_face := Vector2.RIGHT
## Who makes its lava (NelvarLavaSplashes: add_blot, add_crack); null: the ground's landing host.
var splashes: Object
var heat := 100.0

## The giants alive (flares()).
static var _giants: Array[NelvarFireGiant] = []

var _state := State.HEAP
var _state_time := 0.0
var _state_length := 0.0
## The way it looks, radians (screen: 0 right, PI/2 down).
var _facing := PI * 0.5
var _move_velocity := Vector2.ZERO
var _side := 1.0
var _fist_cooldown_left := 0.0
var _wave_cooldown_left := 0.0
var _throw_cooldown_left := 0.0
var _volley_cooldown_left := 0.0
var _gap_left := 0.0
var _steady_left := 0.0
var _scoop_left := 0.0
## Its health a hit ago (what the hit took).
var _last_health := 0.0
## It has cooled and is cooled for _cooled_left more.
var _cooled := false
var _cooled_left := 0.0
var _scoops_done := 0
## Phase 2 came while it could not erupt (held, in the air).
var _erupt_pending := false
## The dead end: the nearest it has come to the player lately, and how long since.
var _best_distance := INF
var _no_reach_time := 0.0
var _blocked_time := 0.0
## Fists: locked, how long before the blow they lock, which blow of the row, another to come.
var _fists_locked := false
var _fist_lock := 0.25
var _fist_blow := 0
var _fist_again := false
## The ring of shock (phase 2): running, its middle, how far out, whom it hit.
var _ring_on := false
var _ring_at := Vector2.ZERO
var _ring_radius := 0.0
var _ring_hit_player := false
var _ring_struck := {}
## The volley's shards in the air.
var _shards: Array[NelvarGiantShard] = []
## Wave: where it stands, its way, how long, how far it has rolled, whom it hit.
var _wave_stand := Vector2.INF
var _wave_dir := Vector2.RIGHT
var _wave_from := Vector2.ZERO
var _wave_length := 0.0
var _wave_front := 0.0
var _wave_locked := false
var _wave_struck := {}
var _wave_hit_player := false
## Boulders: which slots hold one, the ones off its body, the ones it winds up to throw, the
## one it pulls back.
var _slots: Array[bool] = []
var _boulders: Array[NelvarGiantBoulder] = []
var _throwing: Array[NelvarGiantBoulder] = []
var _pulling: NelvarGiantBoulder
## Cracks: their lines, the time left before they open.
var _cracks: Array[PackedVector2Array] = []
var _crack_left := 0.0
## Leap: from, to, how long, height now.
var _leap_from := Vector2.ZERO
var _leap_to := Vector2.ZERO
var _leap_time := 1.0
var _height := 0.0
## Its lost-in-the-lava walk out (phase 1).
var _wading_out := false
var _step_left := 0.0
var _steps := 0
var _last_blot := -100.0
var _anim_time := 0.0
var _phase_offset := 0.0
var _pose := -1
var _painted := -1
var _death_fill := 1.0
var _look: NelvarFireGiantArt.Look
var _material: ShaderMaterial
var _dust: NelvarRunnerDust
var _fist_mark: NelvarFistMark
var _wave_mark: NelvarWaveMark
var _steam_mark: NelvarSteamMark
var _crack_mark: NelvarCrackMark
var _ring_mark: NelvarShockMark
var _leap_mark: NelvarLandingMark
var _hurtbox: NelvarEnemyHurtbox

@onready var shadow_sprite: Sprite2D = $Shadow/Sprite
@onready var body: Sprite2D = $Visual/Body
@onready var rumble_sound: AudioStreamPlayer2D = $RumbleSound


func _ready() -> void:
	super()
	_last_health = health
	_side = 1.0 if randf() < 0.5 else -1.0
	_phase_offset = randf() * TAU
	heat = heat_max
	_slots.clear()
	for i in SLOTS:
		_slots.append(true)
	if lair_face != Vector2.ZERO:
		_facing = lair_face.angle()
	_look = NelvarFireGiantArt.look_of(self)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	for key: String in ["seam_hot", "seam_bright", "seam_cool", "seam_flash", "core_color",
			"lava_color"]:
		_material.set_shader_parameter(key, get(key))
	body.material = _material
	body.scale = Vector2.ONE * pixel_size
	body.offset = Vector2(CANVAS) * 0.5 - PIVOT
	shadow_sprite.texture = NelvarEnemyArt.texture("giant_shadow|%s" % shadow_color,
		NelvarEnemyArt.shadow.bind(Vector2(30.0, 14.0), shadow_color))
	shadow_sprite.scale = Vector2.ONE * pixel_size
	rumble_sound.stream = rumble_stream
	_hurtbox = NelvarEnemyHurtbox.new()
	_hurtbox.name = "Hurtbox"
	_hurtbox.enemy = self
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = hurtbox_radius
	shape.shape = circle
	_hurtbox.add_child(shape)
	add_child(_hurtbox)
	(collision_shape.shape as CircleShape2D).radius = body_radius
	_fist_mark = NelvarFistMark.new()
	_fist_mark.setup(self)
	_fist_mark.radius = fist_radius
	add_child(_fist_mark)
	_wave_mark = NelvarWaveMark.new()
	_wave_mark.setup(self)
	_wave_mark.width = wave_width
	_wave_mark.glow = Color(seam_hot, 0.95)
	add_child(_wave_mark)
	_steam_mark = NelvarSteamMark.new()
	_steam_mark.setup(self)
	_steam_mark.radius = steam_radius
	add_child(_steam_mark)
	_crack_mark = NelvarCrackMark.new()
	_crack_mark.setup(self)
	_crack_mark.glow = seam_bright
	add_child(_crack_mark)
	_ring_mark = NelvarShockMark.new()
	_ring_mark.setup(self)
	_ring_mark.glow = seam_bright
	_ring_mark.fill = seam_hot
	_ring_mark.width = ring_width
	add_child(_ring_mark)
	_leap_mark = NelvarLandingMark.new()
	_leap_mark.setup(self)
	_leap_mark.radius = leap_radius
	add_child(_leap_mark)
	_dust = DUST_SCRIPT.new()
	add_child(_dust)
	_scoop_left = randf_range(scoop_every.x * 0.3, scoop_every.y * 0.6)
	_enter(State.HEAP)
	NelvarFireGiantArt.warm(_look)
	_place_hurtbox()
	_update_look(0.0)


func _enter_tree() -> void:
	if not _giants.has(self):
		_giants.append(self)
	if is_node_ready():
		NelvarFireGiantArt.warm(_look)
		if rumble_sound.stream != null and not is_dead():
			rumble_sound.play()


func _exit_tree() -> void:
	_giants.erase(self)
	NelvarFireGiantArt.stop_warming()


## Light on the ground round the giants (NelvarCraterMain adds it to its glow and haze): the
## burning seams of a hot one, the white flash before its steam, the core of its second
## phase. (x, y, radius, strength), world units.
static func flares() -> Array[Vector4]:
	var result: Array[Vector4] = []
	for giant in _giants:
		if giant.is_dead() or not giant.is_inside_tree():
			continue
		var at := giant.global_position
		if giant._state == State.STEAM:
			result.append(Vector4(at.x, at.y, giant.steam_radius * 1.3, 0.6 + giant._progress() * 0.9))
		elif giant.is_hot():
			result.append(Vector4(at.x, at.y, 120.0, 0.25 + 0.55 * giant.heat / maxf(giant.heat_max, 1.0)))
		if giant.phase >= 1:
			result.append(Vector4(at.x, at.y - 40.0, 60.0, 0.6))
	return result


func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_update_boss(delta)
	_fist_cooldown_left -= delta
	_wave_cooldown_left -= delta
	_throw_cooldown_left -= delta
	_volley_cooldown_left -= delta
	_gap_left -= delta
	_steady_left -= delta
	_update_cracks(delta)
	_update_ring(delta)
	if _hold_left > 0.0:
		_move_velocity = Vector2.ZERO
		if _count_hold(delta) and _erupt_pending:
			_erupt_pending = false
			_start_erupt()
	else:
		_state_time -= delta
		if _cooled:
			_cooled_left -= delta
		match _state:
			State.HEAP:
				_update_heap(delta)
			State.SCOOP:
				_update_scoop(delta)
			State.WAKE, State.COOLING, State.STAGGER, State.ERUPT, State.LEAP_LAND, State.THROW, State.VOLLEY:
				_brake(delta)
				if _state_time <= 0.0:
					_end_pause()
			State.FIGHT:
				_update_fight(delta)
			State.FISTS_UP:
				_update_fists_up(delta)
			State.FISTS_STUCK:
				_move_velocity = Vector2.ZERO
				if int(_state_time * 6.0) != int((_state_time + delta) * 6.0):
					_rubble(_fist_point(), 2, 60.0)
				if _state_time <= 0.0:
					_fists_again()
			State.WAVE_SETUP:
				_update_wave_setup(delta)
			State.WAVE_WINDUP:
				_update_wave_windup(delta)
			State.WAVE:
				_update_wave(delta)
			State.THROW_WINDUP:
				_update_throw_windup(delta)
			State.VOLLEY_WINDUP:
				_update_volley_windup(delta)
			State.PULL:
				_update_pull(delta)
			State.COOLED:
				_update_cooled(delta)
			State.STEAM:
				_update_steam(delta)
			State.LEAP_CROUCH:
				_brake(delta)
				if _state_time <= 0.0:
					_leap()
			State.LEAP:
				_update_leap(delta)
				return
	velocity = _move_velocity + _knockback_velocity
	move_and_slide()
	_settle_knockback(delta)
	_place_hurtbox()
	# Lost in the lava in phase 1, it wades only until it is out on firm ground.
	if _wading_out and phase < 1 and _lava_depth(global_position) <= 0.0 \
			and (ground == null or ground.is_walkable(global_position)):
		_wading_out = false


func _process(delta: float) -> void:
	if is_dead():
		return
	_anim_time += delta
	_update_look(delta)
	_update_steps(delta)


# --- what it is --------------------------------------------------------------------

func facing() -> Vector2:
	return Vector2.from_angle(_facing)


func state() -> State:
	return _state


## Hot: it has heat and is not cooled (its seams burn, it leaves lava behind).
func is_hot() -> bool:
	return heat > 0.0 and not _cooled and _state != State.COOLING


## Cooled: it takes cooled_scale (from its cooling until its burst of steam).
func is_cool() -> bool:
	return not is_hot() and _state != State.STEAM


## In the air (the leap): the hazards on the ground do not reach it.
func is_airborne() -> bool:
	return _state == State.LEAP


## Not caught by a web: it tears through.
func can_be_snared() -> bool:
	return false


## Boulders still on its body.
func slots_left() -> int:
	return _slots.count(true)


## Its boulders off its body (aimed, flying, lying, rolling back).
func boulders() -> Array[NelvarGiantBoulder]:
	_boulders.assign(_boulders.filter(func(b: Object) -> bool: return is_instance_valid(b)))
	return _boulders


func fist_mark() -> NelvarFistMark:
	return _fist_mark


## The volley's shards still in the air.
func shards() -> Array[NelvarGiantShard]:
	_shards.assign(_shards.filter(func(s: Object) -> bool: return is_instance_valid(s) and not (s as NelvarGiantShard).has_landed()))
	return _shards


func ring_mark() -> NelvarShockMark:
	return _ring_mark


func wave_mark() -> NelvarWaveMark:
	return _wave_mark


func steam_mark() -> NelvarSteamMark:
	return _steam_mark


func leap_mark() -> NelvarLandingMark:
	return _leap_mark


func crack_lines() -> Array[PackedVector2Array]:
	return _cracks


func leap_point() -> Vector2:
	return _leap_to


## Where its lava comes from: its own host, else the ground's.
func lava_host() -> Object:
	if splashes != null:
		return splashes
	return ground.landing_host if ground != null else null


## The colours it is painted in (its boulders share them).
func look() -> NelvarFireGiantArt.Look:
	return _look


func _progress() -> float:
	return clampf(1.0 - _state_time / maxf(_state_length, 0.001), 0.0, 1.0)


func _speed() -> float:
	if phase >= 1:
		return lava_speed if _lava_depth(global_position) > 8.0 else walk_speed_2
	return walk_speed


# --- the ground under it --------------------------------------------------------------

## How deep the point is in a lava it could wade (positive in it); -INF without lava.
func _lava_depth(point: Vector2) -> float:
	return ground.swim_depth(point) if ground != null else -INF


## It wades the lava: in phase 2, or lost in it (it walks out).
func _wades() -> bool:
	return phase >= 1 or _wading_out


## Its middle may be here: firm ground, lava narrower than step_over (a ford), or any lava
## while it wades.
func _firm(point: Vector2) -> bool:
	if ground == null or ground.is_walkable(point):
		return true
	var depth := _lava_depth(point)
	if depth <= 0.0:
		return false
	return _wades() or depth < step_over * 0.5


## Not past the map's brink (firm ground or lava).
func _not_edge(point: Vector2) -> bool:
	return ground == null or ground.is_walkable(point) or _lava_depth(point) > 0.0


## Its body can stand at the point: firm under its middle, no brink under it, no solid thing.
func _fits_at(point: Vector2) -> bool:
	if not _firm(point):
		return false
	for i in 8:
		if not _not_edge(point + Vector2.from_angle(TAU * i / 8.0) * body_radius * 0.7):
			return false
	var query := PhysicsShapeQueryParameters2D.new()
	var circle := CircleShape2D.new()
	circle.radius = body_radius
	query.shape = circle
	query.transform = Transform2D(0.0, point)
	query.collision_mask = NelvarObstacle.WORLD_LAYER
	query.collide_with_areas = false
	query.exclude = _boulder_rids()
	return get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


func _boulder_rids() -> Array[RID]:
	var rids: Array[RID] = []
	for boulder in boulders():
		rids.append(boulder.get_rid())
	return rids


func _nearest_shore(from: Vector2) -> Vector2:
	if ground == null:
		return from
	var wading := _wading_out
	_wading_out = false
	var found := from
	for ring in range(1, 60):
		var done := false
		for i in 16:
			var at := from + Vector2.from_angle(TAU * i / 16.0) * ring * 24.0
			if ground.is_walkable(at) and _fits_at(at):
				found = at
				done = true
				break
		if done:
			break
	_wading_out = wading
	return found


# --- what attacks do to it -----------------------------------------------------------

## Lying in its lair: the first hit on the heap is doubled (NelvarEnemy.sleeper_scale).
func _asleep() -> bool:
	return _state == State.HEAP or _state == State.SCOOP


func _absorb(amount: float, _from: Vector2) -> float:
	if is_cool():
		return amount * cooled_scale
	return amount


func _on_boss_hurt() -> void:
	var lost := maxf(_last_health - health, 0.0)
	_last_health = health
	_kick(Vector2(0.02, -0.02))
	_no_reach_time = 0.0
	_best_distance = INF
	if is_dead():
		return
	if is_hot():
		_spend_heat(lost * hurt_heat / maxf(hurt_share * max_health, 1.0))


## A push: it hardly moves (knockback_scale), but what it winds up is broken off (not the
## fists); then it is steady a while.
func apply_knockback(force: Vector2) -> void:
	if is_dead():
		return
	if force.length() > 1.0:
		_pushed()
	super(force)


func _pushed() -> void:
	begin_fight()
	if _steady_left > 0.0:
		return
	match _state:
		State.WAVE_SETUP, State.WAVE_WINDUP:
			_wave_cooldown_left = randf_range(wave_cooldown.x, wave_cooldown.y)
			_cancel_attack()
			_stagger()
		State.THROW_WINDUP:
			_throw_cooldown_left = randf_range(throw_cooldown.x, throw_cooldown.y)
			_cancel_attack()
			_stagger()
		State.VOLLEY_WINDUP:
			_volley_cooldown_left = randf_range(volley_cooldown.x, volley_cooldown.y)
			_cancel_attack()
			_stagger()
		_:
			return
	_steady_left = steady_time


## Compression: it holds it and breaks off whatever it winds up (the fists too).
func _on_hold() -> void:
	begin_fight()
	match _state:
		State.FISTS_UP:
			_fist_cooldown_left = fist_cooldown
		State.FISTS_STUCK:
			# Between two blows: the next one is broken off.
			if not _fist_again:
				return
			_fist_cooldown_left = fist_cooldown
		State.WAVE_SETUP, State.WAVE_WINDUP:
			_wave_cooldown_left = randf_range(wave_cooldown.x, wave_cooldown.y)
		State.THROW_WINDUP:
			_throw_cooldown_left = randf_range(throw_cooldown.x, throw_cooldown.y)
		State.VOLLEY_WINDUP:
			_volley_cooldown_left = randf_range(volley_cooldown.x, volley_cooldown.y)
		_:
			return
	_cancel_attack()
	_back_to_fight()


## Into the lava (NelvarCraterMain) or past the brink. Lava neither burns nor drowns it: in
## phase 2 it wades on; in phase 1 it walks out to the shore (cooled, once hot again). Past
## the brink it is put back on the ground.
func fall() -> void:
	if is_dead() or _state == State.LEAP:
		return
	if _lava_depth(global_position) <= 0.0:
		global_position = _nearest_shore(global_position)
		_knockback_velocity = Vector2.ZERO
		return
	if _wades() or _firm(global_position):
		return
	_wading_out = true


# --- the lair ---------------------------------------------------------------------

func _update_heap(delta: float) -> void:
	_brake(delta)
	_play_rumble(-6.0)
	_scoop_left -= delta
	if _scoop_left <= 0.0:
		_enter(State.SCOOP, scoop_rise + scoop_time)
		_scoops_done = 0


## It rises half up, pours lava over itself twice (a hiss, steam), its seams flaring, and
## lies down again.
func _update_scoop(delta: float) -> void:
	_brake(delta)
	_play_rumble(-6.0)
	var into := scoop_rise + scoop_time - _state_time
	var due := 0 if into < scoop_rise else 1 + int((into - scoop_rise) / maxf(scoop_time * 0.5, 0.01))
	if due > _scoops_done and _scoops_done < 2:
		_scoops_done += 1
		_pour()
	if _state_time <= 0.0:
		_scoop_left = randf_range(scoop_every.x, scoop_every.y)
		_enter(State.HEAP)


func _on_fight_begun() -> void:
	_gap_left = maxf(_gap_left, 0.6)
	_no_reach_time = 0.0
	_best_distance = INF
	_play_rumble(-10.0)
	if _state == State.HEAP or _state == State.SCOOP:
		_enter(State.WAKE, wake_time)
		_sound(rise_stream, 0.0)
		_quake(4.0, 0.5)
		_rubble(global_position, 16, 90.0)


# --- the fight --------------------------------------------------------------------

## A pause (waking, cooling, staggering, erupting, landing, throwing) is over.
func _end_pause() -> void:
	match _state:
		State.COOLING:
			_cooled = true
			_cooled_left = cooled_time
			_enter(State.COOLED)
		_:
			_back_to_fight()


## Back to the fight after an attack: a phase that came meanwhile erupts now; out of heat it
## cools, cooled it stays cooled until its time is out.
func _back_to_fight() -> void:
	_gap_left = maxf(_gap_left, attack_gap)
	if _erupt_pending and _hold_left <= 0.0:
		_erupt_pending = false
		_start_erupt()
		return
	if heat <= 0.0 and not _cooled:
		_start_cooling()
	elif _cooled:
		_enter(State.COOLED)
	else:
		_enter(State.FIGHT)


func _update_fight(delta: float) -> void:
	if not _player_alive():
		_brake(delta)
		return
	var player := _player as NelvarPlayer
	var to := _player.global_position - global_position
	var distance := to.length()
	var grounded := player == null or (not player.is_airborne() and not player.is_falling())
	_turn_toward(to.angle(), turn_rate, delta)
	var off := rad_to_deg(absf(facing().angle_to(to)))
	_track_reach(distance, delta)
	if _gap_left <= 0.0:
		if _fist_cooldown_left <= 0.0 and grounded and distance < fist_range and off < fist_arc:
			_start_fists()
			return
		if _wave_cooldown_left <= 0.0 and distance >= wave_range.x and distance <= wave_range.y:
			_start_wave()
			return
		if _volley_cooldown_left <= 0.0 and distance >= volley_range.x and distance <= volley_range.y \
				and (player == null or player.can_see(global_position)):
			_start_volley()
			return
		var far := distance >= throw_range.x or _no_reach_time >= throw_early or _blocked_time >= throw_early
		if _throw_cooldown_left <= 0.0 and _can_throw() and far and distance <= throw_range.y \
				and (player == null or player.can_see(global_position)):
			_start_throw()
			return
		var back := _boulder_to_pull()
		if back != null:
			_start_pull(back)
			return
	if _no_reach_time >= unreachable_time:
		_start_leap()
		return
	if distance > keep_range.y:
		_walk(to / distance, _speed(), delta)
	elif distance < keep_range.x * 0.75:
		_walk(-to / maxf(distance, 0.01), _speed() * 0.5, delta, false)
	else:
		_brake(delta)
		_blocked_time = 0.0


## The dead end: no nearer to the player for a while.
func _track_reach(distance: float, delta: float) -> void:
	if distance > keep_range.y + 40.0:
		if distance < _best_distance - 30.0:
			_best_distance = distance
			_no_reach_time = 0.0
		else:
			_no_reach_time += delta
	else:
		_best_distance = INF
		_no_reach_time = 0.0


func _walk(direction: Vector2, speed: float, delta: float, track := true) -> void:
	var way := _steer(direction)
	if track:
		_blocked_time = _blocked_time + delta if way == Vector2.ZERO else 0.0
	_move_velocity = _move_velocity.move_toward(way * speed, acceleration * delta)


## The first of STEER_ANGLES off `direction` with firm ground and no solid thing a probe
## ahead; none: it stands.
func _steer(direction: Vector2) -> Vector2:
	for angle in STEER_ANGLES:
		var candidate := direction.rotated(angle * _side)
		if _clear_step(candidate):
			return candidate
	return Vector2.ZERO


func _clear_step(direction: Vector2) -> bool:
	if ground != null:
		for k: float in [0.5, 1.0]:
			var at := global_position + direction * (body_radius * 0.5 + step_probe * k)
			if not _firm(at) or not _not_edge(at + direction * body_radius * 0.5):
				return false
	return not test_move(global_transform, direction * step_probe * 0.6)


func _enter(to: State, time: float = 0.0) -> void:
	_state = to
	_state_time = time
	_state_length = time


func _brake(delta: float) -> void:
	_move_velocity = _move_velocity.move_toward(Vector2.ZERO, acceleration * 2.0 * delta)


func _turn_toward(angle: float, rate: float, delta: float) -> void:
	_facing = rotate_toward(_facing, angle, rate * delta)


func _stagger() -> void:
	_enter(State.STAGGER, stagger_time)
	_move_velocity = Vector2.ZERO
	_kick(Vector2(0.06, -0.06))
	_rubble(global_position, 8, 70.0)


## The marks of what it began go; boulders aimed but not thrown go back on its body.
func _cancel_attack() -> void:
	_fist_mark.clear()
	_fist_again = false
	if _state != State.WAVE:
		_wave_mark.clear()
	_steam_mark.clear()
	if _state != State.LEAP:
		_leap_mark.clear()
	for boulder in _throwing:
		if is_instance_valid(boulder) and boulder.is_aiming():
			_slots[boulder.slot] = true
			_boulders.erase(boulder)
			boulder.queue_free()
	_throwing.clear()


# --- heat ----------------------------------------------------------------------------

func _spend_heat(amount: float) -> void:
	if not is_hot() or amount <= 0.0:
		return
	heat = maxf(heat - amount, 0.0)
	if heat <= 0.0 and _state == State.FIGHT:
		_start_cooling()


## Out of heat: its seams go grey from the top down; then it stands cooled.
func _start_cooling() -> void:
	heat = 0.0
	_enter(State.COOLING, cooling_time)
	_move_velocity = Vector2.ZERO
	_sound(cool_stream, 0.0)
	_steam(global_position + Vector2(0.0, -110.0), 8)


## Cooled: it stands, turns to the player and strikes with its fists only; its time out, it
## bursts with steam.
func _update_cooled(delta: float) -> void:
	_brake(delta)
	if _cooled_left <= 0.0:
		_rekindle()
		return
	if not _player_alive():
		return
	var player := _player as NelvarPlayer
	var to := _player.global_position - global_position
	var grounded := player == null or (not player.is_airborne() and not player.is_falling())
	_turn_toward(to.angle(), turn_rate, delta)
	var off := rad_to_deg(absf(facing().angle_to(to)))
	if _gap_left <= 0.0 and _fist_cooldown_left <= 0.0 and grounded and to.length() < fist_range and off < fist_arc:
		_start_fists()


## Hot again: the lava in it bakes one lost boulder anew (an empty slot whose boulder is gone
## for good); its seams flash white, the ring shows, then the burst.
func _rekindle() -> void:
	for i in SLOTS:
		if not _slots[i] and not _slot_out(i):
			_slots[i] = true
			break
	heat = heat_max
	_cooled = false
	_cooled_left = 0.0
	_enter(State.STEAM, steam_warn)
	_move_velocity = Vector2.ZERO
	_steam_mark.aim(global_position, 0.0)
	_sound(hiss_stream, 2.0)


## Some boulder off its body still belongs in slot `i` (it may come back).
func _slot_out(i: int) -> bool:
	for boulder in boulders():
		if boulder.slot == i:
			return true
	return false


func _update_steam(delta: float) -> void:
	_brake(delta)
	_steam_mark.aim(global_position, _progress())
	if _state_time <= 0.0:
		_burst_steam()


## The burst: whoever is in the ring is scalded and the enemies thrown out.
func _burst_steam() -> void:
	_steam_mark.strike()
	_sound(steam_stream, 0.0)
	_quake(3.0, 0.3)
	_steam(global_position, 22)
	var player := _player as NelvarPlayer
	if player != null and _player_alive() and not player.is_airborne() and not player.is_falling() \
			and player.global_position.distance_to(global_position) < steam_radius + NelvarPlayer.BODY_RADIUS:
		player.take_damage(steam_damage, global_position)
	for enemy in _enemies_near(global_position, steam_radius + 12.0):
		enemy.take_damage(steam_enemy_damage, global_position)
		enemy.apply_knockback(_away(global_position, enemy.global_position) * steam_push)
	_back_to_fight()


## One scoop of lava poured over itself: a hiss and a puff of steam.
func _pour() -> void:
	_sound(hiss_stream, -3.0 if _state == State.SCOOP else 0.0)
	_steam(global_position + Vector2(0.0, -80.0), 6)
	_sparks(global_position + facing() * 50.0, 4, 80.0)


# --- fists ------------------------------------------------------------------------

func _start_fists() -> void:
	_fist_blow = 0
	_fist_again = false
	_raise_fists(fist_windup, fist_lock_time)


## Both fists over its head for `windup`, the circles locking for its last `lock`; hot, the
## circles are bigger.
func _raise_fists(windup: float, lock: float) -> void:
	_enter(State.FISTS_UP, windup)
	_move_velocity = Vector2.ZERO
	_fists_locked = false
	_fist_lock = lock
	_fist_mark.radius = fist_hot_radius if is_hot() else fist_radius
	_sound(raise_stream, -2.0 if _fist_blow == 0 else -4.0, 1.0 if _fist_blow == 0 else 1.12)
	_fist_mark.aim(_fist_centers(), 0.0, false)


## The fists come out of the rock: the next blow of the row, or back to the fight.
func _fists_again() -> void:
	if not _fist_again:
		_back_to_fight()
		return
	_fist_again = false
	_fist_blow += 1
	_raise_fists(fist_again_windup, fist_again_lock)


func _fist_centers() -> PackedVector2Array:
	var ahead := global_position + facing() * fist_reach
	var across := facing().orthogonal() * fist_apart * _fist_mark.radius / maxf(fist_radius, 1.0)
	return PackedVector2Array([ahead + across, ahead - across])


func _fist_point() -> Vector2:
	return global_position + facing() * fist_reach


func _update_fists_up(delta: float) -> void:
	_brake(delta)
	_fists_locked = _state_time <= _fist_lock
	if not _fists_locked and _player_alive():
		_turn_toward((_player.global_position - global_position).angle(), turn_rate, delta)
		_fist_mark.aim(_fist_centers(), _progress(), false)
	else:
		_fist_mark.aim(_fist_mark.centers(), _progress(), true)
	if _state_time <= 0.0:
		_slam()


## The blow: whoever is in a circle is hurt and lava comes out between the fists. Hot, with
## the player still near, another blow follows at once (fist_combo); the last one sticks in
## the rock, spends heat and, in phase 2, sends three cracks and a ring of shock.
func _slam() -> void:
	var centers := _fist_mark.centers()
	var radius := _fist_mark.radius
	_fist_again = is_hot() and _fist_blow + 1 < fist_combo and _player_alive() \
		and _player.global_position.distance_to(global_position) < fist_again_reach
	_enter(State.FISTS_STUCK, fist_recover if _fist_again else fist_stuck)
	if not _fist_again:
		_fist_cooldown_left = fist_cooldown
	_fist_mark.strike()
	_sound(slam_stream, 0.0)
	_quake(6.0, 0.3)
	for center in centers:
		_rubble(center, 10, 120.0)
		_sparks(center, 5, 140.0)
	var player := _player as NelvarPlayer
	if player != null and _player_alive() and not player.is_airborne() and not player.is_falling() \
			and _fist_mark.covers(player.global_position, NelvarPlayer.BODY_RADIUS):
		player.take_damage(fist_damage, global_position)
	for enemy in _enemies_near(global_position, fist_reach + radius * 2.0 + fist_apart):
		for center in centers:
			if enemy.global_position.distance_to(center) < radius + 12.0:
				enemy.take_damage(fist_enemy_damage, center)
				enemy.apply_knockback(_away(center, enemy.global_position) * fist_push)
				break
	var middle := (centers[0] + centers[1]) * 0.5
	if _lava_depth(middle) <= 0.0:
		_add_blot(middle, fist_lava_radius, fist_lava_warn, &"", 0)
	if _fist_again:
		return
	if is_hot():
		_spend_heat(fist_heat)
	if phase >= 1:
		_start_cracks(middle)
		_start_ring(middle, radius)


# --- wave -------------------------------------------------------------------------

func _start_wave() -> void:
	_wave_stand = _wave_spot()
	_enter(State.WAVE_SETUP, wave_setup_time)
	if not _wave_stand.is_finite():
		_start_wave_windup()


## Where it stands for the lava to be behind the player; INF: no lava near them.
func _wave_spot() -> Vector2:
	if ground == null or not _player_alive():
		return Vector2.INF
	var player_at := _player.global_position
	var drop := ground.nearest_drop(player_at, wave_drop_reach)
	if not drop.is_finite() or drop.distance_squared_to(player_at) < 1.0:
		return Vector2.INF
	var way := (player_at - drop).normalized()
	for turn: float in [0.0, 0.52, -0.52, 1.05, -1.05]:
		var at := player_at + way.rotated(turn * _side) * wave_stand
		if _fits_at(at):
			return at
	return Vector2.INF


func _update_wave_setup(delta: float) -> void:
	if not _player_alive():
		_back_to_fight()
		return
	var to := _wave_stand - global_position
	if to.length() < 24.0 or _state_time <= 0.0:
		_start_wave_windup()
		return
	_turn_toward((_player.global_position - global_position).angle(), turn_rate, delta)
	_walk(to.normalized(), _speed() * 1.2, delta, false)


func _start_wave_windup() -> void:
	_enter(State.WAVE_WINDUP, wave_windup)
	_move_velocity = Vector2.ZERO
	_wave_locked = false
	_wave_dir = (_player.global_position - global_position).normalized() if _player_alive() else facing()
	_aim_wave()
	_sound(wave_windup_stream, -2.0)


func _aim_wave() -> void:
	_wave_from = global_position + _wave_dir * body_radius * 0.6
	if not _wave_locked and _player_alive():
		_wave_length = clampf(_wave_from.distance_to(_player.global_position) + wave_beyond, wave_beyond, wave_range.y + wave_beyond)
	_wave_mark.aim(_wave_from, _wave_dir, _wave_length, _progress(), _wave_locked)


func _update_wave_windup(delta: float) -> void:
	_brake(delta)
	_wave_locked = _state_time <= wave_lock_time
	if not _wave_locked and _player_alive():
		var want := (_player.global_position - global_position).angle()
		_wave_dir = Vector2.from_angle(rotate_toward(_wave_dir.angle(), want, wave_turn * delta))
		_turn_toward(_wave_dir.angle(), turn_rate, delta)
	_aim_wave()
	if randf() < delta * 10.0:
		_sparks(global_position + facing().orthogonal() * 40.0 + Vector2(0.0, -110.0), 1, 40.0)
	if _state_time <= 0.0:
		_wave()


## The roll of red-hot rubble along the strip.
func _wave() -> void:
	_enter(State.WAVE, _wave_length / maxf(wave_speed, 1.0) + 0.15)
	_wave_cooldown_left = randf_range(wave_cooldown.x, wave_cooldown.y)
	_wave_front = 0.0
	_wave_struck.clear()
	_wave_hit_player = false
	_sound(wave_stream, 0.0)
	_quake(3.0, 0.3)
	_spend_heat(wave_heat)
	_wave_mark.front(0.0)


func _update_wave(delta: float) -> void:
	_brake(delta)
	_wave_front += wave_speed * delta
	_wave_mark.front(_wave_front)
	var at := _wave_from + _wave_dir * minf(_wave_front, _wave_length)
	if randf() < delta * 40.0:
		var across := _wave_dir.orthogonal() * randf_range(-0.5, 0.5) * wave_width
		_rubble(at + across, 1, 80.0)
		if randf() < 0.4:
			_sparks(at + across, 1, 90.0)
	_wave_strike()
	if _wave_front >= _wave_length:
		_wave_mark.clear()
		_back_to_fight()


## Who the front has reached on the strip: hurt once and shoved along it.
func _wave_strike() -> void:
	var player := _player as NelvarPlayer
	if not _wave_hit_player and player != null and _player_alive() and not player.is_airborne() and not player.is_falling() \
			and _on_wave(player.global_position, NelvarPlayer.BODY_RADIUS):
		_wave_hit_player = true
		player.take_damage(wave_damage, global_position)
		player.shove(_wave_dir * 2.0 * wave_shove / maxf(wave_shove_time, 0.01), wave_shove_time)
	for enemy in _enemies_near(_wave_from, _wave_length + 20.0):
		if _wave_struck.has(enemy.get_instance_id()) or not _on_wave(enemy.global_position, 12.0):
			continue
		_wave_struck[enemy.get_instance_id()] = true
		enemy.take_damage(wave_enemy_damage, global_position)
		enemy.apply_knockback(_wave_dir * wave_enemy_push)


## A body of `reach` at the point is on the strip, behind its front.
func _on_wave(point: Vector2, reach: float) -> bool:
	var rel := point - _wave_from
	var along := rel.dot(_wave_dir)
	return along >= -reach and along <= minf(_wave_front, _wave_length) + reach \
		and absf(rel.dot(_wave_dir.orthogonal())) <= wave_width * 0.5 + reach


# --- throw -------------------------------------------------------------------------

func _can_throw() -> bool:
	return slots_left() > 0 and boulders().size() < boulders_out


func _start_throw() -> void:
	var count := 2 if phase >= 1 and slots_left() >= 2 and boulders().is_empty() else 1
	_throwing.clear()
	_enter(State.THROW_WINDUP, throw_windup)
	_move_velocity = Vector2.ZERO
	for i in count:
		var slot := _slots.find(true)
		_slots[slot] = false
		var boulder := BOULDER_SCENE.instantiate() as NelvarGiantBoulder
		boulder.giant = self
		boulder.slot = slot
		boulder.ground = ground
		boulder.max_health = boulder_health
		boulder.position = global_position
		get_parent().add_child(boulder)
		boulder.prepare(_player, throw_lead * i, _throwing[0] if i > 0 else null)
		_throwing.append(boulder)
		_boulders.append(boulder)
	_sound(tear_stream, 0.0)
	_rubble(global_position + Vector2(0.0, -150.0), 8, 60.0)


func _update_throw_windup(delta: float) -> void:
	_brake(delta)
	if _player_alive():
		_turn_toward((_player.global_position - global_position).angle(), turn_rate, delta)
	if _state_time <= 0.0:
		_throw()


func _throw() -> void:
	_enter(State.THROW, throw_hold)
	_throw_cooldown_left = throw_hold + randf_range(throw_cooldown.x, throw_cooldown.y)
	_spend_heat(throw_heat)
	_sound(throw_stream, 0.0)
	var from := global_position + facing() * 30.0
	for boulder in _throwing:
		if is_instance_valid(boulder):
			boulder.launch(from, throw_flight, throw_height)
	_throwing.clear()


# --- volley ------------------------------------------------------------------------

## It breaks a lump off its shoulder (the throw's pose) and shatters it into a fan of shards.
func _start_volley() -> void:
	_enter(State.VOLLEY_WINDUP, volley_windup)
	_move_velocity = Vector2.ZERO
	_sound(tear_stream, -2.0, 1.2)
	_rubble(global_position + Vector2(0.0, -150.0), 6, 60.0)


func _update_volley_windup(delta: float) -> void:
	_brake(delta)
	if _player_alive():
		_turn_toward((_player.global_position - global_position).angle(), turn_rate, delta)
	if randf() < delta * 14.0:
		_sparks(global_position + facing() * 20.0 + Vector2(0.0, -150.0), 1, 60.0)
	if _state_time <= 0.0:
		_volley()


## The fan: the middle shard on the player, the others spread round them and scattered
## along their lines; they leave from the middle outward.
func _volley() -> void:
	_enter(State.VOLLEY, volley_hold)
	_volley_cooldown_left = volley_hold + randf_range(volley_cooldown.x, volley_cooldown.y)
	_spend_heat(volley_heat)
	_sound(throw_stream, 0.0, 1.15)
	var count := maxi(volley_count_2 if phase >= 1 else volley_count, 1)
	var spread := deg_to_rad(volley_spread_2 if phase >= 1 else volley_spread)
	var toward := facing()
	var reach := (volley_range.x + volley_range.y) * 0.5
	if _player_alive() and _player.global_position.distance_to(global_position) > 1.0:
		toward = (_player.global_position - global_position).normalized()
		reach = _player.global_position.distance_to(global_position)
	var from := global_position + facing() * 30.0
	var middle := (count - 1) * 0.5
	_sparks(from + Vector2(0.0, -150.0), 10, 140.0)
	for i in count:
		var off := 0.0 if count < 2 else lerpf(-spread, spread, float(i) / (count - 1))
		var scatter := 0.0 if absf(i - middle) < 0.6 else randf_range(-volley_scatter, volley_scatter)
		var to := global_position + toward.rotated(off) * maxf(reach + scatter, body_radius + shard_radius)
		var shard := SHARD_SCRIPT.new() as NelvarGiantShard
		shard.setup(self, from, to, roundf(absf(i - middle)) * volley_gap, shard_flight, shard_height)
		get_parent().add_child(shard)
		_shards.append(shard)


## A boulder that has lain boulder_rest, with a way back it can roll (not over open lava in
## phase 1), or null.
func _boulder_to_pull() -> NelvarGiantBoulder:
	if not is_hot() or _state != State.FIGHT:
		return null
	for boulder in boulders():
		if boulder.is_resting() and boulder.resting_for() >= boulder_rest and _can_roll_from(boulder.global_position):
			return boulder
	return null


func _can_roll_from(point: Vector2) -> bool:
	if phase >= 1 or ground == null:
		return true
	var length := point.distance_to(global_position)
	var steps := maxi(1, int(length / 20.0))
	for i in steps + 1:
		if not _firm(point.lerp(global_position, float(i) / steps)):
			return false
	return true


func _start_pull(boulder: NelvarGiantBoulder) -> void:
	_pulling = boulder
	_enter(State.PULL, boulder_thread + boulder.global_position.distance_to(global_position) / maxf(boulder_roll, 1.0) + 1.0)
	_move_velocity = Vector2.ZERO
	boulder.pull()


func _update_pull(delta: float) -> void:
	_brake(delta)
	if is_instance_valid(_pulling):
		_turn_toward((_pulling.global_position - global_position).angle(), turn_rate, delta)
	if not is_instance_valid(_pulling) or _pulling.is_dead() or _state_time <= 0.0:
		_pulling = null
		_back_to_fight()


## A boulder rolled back to it: on its body again.
func boulder_home(boulder: NelvarGiantBoulder) -> void:
	_boulders.erase(boulder)
	if boulder.slot >= 0 and boulder.slot < SLOTS:
		_slots[boulder.slot] = true
	_sparks(global_position + Vector2(0.0, -140.0), 5, 80.0)


## A boulder broken or pushed into the lava: a piece of itself lost (it hurts), the slot
## stays empty until its next burst of steam after cooling.
func boulder_lost(boulder: NelvarGiantBoulder, hurts: bool) -> void:
	_boulders.erase(boulder)
	_throwing.erase(boulder)
	if hurts and not is_dead():
		_sparks(global_position + Vector2(0.0, -150.0), 8, 120.0)
		take_damage(max_health * boulder_share)


# --- phase 2 ---------------------------------------------------------------------------

func _enter_phase(index: int) -> void:
	if index < 1:
		return
	if _hold_left > 0.0 or _state == State.LEAP:
		_erupt_pending = true
		return
	_start_erupt()


## Its fists into the ground, its chest splits and the core shows; then it wades the lava.
func _start_erupt() -> void:
	_cancel_attack()
	_height = 0.0
	_enter(State.ERUPT, erupt_time)
	_move_velocity = Vector2.ZERO
	_sound(roar_stream, 0.0)
	_quake(6.0, 0.8)
	_rubble(global_position, 20, 120.0)
	_sparks(global_position + Vector2(0.0, -100.0), 16, 160.0)


## Three cracks fan out from the blow toward the player: dots first, then lava.
func _start_cracks(from: Vector2) -> void:
	var toward := facing()
	if _player_alive() and _player.global_position.distance_to(from) > 1.0:
		toward = (_player.global_position - from).normalized()
	_cracks.clear()
	for i in crack_count:
		var off := 0.0 if crack_count < 2 else lerpf(-crack_spread, crack_spread, float(i) / (crack_count - 1))
		var way := toward.rotated(deg_to_rad(off))
		var end := from
		var d := 12.0
		while d <= crack_length:
			var at := from + way * d
			if ground != null and (not ground.is_walkable(at) or _lava_depth(at) > 0.0):
				break
			end = at
			d += 12.0
		if end.distance_to(from) > 30.0:
			_cracks.append(PackedVector2Array([from, end]))
	if _cracks.is_empty():
		return
	_crack_left = crack_warn
	_crack_mark.aim(_cracks, 0.0)
	var host := lava_host()
	if host != null and host.has_method(&"add_crack"):
		for line in _cracks:
			host.call(&"add_crack", line[0], line[1], crack_width, crack_warn, self, crack_damage)


func _update_cracks(delta: float) -> void:
	if _cracks.is_empty():
		return
	_crack_left -= delta
	_crack_mark.aim(_cracks, 1.0 - _crack_left / maxf(crack_warn, 0.01))
	if _crack_left > 0.0:
		return
	_crack_mark.clear()
	_sound(crack_stream, -2.0)
	for line in _cracks:
		_sparks(line[0].lerp(line[1], 0.5), 4, 100.0)
	# On the map the lava's host strikes as it opens; elsewhere it is done here.
	var host := lava_host()
	if host == null or not host.has_method(&"add_crack"):
		var player := _player as NelvarPlayer
		if player != null and _player_alive() and not player.is_airborne() and not player.is_falling() \
				and _on_crack(player.global_position, NelvarPlayer.BODY_RADIUS):
			player.take_damage(crack_damage, global_position)
		for enemy in NelvarEnemy.on_ground(get_tree()):
			if enemy != self and not (enemy is NelvarGiantBoulder) and _on_crack(enemy.global_position, 12.0):
				enemy.take_damage(crack_damage, global_position)
	_cracks.clear()


func _on_crack(point: Vector2, reach: float) -> bool:
	for line in _cracks:
		if Geometry2D.get_closest_point_to_segment(point, line[0], line[1]).distance_to(point) < crack_width * 0.5 + reach:
			return true
	return false


## The ring of shock: it runs out from the fists' circle.
func _start_ring(at: Vector2, from_radius: float) -> void:
	_ring_on = true
	_ring_at = at
	_ring_radius = from_radius
	_ring_hit_player = false
	_ring_struck.clear()
	_ring_mark.aim(_ring_at, _ring_radius, 1.0)


func _update_ring(delta: float) -> void:
	if not _ring_on:
		return
	_ring_radius += ring_speed * delta
	if _ring_radius >= ring_reach:
		_ring_on = false
		_ring_mark.clear()
		return
	_ring_mark.aim(_ring_at, _ring_radius, 1.0 - pow(_ring_radius / maxf(ring_reach, 1.0), 3.0))
	for i in 2:
		_rubble(_ring_at + Vector2.from_angle(randf() * TAU) * _ring_radius, 1, 60.0)
	if randf() < delta * 40.0:
		_sparks(_ring_at + Vector2.from_angle(randf() * TAU) * _ring_radius, 1, 80.0)
	var player := _player as NelvarPlayer
	if not _ring_hit_player and player != null and _player_alive() and not player.is_airborne() \
			and not player.is_falling() and _on_ring(player.global_position, NelvarPlayer.BODY_RADIUS):
		_ring_hit_player = true
		player.take_damage(ring_damage, _ring_at)
		player.shove(_away(_ring_at, player.global_position) * 2.0 * ring_shove / 0.25, 0.25)
	for enemy in _enemies_near(_ring_at, _ring_radius + ring_width):
		if _ring_struck.has(enemy.get_instance_id()) or not _on_ring(enemy.global_position, 12.0):
			continue
		_ring_struck[enemy.get_instance_id()] = true
		enemy.take_damage(ring_enemy_damage, _ring_at)
		enemy.apply_knockback(_away(_ring_at, enemy.global_position) * ring_enemy_push)


## A body of `reach` at the point is in the ring's band.
func _on_ring(point: Vector2, reach: float) -> bool:
	return absf(point.distance_to(_ring_at) - _ring_radius) < ring_width * 0.5 + reach


# --- leap --------------------------------------------------------------------------

func _start_leap() -> void:
	_cancel_attack()
	_enter(State.LEAP_CROUCH, leap_crouch)
	_move_velocity = Vector2.ZERO
	_no_reach_time = 0.0
	_best_distance = INF
	_blocked_time = 0.0
	_sound(crouch_stream, 0.0)
	_rubble(global_position, 8, 60.0)


func _leap() -> void:
	_leap_from = global_position
	_leap_to = _leap_goal()
	_leap_time = clampf(_leap_from.distance_to(_leap_to) / maxf(leap_speed, 1.0), 0.7, leap_time_max)
	_enter(State.LEAP, _leap_time)
	_leap_mark.ringed = true
	_leap_mark.aim(_leap_to, 0.0, false)
	_quake(4.0, 0.3)
	_rubble(global_position, 14, 110.0)


## Firm ground by the player (a body's width off them), the nearest such to its way; none:
## by them in the lava, which does not hurt it.
func _leap_goal() -> Vector2:
	if not _player_alive():
		return global_position
	var player_at := _player.global_position
	var back := (global_position - player_at).normalized()
	if back == Vector2.ZERO:
		back = Vector2.UP
	for reach: float in [body_radius + 50.0, body_radius + 110.0, body_radius + 180.0]:
		for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3, PI]:
			var at := player_at + back.rotated(turn) * reach
			if ground == null or (ground.is_firm_drop(at, body_radius * 0.6) and _fits_at(at)):
				return at
	return player_at + back * (body_radius + 50.0)


func _update_leap(delta: float) -> void:
	var locked := _state_time <= leap_lock_time
	if not locked:
		_leap_to = _leap_to.move_toward(_leap_goal(), leap_follow * delta)
	var t := clampf(1.0 - _state_time / maxf(_leap_time, 0.01), 0.0, 1.0)
	global_position = _leap_from.lerp(_leap_to, smoothstep(0.0, 1.0, t))
	_height = leap_height * sin(PI * t)
	_turn_toward((_leap_to - _leap_from).angle(), 3.0, delta)
	_leap_mark.aim(_leap_to, t, locked)
	_place_hurtbox()
	if _state_time <= 0.0:
		_land()


## Down: no blow (it is a way to the player), enemies under it are thrown out.
func _land() -> void:
	global_position = _leap_to
	_height = 0.0
	_leap_mark.clear()
	_enter(State.LEAP_LAND, leap_land_time)
	_sound(land_stream, 0.0)
	_quake(8.0, 0.4)
	for i in 22:
		var way := Vector2.from_angle(TAU * i / 22.0)
		_dust.emit(_leap_to + way * 50.0, way * randf_range(120.0, 240.0), dust_light if i % 2 else dust_color,
			randf_range(0.4, 0.8), 2, 10.0)
	for enemy in _enemies_near(_leap_to, leap_radius + 12.0):
		enemy.apply_knockback(_away(_leap_to, enemy.global_position) * leap_push)
	if _lava_depth(global_position) > 0.0 and not _wades() and not _firm(global_position):
		_wading_out = true


# --- what it shares ------------------------------------------------------------------

## The living enemies on the ground within `reach` of the point, not itself or its boulders.
func _enemies_near(point: Vector2, reach: float) -> Array[NelvarEnemy]:
	var found: Array[NelvarEnemy] = []
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if enemy == self or (enemy is NelvarGiantBoulder and (enemy as NelvarGiantBoulder).giant == self):
			continue
		if enemy.global_position.distance_squared_to(point) < reach * reach:
			found.append(enemy)
	return found


func _away(from: Vector2, to: Vector2) -> Vector2:
	var way := to - from
	return way.normalized() if way.length() > 1.0 else Vector2.from_angle(randf() * TAU)


## A blot of its lava (NelvarLavaSplashes.add_blot) on rock or a steady floe; `group` empty:
## no cap of its own.
func _add_blot(point: Vector2, radius: float, warn: float, group: StringName, limit: int) -> Node2D:
	var host := lava_host()
	if host == null or not host.has_method(&"add_blot"):
		return null
	if group.is_empty():
		return host.call(&"add_blot", point, radius, warn, self, -1.0, &"", 0)
	return host.call(&"add_blot", point, radius, warn, self, -1.0, group, limit)


# --- the hurtbox, the look, the sound -----------------------------------------------------

func _place_hurtbox() -> void:
	if _hurtbox != null:
		_hurtbox.position = Vector2(0.0, -HURTBOX_LIFT - _height)


func _pose_now() -> int:
	var walking := _move_velocity.length() > 10.0
	var beat := int(_anim_time * 2.2 + _phase_offset) % 4
	var t := _progress()
	match _state:
		State.HEAP:
			return Pose.HEAP_0 + int(_anim_time * 0.8) % 2
		State.SCOOP:
			var into := scoop_rise + scoop_time - _state_time
			if into < scoop_rise * 0.5 or _state_time < scoop_rise * 0.5:
				return Pose.RISE_HALF
			return Pose.SCOOP
		State.WAKE:
			return Pose.WAKE_0 + mini(int(t * 3.0), 2)
		State.FISTS_UP:
			return Pose.FISTS_UP
		State.FISTS_STUCK:
			return Pose.FISTS_DOWN_0 + int(_anim_time * 6.0) % 2
		State.WAVE_WINDUP:
			return Pose.WAVE_BACK
		State.WAVE:
			return Pose.WAVE_SWEEP
		State.THROW_WINDUP, State.VOLLEY_WINDUP:
			return Pose.THROW_UP
		State.THROW, State.VOLLEY:
			return Pose.THROW
		State.PULL:
			return Pose.PULL
		State.COOLING, State.STAGGER:
			return Pose.STAGGER
		State.ERUPT:
			return Pose.FISTS_UP if t < 0.3 else Pose.ERUPT
		State.LEAP_CROUCH:
			return Pose.CROUCH
		State.LEAP:
			return Pose.AIR
		State.LEAP_LAND:
			return Pose.LAND
	if walking:
		# Four frames a step, in time with its footfalls (_update_steps): the contact on the
		# stomp, then the weight down onto that foot, the other leg passing, reaching out.
		var into := clampf(1.0 - _step_left / maxf(step_gap, 0.01), 0.0, 0.999)
		return Pose.WALK_0 + (0 if _steps % 2 == 1 else 4) + int(into * 4.0)
	# Breathing: in, held, out, rest.
	return [Pose.STAND, Pose.STAND_1, Pose.STAND_2, Pose.STAND_1][beat]


## How its seams glow now: (glow 0..1, fill: lit up to this height 0..1, white flash 0..1).
func _seams() -> Vector3:
	var hot := 0.45 + 0.55 * heat / maxf(heat_max, 1.0)
	match _state:
		State.HEAP:
			return Vector3(0.35 + 0.12 * sin(_anim_time * 1.6), 1.0, 0.0)
		State.SCOOP:
			return Vector3(0.35 + 0.55 * sin(PI * _progress()), 1.0, 0.0)
		State.COOLING:
			return Vector3(hot, _state_time / maxf(cooling_time, 0.01), 0.0)
		State.STEAM:
			return Vector3(1.0, 1.0, _progress())
	if _cooled:
		# Lighting again from the feet up as its cooled time runs out.
		return Vector3(1.0, 1.0 - _cooled_left / maxf(cooled_time, 0.01), 0.0)
	if heat <= 0.0:
		return Vector3(0.0, 0.0, 0.0)
	return Vector3(hot, 1.0, 0.0)


func _update_look(delta: float) -> void:
	_spring(delta, 90.0, 12.0)
	var pose := _pose_now()
	var way: Array = NelvarFireGiantArt.direction_of(_facing, DIRECTIONS)
	var painted: int = way[0]
	if pose != _pose or painted != _painted:
		_pose = pose
		_painted = painted
		body.texture = NelvarFireGiantArt.texture(_look, pose, painted)
		_material.set_shader_parameter("mask_tex", NelvarFireGiantArt.mask(_look, pose, painted))
	body.flip_h = way[1]
	_show_seams(_seams())
	var shake := 0.0
	if _state == State.FISTS_STUCK or _state == State.STAGGER or _state == State.ERUPT or _hold_left > 0.0 \
			or (_state == State.WAKE and _progress() < 0.6):
		shake = 1.0 if int(_anim_time * 20.0) % 2 == 0 else -1.0
	var walking := _move_velocity.length() > 10.0
	# Its walk's rise and fall is in the walking poses.
	visual.position = (Vector2(shake * 0.5, -_height / pixel_size) * pixel_size).round()
	visual.scale = (Vector2.ONE + _pulse) * _appear
	shadow.scale = Vector2.ONE * _appear * lerpf(1.0, 0.6, clampf(_height / maxf(leap_height, 1.0), 0.0, 1.0))
	# Wading: the lava hides it to its knees.
	var depth := _lava_depth(global_position) if _height <= 0.0 else 0.0
	var wade := clampf(depth / 30.0, 0.0, 1.0) * 18.0 if depth > 4.0 else 0.0
	_material.set_shader_parameter("wade_line", (PIVOT.y - wade) / CANVAS.y if wade > 0.0 else 2.0)
	shadow.visible = wade <= 0.0
	if wade > 0.0 and walking and randf() < delta * 10.0:
		_dust.emit(global_position + Vector2(randf_range(-40.0, 40.0), randf_range(-6.0, 10.0)),
			-_move_velocity * 0.3 + Vector2(0.0, -20.0), lava_color, randf_range(0.3, 0.6), 1, 20.0)


func _show_seams(seams: Vector3) -> void:
	_material.set_shader_parameter("glow", seams.x)
	_material.set_shader_parameter("fill", minf(seams.y, _death_fill))
	_material.set_shader_parameter("flash", seams.z)
	_material.set_shader_parameter("core", 1.0 if phase >= 1 else 0.0)
	_material.set_shader_parameter("time", _anim_time)


func _update_steps(delta: float) -> void:
	if _move_velocity.length() < 10.0 or _state == State.LEAP:
		return
	_step_left -= delta
	if _step_left > 0.0:
		return
	_step_left = step_gap
	_steps += 1
	_sound(step_stream, -6.0, randf_range(0.9, 1.05))
	if _player_alive() and _player.global_position.distance_to(global_position) < shake_range:
		_quake(2.0, 0.12)
	var heel := global_position - _move_velocity.normalized() * 24.0 + facing().orthogonal() * (14.0 if _steps % 2 else -14.0)
	if is_hot() and _steps % maxi(trail_every, 1) == 0 and _anim_time - _last_blot >= trail_gap \
			and _lava_depth(heel) <= 0.0 and (ground == null or ground.is_walkable(heel)):
		if _add_blot(heel, trail_radius, trail_warn, TRAIL_GROUP, MAX_TRAIL_BLOTS) != null:
			_last_blot = _anim_time


func _play_rumble(volume: float) -> void:
	if rumble_sound.stream == null:
		return
	rumble_sound.volume_db = volume
	if not rumble_sound.playing:
		rumble_sound.play()


func _sound(stream: AudioStream, volume: float, pitch: float = 1.0) -> void:
	NelvarOneShotSound.play(get_parent(), stream, global_position, volume, pitch, 0.0)


func _rubble(at: Vector2, count: int, speed: float) -> void:
	for i in count:
		var way := Vector2.from_angle(randf() * TAU)
		_dust.emit(at + way * randf_range(4.0, 20.0), Vector2(way.x * speed, way.y * speed * 0.5 - speed * 0.4),
			dust_color if i % 3 else dust_light, randf_range(0.35, 0.7), 1 + i % 2, -90.0)


func _sparks(at: Vector2, count: int, speed: float) -> void:
	for i in count:
		var way := Vector2.from_angle(randf() * TAU)
		_dust.emit(at + way * randf_range(2.0, 12.0), way * randf_range(speed * 0.5, speed) + Vector2(0.0, -speed * 0.3),
			spark_color if i % 2 else seam_bright, randf_range(0.2, 0.45), 1, -60.0)


func _steam(at: Vector2, count: int) -> void:
	for i in count:
		_dust.emit(at + Vector2(randf_range(-40.0, 40.0), randf_range(-20.0, 10.0)),
			Vector2(randf_range(-30.0, 30.0), randf_range(-70.0, -30.0)), steam_color,
			randf_range(0.7, 1.3), 2 + i % 2, 30.0)


## Shakes the player's camera.
func _quake(strength: float, time: float) -> void:
	if _player_alive() and _player.has_method(&"shake_camera"):
		_player.call(&"shake_camera", strength, time)


# --- death -------------------------------------------------------------------------

func _break_off() -> void:
	_cancel_attack()
	_wave_mark.clear()
	_leap_mark.clear()
	_crack_mark.clear()
	_cracks.clear()
	_ring_on = false
	_ring_mark.clear()
	for boulder in boulders():
		boulder.crumble()
	_fade_out(rumble_sound, 0.6)
	_hurtbox.set_deferred("monitorable", false)
	_hurtbox.set_deferred("collision_layer", 0)


## Its seams go out one by one, it sinks to its knees and falls apart into a heap of grey
## boulders, which stays on the floor.
func _on_death() -> void:
	_move_velocity = Vector2.ZERO
	_height = 0.0
	visual.position = Vector2.ZERO
	set_process(false)
	_quake(6.0, 0.5)
	_rubble(global_position, 20, 110.0)
	_show_pose(Pose.DEATH_0)
	var tween := create_tween()
	tween.tween_method(func(fill: float) -> void:
		_death_fill = fill
		_show_seams(Vector3(0.8, 1.0, 0.0)), 1.0, 0.0, death_duration * 0.6)
	tween.parallel().tween_callback(_show_pose.bind(Pose.DEATH_1)).set_delay(death_duration * 0.3)
	tween.parallel().tween_callback(_crumble).set_delay(death_duration * 0.55)
	tween.tween_interval(maxf(death_duration * 0.4 - 0.5, 0.1))
	tween.tween_property(visual, "modulate:a", 0.0, 0.5)
	tween.parallel().tween_property(shadow, "modulate:a", 0.0, 0.5)
	tween.tween_callback(_finish_death)


func _show_pose(pose: int) -> void:
	var way: Array = NelvarFireGiantArt.direction_of(_facing, DIRECTIONS)
	_pose = pose
	body.texture = NelvarFireGiantArt.texture(_look, pose, way[0])
	_material.set_shader_parameter("mask_tex", NelvarFireGiantArt.mask(_look, pose, way[0]))
	body.flip_h = way[1]


func _crumble() -> void:
	_show_pose(Pose.DEATH_2)
	_quake(4.0, 0.3)
	for i in 30:
		var out := Vector2.from_angle(randf() * TAU)
		_dust.emit(global_position + Vector2(out.x * randf_range(4.0, 80.0), -randf_range(4.0, 80.0)),
			Vector2(out.x * randf_range(20.0, 80.0), randf_range(-50.0, 10.0)),
			dust_color if i % 3 else dust_light, randf_range(0.6, 1.2), 2, 10.0)
	var heap := Sprite2D.new()
	heap.name = "GiantHeap"
	heap.texture = body.texture
	heap.flip_h = body.flip_h
	heap.scale = body.scale
	heap.offset = body.offset
	heap.modulate = Color(0.55, 0.53, 0.52)
	heap.z_index = -1
	var parent := get_parent()
	if parent != null:
		parent.add_child(heap)
		heap.global_position = global_position


func _finish_death() -> void:
	if _leave_behind(_dust):
		_dust.release()
	queue_free()
