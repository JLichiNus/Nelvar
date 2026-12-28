class_name NelvarFrozenBeast
extends NelvarMiniBoss
## Вмёрзший: the ice cave's mini-boss (GDD §4.17, ENEMIES.md «Вмёрзший»). An ancient beast — a
## bison's hump and horns, a mole's shovel paws, a white bear's fur — frozen into the wall of
## the cave's biggest cold hall. Big (a body of ~56×40 art pixels) and fast (run_speed, the
## player runs at 300). Touching it is safe; only its attacks hurt.
##
## 1. The floor is the fight. All its moving goes through a velocity that speeds up and slows
##    down by the grip under it (NelvarGround.grip_at): on snow and stone it grips (grip_accel,
##    snow_brake, it turns on the spot), on ice it slides (ice_accel, ice_brake, it hardly
##    turns: SLIP shows its paws scraping). Thin and melting ice give under it after
##    thin_break (a hole of hole_radius: NelvarIceHazards.break_at), in the water it swims to
##    the nearest firm shore (SWIM → CLIMB_OUT). A fall into a crevasse or a chasm does not
##    kill it: it takes fall_share of its health past its shell and climbs out (CLIMB), then
##    brakes before brinks for edge_wary.
## 2. In its wall (FROZEN) it is a dark shape under the ice with two dim eyes, stirring now and
##    then (STIR: `stirred`, the lair cracks its face); its heartbeat is heard from far off.
##    The player in its hall and near, or a hit, wakes it (WAKE: a cone on the floor), it
##    bursts out (BURST: shards of ice along the cone's rays, `broke_out`). The first hit on it
##    in the wall passes ×2 (NelvarEnemy.sleeper_scale).
## 3. Its shell (phase 1): three slabs of ice, hits pass ×shell_scale[slabs]. Only the world
##    knocks one off: a crash into a wall, a pillar or a rock faster than crash_speed (STUN),
##    a fall into a crevasse (CLIMB), a geyser throwing it up (toss(): TOSSED, then STUN).
## 4. In the fight (FIGHT) it picks, in this order: the swipe (the player close in front), the
##    dig (phase 2, mid range, on firm floor), the run (mid range, seen, nothing between).
##    attack_gap between two; otherwise it chases.
## 5. Run (BRACE → RAM → SKID). It lowers its horns and paws the floor; a strip runs from it to
##    the player and past, its skid's tail on beyond and what ends it (NelvarSlideMark, the
##    same _slide_path that moves it). It locks, runs ram_speed along the strip and skids by
##    the floor: into something solid it crashes (STUN, ×1.5, a slab), over a brink it falls,
##    on thin ice it breaks through, else it stops (HALT). It runs through the player (it
##    never pushes them), hurting them once; enemies on the way are thrown aside.
## 6. Swipe (REAR → SWIPE → LOWER). Up on its hind legs, a sector before it (NelvarSwipeMark),
##    locking before the blow; in phase 2 two sectors, the left paw then the right.
## 7. Phase 2 «Сбросил лёд» (half its health): SHED: it roars, frost stars show under its
##    slabs and they burst into shards; then faster, the double swipe and the dig.
## 8. Dig (DIG → TUNNEL → SURFACE → HALF): under the floor a bump of cracks runs to the player
##    (NelvarTunnelMark), stops before water, brinks and walls, breaks thin ice; a ring shows
##    where it bursts out, with shards along its rays. Under the floor only a push, compression
##    or a hit from every side (from INF) reaches it: it is torn out (STUN); a shot only puffs.
## 9. Cannot reach the player for unreachable_time and unhurt: it digs to them (phase 1 with
##    no blow), coming up on firm floor the player can walk to.
## 10. Pushes move it little on snow, much on ice (it slides on, may crash); a push breaks off
##    its brace (then it is steady a while). Compression holds it, breaks off the brace, the
##    swipe and the dig; stopped mid-run on ice, it spins (SPIN) once let go.
##
## On the map: NelvarCaveMain puts it in its wall (lair_wall, lair_rest, lair_face, lair_hall)
## with the cave's data as its ground, the ice's hazards and the snow's marks.

signal stirred
signal broke_out
signal slab_lost(left: int)

const DUST_SCRIPT := preload("res://enemies/runner/runner_dust.gd")
const SPIKES := preload("res://enemies/hopper/ice/ice_spikes.gd")
const CANVAS := Vector2i(88, 92)
const PIVOT := Vector2(44.0, 62.0)
const DIRECTIONS := 16
const STEER_ANGLES: Array[float] = [0.0, 0.4, -0.4, 0.8, -0.8, 1.3, -1.3, 1.9, -1.9]
## The hurtbox's middle over the ground point.
const HURTBOX_LIFT := 30.0
const SLABS := 3
## Holes at once when it breaks the ice itself (NelvarIceHazards.MAX_HOLES: that class is not
## named here, it needs the map's autoloads).
const MAX_HOLES := 16
const Surface = NelvarIceData.Surface
const Fall = NelvarIceData.Fall
const End = NelvarSlideMark.End
## Frames of one gallop stride (RUN_*, RAM_*).
const GAIT_FRAMES := 6
## Ground one stride covers (texels): the gait follows the way it goes, so the planted feet do
## not slide; faster than GAIT_MAX_RATE strides a second (the ram) it only runs at that rate.
const GAIT_STRIDE := 42.0
const GAIT_MAX_RATE := 3.4
## Breaths a second, standing (STAND_*).
const BREATH_RATE := 0.6

enum State { FROZEN, STIR, WAKE, BURST, FIGHT, BRACE, RAM, SKID, HALT, STUN, CLIMB, SWIM, CLIMB_OUT,
	SPIN, TOSSED, REAR, SWIPE, LOWER, SHED, DIG, TUNNEL, SURFACE, HALF }
## STAND_* breathe, RUN_* and RAM_* are one stride of the gallop (GAIT_FRAMES), STUN_* a sway.
enum Pose { STAND, STAND_1, STAND_2, STAND_3, FROZEN, STIR, BURST, RUN_0, RUN_1, RUN_2, RUN_3, RUN_4,
	RUN_5, SLIP_0, SLIP_1, BRACE_0, BRACE_1, RAM_0, RAM_1, RAM_2, RAM_3, RAM_4, RAM_5, SKID, STUN_0,
	STUN_1, STUN_2, STUN_3, CLIMB_0, CLIMB_1, SWIM_0, SWIM_1, REAR, SWIPE_L, SWIPE_R, LOWER, SPIN,
	TOSSED, ROAR, DIG_0, DIG_1, HALF, DEATH_0, DEATH_1, DEATH_2 }

@export_category("Body")
## Its own clock against the world's: every move, wind-up, pause and cooldown of it runs this
## fast (0.8: all 1.25× slower). The ways it goes stay the same, only slower: speeds, brakes
## and times all scale together (velocity × tempo at move_and_slide, delta × tempo for the rest).
@export var tempo: float = 1.0 / 1.25
@export var body_radius: float = 44.0
@export var hurtbox_length: float = 168.0
@export var hurtbox_radius: float = 46.0
## In the wall: a circle on the face (half over the floor), shots die on the ice before it.
@export var wall_hurtbox_radius: float = 60.0
## Under the floor: the bump's circle.
@export var mound_radius: float = 40.0

@export_category("Floor")
@export var run_speed: float = 280.0
@export var run_speed_2: float = 330.0
@export var grip_accel: float = 1400.0
@export var ice_accel: float = 260.0
@export var snow_brake: float = 5300.0
@export var ice_brake: float = 960.0
@export var snow_turn: float = 4.0
@export var ice_turn: float = 1.2
## A push moves it this share of itself on snow and stone, and on ice.
@export var push_snow: float = 0.1
@export var push_ice: float = 0.6
## A push on ice leaves it sliding this long (a crash counts meanwhile).
@export var drift_time: float = 1.5
## Into something solid faster than this: it crashes.
@export var crash_speed: float = 260.0
@export var crash_stun: float = 2.0
@export var stun_scale: float = 1.5
## On thin or melting ice this long, it breaks through: a hole this wide.
@export var thin_break: float = 0.15
@export var hole_radius: float = 72.0
@export var swim_speed: float = 90.0
@export var climb_out_time: float = 0.8
## A crevasse or a chasm: this share of its health (past the shell), climbing this long,
## then braking before brinks (edge_gap short of them) for edge_wary.
@export var fall_share: float = 0.1
@export var climb_time: float = 2.5
@export var edge_wary: float = 6.0
@export var edge_gap: float = 30.0
## The way ahead keeps this clear of drops and thin ice (beyond its body).
@export var hazard_spare: float = 20.0
@export var step_probe: float = 90.0
@export var keep_close: float = 90.0
## No nearer than reach_range to the player this long (and unhurt): it digs to them.
@export var unreachable_time: float = 15.0
@export var reach_range: float = 400.0
@export var attack_gap: float = 0.4
## After a push broke off its brace, pushes break nothing for this long.
@export var steady_time: float = 3.0
@export var spin_time: float = 1.0
@export var halt_time: float = 0.4

@export_category("Shell")
## What a hit passes with 0, 1, 2, 3 slabs on.
@export var shell_scale := PackedFloat32Array([1.0, 0.85, 0.7, 0.55])

@export_category("Run")
@export var ram_range := Vector2(200.0, 650.0)
@export var ram_cooldown := Vector2(2.5, 3.5)
@export var ram_cooldown_2 := Vector2(2.0, 3.0)
@export var brace_time: float = 0.8
@export var ram_lock_time: float = 0.25
@export var ram_speed: float = 650.0
@export var ram_speed_2: float = 750.0
@export var ram_width: float = 108.0
@export var ram_beyond: float = 60.0
@export var ram_max: float = 650.0
@export var tail_max: float = 900.0
@export var ram_damage: float = 30.0
## In the skid it hurts while faster than this.
@export var skid_hurt_speed: float = 250.0
@export var ram_enemy_damage: float = 30.0
@export var ram_enemy_push: float = 500.0

@export_category("Swipe")
@export var swipe_range: float = 140.0
@export var swipe_arc: float = 60.0
@export var swipe_cooldown: float = 1.5
@export var rear_time: float = 0.6
@export var swipe_lock_time: float = 0.25
@export var swipe_radius: float = 150.0
@export var swipe_half: float = 70.0
## Phase 2: two sectors (degrees off its way), the second blow this long after the first.
@export var swipe_left := Vector2(-80.0, 10.0)
@export var swipe_right := Vector2(-10.0, 80.0)
@export var swipe_again: float = 0.35
@export var swipe_damage: float = 20.0
@export var swipe_enemy_damage: float = 30.0
@export var swipe_enemy_push: float = 450.0
@export var lower_time: float = 0.6

@export_category("Phase 2")
@export var shed_time: float = 1.4
@export var shed_warn: float = 1.0
@export var shed_rays: int = 4
@export var shed_damage: float = 15.0
@export var shed_reach: float = 260.0

