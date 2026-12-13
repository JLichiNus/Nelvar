class_name NelvarWhistler
extends NelvarEnemy
## Свистун: a hollow sack of dry reed (straw-coloured, so it stands out from
## the green islands) rooted in the ground, with a tube for a mouth
## that turns after the player. It hardly moves. It draws air in — swells,
## quivers, the air streams into the tube and it whistles higher and higher:
## that is the warning — and blows slow soap bubbles: a fan of 3–5, or now and
## then a trill of three one after another, each aimed anew.
##
## The LMB shot bursts a bubble, the RMB wave sends it back (whistler_bubble),
## R compression breaks off the breath. Touching it hurts only a little.
##
## On a late map (is_late()) about one breath in three (ring_*) is a ring: a longer
## breath that swells the sack far more than a fan's, then ring_count slower bubbles
## out every way with gaps to stand in between. Never two rings in a row.

const BUBBLE_SCENE := preload("res://enemies/whistler/whistler_bubble.tscn")
const TRAIL_SCRIPT := preload("res://fx/wind_projectile_trail.gd")
const DIRECTIONS := 16
## The art canvas, in texels; the sack's centre is the node origin.
const CANVAS := Vector2i(31, 37)
const SACK_CENTER := Vector2(15.5, 22.5)
## The tube's mouth this far from its base (NelvarWhistlerArt), in texels.
const NOZZLE_LENGTH := 10.0
## Feet (and shadow) below the origin, world units.
const FEET := 16.0
## Height of the mouth above the ground: bubbles float at it.
const MOUTH_HEIGHT := 19.0

enum State { IDLE, INHALE, BLOW, RECOVER }
enum Pattern { FAN, TRILL, RING }
enum Eyes { LEFT, CENTER, RIGHT, CLOSED }

@export_category("Attack")
## The player must be this close (from the feet) for it to start a breath.
@export var aggro_range: float = 640.0
@export var first_delay := Vector2(1.2, 2.2)
@export var recover_time := Vector2(1.7, 2.6)
@export var inhale_duration: float = 0.9
## The tube stops following the player this long before the blow.
@export var aim_lock_time: float = 0.25
@export var turn_speed: float = 4.0
@export var fan_count_min: int = 3
@export var fan_count_max: int = 5
@export var fan_spread_degrees: float = 44.0
@export_range(0.0, 1.0) var trill_chance: float = 0.3
@export var trill_count: int = 3
@export var trill_interval: float = 0.17
@export var bubble_speed: float = 170.0
@export var trill_bubble_speed: float = 215.0
@export var bubble_damage: float = 10.0

@export_category("Ring (late maps)")
## On a late map: the chance a breath is a ring (never after a ring).
@export_range(0.0, 1.0) var ring_chance: float = 0.33
@export var ring_count: int = 8
@export var ring_bubble_speed: float = 140.0
## A ring's breath: longer than a fan's…
@export var ring_inhale_duration: float = 1.3
## …and the sack swells this many times as much.
@export var ring_swell_depth: float = 1.7

@export_category("Visual")
## The art (NelvarWhistlerArt) is painted in these.
@export_range(1, 8, 1) var pixel_size: int = 3
@export var outline_color := Color("4a2c1e")
@export var shade_color := Color("a8693a")
@export var base_color := Color("d59f58")
@export var light_color := Color("efcd86")
@export var highlight_color := Color("fff4d8")
@export var eye_color := Color("2a1a14")
@export var reed_color := Color("6f9e5e")
@export var reed_outline := Color("2c4a33")
@export var cattail_color := Color("a2794e")
@export var leaf_color := Color("5f9a5a")
@export var leaf_light := Color("8cc274")
@export var mouth_rim := Color("e46fa8")
@export var mouth_rim_light := Color("f7b3d2")
@export var mouth_hole := Color("3a1f3a")
@export var shadow_color := Color(0.0, 0.0, 0.0, 0.35)
## Swell at the end of a breath (x, y).
@export var inhale_swell := Vector2(0.22, 0.3)
@export var inhale_brightness: float = 1.15

@export_category("Sound")
@export var inhale_stream: AudioStream
@export var blow_stream: AudioStream
@export var toot_stream: AudioStream


var _state := State.IDLE
var _pattern := Pattern.FAN
## How long the breath going on lasts (a ring's is longer).
var _inhale_length := 0.9
var _state_time := 0.0
var _shots_left := 0
var _shot_time := 0.0
var _aim_angle := PI * 0.5
var _nozzle_index := -1
var _nozzle_in_front := true
var _eyes := Eyes.CENTER
var _swell := 0.0
var _breath_phase := 0.0
var _quiver := Vector2.ZERO
var _quiver_time := 0.0
var _air_carry := 0.0
var _air: NelvarWindProjectileTrail
var _idle_target := 0.0

