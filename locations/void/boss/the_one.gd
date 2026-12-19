class_name NelvarTheOne
extends CharacterBody2D
## Единственный — the Only One, the boss of the Void's arena. One body that the
## fight bends out of shape (NelvarTheOneBody), four phases of PHASE_HEALTH each:
## the bar empties, the body breaks into the next phase and the bar fills again.
##
##   I   Единственный — a dash that leads the player, a gravity well around
##                      itself, a rift towards the player.
##   II  Искажение    — two leading dashes, a well that creeps after the player,
##                      three parallel rifts cutting the floor into corridors.
##   III Отторжение   — three dashes whose tears all stay open, dividing the arena;
##                      twin wells circling one point, pulling in turn; a maze of
##                      crossing rifts; the collapse: rotating sectors.
##   IV  Поглощённый  — hardly moves: rings of shards that fly out and return, and
##                      a closing ring of the Void with a single gap. Short and tense.
##
## Principles: every attack is readable (it shows where and when), gets in the way
## of hitting the boss, and can be avoided at plain walking or running speed.
##
## Attacks (NelvarTheOneAttacks) are coroutines guarded by a token: a phase change or
## death bumps it and whatever was running stops at its next wait. Hazards are
## NelvarVoidHazard subclasses (hazards/).

const GameSettingsScript := preload("res://core/game_settings.gd")

signal health_changed(current: float, maximum: float)
signal phase_changed(phase: int)
signal defeated
signal _dash_finished

const DISPLAY_NAME := "Единственный"
const PHASE_TITLES: Array[String] = ["Единственный", "Искажение", "Отторжение", "Поглощённый"]
const PHASE_NUMERALS: Array[String] = ["I", "II", "III", "IV"]
## Health of each phase; the bar shows the current phase only.
const PHASE_HEALTH := 3200.0
const PHASE_COUNT := 4
const MAX_HEALTH := PHASE_HEALTH
const WALK_SPEED := 95.0
const DASH_SPEED := 1150.0
const DASH_REACH := 950.0
const FOOT_RADIUS := 22.0
const CONTACT_RADIUS := 38.0
const DASH_DAMAGE := 22.0
## The aim stops following the player this long before the dash goes.
const AIM_LOCK := 0.26
## How much of the player's motion a dash leads, and for how long at most.
const LEAD := 0.85
const LEAD_TIME := 0.75
const INTRO_TIME := 2.6
const SHIFT_TIME := 1.6
const DEATH_TIME := 2.8
## Where it keeps itself from the player between attacks, and how far from the centre.
const KEEP_DISTANCE := 230.0
const ROAM_RADIUS := 600.0

var max_health := MAX_HEALTH
var health := MAX_HEALTH
var phase := 0
var player: NelvarPlayer
var arena_center := Vector2.ZERO
## The Frostbound's cold (NelvarChill): the share of its walking speed it keeps. It is
## never frozen.
var cold_scale := 1.0
## Where ground hazards go (the world layer: under the actors, over the floor).
var hazard_layer: Node2D
var active := false
var dead := false

var body: NelvarTheOneBody
var _token := 0
var _invulnerable := true
var _walking := false
var _walk_target := Vector2.ZERO
var _dashing := false
var _dash_direction := Vector2.ZERO
var _dash_left := 0.0
var _dash_start := Vector2.ZERO
var _trail_life := 1.9
var _trail_width := 30.0
var _locked_reach := Vector2.ZERO
var _rng := RandomNumberGenerator.new()
var _rng_seeded := false
var _attacks := NelvarTheOneAttacks.new(self, _rng)
var _aim: NelvarVoidAim
var _aim_age := 0.0
var _aim_total := 1.0
var _afterimage_left := 0.0
var _spark_left := 0.0
var _ambience: NelvarVoidAmbience
## Its low presence, heard near it all fight long (NelvarBossSound).
var _presence: AudioStreamPlayer2D
var _presence_level := 0.0
## Where the sounds of its body come from: its chest.
const HEART := Vector2(0.0, -70.0)
## Its presence sinks lower with every phase.
const PRESENCE_PITCH: Array[float] = [1.0, 0.96, 0.92, 0.87]