@export_category("Dig")
@export var dig_range := Vector2(250.0, 700.0)
@export var dig_cooldown := Vector2(7.0, 9.0)
@export var dig_time: float = 0.8
## Not nearer than this to a brink.
@export var dig_spare: float = 30.0
@export var mound_speed: float = 220.0
@export var tunnel_time: float = 3.0
@export var surface_reach: float = 30.0
@export var surface_time: float = 0.7
@export var ring_grow: float = 0.45
@export var ring_radius: float = 100.0
@export var emerge_damage: float = 24.0
@export var emerge_enemy_damage: float = 30.0
@export var emerge_push: float = 450.0
@export var emerge_rays: int = 10
@export var emerge_spike_damage: float = 15.0
@export var emerge_spike_reach: float = 240.0
@export var half_time: float = 1.0
@export var pulled_stun: float = 1.5

@export_category("Geyser")
@export var toss_time: float = 0.9
@export var toss_height: float = 90.0
@export var toss_shift: float = 120.0
@export var toss_stun: float = 0.8

@export_category("Lair")
@export var stir_every := Vector2(8.0, 12.0)
@export var stir_time: float = 1.5
@export var wake_time: float = 1.2
@export var burst_time: float = 0.3
@export var burst_lock_time: float = 0.25
@export var burst_length: float = 320.0
@export var burst_half: float = 35.0
@export var burst_rays: int = 7
@export var burst_damage: float = 15.0

@export_category("Visual")
@export_range(1, 8, 1) var pixel_size: int = 3
@export var outline_color := Color8(18, 28, 44)
@export var fur_light := Color8(252, 252, 255)
@export var fur_color := Color8(236, 240, 244)
@export var fur_shade := Color8(150, 168, 188)
@export var belly_color := Color8(232, 214, 180)
@export var horn_color := Color8(58, 50, 46)
@export var horn_tip := Color8(214, 204, 186)
@export var claw_color := Color8(36, 34, 40)
@export var nose_color := Color8(56, 58, 70)
@export var eye_color := Color8(150, 214, 232)
@export var slab_color := Color8(120, 186, 220)
@export var slab_light := Color8(222, 246, 255)
@export var slab_dark := Color8(40, 86, 132)
## The beast under the ice of its wall.
@export var frozen_tint := Color(0.32, 0.46, 0.64, 0.62)
## Its fur frosting over as it dies.
@export var death_tint := Color(0.66, 0.82, 0.98)
@export var shadow_color := Color(0.0, 0.0, 0.0, 0.32)
@export var snow_color := Color(0.93, 0.96, 1.0)
@export var crumb_color := Color(0.72, 0.88, 0.98)
@export var steam_color := Color(0.95, 0.97, 1.0, 0.85)
@export var star_color := Color(0.85, 0.95, 1.0)
@export var frost_color := Color(0.62, 0.86, 1.0, 1.0)
@export var mark_color := Color(0.82, 0.94, 1.0, 0.9)
@export var mark_lock_color := Color(1.0, 1.0, 1.0, 1.0)
@export var mark_dark := Color(0.04, 0.08, 0.16, 0.8)

@export_category("Sound")
@export var heartbeat_stream: AudioStream
@export var groan_stream: AudioStream
@export var crack_stream: AudioStream
@export var burst_stream: AudioStream
@export var step_stream: AudioStream
@export var scrape_stream: AudioStream
@export var snort_stream: AudioStream
@export var paw_stream: AudioStream
@export var ram_stream: AudioStream
@export var skid_stream: AudioStream
@export var crash_stream: AudioStream
@export var slab_stream: AudioStream
@export var fall_stream: AudioStream
@export var climb_stream: AudioStream
@export var splash_stream: AudioStream
@export var swim_stream: AudioStream
@export var rear_stream: AudioStream
@export var swipe_stream: AudioStream
@export var roar_stream: AudioStream
@export var dig_stream: AudioStream
@export var rumble_stream: AudioStream
@export var emerge_stream: AudioStream
@export var step_gap: float = 0.32
@export var shake_range: float = 320.0

## Its lair (NelvarCaveMain): the middle of its shape in the ice, where it lands on the floor,
## the way out of the wall, the hall; lair_wall INF: no wall (the console, a test).
var lair_wall := Vector2.INF
var lair_rest := Vector2.INF
var lair_face := Vector2.DOWN
var lair_hall := -1
## Who breaks the ice (NelvarIceHazards.break_at(point, radius)); null: the map's, if any.
var hazards: Object
## Where its furrows go on snow (NelvarSnowMarks), or null.
var marks: Object

var _state := State.FIGHT
var _state_time := 0.0
var _state_length := 0.0
var _facing := PI * 0.5
## Its own velocity: the floor's grip moves it toward what it wants.
var _vel := Vector2.ZERO
var _side := 1.0
var _slabs: Array[bool] = [true, true, true]
var _ram_cooldown_left := 0.0
var _swipe_cooldown_left := 0.0
var _dig_cooldown_left := 0.0
var _gap_left := 0.0
var _steady_left := 0.0
var _drift_left := 0.0
var _wary_left := 0.0
var _thin_time := 0.0
var _stir_left := 0.0
var _shed_pending := false
var _spin_after := false
## Its health past its shell (a fall's share): no shell, no sleeper's double.
var _raw_hit := false
## The dead end: the nearest it has come lately and how long since.
var _best_distance := INF
var _no_reach_time := 0.0
## The run: its way, how long the strip, its path (strip, tail, end), how far it has gone,
## how fast now, whom it hit.
var _ram_dir := Vector2.RIGHT
var _ram_strip := 300.0
var _ram_path := {}
var _ram_locked := false
var _ram_gone := 0.0
var _ram_v := 0.0
var _ram_hit_player := false
var _ram_struck := {}
## The swipe: its sectors (Vector4 from, to, locked, dim, world angles), which blow is next.
var _arcs: Array[Vector4] = []
var _blow := 0
var _swipe_pose_left := 0.0
var _swipe_side := 1
## The dig: out of a dead end, where it comes up then, whether it strikes.
var _escape := false
var _escape_goal := Vector2.INF
var _strikes := true
## Swimming to here.
var _shore := Vector2.ZERO
var _swim_stuck := 0.0
## The geyser's throw: from, to.
var _toss_from := Vector2.ZERO
var _toss_to := Vector2.ZERO
var _height := 0.0
## The shed's marks under the slabs: [mark, point, turn].
var _shed_marks: Array = []
var _shed_burst := false
var _step_left := 0.0
var _scrape_left := 0.0
var _anim_time := 0.0
var _phase_offset := 0.0
## Where in its stride it is (0..1).
var _gait := 0.0
var _pose := -1
var _painted := -1
var _flipped := false
## How the floor holds it where it stands, this physics frame (_hold_at is asked often).
var _hold_frame := -1
var _hold_here := 1.0
var _look: NelvarFrozenBeastArt.Look
var _dust: NelvarRunnerDust
var _slide_mark: NelvarSlideMark
var _swipe_mark: NelvarSwipeMark
var _burst_mark: NelvarBurstMark
var _tunnel_mark: NelvarTunnelMark
var _hurtbox: NelvarEnemyHurtbox
var _hurt_shape: CollisionShape2D
var _slab_sprites: Array[Sprite2D] = []
var _eyes: Eyes
var _stars: Node2D

@onready var shadow_sprite: Sprite2D = $Shadow/Sprite
@onready var tint: Node2D = $Visual/Tint
@onready var body: Sprite2D = $Visual/Tint/Body
@onready var heart_sound: AudioStreamPlayer2D = $HeartSound
@onready var rumble_sound: AudioStreamPlayer2D = $RumbleSound


## Its eyes glowing through the ice of its wall: two texels and a faint halo.
class Eyes extends Node2D:
	var points := PackedVector2Array()
	var color := Color.WHITE
	var glow := 0.4
	var texel := 3.0

	func _draw() -> void:
		for at in points:
			var cell := (at / texel).floor() * texel
			draw_rect(Rect2(cell - Vector2.ONE * texel, Vector2.ONE * texel * 3.0), Color(color, 0.18 * glow))
			draw_rect(Rect2(cell, Vector2.ONE * texel), Color(color.lightened(0.3 * glow), minf(1.0, 0.45 + glow)))


## A slab knocked off: it flies in an arc and shatters on the floor.
class Chunk extends Node2D:
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	var time := 0.55
	var height := 70.0
	var colors := PackedColorArray()
	var _age := 0.0

	func _ready() -> void:
		z_index = 1
		global_position = from

	func _process(delta: float) -> void:
		_age += delta
		var t := minf(_age / time, 1.0)
		global_position = from.lerp(to, t) - Vector2(0.0, sin(PI * t) * height)
		rotation = t * 5.0
		queue_redraw()
		if t >= 1.0:
			var parent := get_parent()
			if parent != null:
				NelvarPixelBurst.spawn(parent, to, colors[1], 12, Vector2(60.0, 170.0))
				NelvarPixelBurst.spawn(parent, to, colors[2], 8, Vector2(40.0, 140.0))
			queue_free()

	func _draw() -> void:
		var s := NelvarPixelArt.FIGURE_TEXEL
		var cells: Array[Vector2i] = [Vector2i(0, -2), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
			Vector2i(-2, 0), Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]
		for c in cells:
			draw_rect(Rect2(Vector2(c) * s - Vector2.ONE * s * 0.5, Vector2.ONE * s * 1.0), colors[0])
		for c in cells:
			var tint := colors[2] if c.y < 0 else colors[1]
			draw_rect(Rect2(Vector2(c) * s * 0.75 - Vector2.ONE * s * 0.4, Vector2.ONE * s * 0.8), tint)


## The pit it dug: dark cells and crumbs on the floor, fading out.
class Pit extends Node2D:
	var life := 10.0
	var color := Color(0.1, 0.14, 0.2, 0.5)
	var crumb := Color.WHITE
	var _age := 0.0
	var _cells := PackedVector2Array()

	func _ready() -> void:
		z_index = -1
		var s := NelvarPixelArt.FIGURE_TEXEL
		for y in range(-5, 6):
			for x in range(-9, 10):
				var d := Vector2(x / 9.0, y / 5.0).length()
				if d < 1.0 and (d < 0.75 or (x * 7 + y * 13) % 3 != 0):
					_cells.append(Vector2(x, y) * s)

	func _process(delta: float) -> void:
		_age += delta
		if _age >= life:
			queue_free()
			return
		modulate.a = 1.0 - smoothstep(life * 0.6, life, _age)

	func _draw() -> void:
		var s := NelvarPixelArt.FIGURE_TEXEL
		for at in _cells:
			draw_rect(Rect2(at, Vector2.ONE * s), color)
		for i in 10:
			var a := TAU * i / 10.0 + i
			var at := (Vector2(cos(a) * 44.0, sin(a) * 26.0) / s).floor() * s
			draw_rect(Rect2(at, Vector2.ONE * s), crumb)