@onready var shadow_sprite: Sprite2D = $Shadow/Sprite
@onready var body: Sprite2D = $Visual/Body
@onready var nozzle: Sprite2D = $Visual/Nozzle
@onready var inhale_sound: AudioStreamPlayer2D = $InhaleSound


func _ready() -> void:
	super()
	_breath_phase = randf() * TAU
	_next_blink = randf_range(1.5, 4.0)
	var texel_scale := Vector2.ONE * pixel_size
	# Canvas centre vs. sack centre: the sprites sit so the sack is at the origin.
	var offset := Vector2(CANVAS) * 0.5 - SACK_CENTER
	for sprite in [body, nozzle]:
		sprite.scale = texel_scale
		sprite.offset = offset
		sprite.position = Vector2(0.0, -FEET)
	visual.position = Vector2(0.0, FEET)
	shadow.position = Vector2(0.0, FEET)
	shadow_sprite.texture = NelvarWhistlerArt.shadow(self)
	shadow_sprite.scale = texel_scale
	inhale_sound.stream = inhale_stream
	_air = TRAIL_SCRIPT.new()
	_air.lifetime = Vector2(0.28, 0.4)
	_air.curl_radius = 2.2
	add_child(_air)
	_seek_player()
	if _player != null:
		_aim_angle = (_player.global_position - _feet()).angle()
	_set_nozzle(_aim_angle)
	_set_eyes(Eyes.CENTER)
	_enter(State.RECOVER, randf_range(first_delay.x, first_delay.y))


func _physics_process(delta: float) -> void:
	if is_dead():
		return
	_seek_player()

	if _hold_left > 0.0:
		_update_hold(delta)
	else:
		_state_time -= delta
		match _state:
			State.IDLE:
				_update_idle(delta)
			State.INHALE:
				_update_inhale(delta)
			State.BLOW:
				_update_blow(delta)
			State.RECOVER:
				_update_recover(delta)

	velocity = _knockback_velocity
	move_and_slide()
	for i in get_slide_collision_count():
		var normal := get_slide_collision(i).get_normal()
		if _knockback_velocity.dot(normal) < 0.0:
			_knockback_velocity = _knockback_velocity.bounce(normal) * 0.5
	_settle_knockback(delta)


func _process(delta: float) -> void:
	if is_dead():
		return
	_update_blink(delta)
	_update_body(delta)


# --- what attacks do to it (NelvarEnemy; rooted: knockback_scale in the scene) --

func _on_hurt() -> void:
	_kick(Vector2(0.1, -0.1))


func _on_knockback() -> void:
	_kick(Vector2(-0.08, 0.08))


# R compression: held and squeezed, the breath it was drawing is lost.
func _on_hold() -> void:
	if _state == State.INHALE or _state == State.BLOW:
		_fade_out(inhale_sound, 0.12)
		_enter(State.RECOVER, randf_range(recover_time.x, recover_time.y) * 0.6)


# --- states -------------------------------------------------------------------

func _enter(state: State, time: float = 0.0) -> void:
	_state = state
	_state_time = time


func _update_idle(delta: float) -> void:
	# Out of range: it looks about slowly, and starts a breath when the player
	# comes close enough.
	if _player_in_range():
		_turn_toward_player(delta, 0.5)
		_start_inhale()
	elif _state_time <= 0.0:
		_state_time = randf_range(1.5, 3.0)
		_idle_target = _aim_angle + randf_range(-1.2, 1.2)
	else:
		_aim_angle = rotate_toward(_aim_angle, _idle_target, turn_speed * 0.2 * delta)
		_set_nozzle(_aim_angle)


func _update_recover(delta: float) -> void:
	if _player_in_range():
		_turn_toward_player(delta, 0.7)
	_swell = move_toward(_swell, 0.0, delta * 3.0)
	if _state_time > 0.0:
		return
	if _player_in_range():
		_start_inhale()
	else:
		_enter(State.IDLE)


func _start_inhale() -> void:
	if is_late() and _pattern != Pattern.RING and randf() < ring_chance:
		_pattern = Pattern.RING
	else:
		_pattern = Pattern.TRILL if randf() < trill_chance else Pattern.FAN
	_inhale_length = ring_inhale_duration if _pattern == Pattern.RING else inhale_duration
	_enter(State.INHALE, _inhale_length)
	_air_carry = 0.0
	if inhale_sound.stream != null:
		inhale_sound.volume_db = 0.0
		inhale_sound.play()