func _ready() -> void:
	name = "TheOne"
	add_to_group("enemies")
	# Its feet stop at walls (the seal, obelisks); attacks hit the hurtbox instead.
	collision_layer = 0
	collision_mask = 1
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var feet := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = FOOT_RADIUS
	feet.shape = circle
	add_child(feet)
	var hurtbox := NelvarBossHurtbox.new()
	hurtbox.name = "Hurtbox"
	hurtbox.boss = self
	hurtbox.collision_layer = 8
	hurtbox.collision_mask = 0
	hurtbox.monitoring = false
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(56.0, 140.0)
	shape.shape = rect
	shape.position = Vector2(0.0, -74.0)
	hurtbox.add_child(shape)
	add_child(hurtbox)
	body = NelvarTheOneBody.new()
	body.name = "Body"
	add_child(body)
	body.presence = 0.0
	if not _rng_seeded:
		_rng.randomize()


## Its choices from a fixed seed (the arena gives the visit's); random otherwise.
func seed_rng(value: int) -> void:
	_rng.seed = value
	_rng_seeded = true


## Called by the arena once the fight starts: the Only One forms out of the sigil.
func begin(target: NelvarPlayer, center: Vector2, hazards: Node2D) -> void:
	player = target
	arena_center = center
	hazard_layer = hazards
	health_changed.emit(health, max_health)
	_ambience = NelvarVoidAmbience.new()
	_ambience.radius = NelvarVoidData.ARENA_REACH * 0.9
	spawn(_ambience, arena_center, 0.0)
	# A pillar of light out of the sigil, the Void streaming into it, then a body.
	var pillar := NelvarVoidPillar.new()
	pillar.life = INTRO_TIME
	spawn(pillar, global_position, 0.0)
	NelvarBossSound.play(&"boss_intro", hazard_layer, global_position + HEART)
	NelvarVoidFx.glitch(self, 0.4, 0.4)
	body.glitch(INTRO_TIME * 0.6)
	var tween := create_tween()
	tween.tween_property(body, "presence", 1.0, INTRO_TIME).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	await tween.finished
	if dead:
		return
	burst(260.0, 1.1)
	var cracks := NelvarVoidShatter.new()
	cracks.radius = 520.0
	spawn(cracks, global_position, 0.0)
	NelvarVoidFx.flash(self, NelvarVoidFx.PALE, 0.35, 0.5)
	NelvarVoidFx.glitch(self, 0.35, 0.8)
	body.flare(1.5)
	_presence = NelvarBossSound.hold(&"boss_presence", self, HEART)
	_invulnerable = false
	active = true
	_brain(_token)


func take_damage(amount: float, _from: Vector2 = Vector2.INF) -> void:
	if dead or _invulnerable or amount <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	body.flash()
	body.flare(0.25)
	if _spark_left <= 0.0:
		_spark_left = 0.07
		var at := global_position + Vector2(_rng.randf_range(-18.0, 18.0), _rng.randf_range(-130.0, -30.0))
		NelvarVoidFx.burst(hazard_layer if hazard_layer != null else self, at, 7, NelvarVoidFx.PALE, 170.0, 0.3)
	NelvarBossSound.play(&"boss_hit", self, global_position + HEART, 0.0, _rng.randf_range(0.92, 1.08))
	health_changed.emit(health, max_health)
	if health > 0.0:
		return
	if phase >= PHASE_COUNT - 1:
		_die()
	else:
		_shift_phase()


## The wind cannot hold the Only One, nor push it.
func apply_hold(_duration: float) -> void:
	pass


func apply_knockback(_force: Vector2) -> void:
	pass


func phase_title() -> String:
	return "%s · %s" % [PHASE_NUMERALS[phase], PHASE_TITLES[phase]]


# --- Movement and contact ------------------------------------------------------