## What is left of it: the beast frozen into a block of ice where it fell.
class Block extends Node2D:
	var size := Vector2(130.0, 80.0)
	var fill := Color(0.7, 0.88, 1.0, 0.28)
	var edge := Color(0.86, 0.96, 1.0, 0.75)
	var dark := Color(0.1, 0.2, 0.36, 0.6)

	func _draw() -> void:
		var s := NelvarPixelArt.FIGURE_TEXEL
		var half := (size * 0.5 / s).floor()
		for y in range(-int(half.y) - 6, int(half.y) + 1):
			for x in range(-int(half.x), int(half.x) + 1):
				var d := Vector2(x / half.x, (y + half.y * 0.5) / (half.y * 1.5)).length()
				if d > 1.0:
					continue
				var tint := edge if d > 0.9 else fill
				if d > 0.9 and y > 0:
					tint = dark
				draw_rect(Rect2(Vector2(x, y) * s, Vector2.ONE * s), tint)


func _ready() -> void:
	super()
	_side = 1.0 if randf() < 0.5 else -1.0
	_phase_offset = randf() * TAU
	_gait = randf()
	if lair_face != Vector2.ZERO:
		_facing = lair_face.angle()
	_look = NelvarFrozenBeastArt.look_of(self)
	for node: Sprite2D in [body]:
		node.scale = Vector2.ONE * pixel_size
		node.offset = Vector2(CANVAS) * 0.5 - PIVOT
	for slot in SLABS:
		var sprite := Sprite2D.new()
		sprite.name = "Slab%d" % slot
		sprite.scale = Vector2.ONE * pixel_size
		sprite.offset = Vector2(CANVAS) * 0.5 - PIVOT
		tint.add_child(sprite)
		_slab_sprites.append(sprite)
	shadow_sprite.texture = NelvarEnemyArt.texture("beast_shadow|%s" % shadow_color,
		NelvarEnemyArt.shadow.bind(Vector2(26.0, 13.0), shadow_color))
	shadow_sprite.scale = Vector2.ONE * pixel_size
	heart_sound.stream = heartbeat_stream
	rumble_sound.stream = rumble_stream
	_hurtbox = NelvarEnemyHurtbox.new()
	_hurtbox.name = "Hurtbox"
	_hurtbox.enemy = self
	_hurt_shape = CollisionShape2D.new()
	_hurtbox.add_child(_hurt_shape)
	add_child(_hurtbox)
	(collision_shape.shape as CircleShape2D).radius = body_radius
	_slide_mark = NelvarSlideMark.new()
	_slide_mark.setup(self)
	_slide_mark.width = ram_width
	add_child(_slide_mark)
	_swipe_mark = NelvarSwipeMark.new()
	_swipe_mark.setup(self)
	_swipe_mark.radius = swipe_radius
	add_child(_swipe_mark)
	_burst_mark = NelvarBurstMark.new()
	_burst_mark.setup(self)
	_burst_mark.length = burst_length
	_burst_mark.half_angle = deg_to_rad(burst_half)
	_burst_mark.rays = burst_rays
	add_child(_burst_mark)
	_tunnel_mark = NelvarTunnelMark.new()
	_tunnel_mark.setup(self)
	_tunnel_mark.mound_radius = mound_radius
	_tunnel_mark.ring_radius = ring_radius
	_tunnel_mark.rays = emerge_rays
	_tunnel_mark.ray_length = emerge_spike_reach * 0.6
	_tunnel_mark.ground = ground
	add_child(_tunnel_mark)
	_dust = DUST_SCRIPT.new()
	add_child(_dust)
	_eyes = Eyes.new()
	_eyes.color = eye_color
	_eyes.texel = pixel_size
	visual.add_child(_eyes)
	_stars = NelvarRhinoBeetle.Stars.new()
	_stars.set(&"color", star_color)
	_stars.set(&"dark", mark_dark)
	_stars.position = Vector2(0.0, -28.0 * pixel_size)
	visual.add_child(_stars)
	if lair_wall.is_finite():
		_enter(State.FROZEN)
		_stir_left = randf_range(stir_every.x * 0.4, stir_every.y)
		collision_shape.disabled = true
		if not lair_rest.is_finite():
			lair_rest = lair_wall + lair_face * 150.0
	else:
		_enter(State.FIGHT)
	_shape_hurtbox()
	NelvarFrozenBeastArt.warm(_look)
	_update_look(0.0)


func _enter_tree() -> void:
	if is_node_ready():
		NelvarFrozenBeastArt.warm(_look)
		if _asleep() and heart_sound.stream != null:
			heart_sound.play()


func warm_art() -> void:
	NelvarFrozenBeastArt.warm(NelvarFrozenBeastArt.look_of(self))


func is_warming() -> bool:
	return NelvarFrozenBeastArt.is_warming()


func stop_warming() -> void:
	NelvarFrozenBeastArt.stop_warming()


func _exit_tree() -> void:
	stop_warming()


func _physics_process(real_delta: float) -> void:
	if is_dead():
		return
	_update_boss(real_delta)
	var delta := real_delta * tempo
	_ram_cooldown_left -= delta
	_swipe_cooldown_left -= delta
	_dig_cooldown_left -= delta
	_gap_left -= delta
	_steady_left -= delta
	_drift_left -= delta
	_wary_left -= delta
	if _hold_left > 0.0:
		_vel = Vector2.ZERO
		if _count_hold(real_delta):
			_released()
		_place_hurtbox()
		return
	_state_time -= delta
	match _state:
		State.FROZEN:
			_update_frozen(delta)
		State.STIR:
			if _state_time <= 0.0:
				_stir_left = randf_range(stir_every.x, stir_every.y)
				_enter(State.FROZEN)
		State.WAKE:
			_update_wake(delta)
		State.BURST:
			_update_burst()
		State.FIGHT:
			_update_fight(delta)
		State.BRACE:
			_update_brace(delta)
		State.RAM, State.SKID:
			_update_ram(delta)
		State.HALT, State.LOWER, State.SPIN:
			_brake(delta)
			if _state_time <= 0.0:
				_back_to_fight()
		State.STUN:
			_brake(delta)
			if randf() < delta * 6.0:
				_crumbs(global_position + facing() * 50.0 + Vector2(randf_range(-30.0, 30.0), -90.0), 1, 30.0)
			if _state_time <= 0.0:
				_back_to_fight()
		State.CLIMB:
			_vel = Vector2.ZERO
			if randf() < delta * 5.0:
				_crumbs(global_position + facing() * 40.0, 2, 60.0)
			if _state_time <= 0.0:
				_wary_left = edge_wary
				_back_to_fight()
		State.SWIM:
			_update_swim(delta)
		State.CLIMB_OUT:
			_vel = Vector2.ZERO
			if _state_time <= 0.0:
				_back_to_fight()
		State.TOSSED:
			_update_tossed()
		State.REAR:
			_update_rear(delta)
		State.SWIPE:
			_update_swipe(delta)
		State.SHED:
			_update_shed(delta)
		State.DIG:
			_update_dig(delta)
		State.TUNNEL:
			_update_tunnel(delta)
		State.SURFACE:
			_update_surface()
		State.HALF:
			_vel = Vector2.ZERO
			if _state_time <= 0.0:
				_back_to_fight()
	_check_floor(delta)
	_place_hurtbox()


func _process(real_delta: float) -> void:
	if is_dead():
		return
	var delta := real_delta * tempo
	_anim_time += delta
	_swipe_pose_left -= delta
	_update_look(delta)
	_update_steps(delta)


# --- what it is --------------------------------------------------------------------

func facing() -> Vector2:
	return Vector2.from_angle(_facing)


func state() -> State:
	return _state


## Slabs of ice still on it.
func slabs() -> int:
	return _slabs.count(true)


## How fast it moves now (its own velocity).
func speed() -> float:
	return _vel.length()


func slide_mark() -> NelvarSlideMark:
	return _slide_mark


func swipe_mark() -> NelvarSwipeMark:
	return _swipe_mark


func burst_mark() -> NelvarBurstMark:
	return _burst_mark


func tunnel_mark() -> NelvarTunnelMark:
	return _tunnel_mark


## Where its run's skid ends from `from` along `way` (the strip `strip` long at `speed`):
## {strip, tail, end (NelvarSlideMark.End), speed (at the end)}.
func slide_path(from: Vector2, way: Vector2, strip: float, at_speed: float) -> Dictionary:
	return _slide_path(from, way, strip, at_speed)


## The point on the face of its wall (INF without a wall).
func lair_edge() -> Vector2:
	if not lair_wall.is_finite():
		return Vector2.INF
	return lair_rest - lair_face * (body_radius + 30.0)


## Asleep in its wall: the first hit on it is doubled.
func _asleep() -> bool:
	return _state == State.FROZEN or _state == State.STIR


## In the air (the burst out of the wall, a geyser's throw): the floor's hazards miss it.
func is_airborne() -> bool:
	return _state == State.TOSSED or _state == State.BURST


func can_be_snared() -> bool:
	return false


func _progress() -> float:
	return clampf(1.0 - _state_time / maxf(_state_length, 0.001), 0.0, 1.0)


func _run_speed() -> float:
	return run_speed_2 if phase >= 1 else run_speed


func _ram_speed() -> float:
	return ram_speed_2 if phase >= 1 else ram_speed


func _enter(to: State, time: float = 0.0) -> void:
	_state = to
	_state_time = time
	_state_length = time


# --- the floor -----------------------------------------------------------------------

## What lies under the point (NelvarIceData.Surface); stone where the ground knows no ice.
func _surface(point: Vector2) -> int:
	if ground != null and ground.has_method(&"ice_at"):
		return int(ground.call(&"ice_at", point))
	return Surface.STONE


## 0 on ice, 1 on snow and stone (how the floor holds it, between the two).
func _hold_at(point: Vector2) -> float:
	if point == global_position:
		var frame := Engine.get_physics_frames()
		if frame != _hold_frame:
			_hold_frame = frame
			_hold_here = _grip_share(point)
		return _hold_here
	return _grip_share(point)


func _grip_share(point: Vector2) -> float:
	var grip := ground.grip_at(point) if ground != null else 1.0
	return clampf((grip - NelvarIceData.ICE_GRIP) / (1.0 - NelvarIceData.ICE_GRIP), 0.0, 1.0)


func _accel_at(point: Vector2) -> float:
	return lerpf(ice_accel, grip_accel, _hold_at(point))


func _decel_at(point: Vector2) -> float:
	return lerpf(ice_brake, snow_brake, _hold_at(point))


func _turn_at(point: Vector2) -> float:
	return lerpf(ice_turn, snow_turn, _hold_at(point))


func _drop_at(point: Vector2) -> int:
	return ground.fall_at(point) if ground != null else NelvarGround.NO_DROP


## Water under the point (an open hole, open water) rather than a crevasse.
func _is_water(kind: int) -> bool:
	return kind == Fall.WATER and ground != null and ground.has_method(&"ice_at")