func _update_inhale(delta: float) -> void:
	var progress := 1.0 - clampf(_state_time / maxf(_inhale_length, 0.01), 0.0, 1.0)
	if _state_time > aim_lock_time:
		_turn_toward_player(delta, 1.0)
	# A trill swells less: the breath is spent on three small blows; a ring far more.
	var depth := 1.0
	if _pattern == Pattern.TRILL:
		depth = 0.75
	elif _pattern == Pattern.RING:
		depth = ring_swell_depth
	_swell = depth * progress * progress * (3.0 - 2.0 * progress)
	_emit_inhale_air(delta, progress)
	if _state_time <= 0.0:
		_start_blow()


func _start_blow() -> void:
	_enter(State.BLOW)
	if _pattern == Pattern.FAN:
		var count := randi_range(fan_count_min, maxi(fan_count_min, fan_count_max))
		var spread := deg_to_rad(fan_spread_degrees)
		for i in count:
			var t := 0.5 if count == 1 else float(i) / (count - 1)
			_shoot(_aim_angle + lerpf(-spread * 0.5, spread * 0.5, t), bubble_speed)
		NelvarOneShotSound.play(get_parent(), blow_stream, _mouth_position(), -2.0, 1.0, 0.0)
		_release_breath(1.0, 12)
		_state_time = 0.3
	elif _pattern == Pattern.RING:
		# Every way round, the first straight at the player.
		for i in ring_count:
			_shoot(_aim_angle + TAU * i / maxi(ring_count, 1), ring_bubble_speed)
		NelvarOneShotSound.play(get_parent(), blow_stream, _mouth_position(), 0.0, 0.85, 0.0)
		_release_breath(1.0, 18)
		_state_time = 0.35
	else:
		_shots_left = trill_count
		_shot_time = 0.0
		_state_time = trill_count * trill_interval + 0.15


func _update_blow(delta: float) -> void:
	if _pattern == Pattern.TRILL:
		# Each blow of a trill aims anew, a little slower than it turns at rest.
		_turn_toward_player(delta, 0.6)
		_shot_time -= delta
		if _shots_left > 0 and _shot_time <= 0.0:
			_shots_left -= 1
			_shot_time = trill_interval
			_shoot(_aim_angle, trill_bubble_speed)
			NelvarOneShotSound.play(get_parent(), toot_stream, _mouth_position(), -3.0, 1.0, 0.0)
			_release_breath(0.3 if _shots_left > 0 else 1.0, 5)
	if _state_time <= 0.0:
		_enter(State.RECOVER, randf_range(recover_time.x, recover_time.y))


func _update_hold(delta: float) -> void:
	_swell = move_toward(_swell, 0.0, delta * 4.0)
	if _count_hold(delta):
		_kick(Vector2(-0.12, 0.15))


func _player_in_range() -> bool:
	if not _player_alive():
		return false
	return _feet().distance_to(_player.global_position) <= aggro_range


func _turn_toward_player(delta: float, speed_scale: float) -> void:
	if not is_instance_valid(_player):
		return
	var target := (_player.global_position - _feet()).angle()
	_aim_angle = rotate_toward(_aim_angle, target, turn_speed * speed_scale * delta)
	_set_nozzle(_aim_angle)


# --- bubbles and air ----------------------------------------------------------

func _shoot(angle: float, speed: float) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var direction := Vector2.from_angle(angle)
	var bubble := BUBBLE_SCENE.instantiate() as NelvarWhistlerBubble
	bubble.speed = speed * pace
	bubble.damage = bubble_damage * damage_scale
	bubble.float_height = MOUTH_HEIGHT
	parent.add_child(bubble)
	bubble.launch(_feet() + direction * NOZZLE_LENGTH * pixel_size, direction)


# Where the mouth is drawn, in world coordinates.
func _mouth_position() -> Vector2:
	var direction := Vector2.from_angle(_aim_angle)
	return _feet() + direction * NOZZLE_LENGTH * pixel_size + Vector2(0.0, -MOUTH_HEIGHT)


func _feet() -> Vector2:
	return global_position + Vector2(0.0, FEET)


# Air streams into the tube from in front of it, more and more as the breath
# deepens; it starts farther out, so it is seen converging on the mouth.
func _emit_inhale_air(delta: float, progress: float) -> void:
	_air_carry += delta * lerpf(18.0, 60.0, progress)
	var mouth := _mouth_position()
	while _air_carry >= 1.0:
		_air_carry -= 1.0
		var angle := _aim_angle + randf_range(-1.0, 1.0)
		var at := mouth + Vector2.from_angle(angle) * randf_range(36.0, 64.0)
		_air.emit_puff(at, (mouth - at) * 4.5, (mouth - at).normalized())
	if progress > 0.6:
		# Strain: the sack quivers by whole texels.
		_quiver_time -= delta
		if _quiver_time <= 0.0:
			_quiver_time = 0.05
			_quiver = Vector2(randi_range(-1, 1), randi_range(-1, 0)) * pixel_size