func _physics_process(delta: float) -> void:
	if dead or player == null:
		return
	body.aim = global_position.direction_to(player.global_position)
	_spark_left -= delta
	_presence_level = move_toward(_presence_level, 1.0, delta * 0.5)
	NelvarBossSound.set_level(_presence, _presence_level)
	if is_instance_valid(_aim):
		_aim_age += delta
		var left := _aim_total - _aim_age
		if left > AIM_LOCK:
			_locked_reach = _dash_target(left)
		elif not _aim.locked:
			_aim.locked = true
			body.flare(0.8)
			NelvarBossSound.play(&"dash_lock", self, global_position + HEART)
		_aim.from = global_position
		_aim.to = global_position + _locked_reach
		_aim.charge = clampf(_aim_age / _aim_total, 0.0, 1.0)
	if _dashing:
		_step_dash(delta)
		return
	velocity = Vector2.ZERO
	if _walking and phase < 3:
		var to_target := _walk_target - global_position
		if to_target.length() > 12.0:
			velocity = to_target.normalized() * WALK_SPEED * (1.35 if phase == 2 else 1.0) * cold_scale
	move_and_slide()
	if _walking:
		body.pose = &"walk" if velocity.length() > 1.0 else &"idle"
	# Walking into it does nothing: only the dash hurts (GDD §2.1).


func _touch(damage: float) -> void:
	if player.is_flight_protected() or player.is_falling():
		return
	if player.global_position.distance_to(global_position) < CONTACT_RADIUS:
		player.take_damage(damage, global_position)


func _start_dash(direction: Vector2, distance: float) -> void:
	_dashing = true
	_dash_direction = direction
	_dash_left = distance
	_dash_start = global_position
	body.pose = &"dash"
	body.flare(1.0)
	_afterimage_left = 0.0
	NelvarVoidFx.shock(self, global_position, 0.3)
	NelvarVoidFx.burst(hazard_layer, global_position + Vector2(0.0, -40.0), 16, NelvarVoidFx.VIOLET, 240.0, 0.4)
	# Rides with the body as it tears across the arena.
	NelvarBossSound.play(&"dash_rush", self, global_position + HEART)


func _step_dash(delta: float) -> void:
	var step := minf(DASH_SPEED * delta, _dash_left)
	var hit := move_and_collide(_dash_direction * step)
	_dash_left -= step
	_touch(DASH_DAMAGE)
	# Afterimages: the body leaves copies of itself as it tears through.
	_afterimage_left -= delta
	if _afterimage_left <= 0.0:
		_afterimage_left = 0.035
		body.afterimage()
	if hit != null or _dash_left <= 0.0:
		_end_dash()


func _end_dash() -> void:
	if not _dashing:
		return
	_dashing = false
	if not dead:
		burst(90.0, 0.35)
	if _dash_start.distance_to(global_position) > 20.0 and not dead:
		var trail := NelvarVoidTrail.new()
		trail.from = _dash_start
		trail.to = global_position
		trail.life = _trail_life
		trail.width = _trail_width
		spawn(trail, Vector2.ZERO, NelvarTheOneAttacks.DAMAGE["trail"])
	_dash_finished.emit()


## A ring of the Void bursting out of the boss (or out of `at`), pushing by `power`.
func burst(radius: float, power: float, at := Vector2.INF) -> void:
	var ring := NelvarVoidBurst.new()
	ring.radius = radius
	ring.power = power
	spawn(ring, global_position if at == Vector2.INF else at, 0.0)


## Puts a hazard on the hazard layer, aimed at the player.
func spawn(hazard: NelvarVoidHazard, at: Vector2, damage: float) -> NelvarVoidHazard:
	hazard.player = player
	hazard.damage = damage
	hazard.position = at
	hazard_layer.add_child(hazard)
	return hazard


## Gone for a moment and back elsewhere; its contours stay behind a little longer.
func blink_to(point: Vector2, token: int) -> bool:
	var out := create_tween()
	out.tween_property(body, "presence", 0.0, 0.22)
	await out.finished
	if token != _token or dead:
		body.presence = 1.0
		return false
	NelvarBossSound.play(&"blink", hazard_layer, global_position + HEART)
	burst(80.0, 0.0)
	global_position = point
	burst(110.0, 0.4)
	var back := create_tween()
	back.tween_property(body, "presence", 1.0, 0.22)
	await back.finished
	return token == _token and not dead


# --- Brain -----------------------------------------------------------------

func _brain(token: int) -> void:
	while token == _token and not dead:
		if not await _between(token):
			return
		await _attacks.run(_attacks.pick(phase), token)