func _gives(surface: int) -> bool:
	return surface == Surface.THIN or surface == Surface.MELT or surface == Surface.WATER


## Its body could stand here: no wall, no solid thing.
func _fits_at(point: Vector2) -> bool:
	if ground != null and ground.has_method(&"wall_depth") and float(ground.call(&"wall_depth", point)) > -body_radius * 0.7:
		return false
	var query := PhysicsShapeQueryParameters2D.new()
	var circle := CircleShape2D.new()
	circle.radius = body_radius * 0.9
	query.shape = circle
	query.transform = Transform2D(0.0, point)
	query.collision_mask = NelvarObstacle.WORLD_LAYER
	query.collide_with_areas = false
	return get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


## Firm floor for it to stand on: no drop near, no thin or melting ice.
func _firm(point: Vector2) -> bool:
	if ground == null:
		return true
	if _drop_at(point) != NelvarGround.NO_DROP or _gives(_surface(point)):
		return false
	return ground.is_firm_drop(point, body_radius * 0.6)


## The nearest firm floor it fits on (from a crevasse, the water).
func _nearest_shore(from: Vector2) -> Vector2:
	if ground == null:
		return from
	for ring in range(1, 50):
		for i in 16:
			var at := from + Vector2.from_angle(TAU * i / 16.0 + ring * 0.3) * ring * 20.0
			if _firm(at) and _fits_at(at):
				return at
	return from


## Each physics frame: over a drop it falls (the map calls fall() too), on thin ice long
## enough it breaks through.
func _check_floor(delta: float) -> void:
	if ground == null or is_airborne():
		return
	match _state:
		State.FROZEN, State.STIR, State.WAKE, State.TUNNEL, State.SWIM, State.CLIMB, State.CLIMB_OUT, State.SURFACE:
			_thin_time = 0.0
			return
	if _drop_at(global_position) != NelvarGround.NO_DROP:
		fall()
		return
	var surface := _surface(global_position)
	if surface == Surface.THIN or surface == Surface.MELT:
		_thin_time += delta
		if _thin_time >= thin_break:
			_break_through(global_position)
	else:
		_thin_time = 0.0


## The ice gives under it: a hole it fits in, and it is in the water.
func _break_through(point: Vector2) -> void:
	_thin_time = 0.0
	_break_ice(point)
	_start_swim()


func _break_ice(point: Vector2) -> void:
	var breaker := hazards
	if breaker == null:
		var scene := get_tree().current_scene if is_inside_tree() else null
		breaker = scene.get(&"hazards") as Object if scene != null else null
	if breaker != null and breaker.has_method(&"break_at"):
		breaker.call(&"break_at", point, hole_radius)
	elif ground is NelvarIceData:
		var data := ground as NelvarIceData
		if data.holes.size() >= MAX_HOLES:
			data.holes.remove_at(0)
		var hole := NelvarIceData.Hole.new()
		hole.center = point
		hole.radius = hole_radius
		data.holes.append(hole)
	NelvarPixelBurst.spawn(get_parent(), point, crumb_color, 18, Vector2(60.0, 180.0))


## Into a drop: the water — it swims; a crevasse or a chasm — it takes fall_share and climbs
## out (never to death). While it swims or climbs another fall changes nothing.
func fall() -> void:
	if is_dead() or is_airborne():
		return
	match _state:
		State.FROZEN, State.STIR, State.WAKE, State.TUNNEL, State.SWIM, State.CLIMB, State.CLIMB_OUT:
			return
	var kind := _drop_at(global_position)
	if kind == NelvarGround.NO_DROP:
		return
	if _is_water(kind):
		_start_swim()
	else:
		_start_climb()


func _start_swim() -> void:
	_cancel_attack()
	_enter(State.SWIM)
	_vel = Vector2.ZERO
	_shore = _nearest_shore(global_position)
	_swim_stuck = 0.0
	_sound(splash_stream, 0.0)
	_quake(3.0, 0.2)
	NelvarPixelBurst.spawn(get_parent(), global_position, Color(0.62, 0.86, 0.92), 18, Vector2(60.0, 180.0))


func _update_swim(delta: float) -> void:
	var to := _shore - global_position
	if to.length() < 12.0 or (_firm(global_position) and _drop_at(global_position) == NelvarGround.NO_DROP):
		_enter(State.CLIMB_OUT, climb_out_time)
		_vel = Vector2.ZERO
		_sound(climb_stream, -2.0)
		NelvarPixelBurst.spawn(get_parent(), global_position, Color(0.7, 0.9, 0.96), 14, Vector2(50.0, 150.0))
		return
	_turn_toward(to.angle(), 2.0, delta)
	var before := global_position
	_vel = to.normalized() * swim_speed
	velocity = _vel * tempo
	move_and_slide()
	_swim_stuck = _swim_stuck + delta if before.distance_to(global_position) < swim_speed * delta * 0.3 else 0.0
	if _swim_stuck > 2.0:
		global_position = _shore
	if randf() < delta * 2.0:
		_sound(swim_stream, -8.0, randf_range(0.9, 1.1))


## Into a crevasse or a chasm: fall_share past the shell, a slab off, climbing out at the
## nearest brink.
func _start_climb() -> void:
	_cancel_attack()
	_sound(fall_stream, 0.0)
	_quake(5.0, 0.3)
	_raw_hit = true
	take_damage(minf(max_health * fall_share, health - 1.0))
	_raw_hit = false
	global_position = _nearest_shore(global_position)
	_enter(State.CLIMB, climb_time)
	_vel = Vector2.ZERO
	_lose_slab()
	_sound(climb_stream, 0.0)


# --- what attacks do to it -----------------------------------------------------------

func _absorb(amount: float, from: Vector2) -> float:
	if _state == State.TUNNEL:
		if from.is_finite():
			NelvarPixelBurst.spawn(get_parent(), global_position, snow_color, 8, Vector2(40.0, 120.0))
			return 0.0
		_pull_out()
		return 0.0
	if _raw_hit:
		return amount
	var factor := 1.0
	if phase < 1:
		factor = shell_scale[clampi(slabs(), 0, shell_scale.size() - 1)]
	if _state == State.STUN or _state == State.CLIMB:
		factor *= stun_scale
	return amount * factor


func _on_boss_hurt() -> void:
	_kick(Vector2(0.02, -0.02))
	_no_reach_time = 0.0
	_best_distance = INF


## A push: on snow and stone it hardly moves, on ice it slides on (and may crash). It breaks
## off its brace (then it is steady a while), not its swipe. Under the floor it tears it out.
func apply_knockback(force: Vector2) -> void:
	_push(force, true)


## The Air Wanderer's wave: as a push (under the floor it tears it out), but its brace goes on.
func wind_push(force: Vector2) -> void:
	_push(force, false)


## The Air Wanderer's compression: under the floor it tears it out; else it neither holds it
## nor breaks anything off.
func wind_hold(_duration: float) -> void:
	if is_dead():
		return
	begin_fight()
	_pull_out()


func _push(force: Vector2, breaks: bool) -> void:
	if is_dead():
		return
	if _state == State.TUNNEL:
		_pull_out()
		return
	if _squeeze_left > 0.0 or force.length() < 1.0:
		return
	begin_fight()
	match _state:
		State.FROZEN, State.STIR, State.WAKE, State.BURST, State.TOSSED, State.SURFACE, State.CLIMB, State.CLIMB_OUT:
			return
	var hold := _hold_at(global_position)
	_vel += force * lerpf(push_ice, push_snow, hold)
	if hold < 0.5:
		_drift_left = drift_time
	_kick(Vector2(0.04, -0.03))
	if breaks and _state == State.BRACE and _steady_left <= 0.0:
		_ram_cooldown_left = _ram_pause()
		_cancel_attack()
		_steady_left = steady_time
		_gap_left = attack_gap
		_enter(State.FIGHT)


## Compression: it holds it, breaks off the brace, the swipe and the dig; a run stopped on
## ice leaves it spinning once let go. Under the floor it tears it out.
func _on_hold() -> void:
	begin_fight()
	match _state:
		State.TUNNEL:
			_pull_out()
		State.RAM, State.SKID:
			_spin_after = _hold_at(global_position) < 0.5
			_cancel_attack()
			_enter(State.FIGHT)
		State.BRACE:
			_ram_cooldown_left = _ram_pause()
			_cancel_attack()
			_enter(State.FIGHT)
		State.REAR, State.SWIPE:
			_swipe_cooldown_left = swipe_cooldown
			_cancel_attack()
			_enter(State.FIGHT)
		State.DIG:
			_dig_cooldown_left = randf_range(dig_cooldown.x, dig_cooldown.y)
			_cancel_attack()
			_enter(State.FIGHT)
	_vel = Vector2.ZERO


## Let go by compression: a spin if it was stopped mid-run on ice, the shed if it is due.
func _released() -> void:
	if _spin_after:
		_spin_after = false
		_cancel_attack()
		_enter(State.SPIN, spin_time)
		return
	if _shed_pending and _state == State.FIGHT:
		_start_shed()


## A geyser erupts under it (NelvarCaveMain): thrown up and aside, a slab off, stunned once down.
func toss(mouth: Vector2) -> void:
	if is_dead():
		return
	match _state:
		State.FROZEN, State.STIR, State.WAKE, State.BURST, State.TUNNEL, State.TOSSED, State.SWIM, State.CLIMB:
			return
	begin_fight()
	_cancel_attack()
	var away := global_position - mouth
	away = away.normalized() if away.length() > 1.0 else Vector2.from_angle(randf() * TAU)
	_toss_from = global_position
	_toss_to = global_position
	for share: float in [1.0, 0.6, 0.3]:
		var at := global_position + away * toss_shift * share
		if _fits_at(at):
			_toss_to = at
			break
	_vel = Vector2.ZERO
	_enter(State.TOSSED, toss_time)
	_sound(crash_stream, -4.0, 1.2)
	_lose_slab()


func _update_tossed() -> void:
	var t := _progress()
	global_position = _toss_from.lerp(_toss_to, t)
	_height = sin(PI * t) * toss_height
	if _state_time <= 0.0:
		_height = 0.0
		global_position = _toss_to
		_enter(State.STUN, toss_stun)
		_quake(5.0, 0.3)
		_snow(global_position, 14, 120.0)
		_sound(crash_stream, -2.0)


# --- the shell -----------------------------------------------------------------------

## The world knocked a slab off (the hump first, then the shoulders): it flies off and
## shatters, white fur shows under it.
func _lose_slab() -> void:
	if phase >= 1:
		return
	var slot := _slabs.find(true)
	if slot < 0:
		return
	_slabs[slot] = false
	var chunk := Chunk.new()
	chunk.from = _slab_point(slot)
	var away := Vector2.from_angle(randf() * TAU)
	chunk.to = global_position + away * randf_range(110.0, 170.0)
	chunk.colors = PackedColorArray([slab_dark.darkened(0.4), slab_color, slab_light])
	get_parent().add_child(chunk)
	_sound(slab_stream, 0.0)
	NelvarPixelBurst.spawn(get_parent(), chunk.from, slab_light, 10, Vector2(40.0, 140.0))
	if hud != null and _bar_up:
		hud.set_phase_line(_phase_name())
	slab_lost.emit(slabs())