# The blow: the swell collapses with a springy squash and air bursts out of the
# tube; `amount` 1.0 is a whole breath, less is one note of a trill.
func _release_breath(amount: float, puffs: int) -> void:
	_swell *= 1.0 - amount
	_quiver = Vector2.ZERO
	_kick(Vector2(-0.18, -0.24) * amount + Vector2(0.06, -0.04))
	var mouth := _mouth_position()
	var forward := Vector2.from_angle(_aim_angle)
	for _i in puffs:
		var side := forward.orthogonal() * randf_range(-70.0, 70.0)
		_air.emit_puff(mouth, forward * randf_range(90.0, 210.0) + side, forward)


# --- look -----------------------------------------------------------------------

func _update_body(delta: float) -> void:
	# A springy pulse on top of a slow breath, the swell of a deep breath and the
	# squeeze of compression.
	_spring(delta, 170.0, 11.0)
	_breath_phase += delta * TAU * 0.55
	var breath := Vector2(1.0 - 0.02 * sin(_breath_phase), 1.0 + 0.035 * sin(_breath_phase))
	var swell := Vector2.ONE + inhale_swell * _swell
	if _hold_left > 0.0:
		swell *= Vector2(0.84, 0.9)
	visual.scale = breath * swell * (Vector2.ONE + _pulse) * _appear
	shadow.scale = Vector2.ONE * (1.0 + 0.2 * _swell) * _appear
	if _state != State.INHALE and _hold_left <= 0.0:
		_quiver = Vector2.ZERO
	elif _hold_left > 0.0:
		_quiver_time -= delta
		if _quiver_time <= 0.0:
			_quiver_time = 0.04
			_quiver = Vector2(randi_range(-1, 1), 0) * pixel_size
	visual.position = Vector2(0.0, FEET) + _quiver
	var bright := lerpf(1.0, inhale_brightness, _swell)
	body.self_modulate = Color(bright, bright, bright)


func _update_blink(delta: float) -> void:
	var straining := _state == State.INHALE and _state_time < aim_lock_time
	if _blinking(delta, 0.12) or straining or _hold_left > 0.0:
		_set_eyes(Eyes.CLOSED)
		return
	var x := cos(_aim_angle)
	_set_eyes(Eyes.RIGHT if x > 0.38 else (Eyes.LEFT if x < -0.38 else Eyes.CENTER))


func _set_eyes(eyes: Eyes) -> void:
	if eyes == _eyes and body.texture != null:
		return
	_eyes = eyes
	body.texture = NelvarWhistlerArt.body(self, eyes)


func _set_nozzle(angle: float) -> void:
	var index := posmod(roundi(angle / TAU * DIRECTIONS), DIRECTIONS)
	if index == _nozzle_index:
		return
	_nozzle_index = index
	nozzle.texture = NelvarWhistlerArt.nozzle(self, index)
	# Pointing away from the viewer the tube is behind the sack.
	var in_front := Vector2.from_angle(index * TAU / DIRECTIONS).y > -0.2
	if in_front != _nozzle_in_front:
		_nozzle_in_front = in_front
		visual.move_child(nozzle, -1 if in_front else 0)


func _break_off() -> void:
	_fade_out(inhale_sound, 0.12)


# The sack deflates with a wheeze — flattening, air escaping from the tube —
# and fades.
func _on_death() -> void:
	_set_eyes(Eyes.CLOSED)
	var start_scale := visual.scale
	var tween := create_tween()
	tween.tween_method(_deflate.bind(start_scale), 0.0, 1.0, death_duration)
	tween.tween_callback(_finish_death)


func _deflate(t: float, start_scale: Vector2) -> void:
	var flat := Vector2(lerpf(start_scale.x, 1.3, t), lerpf(start_scale.y, 0.3, t * t))
	visual.scale = flat
	var shake := float(randi_range(-1, 1) * pixel_size) if t < 0.7 else 0.0
	visual.position = Vector2(shake, FEET)
	visual.modulate.a = 1.0 - smoothstep(0.65, 1.0, t)
	shadow.modulate.a = visual.modulate.a
	if t < 0.75 and randf() < 0.7:
		var mouth := _mouth_position()
		var out := Vector2.from_angle(_aim_angle + randf_range(-0.8, 0.8))
		_air.emit_puff(mouth, out * randf_range(60.0, 160.0), out)


func _finish_death() -> void:
	# The air already let out drifts on after the body is gone.
	if _leave_behind(_air):
		_air.release(_mouth_position(), Vector2.UP, 6)
	queue_free()