## Between attacks it stalks the player, keeping a little distance; in the last
## phase it only hangs in the centre.
func _between(token: int) -> bool:
	var pauses: Array[Vector2] = [Vector2(1.1, 1.8), Vector2(0.8, 1.4), Vector2(0.5, 1.0), Vector2(0.6, 0.9)]
	var time := _rng.randf_range(pauses[phase].x, pauses[phase].y)
	if phase >= 3:
		body.pose = &"spread"
		return await wait(time, token)
	var away := player.global_position.direction_to(global_position)
	_walk_target = player.global_position + away * KEEP_DISTANCE
	var from_center := _walk_target - arena_center
	if from_center.length() > ROAM_RADIUS:
		_walk_target = arena_center + from_center.normalized() * ROAM_RADIUS
	_walking = true
	# A stale pause (the phase broke meanwhile) leaves the new brain's walk alone.
	if not await wait(time, token):
		return false
	_walking = false
	body.pose = &"idle"
	return true


## False once the token is stale (a new phase, death): the attack must stop.
func wait(seconds: float, token: int) -> bool:
	await _after(seconds)
	return token == _token and not dead


## Fires after `seconds` of the boss's own time. Its own tween, not a SceneTreeTimer: once
## the boss is freed (its death, the map left mid-fight) the coroutines waiting on it never
## resume on the freed instance.
func _after(seconds: float) -> Signal:
	var tween := create_tween()
	tween.tween_interval(maxf(seconds, 0.0))
	return tween.finished


# --- The dash (wind_up(), then dash()) ---------------------------------------

## Fires a dash at the reach locked by the wind-up; its tear lives `life` seconds,
## `width` wide. False once the token is stale (a new phase, death).
func dash(life: float, width: float, token: int) -> bool:
	_trail_width = width
	_trail_life = life
	var reach := _locked_reach
	if reach.length() < 1.0:
		reach = _dash_target(0.0)
	_start_dash(reach.normalized(), reach.length())
	await _dash_finished
	return token == _token and not dead


## The dash as it would go `delay` seconds from now: towards where the player will
## be when it gets there if they keep going (most of the way: LEAD), and on past.
func _dash_target(delay: float) -> Vector2:
	var at := player.global_position
	var motion := player.velocity * LEAD
	var point := at
	for i in 2:
		var time := minf(delay + global_position.distance_to(point) / DASH_SPEED, LEAD_TIME)
		point = at + motion * time
	var to_point := point - global_position
	if to_point.length() < 1.0:
		to_point = global_position.direction_to(at) * 1.0
	return to_point.normalized() * clampf(to_point.length() + 140.0, 260.0, DASH_REACH)


## Crouches, gathers the Void into itself and shows where it is about to go.
func wind_up(time: float, token: int) -> bool:
	body.pose = &"windup"
	body.flare(0.6)
	NelvarVoidFx.burst(hazard_layer, global_position + Vector2(0.0, -70.0), 22, NelvarVoidFx.VIOLET,
		-220.0, minf(time, 0.6), 110.0)
	_aim = NelvarVoidAim.new()
	_aim_age = 0.0
	_aim_total = time
	_locked_reach = _dash_target(time)
	spawn(_aim, Vector2.ZERO, 0.0)
	# The aim sound is 0.75 s long up to the lock; a quicker wind-up plays it faster.
	NelvarBossSound.play(&"dash_aim", self, global_position + HEART, 0.0, clampf(0.75 / time, 0.9, 1.4))
	var alive := await wait(time, token)
	_drop_aim()
	return alive


func _drop_aim() -> void:
	if is_instance_valid(_aim):
		_aim.queue_free()
	_aim = null


# --- Phases and death ----------------------------------------------------------