## The line under its bar: in phase 1 the slabs left.
func _phase_name() -> String:
	if phase == 0 and not phase_names.is_empty():
		var left := slabs()
		return "%s · %s" % [phase_names[0], str(left) if left > 0 else "снят"]
	return super()


## Where slab `slot` is in the world now.
func _slab_point(slot: int) -> Vector2:
	var way: Array = NelvarFrozenBeastArt.direction_of(_facing, DIRECTIONS)
	var pose := _pose if _pose >= 0 else Pose.STAND
	var at: Vector2 = NelvarFrozenBeastArt.slab_points(pose, way[0])[slot] - PIVOT
	if way[1]:
		at.x = -at.x
	return global_position + at * pixel_size + Vector2(0.0, -_height)


# --- the lair ---------------------------------------------------------------------

func _update_frozen(delta: float) -> void:
	_vel = Vector2.ZERO
	_stir_left -= delta
	if _stir_left <= 0.0:
		_enter(State.STIR, stir_time)
		stirred.emit()
		_sound(groan_stream, -2.0, randf_range(0.9, 1.05))
		var edge := lair_edge()
		for i in 8:
			_dust.emit(edge + lair_face.orthogonal() * randf_range(-60.0, 60.0) + Vector2(0.0, -randf_range(10.0, 50.0)),
				Vector2(randf_range(-15.0, 15.0), randf_range(10.0, 40.0)), snow_color, randf_range(0.6, 1.1), 1, 40.0)


## The player in its hall and near the wall, or seen near without a wall.
func _noticed() -> bool:
	if not _asleep() or not lair_wall.is_finite():
		return super()
	if not _player_alive():
		return false
	if lair_hall >= 0 and ground != null and ground.has_method(&"hall_at") \
			and int(ground.call(&"hall_at", _player.global_position)) != lair_hall:
		return false
	return _player.global_position.distance_to(lair_edge()) < notice_range


func _on_fight_begun() -> void:
	_gap_left = maxf(_gap_left, 0.6)
	_no_reach_time = 0.0
	_best_distance = INF
	_fade_out(heart_sound, 0.8)
	if _asleep():
		_enter(State.WAKE, wake_time)
		_sound(crack_stream, 0.0)
		_quake(2.0, 0.4)
		_burst_mark.aim(lair_edge(), lair_face, 0.0, false)


func _update_wake(delta: float) -> void:
	var locked := _state_time <= burst_lock_time
	_burst_mark.aim(lair_edge(), lair_face, _progress(), locked)
	if randf() < delta * 12.0:
		var edge := lair_edge()
		_crumbs(edge + lair_face.orthogonal() * randf_range(-80.0, 80.0) + Vector2(0.0, -randf_range(0.0, 40.0)), 1, 50.0)
	if _state_time <= 0.0:
		_burst()


## Out of the wall: shards of ice along the cone's rays, a leap to the floor before it.
func _burst() -> void:
	_burst_mark.strike()
	_enter(State.BURST, burst_time)
	_sound(burst_stream, 0.0)
	_quake(7.0, 0.5)
	var edge := lair_edge()
	var spikes: NelvarIceSpikes = SPIKES.new()
	spikes.damage = burst_damage
	spikes.count = burst_rays
	spikes.speed = 420.0
	spikes.reach = burst_length
	spikes.spread = deg_to_rad(burst_half * 2.0)
	spikes.heading = lair_face.angle()
	spikes.start = 20.0
	get_parent().add_child(spikes)
	spikes.global_position = edge
	for i in 24:
		var way := lair_face.rotated(randf_range(-0.8, 0.8))
		_dust.emit(edge + way * randf_range(0.0, 30.0), way * randf_range(80.0, 260.0) + Vector2(0.0, -60.0),
			slab_light if i % 3 == 0 else crumb_color, randf_range(0.4, 0.9), 1 + i % 2, 200.0)
	broke_out.emit()
	create_tween().tween_property(tint, "modulate", Color.WHITE, burst_time / tempo)


func _update_burst() -> void:
	var t := _progress()
	global_position = lair_wall.lerp(lair_rest, smoothstep(0.0, 1.0, t))
	_height = sin(PI * t) * 30.0
	if _state_time <= 0.0:
		_height = 0.0
		global_position = lair_rest
		collision_shape.disabled = false
		_shape_hurtbox()
		_quake(4.0, 0.25)
		_snow(global_position, 16, 140.0)
		_gap_left = 0.6
		_enter(State.FIGHT)


# --- the fight --------------------------------------------------------------------

func _back_to_fight() -> void:
	_gap_left = maxf(_gap_left, attack_gap)
	_enter(State.FIGHT)
	if _shed_pending and _hold_left <= 0.0:
		_start_shed()


func _ram_pause() -> float:
	var cooldown := ram_cooldown_2 if phase >= 1 else ram_cooldown
	return randf_range(cooldown.x, cooldown.y)


func _update_fight(delta: float) -> void:
	if not fighting() or not _player_alive():
		_brake(delta)
		return
	var player := _player as NelvarPlayer
	var to := _player.global_position - global_position
	var distance := to.length()
	var grounded := player == null or (not player.is_airborne() and not player.is_falling())
	var off := rad_to_deg(absf(facing().angle_to(to)))
	_track_reach(distance, delta)
	if _gap_left <= 0.0:
		if _swipe_cooldown_left <= 0.0 and grounded and distance < swipe_range and off < swipe_arc:
			_start_rear()
			return
		if phase >= 1 and _dig_cooldown_left <= 0.0 and distance >= dig_range.x and distance <= dig_range.y and _can_dig():
			_start_dig(false)
			return
		if _ram_cooldown_left <= 0.0 and distance >= ram_range.x and distance <= ram_range.y and _clear_line(_player.global_position) \
				and (player == null or player.can_see(global_position)):
			_start_brace()
			return
	if _no_reach_time >= unreachable_time and _can_dig():
		_start_dig(true)
		return
	_turn_toward(to.angle(), _turn_at(global_position), delta)
	var want := Vector2.ZERO
	if distance > keep_close:
		want = _steer(to / maxf(distance, 0.01)) * _run_speed()
	_vel = _vel.move_toward(want, _accel_at(global_position) * delta)
	_move()


## The dead end: no nearer than reach_range to the player for a while.
func _track_reach(distance: float, delta: float) -> void:
	if distance > reach_range:
		if distance < _best_distance - 30.0:
			_best_distance = distance
			_no_reach_time = 0.0
		else:
			_no_reach_time += delta
	else:
		_best_distance = INF
		_no_reach_time = 0.0


## Nothing solid between it and the point.
func _clear_line(point: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(global_position, point, NelvarObstacle.WORLD_LAYER)
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## The first of STEER_ANGLES off `direction` with firm floor and nothing solid a probe ahead.
func _steer(direction: Vector2) -> Vector2:
	for angle in STEER_ANGLES:
		var candidate := direction.rotated(angle * _side)
		if _clear_step(candidate):
			return candidate
	return Vector2.ZERO


func _clear_step(direction: Vector2) -> bool:
	if ground != null:
		var across := direction.orthogonal() * (body_radius * 0.6)
		for k: float in [0.5, 1.0]:
			var at := global_position + direction * (body_radius * 0.5 + step_probe * k + hazard_spare)
			for point: Vector2 in [at, at + across, at - across]:
				if _drop_at(point) != NelvarGround.NO_DROP or _gives(_surface(point)):
					return false
	return not test_move(global_transform, direction * step_probe * 0.6)


func _turn_toward(angle: float, rate: float, delta: float) -> void:
	_facing = rotate_toward(_facing, angle, rate * delta)


## Slows by the floor's brake.
func _brake(delta: float) -> void:
	_vel = _vel.move_toward(Vector2.ZERO, _decel_at(global_position) * delta)
	_move()


## Moves by its velocity; true if it crashed (a run, a skid or a slide on ice into something
## solid faster than crash_speed).
func _move() -> bool:
	if _vel.length_squared() < 0.01:
		velocity = Vector2.ZERO
		return false
	var before := _vel
	velocity = _vel * tempo
	move_and_slide()
	_vel = velocity / tempo
	var armed := _state == State.RAM or _state == State.SKID or _drift_left > 0.0
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var other := hit.get_collider() as CollisionObject2D
		if other == null or other.collision_layer & NelvarObstacle.WORLD_LAYER == 0 \
				or other.collision_layer & NelvarGround.EDGE_LAYER != 0:
			continue
		var into := -before.dot(hit.get_normal())
		if armed and into > crash_speed:
			_crash()
			return true
	return false


## Into something solid: stunned, ice raining on its head, a slab off.
func _crash() -> void:
	_cancel_attack()
	_vel = Vector2.ZERO
	_drift_left = 0.0
	_enter(State.STUN, crash_stun)
	_sound(crash_stream, 0.0)
	_quake(7.0, 0.4)
	_kick(Vector2(0.1, -0.08))
	for i in 10:
		_crumbs(global_position + facing() * 60.0 + Vector2(randf_range(-40.0, 40.0), -randf_range(30.0, 110.0)), 1, 40.0)
	_lose_slab()


## Marks of what it began go.
func _cancel_attack() -> void:
	_slide_mark.clear()
	_swipe_mark.clear()
	_arcs.clear()
	for entry: Array in _shed_marks:
		if is_instance_valid(entry[0]):
			(entry[0] as NelvarHopperMark).fade_out()
	_shed_marks.clear()


# --- the run -------------------------------------------------------------------------

func _start_brace() -> void:
	_enter(State.BRACE, brace_time)
	_ram_locked = false
	_ram_path = {}
	_sound(snort_stream, 0.0)
	_sound(paw_stream, -2.0)
	_aim_ram(0.0)


func _update_brace(delta: float) -> void:
	_brake(delta)
	var locked := _state_time <= ram_lock_time
	if not locked and _player_alive():
		_turn_toward((_player.global_position - global_position).angle(), _turn_at(global_position), delta)
	if locked and not _ram_locked:
		_aim_ram(delta)
		_ram_locked = true
	if not _ram_locked:
		if _ram_path.is_empty() or Engine.get_physics_frames() % 3 == 0:
			_aim_ram(delta)
		else:
			_ram_dir = facing()
			_slide_mark.aim(global_position, _ram_dir, _ram_path.strip, _ram_path.tail, _ram_path.end, _progress(), false)
	else:
		_slide_mark.aim(global_position, _ram_dir, _ram_path.strip, _ram_path.tail, _ram_path.end, _progress(), true)
	if randf() < delta * 8.0:
		_snow(global_position + facing() * 60.0, 1, 70.0)
	if int(_state_time * 5.0) != int((_state_time + delta) * 5.0):
		_breath()
	if _state_time <= 0.0:
		_ram()


func _aim_ram(_delta: float) -> void:
	_ram_dir = facing()
	var distance := _player.global_position.distance_to(global_position) if _player_alive() else ram_range.x
	_ram_strip = clampf(distance + ram_beyond, ram_range.x * 0.5, ram_max)
	_ram_path = _slide_path(global_position, _ram_dir, _ram_strip, _ram_speed())
	_slide_mark.aim(global_position, _ram_dir, _ram_path.strip, _ram_path.tail, _ram_path.end, _progress(), false)


## The run's path from `from` along `way`: the strip at `at_speed`, then the skid braking by the
## floor at every step (the run itself goes the same way), up to whatever stops it.
func _slide_path(from: Vector2, way: Vector2, strip: float, at_speed: float) -> Dictionary:
	var wall := _wall_distance(from, way, strip + tail_max)
	var gone := 0.0
	var v2 := at_speed * at_speed
	var end := End.STOP
	var step := 8.0
	var wary := _wary_left > 0.0
	while true:
		if gone >= wall:
			gone = wall
			end = End.WALL if sqrt(maxf(v2, 0.0)) > crash_speed else End.STOP
			break
		if gone >= strip + tail_max:
			break
		var at := from + way * gone
		if gone > 0.0 and ground != null:
			if wary and _drop_at(at + way * edge_gap) != NelvarGround.NO_DROP:
				break
			var kind := _drop_at(at)
			if kind != NelvarGround.NO_DROP:
				end = End.WATER if _is_water(kind) else End.EDGE
				break
			if _gives(_surface(at)):
				end = End.WATER
				break
		if gone >= strip:
			v2 -= 2.0 * _decel_at(at) * step
			if v2 <= 0.0:
				break
		gone += step
	return {strip = minf(strip, gone), tail = maxf(gone - strip, 0.0), end = end, speed = sqrt(maxf(v2, 0.0))}


## How far its body goes along `way` before it meets something solid.
func _wall_distance(from: Vector2, way: Vector2, length: float) -> float:
	var free := length
	var space := get_world_2d().direct_space_state
	for offset: float in [0.0, body_radius * 0.75, -body_radius * 0.75]:
		var start := from + way.orthogonal() * offset
		var query := PhysicsRayQueryParameters2D.create(start, start + way * (length + body_radius), NelvarObstacle.WORLD_LAYER)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var other := hit.collider as CollisionObject2D
		if other != null and other.collision_layer & NelvarGround.EDGE_LAYER != 0:
			continue
		var reach := body_radius * (1.0 if offset == 0.0 else 0.66)
		free = minf(free, maxf(start.distance_to(hit.position) - reach, 0.0))
	return free


func _ram() -> void:
	_enter(State.RAM)
	_ram_cooldown_left = _ram_pause()
	_ram_gone = 0.0
	_ram_v = _ram_speed()
	_ram_hit_player = false
	_ram_struck.clear()
	_slide_mark.strike()
	_sound(ram_stream, 0.0)
	_quake(3.0, 0.25)
	_kick(Vector2(0.08, -0.05))


## Along the strip at its speed, then skidding by the floor to the path's end.
func _update_ram(delta: float) -> void:
	var total: float = _ram_path.strip + _ram_path.tail
	if _state == State.RAM and _ram_gone >= _ram_path.strip:
		_enter(State.SKID)
		_sound(skid_stream, -2.0)
	if _state == State.SKID:
		_ram_v = maxf(_ram_v - _decel_at(global_position) * delta, 0.0)
	var step := minf(_ram_v * delta, maxf(total - _ram_gone, 0.0))
	if _ram_path.end == End.WALL:
		step = _ram_v * delta
	_vel = _ram_dir * (step / maxf(delta, 0.0001))
	var before := global_position
	if _move():
		return
	_ram_gone += before.distance_to(global_position)
	_ram_strike_enemies()
	_ram_strike_player()
	if randf() < delta * (24.0 if _state == State.SKID else 12.0):
		if _hold_at(global_position) < 0.5:
			_crumbs(global_position - _ram_dir * 30.0 + _ram_dir.orthogonal() * randf_range(-40.0, 40.0), 1, 90.0)
		else:
			_snow(global_position - _ram_dir * 40.0, 1, 80.0)
	var stopped := before.distance_to(global_position) < 0.5 * _ram_v * delta
	if _ram_v <= 1.0 or _ram_gone >= total - 0.5 or stopped:
		_end_ram()


## The player on its way: hurt once (in the skid while fast), never pushed.
func _ram_strike_player() -> void:
	var player := _player as NelvarPlayer
	if _ram_hit_player or player == null or not _player_alive() or player.is_airborne() or player.is_falling():
		return
	if _state == State.SKID and _ram_v < skid_hurt_speed:
		return
	if _body_distance(player.global_position) > hurtbox_radius + NelvarPlayer.BODY_RADIUS:
		return
	_ram_hit_player = true
	player.take_damage(ram_damage, global_position)


func _ram_strike_enemies() -> void:
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if enemy == self or _ram_struck.has(enemy.get_instance_id()):
			continue
		if _body_distance(enemy.global_position) > hurtbox_radius + 14.0:
			continue
		_ram_struck[enemy.get_instance_id()] = true
		var rel := enemy.global_position - global_position
		enemy.take_damage(ram_enemy_damage, global_position)
		var aside := _ram_dir.orthogonal() * signf(rel.dot(_ram_dir.orthogonal()) + 0.01)
		enemy.apply_knockback((aside + _ram_dir * 0.4).normalized() * ram_enemy_push)


## How far the point is from its body's middle line (the capsule along its way).
func _body_distance(point: Vector2) -> float:
	var half := (hurtbox_length * 0.5 - hurtbox_radius)
	var a := global_position - facing() * half
	var b := global_position + facing() * half
	return point.distance_to(Geometry2D.get_closest_point_to_segment(point, a, b))


func _end_ram() -> void:
	_vel = Vector2.ZERO
	_slide_mark.clear()
	_enter(State.HALT, halt_time)


# --- the swipe -----------------------------------------------------------------------

func _start_rear() -> void:
	_enter(State.REAR, rear_time)
	_blow = 0
	_sound(rear_stream, 0.0)
	_arcs.clear()
	if phase >= 1:
		_arcs.append(Vector4(deg_to_rad(swipe_left.x), deg_to_rad(swipe_left.y), 0.0, 0.0))
		_arcs.append(Vector4(deg_to_rad(swipe_right.x), deg_to_rad(swipe_right.y), 0.0, 1.0))
	else:
		_arcs.append(Vector4(-deg_to_rad(swipe_half), deg_to_rad(swipe_half), 0.0, 0.0))
	# Kept relative to its way until each locks; aimed in world angles.
	for i in _arcs.size():
		_arcs[i].x += _facing
		_arcs[i].y += _facing
	_show_arcs()


func _update_rear(delta: float) -> void:
	_brake(delta)
	_follow_arcs(delta, _state_time <= swipe_lock_time)
	if _state_time <= 0.0:
		_swipe()


func _update_swipe(delta: float) -> void:
	_brake(delta)
	_follow_arcs(delta, _state_time <= swipe_lock_time)
	if _state_time <= 0.0:
		_swipe()


## The unlocked sectors turn with it; the next locks `lock_next`.
func _follow_arcs(delta: float, lock_next: bool) -> void:
	var turning := false
	for i in _arcs.size():
		if _arcs[i].z > 0.5:
			continue
		if i == 0 and lock_next:
			_arcs[i].z = 1.0
			continue
		turning = true
	if turning and _player_alive():
		var before := _facing
		_turn_toward((_player.global_position - global_position).angle(), _turn_at(global_position), delta)
		var turn := angle_difference(before, _facing)
		for i in _arcs.size():
			if _arcs[i].z < 0.5:
				_arcs[i].x += turn
				_arcs[i].y += turn
	_show_arcs()


func _show_arcs() -> void:
	var length := rear_time if _state == State.REAR else swipe_again
	_swipe_mark.aim(global_position, _arcs, clampf(1.0 - _state_time / maxf(length, 0.001), 0.0, 1.0))


## The paw comes down on the first sector: who is in it is hurt; then the next, or down.
func _swipe() -> void:
	if _arcs.is_empty():
		_enter(State.LOWER, lower_time)
		return
	var arc := _arcs[0]
	_arcs.remove_at(0)
	_swipe_mark.flash(arc)
	_sound(swipe_stream, 0.0, 1.0 if _blow == 0 else 1.1)
	_quake(3.0, 0.15)
	_swipe_side = 1 if angle_difference(_facing, (arc.x + arc.y) * 0.5) > 0.0 else -1
	_swipe_pose_left = 0.25
	var middle := Vector2.from_angle((arc.x + arc.y) * 0.5)
	_snow(global_position + middle * swipe_radius * 0.6, 8, 120.0)
	var player := _player as NelvarPlayer
	if player != null and _player_alive() and not player.is_airborne() and not player.is_falling() \
			and _in_sector(player.global_position, NelvarPlayer.BODY_RADIUS, arc):
		player.take_damage(swipe_damage, global_position)
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if enemy != self and _in_sector(enemy.global_position, 12.0, arc):
			enemy.take_damage(swipe_enemy_damage, global_position)
			enemy.apply_knockback((enemy.global_position - global_position).normalized() * swipe_enemy_push)
	_blow += 1
	if not _arcs.is_empty():
		_arcs[0].w = 0.0
		_enter(State.SWIPE, swipe_again)
		_show_arcs()
		return
	_swipe_cooldown_left = swipe_cooldown
	_show_arcs()
	_enter(State.LOWER, lower_time)


## A body of `reach` at the point is in the sector (from, to: world angles).
func _in_sector(point: Vector2, reach: float, arc: Vector4) -> bool:
	var rel := point - global_position
	var distance := rel.length()
	if distance > swipe_radius + reach:
		return false
	if distance < reach + 20.0:
		return true
	var middle := (arc.x + arc.y) * 0.5
	var half := absf(arc.y - arc.x) * 0.5 + asin(clampf(reach / distance, 0.0, 1.0))
	return absf(angle_difference(middle, rel.angle())) <= half


# --- phase 2 ---------------------------------------------------------------------------

func _enter_phase(index: int) -> void:
	if index < 1:
		return
	_shed_pending = true
	match _state:
		State.SWIM, State.CLIMB, State.CLIMB_OUT, State.TUNNEL, State.TOSSED, State.SURFACE, \
				State.FROZEN, State.STIR, State.WAKE, State.BURST:
			return
	if _hold_left > 0.0:
		return
	_start_shed()


## It rears and roars: frost stars under its slabs, then they burst into shards.
func _start_shed() -> void:
	_shed_pending = false
	_cancel_attack()
	_enter(State.SHED, shed_time)
	_vel = Vector2.ZERO
	_shed_burst = false
	_sound(roar_stream, 0.0)
	_quake(6.0, 0.8)
	for slot in SLABS:
		if not _slabs[slot]:
			continue
		var point := _slab_point(slot)
		var floor_point := global_position + (point - global_position) * Vector2(1.0, 0.25)
		var turn := 0.2 + slot * TAU / (shed_rays * SLABS)
		var mark := NelvarHopperMark.new()
		mark.style = NelvarHopperMark.Style.FROST
		mark.radius = shed_reach * 0.45
		mark.color = frost_color
		mark.lead = shed_warn
		mark.rays = shed_rays
		mark.ray_turn = turn
		mark.z_index = -1
		get_parent().add_child(mark)
		mark.place(floor_point)
		_shed_marks.append([mark, floor_point, turn])
	if hud != null and _bar_up:
		hud.set_phase_line(_phase_name())


func _update_shed(delta: float) -> void:
	_brake(delta)
	if not _shed_burst and shed_time - _state_time >= shed_warn:
		_shed_burst = true
		for entry: Array in _shed_marks:
			var spikes: NelvarIceSpikes = SPIKES.new()
			spikes.damage = shed_damage
			spikes.count = shed_rays
			spikes.turn = entry[2]
			spikes.speed = 360.0
			spikes.reach = shed_reach
			get_parent().add_child(spikes)
			spikes.global_position = (entry[1] as Vector2 / NelvarHopperMark.TEXEL).round() * NelvarHopperMark.TEXEL
			if is_instance_valid(entry[0]):
				(entry[0] as NelvarHopperMark).fade_out()
			NelvarPixelBurst.spawn(get_parent(), entry[1], slab_light, 12, Vector2(80.0, 200.0))
		_shed_marks.clear()
		for slot in SLABS:
			_slabs[slot] = false
		_sound(slab_stream, 2.0, 0.9)
		_quake(4.0, 0.3)
	if _state_time <= 0.0:
		_back_to_fight()


# --- the dig -------------------------------------------------------------------------

## Firm floor to dig in: snow, stone or hard ice, no brink near.
func _can_dig() -> bool:
	var surface := _surface(global_position)
	if surface != Surface.SNOW and surface != Surface.STONE and surface != Surface.ICE:
		return false
	if _drop_at(global_position) != NelvarGround.NO_DROP:
		return false
	for i in 8:
		if _drop_at(global_position + Vector2.from_angle(TAU * i / 8.0) * (body_radius * 0.5 + dig_spare)) != NelvarGround.NO_DROP:
			return false
	return true


## `escape`: out of a dead end (in phase 1 it only comes up, no blow).
func _start_dig(escape: bool) -> void:
	_escape = escape
	_strikes = phase >= 1
	_no_reach_time = 0.0
	_best_distance = INF
	_enter(State.DIG, dig_time)
	_sound(dig_stream, 0.0)
	var pit := Pit.new()
	pit.crumb = crumb_color if _surface(global_position) != Surface.SNOW else snow_color
	get_parent().add_child(pit)
	pit.global_position = global_position + facing() * 40.0
	if marks != null and marks.has_method(&"stamp_dent"):
		marks.call(&"stamp_dent", global_position + facing() * 40.0)


func _update_dig(delta: float) -> void:
	_brake(delta)
	if randf() < delta * 20.0:
		if _surface(global_position) == Surface.SNOW:
			_snow(global_position + facing() * 40.0, 2, 140.0)
		else:
			_crumbs(global_position + facing() * 40.0, 2, 140.0)
	if _state_time <= 0.0:
		_tunnel()


## Under the floor: it is gone, only the bump runs.
func _tunnel() -> void:
	_dig_cooldown_left = randf_range(dig_cooldown.x, dig_cooldown.y)
	_enter(State.TUNNEL, tunnel_time)
	_vel = Vector2.ZERO
	collision_shape.set_deferred("disabled", true)
	_shape_hurtbox()
	_tunnel_mark.ground = ground
	_tunnel_mark.mound(global_position)
	_escape_goal = _find_escape_goal() if _escape else Vector2.INF
	if rumble_sound.stream != null:
		rumble_sound.play()


func _update_tunnel(delta: float) -> void:
	var goal := _escape_goal if _escape_goal.is_finite() else (_player.global_position if _player_alive() else global_position)
	var to := goal - global_position
	var distance := to.length()
	var move_speed := mound_speed
	if _escape_goal.is_finite():
		move_speed = maxf(mound_speed, distance / maxf(_state_time, 0.1))
	if distance > 1.0:
		var next := global_position + to / distance * minf(move_speed * delta, distance)
		if _escape_goal.is_finite():
			global_position = next
		elif _mound_can(next):
			global_position = next
			if _gives(_surface(next)):
				_break_ice(next)
				_tunnel_mark.clear()
				_show_body()
				_start_swim()
				return
	_tunnel_mark.mound(global_position)
	if randf() < delta * 10.0:
		NelvarPixelBurst.spawn(get_parent(), global_position, snow_color, 2, Vector2(30.0, 80.0))
	var reached := distance < (2.0 if _escape_goal.is_finite() else surface_reach)
	if reached or _state_time <= 0.0:
		if _escape_goal.is_finite():
			global_position = _escape_goal
		_start_surface()


## The bump may go on to the point: firm floor, no water, brink or wall.
func _mound_can(point: Vector2) -> bool:
	if ground != null:
		var kind := _drop_at(point)
		if kind != NelvarGround.NO_DROP or _surface(point) == Surface.WATER:
			return false
		if ground.has_method(&"wall_depth") and float(ground.call(&"wall_depth", point)) > -20.0:
			return false
	var query := PhysicsPointQueryParameters2D.new()
	query.position = point
	query.collision_mask = NelvarObstacle.WORLD_LAYER
	query.collide_with_areas = false
	return get_world_2d().direct_space_state.intersect_point(query, 1).is_empty()


## Out of a dead end: firm floor by the player that they can walk to (phase 1 a little off
## them: it only comes up there).
func _find_escape_goal() -> Vector2:
	if not _player_alive():
		return global_position
	var player_at := _player.global_position
	var reaches: Array[float] = [0.0, 70.0, 130.0, 200.0, 280.0]
	if not _strikes:
		reaches.assign([140.0, 200.0, 270.0, 340.0])
	for reach in reaches:
		for i in 12:
			var at := player_at + Vector2.from_angle(TAU * i / 12.0) * reach
			if not _firm(at) or not _fits_at(at):
				continue
			if ground != null and ground.path_distance(at, true) == INF:
				continue
			return at
	return global_position


func _start_surface() -> void:
	_enter(State.SURFACE, surface_time)
	_tunnel_mark.ring(global_position, 0.0, _strikes)
	_sound(crack_stream, -2.0, 1.15)


func _update_surface() -> void:
	var grown := minf((surface_time - _state_time) / maxf(ring_grow, 0.01), 1.0)
	_tunnel_mark.ring(global_position, grown, _strikes)
	if _state_time <= 0.0:
		_emerge()


## It bursts out: whoever is in the ring is hurt, shards fly along its rays (phase 2).
func _emerge() -> void:
	_tunnel_mark.strike()
	_show_body()
	_sound(emerge_stream, 0.0)
	_quake(6.0, 0.4)
	_snow(global_position, 24, 200.0)
	if _strikes:
		var player := _player as NelvarPlayer
		if player != null and _player_alive() and not player.is_airborne() and not player.is_falling() \
				and player.global_position.distance_to(global_position) < ring_radius + NelvarPlayer.BODY_RADIUS:
			player.take_damage(emerge_damage, global_position)
		for enemy in NelvarEnemy.on_ground(get_tree()):
			if enemy != self and enemy.global_position.distance_to(global_position) < ring_radius + 12.0:
				enemy.take_damage(emerge_enemy_damage, global_position)
				enemy.apply_knockback((enemy.global_position - global_position).normalized() * emerge_push)
		var spikes: NelvarIceSpikes = SPIKES.new()
		spikes.damage = emerge_spike_damage
		spikes.count = emerge_rays
		spikes.speed = 380.0
		spikes.reach = emerge_spike_reach
		spikes.start = ring_radius
		get_parent().add_child(spikes)
		spikes.global_position = (global_position / NelvarHopperMark.TEXEL).round() * NelvarHopperMark.TEXEL
	_enter(State.HALF, half_time)


## Under the floor a push, compression or a blow from every side tears it out: stunned.
func _pull_out() -> void:
	if _state != State.TUNNEL:
		return
	_tunnel_mark.clear()
	_show_body()
	_sound(emerge_stream, -2.0, 1.1)
	_quake(4.0, 0.3)
	_snow(global_position, 16, 160.0)
	_enter(State.STUN, pulled_stun)


func _show_body() -> void:
	_fade_out(rumble_sound, 0.3)
	collision_shape.set_deferred("disabled", false)
	_shape_hurtbox()


# --- the hurtbox, the look, the sound -----------------------------------------------------

## In the wall a circle on the face, under the floor the bump's, else the capsule along it.
func _shape_hurtbox() -> void:
	if _hurt_shape == null:
		return
	if _asleep() or _state == State.WAKE:
		var circle := CircleShape2D.new()
		circle.radius = wall_hurtbox_radius
		_hurt_shape.shape = circle
	elif _state == State.TUNNEL:
		var circle := CircleShape2D.new()
		circle.radius = mound_radius
		_hurt_shape.shape = circle
	else:
		var capsule := CapsuleShape2D.new()
		capsule.radius = hurtbox_radius
		capsule.height = hurtbox_length
		_hurt_shape.shape = capsule
	_place_hurtbox()


func _place_hurtbox() -> void:
	if _hurtbox == null:
		return
	if _asleep() or _state == State.WAKE:
		_hurtbox.rotation = 0.0
		_hurtbox.position = to_local(lair_edge() + lair_face * 10.0) if lair_wall.is_finite() else Vector2.ZERO
		return
	if _state == State.TUNNEL:
		_hurtbox.rotation = 0.0
		_hurtbox.position = Vector2.ZERO
		return
	var step := roundi(_facing / (TAU / DIRECTIONS))
	_hurtbox.rotation = step * TAU / DIRECTIONS + PI * 0.5
	_hurtbox.position = Vector2(0.0, -HURTBOX_LIFT - _height)


func _pose_now() -> int:
	var moving := _vel.length() > 20.0
	var stride := int(_gait * GAIT_FRAMES) % GAIT_FRAMES
	var breath := Pose.STAND + int((_anim_time + _phase_offset) * BREATH_RATE * 4.0) % 4
	match _state:
		State.FROZEN, State.WAKE:
			return Pose.FROZEN
		State.STIR:
			return Pose.STIR
		State.BURST, State.TOSSED:
			return Pose.BURST if _state == State.BURST else Pose.TOSSED
		State.BRACE:
			return Pose.BRACE_0 + int(_anim_time * 8.0) % 2
		State.RAM:
			return Pose.RAM_0 + stride
		State.SKID:
			return Pose.SKID
		State.STUN:
			return Pose.STUN_0 + int(_anim_time * 4.0 + _phase_offset) % 4
		State.CLIMB:
			return Pose.CLIMB_0 + int(_anim_time * 3.0) % 2
		State.SWIM:
			return Pose.SWIM_0 + int(_anim_time * 3.0) % 2
		State.CLIMB_OUT:
			return Pose.CLIMB_1 if _progress() < 0.5 else Pose.STAND
		State.SPIN:
			return Pose.SPIN
		State.REAR:
			return Pose.REAR
		State.SWIPE:
			return Pose.SWIPE_L if _swipe_side < 0 else Pose.SWIPE_R
		State.LOWER:
			if _swipe_pose_left > 0.0:
				return Pose.SWIPE_L if _swipe_side < 0 else Pose.SWIPE_R
			return Pose.LOWER
		State.SHED:
			return Pose.ROAR
		State.DIG:
			return Pose.DIG_0 + int(_anim_time * 9.0) % 2
		State.SURFACE, State.HALF:
			return Pose.HALF
	if _hold_left > 0.0:
		return breath
	if moving and _hold_at(global_position) < 0.5 and rad_to_deg(absf(facing().angle_to(_vel))) > 50.0:
		return Pose.SLIP_0 + int(_anim_time * 6.0) % 2
	if moving:
		return Pose.RUN_0 + stride
	return breath


func _update_look(delta: float) -> void:
	_spring(delta, 110.0, 12.0)
	var stride_rate := minf(_vel.length() / (GAIT_STRIDE * pixel_size), GAIT_MAX_RATE)
	_gait = fmod(_gait + stride_rate * delta, 1.0)
	var pose := _pose_now()
	var way: Array = NelvarFrozenBeastArt.direction_of(_facing, DIRECTIONS)
	var painted: int = way[0]
	var flipped: bool = way[1]
	if pose != _pose or painted != _painted or flipped != _flipped:
		_pose = pose
		_painted = painted
		_flipped = flipped
		body.texture = NelvarFrozenBeastArt.texture(_look, pose, painted)
		for slot in SLABS:
			if _slabs[slot]:
				_slab_sprites[slot].texture = NelvarFrozenBeastArt.slab_texture(_look, pose, painted, slot)
		_eyes.points = NelvarFrozenBeastArt.eye_points(pose, painted)
		for i in _eyes.points.size():
			var at := (_eyes.points[i] - PIVOT) * pixel_size
			_eyes.points[i] = Vector2(-at.x if flipped else at.x, at.y)
		_eyes.queue_redraw()
	body.flip_h = flipped
	for slot in SLABS:
		var sprite := _slab_sprites[slot]
		sprite.visible = _slabs[slot] and phase < 1
		if sprite.visible and sprite.texture == null:
			sprite.texture = NelvarFrozenBeastArt.slab_texture(_look, pose, painted, slot)
		sprite.flip_h = flipped
	var under := _state == State.TUNNEL or _state == State.SURFACE
	visual.visible = not under
	shadow.visible = not under and _state != State.FROZEN and _state != State.STIR and _state != State.WAKE \
		and _state != State.SWIM and _state != State.CLIMB
	var in_ice := _asleep() or _state == State.WAKE
	if in_ice:
		tint.modulate = frozen_tint
	_eyes.visible = in_ice
	if in_ice:
		var glow := 0.35 + 0.1 * sin(_anim_time * 1.3)
		if _state == State.WAKE:
			glow = 0.4 + 0.6 * _progress()
		_eyes.glow = glow
		_eyes.queue_redraw()
	var shake := 0.0
	if _state == State.STUN or _state == State.STIR or _state == State.DIG or _state == State.SPIN or _hold_left > 0.0 \
			or (_state == State.WAKE and _progress() > 0.4):
		shake = 1.0 if int(_anim_time * 22.0) % 2 == 0 else -1.0
	if _state == State.STIR:
		shake *= 1.5
	# The gallop's rise and fall is in its poses.
	visual.position = (Vector2(shake * 0.5, -_height / pixel_size) * pixel_size).round()
	visual.scale = (Vector2.ONE + _pulse) * _appear
	if _state == State.SPIN:
		_facing += delta * 9.0
	shadow.scale = Vector2.ONE * _appear * lerpf(1.0, 0.6, clampf(_height / maxf(toss_height, 1.0), 0.0, 1.0))
	var dazed := _state == State.STUN
	_stars.set(&"shown", dazed)
	_stars.visible = dazed
	_stars.set_process(dazed)
	# Swimming: ripples round it.
	if _state == State.SWIM and randf() < delta * 6.0:
		_dust.emit(global_position + Vector2(randf_range(-50.0, 50.0), randf_range(-10.0, 16.0)),
			Vector2(randf_range(-20.0, 20.0), -10.0), Color(0.75, 0.92, 0.98), randf_range(0.4, 0.7), 1, 10.0)


## Steps: a thud, a furrow in the snow; on ice its claws scrape when it slips.
func _update_steps(delta: float) -> void:
	if _vel.length() < 40.0 or is_airborne():
		return
	match _state:
		State.FIGHT, State.RAM, State.HALT:
			pass
		State.SKID:
			_scrape_left -= delta
			if _scrape_left <= 0.0:
				_scrape_left = 0.18
				if _hold_at(global_position) < 0.5:
					_sound(scrape_stream, -6.0, randf_range(0.9, 1.1))
			if marks != null and marks.has_method(&"stamp_furrow"):
				marks.call(&"stamp_furrow", global_position, 0.0)
			return
		_:
			return
	if _pose == Pose.SLIP_0 or _pose == Pose.SLIP_1:
		_scrape_left -= delta
		if _scrape_left <= 0.0:
			_scrape_left = 0.22
			_sound(scrape_stream, -5.0, randf_range(0.9, 1.1))
			_crumbs(global_position + facing() * 40.0, 2, 70.0)
	_step_left -= delta
	if _step_left > 0.0:
		return
	_step_left = step_gap * (0.6 if _state == State.RAM else 1.0)
	_sound(step_stream, -7.0, randf_range(0.9, 1.05))
	if _player_alive() and _player.global_position.distance_to(global_position) < shake_range:
		_quake(1.5, 0.1)
	if marks != null and marks.has_method(&"stamp_furrow"):
		marks.call(&"stamp_furrow", global_position, 0.0)


## Steam out of its nostrils.
func _breath() -> void:
	var nose := global_position + facing() * 70.0 + Vector2(0.0, -20.0)
	for i in 4:
		_dust.emit(nose + Vector2(randf_range(-6.0, 6.0), randf_range(-4.0, 4.0)),
			facing() * randf_range(30.0, 70.0) + Vector2(randf_range(-10.0, 10.0), -randf_range(10.0, 30.0)),
			steam_color, randf_range(0.5, 0.9), 2, -20.0)


func _sound(stream: AudioStream, volume: float, pitch: float = 1.0) -> void:
	NelvarOneShotSound.play(get_parent(), stream, global_position, volume, pitch, 0.0)


func _snow(at: Vector2, count: int, fling: float) -> void:
	for i in count:
		var way := Vector2.from_angle(randf() * TAU)
		_dust.emit(at + way * randf_range(4.0, 24.0), Vector2(way.x * fling, way.y * fling * 0.5 - fling * 0.4),
			snow_color if i % 3 else crumb_color, randf_range(0.35, 0.7), 1 + i % 2, -90.0)


func _crumbs(at: Vector2, count: int, fling: float) -> void:
	for i in count:
		var way := Vector2.from_angle(randf() * TAU)
		_dust.emit(at + way * randf_range(2.0, 12.0), way * randf_range(fling * 0.5, fling) + Vector2(0.0, -fling * 0.3),
			crumb_color if i % 2 else slab_light, randf_range(0.25, 0.5), 1, -60.0)


func _quake(strength: float, time: float) -> void:
	if _player_alive() and _player.has_method(&"shake_camera"):
		_player.call(&"shake_camera", strength, time)


# --- death -------------------------------------------------------------------------

func _break_off() -> void:
	_cancel_attack()
	_burst_mark.clear()
	_tunnel_mark.clear()
	_fade_out(rumble_sound, 0.3)
	_fade_out(heart_sound, 0.3)
	_hurtbox.set_deferred("monitorable", false)
	_hurtbox.set_deferred("collision_layer", 0)


## It falls on its side, its fur frosts over, a crust of ice closes on it: frozen again, a
## block that stays on the floor.
func _on_death() -> void:
	_vel = Vector2.ZERO
	_height = 0.0
	visual.visible = true
	visual.position = Vector2.ZERO
	_stars.visible = false
	_eyes.visible = false
	set_process(false)
	_quake(6.0, 0.5)
	_snow(global_position, 20, 120.0)
	_show_pose(Pose.DEATH_0)
	var tween := create_tween()
	tween.tween_callback(_show_pose.bind(Pose.DEATH_1)).set_delay(death_duration * 0.15)
	tween.tween_callback(_show_pose.bind(Pose.DEATH_2)).set_delay(death_duration * 0.15)
	tween.tween_property(tint, "modulate", death_tint, death_duration * 0.5)
	tween.parallel().tween_method(_frost_crumbs, 0.0, 1.0, death_duration * 0.5)
	tween.tween_callback(_freeze_over)
	tween.tween_interval(0.2)
	tween.tween_callback(_finish_death)


func _show_pose(pose: int) -> void:
	var way: Array = NelvarFrozenBeastArt.direction_of(_facing, DIRECTIONS)
	_pose = pose
	body.texture = NelvarFrozenBeastArt.texture(_look, pose, way[0])
	body.flip_h = way[1]
	for slot in SLABS:
		_slab_sprites[slot].visible = false


func _frost_crumbs(_t: float) -> void:
	if randf() < 0.3:
		_crumbs(global_position + Vector2(randf_range(-70.0, 70.0), -randf_range(0.0, 60.0)), 1, 30.0)


## The block of ice it leaves: its body frozen in, on the floor till the map ends.
func _freeze_over() -> void:
	_sound(crack_stream, -2.0, 0.8)
	NelvarPixelBurst.spawn(get_parent(), global_position, slab_light, 20, Vector2(40.0, 140.0))
	var parent := get_parent()
	if parent == null:
		return
	var remains := Node2D.new()
	remains.name = "FrozenBeastBlock"
	remains.z_index = -1
	var frozen := Sprite2D.new()
	frozen.texture = body.texture
	frozen.flip_h = body.flip_h
	frozen.scale = body.scale
	frozen.offset = body.offset
	frozen.modulate = death_tint
	remains.add_child(frozen)
	var block := Block.new()
	block.position = Vector2(0.0, -10.0)
	remains.add_child(block)
	parent.add_child(remains)
	remains.global_position = global_position


func _finish_death() -> void:
	if _leave_behind(_dust):
		_dust.release()
	queue_free()