func _shift_phase() -> void:
	_token += 1
	var token := _token
	active = false
	_invulnerable = true
	_walking = false
	_end_dash()
	_drop_aim()
	body.reach = 1.0
	phase += 1
	body.phase = phase
	body.glitch(SHIFT_TIME)
	body.pose = &"spread"
	phase_changed.emit(phase)
	NelvarBossSound.play(&"phase_shift", hazard_layer, global_position + HEART, 0.0, 1.0 - 0.03 * phase)
	if is_instance_valid(_presence):
		_presence.pitch_scale = PRESENCE_PITCH[phase]
		_presence.set_meta(&"full_db", NelvarBossSound.VOLUME[&"boss_presence"] + 1.5 * phase)
	_presence_level = 0.2
	# The world stutters with it: slow motion, the picture tears, a flash, a wave;
	# the floor cracks open around it and beams of light break out of its body.
	NelvarVoidFx.slow_motion(self, 0.35, 0.55)
	NelvarVoidFx.glitch(self, 0.7, 1.0)
	NelvarVoidFx.flash(self, NelvarVoidFx.PALE, 0.35, 0.45)
	body.flare(2.0)
	burst(300.0, 1.2)
	var heart := global_position + Vector2(0.0, -70.0)
	var rays := NelvarVoidRays.new()
	rays.count = 6 + phase * 2
	rays.life = 1.5
	rays.length = 900.0
	spawn(rays, heart, 0.0)
	var cracks := NelvarVoidShatter.new()
	cracks.radius = 650.0 + phase * 120.0
	cracks.cracks = 12 + phase * 4
	cracks.life = 2.2
	spawn(cracks, global_position, 0.0)
	NelvarVoidFx.burst(hazard_layer, heart, 60, NelvarVoidFx.PALE, -380.0, 0.6, 300.0)
	if is_instance_valid(_ambience):
		_ambience.set_level(phase)
	_echo_burst(token)
	if phase >= 3:
		await blink_to(arena_center, token)
	await _after(SHIFT_TIME)
	if dead or token != _token:
		return
	# Whole again for the next phase (the bar has filled up meanwhile).
	health = max_health
	health_changed.emit(health, max_health)
	_invulnerable = false
	active = true
	_brain(token)


## A second, wider ring a moment after the phase breaks.
func _echo_burst(token: int) -> void:
	await _after(0.45)
	if token == _token and not dead:
		burst(520.0, 0.7)


func _die() -> void:
	dead = true
	# Its death takes ~3 s: no aim, split or reflection must find it meanwhile.
	remove_from_group(&"enemies")
	get_tree().call_group(&"player", &"register_kill")
	_token += 1
	active = false
	_invulnerable = true
	_walking = false
	if _dashing:
		_dashing = false
		_dash_finished.emit()
	_drop_aim()
	for hazard in get_tree().get_nodes_in_group("void_hazards"):
		hazard.queue_free()
	NelvarBossSound.fade_out(_presence, 0.8)
	NelvarBossSound.play(&"death", hazard_layer, global_position + HEART)
	body.pose = &"spread"
	body.glitch(DEATH_TIME)
	body.flare(2.5)
	# Everything slows; the Void it was made of is sucked back into it...
	NelvarVoidFx.slow_motion(self, 0.3, 1.3)
	NelvarVoidFx.glitch(self, 1.3, 0.9)
	var heart := global_position + Vector2(0.0, -70.0)
	NelvarVoidFx.burst(hazard_layer, heart, 70, NelvarVoidFx.PALE, -420.0, 1.0, 340.0)
	var rays := NelvarVoidRays.new()
	rays.count = 14
	rays.life = DEATH_TIME * 1.3
	rays.length = 1600.0
	rays.spin = 0.18
	spawn(rays, heart, 0.0)
	# Light bursting out of it here and there, faster and faster...
	var flashes := 7
	for i in flashes:
		await _after(DEATH_TIME * 0.5 / flashes * (1.0 - i * 0.08))
		var at := heart + Vector2(_rng.randf_range(-28.0, 28.0), _rng.randf_range(-60.0, 60.0))
		burst(50.0 + i * 12.0, 0.25 + i * 0.05, at)
		body.flare((1.0 + i * 0.3) * GameSettingsScript.flash_scale())
	# ...and it comes apart in light.
	NelvarVoidFx.flash(self, NelvarVoidFx.PALE, 0.7, 1.2)
	burst(520.0, 1.5)
	burst(220.0, 0.0, heart)
	var cracks := NelvarVoidShatter.new()
	cracks.radius = 1050.0
	cracks.cracks = 26
	cracks.life = 3.0
	cracks.grow_time = 0.5
	spawn(cracks, global_position, 0.0)
	NelvarVoidFx.burst(hazard_layer, heart, 90, NelvarVoidFx.PALE, 700.0, 1.2)
	NelvarVoidFx.burst(hazard_layer, heart, 40, NelvarVoidFx.DARK, 420.0, 1.4, 0.0, false)
	var tween := create_tween()
	tween.tween_property(body, "presence", 0.0, DEATH_TIME * 0.5).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	await tween.finished
	defeated.emit()
	queue_free()
