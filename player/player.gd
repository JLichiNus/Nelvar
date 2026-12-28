class_name NelvarPlayer
extends CharacterBody2D
## The Wanderer the player controls: movement, health, damage, levels, mutations, falls
## and throws — what every Wanderer shares (GDD §2) — and the Air Wanderer's own kit.
##
## Элементаль ветра «Вихрь»: торс с парящими кулаками, вместо ног — смерч.
## Начало координат — точка на земле под смерчем: по ней идут Y-сортировка
## с деревьями и коллизия с миром. Прицел и атаки считаются от уровня
## кулаков (AimPivot).
##
## Another Wanderer is a script extending this one with a scene of its own
## (NelvarWanderers): it overrides the kit — _ready_abilities(), _use_abilities(),
## _update_sounds(), _ability_stat_bases(), kit_stats(), abilities(), ability_cooldown_left(),
## is_ability_active(), reset_cooldowns() — and its scene has no Attacks, Sounds or
## flight timers (those fields stay null).

const GameSettingsScript := preload("res://core/game_settings.gd")


signal health_changed(current: float, maximum: float)
signal died
## Health was lost; `from` is the world point of the source, INF when unknown.
signal damaged(amount: float, from: Vector2)
## Level or kills toward the next one changed.
signal level_changed(level: int, kills: int, kills_needed: int)
## An enemy died to the player (feeds the adaptation meter).
signal enemy_killed

enum SpeedBoostState { READY, ACTIVE, COOLDOWN }

# Радиус круга-«следа» под ногами; на него опираются проверки мира и спавн.
const BODY_RADIUS := 14.0
# Номер слоя мелких валунов (NelvarObstacle.LOW_OBSTACLE_LAYER) для set_collision_mask_value.
const LOW_OBSTACLE_LAYER_NUMBER := 6
## The body fades into this violet dark when it falls into the abyss (fall_into_abyss()).
const ABYSS_TINT := Color(0.45, 0.25, 0.85, 0.0)
## "Low health" for mutations that wake up near death: below this share.
const LOW_HEALTH_SHARE := 0.3
## Standing still for mutations: slower than this counts as not moving.
const STILL_SPEED := 12.0
## The camera's zoom with the console's free zoom (/zoom): far past any map, deep into a pixel.
const FREE_ZOOM_RANGE := Vector2(0.01, 100.0)
## After a shove the player stands firm this long: shoves do not add up (the enemies'
## rule 5), a new one in this time does nothing.
const SHOVE_GUARD := 1.0
## On slippery ground (traction under 1) a shove carries the player longer: its time is
## divided by the traction, up to this many times (the push is the same, so the slide is
## longer). Every pusher gets it; on ordinary ground nothing changes.
const SHOVE_ICE_STRETCH := 2.5
## A carrier that is gone (the map changed under it) drops the player by itself: this
## much damage from GRAB_LOOSE_HEIGHT up (less from lower, never under GRAB_LOOSE_MIN),
## over GRAB_LOOSE_FALL seconds.
const GRAB_LOOSE_DAMAGE := 12.0
const GRAB_LOOSE_HEIGHT := 56.0
const GRAB_LOOSE_MIN := 3.0
const GRAB_LOOSE_FALL := 0.25
## Armor (percent of a hit shrugged off) stops here, however mutations add up.
const MAX_ARMOR := 80.0
## Stats this script reads for every Wanderer: a mutation of them fits anyone. A kit's
## own stats are kit_stats().
const COMMON_STATS: Array[StringName] = [
	&"move_speed", &"acceleration", &"max_health", &"damage", &"damage_taken",
	&"invulnerability", &"armor", &"regen", &"kill_heal", &"adaptation_gain",
	&"still_armor", &"moving_vulnerability", &"low_health_damage", &"low_health_speed",
	&"blood_price", &"forsake",
]
## Air's kit reads these (its attacks and flight).
const AIR_STATS: Array[StringName] = [
	&"primary_cooldown", &"primary_spread", &"primary_damage", &"primary_projectiles",
	&"projectile_speed", &"projectile_pierce",
	&"wave_cooldown", &"wave_damage", &"wave_range", &"wave_size",
	&"compression_cooldown", &"compression_damage", &"compression_range",
	&"flight_duration", &"flight_cooldown", &"flight_speed", &"flight_unprotected",
	&"air_damage", &"ground_damage",
]

@export_category("Movement")
@export var speed: float = 300.0
# Элементаль скользит: разгоняется и тормозит не мгновенно, но быстро.
@export var acceleration: float = 2400.0
@export var deceleration: float = 2000.0
@export var run_speed_multiplier: float = 1.5
@export var speed_boost_multiplier: float = 1.5
@export var speed_boost_duration: float = 3.0
## Counted from landing, after the flight itself.
@export var speed_boost_cooldown: float = 7.0
@export var flight_height: float = 14.0
@export var flight_lift_duration: float = 0.12
## Share of the usual steering left while thrown through the air (launch()).
@export var launch_control: float = 0.35
## In a wind current (ride()): the share of their own speed they move across it, the share of
## its speed they add or take away along it, how high the body hangs, and the share of the
## speed kept when it sets them down.
@export var ride_across: float = 0.5
@export var ride_along: float = 0.25
@export var ride_lift: float = 3.0
@export var ride_keep: float = 0.5

## Slippery ground does not make it slide (the Frostbound, GDD §2.5.1): it ignores traction.
@export var sure_footed: bool = false

@export_category("Damage")
## Base damage at level 1; every level adds base_damage_per_level. Attacks deal
## a percentage of it (RoR2-style; the percentages are on the Attacks node).
@export var base_damage_start: float = 5.0
@export var base_damage_per_level: float = 1.0
## Kills from level 1 to 2; every next level needs level_kills_growth times more
## (rounded up): 20, 30, 45, 68, 102...
@export var first_level_kills: int = 20
@export var level_kills_growth: float = 1.5

@export_category("Health")
## Before mutations; the current maximum is get_max_health().
@export var max_health: float = 100.0:
	set(value):
		max_health = value
		if stats != null:
			stats.set_base(&"max_health", value)
@export var invulnerability_duration: float = 1.0
## Percent of every hit it shrugs off (the Soul Devourer has 20); mutations change it, but
## it never goes past MAX_ARMOR — no Wanderer becomes untouchable.
@export var armor: float = 0.0
## A fall (the abyss, water, lava: NelvarFallGuard) costs health. Air's passive Невесомость
## (GDD §2.2.3) turns it off in player.tscn.
@export var falls_hurt: bool = true

@export_category("Camera")
## Zoom out at most 2x from the starting camera zoom (1.15).
@export var zoom_min: float = 0.575
@export var zoom_max: float = 1.6

## The exports above (and the Attacks node's cooldowns) are the base values;
## mutations change them through stats (see NelvarStats), and the code reads
## the current values from it.
var stats := NelvarStats.new()
## Console (/god): nothing can hurt the player.
var god_mode := false
## The Rejection carries the player away (GameFlow.reject()): nothing hurts them any more.
var rejected := false
## A scene has the Wanderer (the ending, NelvarVoidEnding): no key moves or arms it, nothing
## hurts it, and whoever holds it moves it; its body still breathes and turns.
var held := false
## Console (/cooldowns off): abilities are ready again right after use.
var no_cooldowns := false
## Console (/zoom): the wheel zooms with no limits but FREE_ZOOM_RANGE (only to keep the
## camera sane); off again, the zoom comes back between zoom_min and zoom_max.
var free_zoom := false:
	set(value):
		free_zoom = value
		if not free_zoom and camera != null and not held:
			camera.zoom = Vector2.ONE * clampf(camera.zoom.x, zoom_min, zoom_max)
var aim_direction := Vector2.RIGHT
## Grip on the ground: 1 — ordinary ground, less — slippery (the ice maps' lakes).
## The map sets it every physics frame; it scales how fast the player speeds up and
## slows down.
var traction := 1.0
## Physics layers that block the player's sight (the ice cave's walls): the wind wave and
## the compression only reach enemies the player can see. 0 (every other map): no check.
## The location sets it on its own player.
var sight_mask := 0
## Shared modifiers: a multiplier of the movement speed, and of the rate of attacks
## (cooldowns, animations, projectiles). move_scale is the result of slow_down() calls:
## the strongest slow of the last physics frame, 1 with none.
var move_scale := 1.0
var attack_rate := 1.0
## The strongest slow asked since this player's last physics step (slow_down()).
var _slow_asked := 1.0
## A Wanderer's own abilities slow it down (the Soul Devourer winding up Exodus).
var ability_speed_scale := 1.0
var _speed_boost_state := SpeedBoostState.READY
# Ctrl переключает бег/ходьбу (или бег, пока Ctrl зажат: GameSettings.run_mode); любая
# атака или остановка сбрасывает бег.
var _is_running := false
# Удержание: атака оборвала бег, и он вернётся только после нового нажатия Ctrl.
var _run_cut := false
## The run this player belongs to (attach(), before _ready): health, level and mutations
## live there and carry to the next location. A player nobody attached has its own.
var run := NelvarRunState.new()
var health: float:
	get:
		return run.player.health
	set(value):
		run.player.health = value
var level: int:
	get:
		return run.player.level
	set(value):
		run.player.level = value
## Kills since the last level-up.
var level_kills: int:
	get:
		return run.player.level_kills
	set(value):
		run.player.level_kills = value
var _invulnerability_left := 0.0
## Shares of kills not yet making a whole one (register_kill).
var _kill_shares := 0.0
## False while register_kill() counts kills that do not grow the Rejection (enemy_killed
## is emitted then: NelvarRejection reads it).
var kills_count_rejection := true
## The camera's shake (shake_camera()): its strength now, and the time it has left of its
## whole time.
var _quake := 0.0
var _quake_left := 0.0
var _quake_time := 0.0
var _is_dead := false
# Полёт кончился, но под смерчем мелкий камень: приземлимся, когда он останется позади.
var _landing_pending := false
# Пустота: тело проваливается в пропасть, управление отключено.
var _is_falling := false
## Above the map's own level (the islands' upper island, GDD §3.9): nothing of the level below
## reaches them (no damage, no shove, no grab). The map sets it.
var aloft := false
# Бросок (гейзер вулкана): тело летит по дуге, управление ослаблено.
var _launch_time := 0.0
var _launch_duration := 0.0
var _launch_push := Vector2.ZERO
var _launch_height := 0.0
# Ветер (поток островов, ride()): несёт, пока карта просит об этом каждый шаг.
var _ride_flow := Vector2.ZERO
var _ride_asked := false
var _riding := false
var _ride_time := 0.0
# Толчок (shove()): добавка к скорости, которая гаснет к концу толчка.
var _shove_push := Vector2.ZERO
var _shove_time := 0.0
var _shove_duration := 0.0
var _shove_guard_left := 0.0
# В когтях (grab()): кто держит, на какой высоте тело; падение после release().
var _grabbed := false
var _carrier: Node2D
var _grab_height := 0.0
var _dropping := false
var _drop_time := 0.0
var _drop_duration := 0.0
var _drop_from := 0.0
var _drop_damage := 0.0
# На языке (tether()): кто тянет и с какой скоростью сейчас (drag()).
var _tethered := false
var _holder: Node2D
var _drag_velocity := Vector2.ZERO
## Where the AimPivot rests (grab() lifts it with the body, so shots leave from it).
var _aim_rest_y := 0.0
var _max_health_now := 0.0
# Health shown by the bar, so regeneration does not spam health_changed.
var _shown_health := 0
# Кровавая цена: each ability's cooldown on the last frame, to see one start.
var _cooldowns_seen := {}

@onready var aim_pivot: Node2D = $AimPivot
@onready var projectile_spawn: Marker2D = get_node_or_null(^"AimPivot/ProjectileSpawn")
## Air's flight; null on another Wanderer.
@onready var boost_duration_timer: Timer = get_node_or_null(^"BoostDuration")
@onready var boost_cooldown_timer: Timer = get_node_or_null(^"BoostCooldown")
## The body: animations, the hover, lift-off, landing, fall and death.
@onready var body_visual: NelvarWandererBody = $Body
@onready var hurtbox: Area2D = $Hurtbox
@onready var camera: Camera2D = $Camera2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
## Air's LMB shot, RMB wave and R compression; null on another Wanderer.
@onready var attacks: NelvarPlayerAttacks = get_node_or_null(^"Attacks")
## Air's sounds; null on another Wanderer.
@onready var sounds: NelvarPlayerSounds = get_node_or_null(^"Sounds")


## The run this player belongs to (its map, before the player enters the tree).
func attach(state: NelvarRunState) -> void:
	assert(not is_node_ready(), "A player takes its run before it is ready")
	run = state


## A map made ahead becomes the one played (NelvarLocation.awaken()): its player, ready
## on a run of its own, takes the run — its mutations, level and health (full when the run
## asks for it, health < 0) — and can be found again.
func take_run(state: NelvarRunState) -> void:
	run = state
	var director := get_node_or_null(^"Mutations") as NelvarMutationDirector
	if director != null:
		director.attach(run.mutations)
	_max_health_now = get_max_health()
	if health < 0.0:
		health = _max_health_now
	health = minf(health, _max_health_now)
	_emit_health()
	level_changed.emit(level, level_kills, kills_to_next_level())
	add_to_group(&"player")


func _ready() -> void:
	_init_stats()
	# The run's mutations go back onto the stats before health is read off them.
	var director := get_node_or_null(^"Mutations") as NelvarMutationDirector
	if director != null:
		director.attach(run.mutations)
	_max_health_now = get_max_health()
	if health < 0.0:
		health = _max_health_now
	health = minf(health, _max_health_now)
	stats.changed.connect(_on_stats_changed)
	# Enemies report kills to this group (register_kill).
	add_to_group(&"player")
	(collision_shape.shape as CircleShape2D).radius = BODY_RADIUS
	_aim_rest_y = aim_pivot.position.y
	_ready_abilities()


## Air's kit gets ready: the flight's timers.
func _ready_abilities() -> void:
	boost_duration_timer.timeout.connect(_on_boost_duration_timeout)
	boost_cooldown_timer.timeout.connect(_on_boost_cooldown_timeout)


func _process(delta: float) -> void:
	_update_sounds(delta)
	_update_quake(delta)
	if _is_dead or _is_falling:
		_watch_cooldowns()
		return
	body_visual.hover(delta)
	if held:
		_watch_cooldowns()
		return
	_update_aim()
	_update_run_key()
	_use_abilities(delta)
	_pay_blood_price()


## Alt+LMB in a modified run (GameMode): the player is put where the click landed, and this
## press of the button does not attack.
func _unhandled_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT \
			or not click.alt_pressed or held:
		return
	var mode := get_node_or_null(^"/root/GameMode")
	if mode == null or not mode.modified:
		return
	teleport(get_canvas_transform().affine_inverse() * click.position)
	# The abilities poll the action: let go until the button is pressed anew.
	Input.action_release(&"attack_primary")
	get_viewport().set_input_as_handled()


## Puts the player at `point` at once, with no camera slide there (/tp, Alt+LMB). Dead or
## falling into the abyss, the player stays: false.
func teleport(point: Vector2) -> bool:
	if _is_dead or _is_falling:
		return false
	global_position = point
	velocity = Vector2.ZERO
	camera.reset_smoothing()
	return true


## Air's sounds follow the shots and the flight.
func _update_sounds(delta: float) -> void:
	sounds.update(delta)


## Air's kit, every frame: the cooldowns run, the keys fire the shot, the wave and the
## compression and lift the flight.
func _use_abilities(delta: float) -> void:
	attacks.cool_down(delta)
	body_visual.set_attack_rate(attack_rate)
	if no_cooldowns:
		reset_cooldowns()
	if Input.is_action_pressed("attack_primary"):
		attacks.try_primary()
	if Input.is_action_just_pressed("attack_wave"):
		attacks.try_wave()
	if Input.is_action_just_pressed("speed_boost"):
		_try_speed_boost()
	if Input.is_action_just_pressed("special_compression"):
		attacks.try_compression()


func _is_move_input_held() -> bool:
	return Input.get_vector("move_left", "move_right", "move_up", "move_down") != Vector2.ZERO


func _update_aim() -> void:
	var mouse_offset := get_global_mouse_position() - get_aim_origin()
	if mouse_offset.length_squared() > 0.0001:
		aim_direction = mouse_offset.normalized()
		aim_pivot.rotation = aim_direction.angle()


# Центр тела, от которого целятся и вылетают атаки.
func get_aim_origin() -> Vector2:
	return aim_pivot.global_position


## How much of what burns around the body is left, 1 to 0 (the ending puts it out as the
## Void takes the Wanderer): the souls, light and sparks of the Devourer; the others have none.
func set_aura(_strength: float) -> void:
	pass


func adjust_zoom(multiplier: float) -> void:
	# A scene that holds the Wanderer frames it itself.
	if held:
		return
	var limits := FREE_ZOOM_RANGE if free_zoom else Vector2(zoom_min, zoom_max)
	var value := clampf(camera.zoom.x * multiplier, limits.x, limits.y)
	camera.zoom = Vector2.ONE * value


func _physics_process(delta: float) -> void:
	# Slows asked before this step (by nodes stepped earlier) or after the last one count.
	move_scale = _slow_asked
	_slow_asked = 1.0
	var riding := _ride_asked and not (_is_dead or _is_falling or held or is_grabbed() or _tethered)
	_ride_asked = false
	if riding != _riding:
		_set_riding(riding)
	if _is_dead or _is_falling:
		return
	if held:
		velocity = Vector2.ZERO
		_is_running = false
		_update_animation(Vector2.ZERO)
		return
	_invulnerability_left = maxf(_invulnerability_left - delta, 0.0)
	_shove_guard_left = maxf(_shove_guard_left - delta, 0.0)
	body_visual.hold_facing(delta)
	_regenerate(delta)
	if is_grabbed():
		_update_grab(delta)
		return
	if _tethered and not is_instance_valid(_holder):
		untether()
	if _tethered:
		_update_tether()
		return

	var direction := Input.get_vector(
		"move_left",
		"move_right",
		"move_up",
		"move_down"
	)
	if is_launched():
		_update_launch(direction, delta)
		return
	if _riding:
		_update_ride(direction, delta)
		return
	# Бег возможен только в движении: остановка его сбрасывает.
	if direction == Vector2.ZERO:
		_is_running = false

	# Полёт умножает текущую скорость: бег в полёте быстрее ходьбы в полёте.
	var speed_multiplier := 1.0
	if _is_running:
		speed_multiplier *= run_speed_multiplier
	if _speed_boost_state == SpeedBoostState.ACTIVE:
		speed_multiplier *= stats.value(&"flight_speed")
	if is_low_health():
		speed_multiplier *= 1.0 + stats.value(&"low_health_speed") / 100.0
	var target_velocity := direction * stats.value(&"move_speed") * speed_multiplier * move_scale \
		* ability_speed_scale
	# Mutations change acceleration and braking together.
	var handling := stats.value(&"acceleration") / acceleration
	var rate := (acceleration if direction != Vector2.ZERO else deceleration) \
		* (1.0 if sure_footed else traction)
	rate *= handling
	velocity = velocity.move_toward(target_velocity, rate * delta)
	if is_shoved():
		_move_shoved(delta)
	else:
		move_and_slide()
	if _landing_pending and not _is_over_low_obstacle():
		_land()
	_update_animation(direction)
	# В полёте игрок проходит над врагами и не получает контактного урона.
	if not is_flight_protected():
		_check_enemy_contact()


func _update_animation(direction: Vector2) -> void:
	body_visual.animate(direction, aim_direction, is_airborne(), _is_running)


## The run key (GameSettings.run_mode). Toggle: a press while moving starts or stops
## running (standing still it does nothing). Hold: running while the key is held and the
## player moves; an attack cuts it until the key is pressed again.
func _update_run_key() -> void:
	if GameSettingsScript.is_run_held():
		if not Input.is_action_pressed("toggle_run"):
			_run_cut = false
			_is_running = false
		elif not _run_cut and _is_move_input_held():
			_is_running = true
	elif Input.is_action_just_pressed("toggle_run") and _is_move_input_held():
		_is_running = not _is_running


## An attack went off (NelvarPlayerAttacks): running stops and the torso plays it.
func on_attack(animation_name: StringName) -> void:
	_is_running = false
	_run_cut = true
	body_visual.play_attack(animation_name)


## The abilities this Wanderer has, in the HUD's order (NelvarAbilityBar): ids for
## ability_cooldown_left(). Air: the shot, the wave, the flight, the compression.
func abilities() -> Array[StringName]:
	return [&"primary", &"wave", &"flight", &"compression"]


## Seconds of cooldown left (0 = none). The primary shot has no cooldown, only
## a fire rate, so it always reports 0. Flight reports 0 while it is going on
## (see is_ability_active): its cooldown starts on landing.
## Abilities: &"primary", &"wave", &"flight", &"compression".
func ability_cooldown_left(ability: StringName) -> float:
	if ability == &"flight":
		if _speed_boost_state == SpeedBoostState.COOLDOWN:
			return boost_cooldown_timer.time_left
		return 0.0
	return attacks.cooldown_left(ability)


## True while the ability is in use and cannot be used again (flight in the air).
func is_ability_active(ability: StringName) -> bool:
	return ability == &"flight" and _speed_boost_state == SpeedBoostState.ACTIVE


func base_damage() -> float:
	return base_damage_start + base_damage_per_level * (level - 1)


func kills_to_next_level() -> int:
	return ceili(first_level_kills * pow(level_kills_growth, level - 1))


## Called by an enemy when it dies (through the "player" group), with the share of a kill
## it counts for (NelvarEnemy.kill_share): shares add up, and every whole one is a kill (a
## mini-boss counts for ten at once). `toward_rejection` false: the kills grow the level and
## the adaptation meter but not the Rejection (a mini-boss gives its own share of it).
func register_kill(share: float = 1.0, toward_rejection := true) -> void:
	if _is_dead:
		return
	_kill_shares += share
	kills_count_rejection = toward_rejection
	while _kill_shares >= 1.0 - 0.0001:
		_kill_shares = maxf(_kill_shares - 1.0, 0.0)
		heal(stats.value(&"kill_heal"))
		enemy_killed.emit()
		run.player.kills += 1
		level_kills += 1
		while level_kills >= kills_to_next_level():
			level_kills -= kills_to_next_level()
			level += 1
		level_changed.emit(level, level_kills, kills_to_next_level())
	kills_count_rejection = true


## The camera shakes by up to `strength` world units, settling over `time` seconds (a
## heavy step nearby, a blow on the ground); a weaker shake does not cut a stronger one short.
func shake_camera(strength: float, time: float) -> void:
	if time <= 0.0 or strength < _quake * _quake_left / maxf(_quake_time, 0.001):
		return
	_quake = strength
	_quake_left = time
	_quake_time = time


func _update_quake(delta: float) -> void:
	if _quake_left <= 0.0:
		return
	_quake_left = maxf(_quake_left - delta, 0.0)
	var power := _quake * _quake_left / _quake_time * GameSettingsScript.camera_shake_scale()
	camera.offset = Vector2(randf_range(-power, power), randf_range(-power, power)).round()


## Slows the player to `factor` of their speed. A source (fresh lava, resin) calls it every
## physics frame while it holds; several at once give the strongest, none gives 1.
func slow_down(factor: float) -> void:
	_slow_asked = minf(_slow_asked, factor)
	move_scale = minf(move_scale, factor)


func is_airborne() -> bool:
	return _speed_boost_state == SpeedBoostState.ACTIVE or is_launched() or is_grabbed() or _riding


## True while thrown through the air (launch()).
func is_launched() -> bool:
	return _launch_time < _launch_duration


## Shoves the player along `push` (world units per second), the push dying down evenly
## over `duration` seconds. The player stays on the ground (a brink lets them fall as
## always) and keeps their control: a step against the shove takes some of it away.
## On ice (traction under 1) it lasts longer, up to SHOVE_ICE_STRETCH times.
## From then the player stands firm for SHOVE_GUARD (and the stretch): another shove in that time does
## nothing. In the air, falling, dead or held, nothing happens. True if it shoved.
func shove(push: Vector2, duration: float) -> bool:
	if _is_dead or _is_falling or held or aloft or is_airborne() or duration <= 0.0 \
			or _shove_guard_left > 0.0 or _tethered:
		return false
	var stretched := duration * clampf(1.0 / maxf(traction, 0.01), 1.0, SHOVE_ICE_STRETCH)
	_shove_push = push
	_shove_duration = stretched
	_shove_time = 0.0
	# The guard grows with the slide: on ice the next push does not cut a long slide short.
	_shove_guard_left = SHOVE_GUARD + stretched - duration
	return true


## True while a shove is still carrying the player.
func is_shoved() -> bool:
	return _shove_time < _shove_duration


# The shove rides on top of the player's own speed for this step and is taken off
# again: the player's own speed is what they steer, the push only carries them.
func _move_shoved(delta: float) -> void:
	_shove_time += delta
	var push := _shove_push * maxf(1.0 - _shove_time / _shove_duration, 0.0)
	var own := velocity
	velocity = own + push
	move_and_slide()
	velocity = own
	for i in get_slide_collision_count():
		var normal := get_slide_collision(i).get_normal()
		if velocity.dot(normal) < 0.0:
			velocity = velocity.slide(normal)
	if _shove_time >= _shove_duration:
		_end_shove()


func _end_shove() -> void:
	_shove_push = Vector2.ZERO
	_shove_time = 0.0
	_shove_duration = 0.0


## Throws the player up and along `push` (world units per second) for `duration`
## seconds, the body rising `height` above the ground and coming down again. In the air
## the player is airborne (lava, enemies and low stones do not touch them) and steers
## only a little (launch_control). The flight's cooldown is not touched. A tongue that
## held the player lets go.
func launch(push: Vector2, height: float, duration: float) -> void:
	if _is_dead or _is_falling or duration <= 0.0:
		return
	untether()
	_end_shove()
	_launch_push = push
	_launch_height = height
	_launch_duration = duration
	_launch_time = 0.0
	_landing_pending = false
	velocity = push
	set_collision_mask_value(LOW_OBSTACLE_LAYER_NUMBER, false)
	body_visual.stop_tween()


func _update_launch(direction: Vector2, delta: float) -> void:
	_launch_time += delta
	var progress := clampf(_launch_time / _launch_duration, 0.0, 1.0)
	velocity = _launch_push + direction * stats.value(&"move_speed") * move_scale * launch_control
	move_and_slide()
	var lift := flight_height if _speed_boost_state == SpeedBoostState.ACTIVE else 0.0
	body_visual.position.y = body_visual.rest_position.y - lift - sin(PI * progress) * _launch_height
	if progress >= 1.0:
		_launch_duration = 0.0
		_launch_time = 0.0
		# The landing takes most of the speed: no sliding on along the rock.
		velocity *= 0.3
		body_visual.position.y = body_visual.rest_position.y - lift
		if _speed_boost_state != SpeedBoostState.ACTIVE:
			set_collision_mask_value(LOW_OBSTACLE_LAYER_NUMBER, true)
	_update_animation(direction)


## Carried by a wind current (the islands' NelvarWindCurrent) this physics step at `flow` (world
## units a second): the map asks every step it holds them, before the player moves. In it the
## player is airborne (enemies below and low stones do not touch them), aims and attacks, and
## steers a little: across it at ride_across of their speed, along it faster or slower by
## ride_along of its speed. The first step it is not asked they are down, keeping ride_keep of
## the speed.
func ride(flow: Vector2) -> void:
	_ride_flow = flow
	_ride_asked = true


## True while a wind current carries them (ride()).
func is_riding() -> bool:
	return _riding


func _set_riding(on: bool) -> void:
	_riding = on
	_ride_time = 0.0
	var lift := flight_height if _speed_boost_state == SpeedBoostState.ACTIVE else 0.0
	if on:
		_end_shove()
		_is_running = false
		set_collision_mask_value(LOW_OBSTACLE_LAYER_NUMBER, false)
		body_visual.stop_tween()
		return
	velocity *= ride_keep
	body_visual.position.y = body_visual.rest_position.y - lift
	if _speed_boost_state != SpeedBoostState.ACTIVE and not is_grabbed():
		set_collision_mask_value(LOW_OBSTACLE_LAYER_NUMBER, true)


func _update_ride(direction: Vector2, delta: float) -> void:
	_ride_time += delta
	var speed := stats.value(&"move_speed") * move_scale
	var own := direction * speed
	var axis := _ride_flow.normalized()
	var ahead := own.dot(axis)
	var push := clampf(ahead / maxf(speed, 1.0), -1.0, 1.0) * ride_along * _ride_flow.length()
	velocity = _ride_flow + axis * push + (own - axis * ahead) * ride_across
	move_and_slide()
	body_visual.position.y = body_visual.rest_position.y - ride_lift - sin(_ride_time * 5.0) * 2.0
	_update_animation(direction)


## Taken up by `carrier` (an enemy that carries the player: the Pterodactyl). From now
## the carrier places the player every physics frame (carry_to) and lets go (release); in
## its claws the player cannot move or fly but aims and attacks, and is airborne (lava,
## geysers and enemies below do not reach them). Refused (false) when dead, falling, held,
## in the air or still standing firm after a shove (SHOVE_GUARD: a grab is a jerk too).
func grab(carrier: Node2D) -> bool:
	if not is_grabbable():
		return false
	_grabbed = true
	_carrier = carrier
	_dropping = false
	_grab_height = 0.0
	_is_running = false
	_landing_pending = false
	_end_shove()
	velocity = Vector2.ZERO
	set_collision_mask_value(LOW_OBSTACLE_LAYER_NUMBER, false)
	body_visual.stop_tween()
	return true


## In the claws: the player's ground point and how high the body is held over it. The
## carrier checked the way beforehand: nothing is in it.
func carry_to(point: Vector2, height: float) -> void:
	if not _grabbed or _dropping:
		return
	global_position = point
	_set_lift(height)


## Can be taken up now (grab() would take): on the ground, not standing firm after a shove,
## not on a tongue (tether() takes on the same terms).
func is_grabbable() -> bool:
	return not (_is_dead or _is_falling or held or rejected or aloft or is_airborne() or _shove_guard_left > 0.0
		or _tethered)


## The claws open: the body falls from where it is to the ground in `fall_time` (faster
## and faster), then takes `damage` (past the invulnerability, like a fall) and stands
## firm for SHOVE_GUARD.
func release(fall_time: float, damage: float) -> void:
	if not _grabbed or _dropping:
		return
	_carrier = null
	_dropping = true
	_drop_time = 0.0
	_drop_duration = maxf(fall_time, 0.01)
	_drop_from = _grab_height
	_drop_damage = damage


## In the claws or falling from them.
func is_grabbed() -> bool:
	return _grabbed


## The body's height over the ground in the claws or falling from them (0 otherwise).
func grab_height() -> float:
	return _grab_height if _grabbed else 0.0


func _update_grab(delta: float) -> void:
	velocity = Vector2.ZERO
	_is_running = false
	if not _dropping and not is_instance_valid(_carrier):
		release(GRAB_LOOSE_FALL, maxf(GRAB_LOOSE_MIN, GRAB_LOOSE_DAMAGE * _grab_height / GRAB_LOOSE_HEIGHT))
	if _dropping:
		_drop_time += delta
		var t := clampf(_drop_time / _drop_duration, 0.0, 1.0)
		_set_lift(_drop_from * (1.0 - t * t))
		if t >= 1.0:
			_land_from_grab()
			return
	_update_animation(Vector2.ZERO)


func _land_from_grab() -> void:
	var damage := _drop_damage
	_clear_grab()
	if sounds != null:
		sounds.land_sound.play()
	_update_animation(Vector2.ZERO)
	_shove_guard_left = SHOVE_GUARD
	take_damage(damage, Vector2.INF, true)


## Out of the claws at once, on the ground, unhurt (a fall into the abyss, a death).
func _clear_grab() -> void:
	if not _grabbed:
		return
	_grabbed = false
	_dropping = false
	_carrier = null
	_drop_damage = 0.0
	_set_lift(0.0)
	set_collision_mask_value(LOW_OBSTACLE_LAYER_NUMBER, _speed_boost_state != SpeedBoostState.ACTIVE)


func _set_lift(height: float) -> void:
	_grab_height = height
	body_visual.position.y = body_visual.rest_position.y - height
	aim_pivot.position.y = _aim_rest_y - height


## Caught on a tongue by `holder` (an enemy that drags the player along the ground: the
## Salamander). The player stays on the ground — the lava and the enemies there reach
## them — but cannot walk or fly; they aim and attack. From now the holder moves them
## every physics frame (drag) and lets go (untether); a holder that is gone lets go by
## itself. Refused (false) on the terms of is_grabbable(): dead, falling, held, in the
## air, standing firm after a shove (SHOVE_GUARD), or on a tongue already.
func tether(holder: Node2D) -> bool:
	if not is_grabbable():
		return false
	_tethered = true
	_holder = holder
	_drag_velocity = Vector2.ZERO
	_end_shove()
	_is_running = false
	velocity = Vector2.ZERO
	return true


## On the tongue: the speed the holder drags the player at, till it says otherwise.
func drag(drag_velocity: Vector2) -> void:
	if _tethered:
		_drag_velocity = drag_velocity


## The tongue lets go: the player keeps a little of the pull (as after a throw) and stands
## firm for SHOVE_GUARD — no shove, grab or tongue at once (the enemies' rule 5).
func untether() -> void:
	if not _tethered:
		return
	_tethered = false
	_holder = null
	_shove_guard_left = SHOVE_GUARD
	velocity = _drag_velocity * 0.3
	_drag_velocity = Vector2.ZERO


func is_tethered() -> bool:
	return _tethered


func is_tethered_by(holder: Node) -> bool:
	return _tethered and _holder == holder


# On the tongue: dragged, the rocks stop the body; it faces the holder.
func _update_tether() -> void:
	_is_running = false
	velocity = _drag_velocity
	move_and_slide()
	var to_holder := _holder.global_position - global_position
	body_visual.animate(Vector2.ZERO, to_holder if to_holder.length_squared() > 1.0 else aim_direction,
		false, false)
	if not is_flight_protected():
		_check_enemy_contact()


## In flight the player passes over enemies and hazards unharmed, unless a
## mutation (Полый вихрь) took that away.
func is_flight_protected() -> bool:
	return is_airborne() and not stats.flag(&"flight_unprotected")


func is_dead() -> bool:
	return _is_dead


func get_max_health() -> float:
	return stats.value(&"max_health")


func is_low_health() -> bool:
	return health < get_max_health() * LOW_HEALTH_SHARE


func is_standing_still() -> bool:
	return velocity.length() < STILL_SPEED and not _is_move_input_held()


func heal(amount: float) -> void:
	if _is_dead or amount <= 0.0 or health >= get_max_health():
		return
	health = minf(health + amount, get_max_health())
	_emit_health()


func is_falling() -> bool:
	return _is_falling


# Пустота: под ногами ничего нет. Тело уходит вниз, сжимается и тает в
# фиолетовой тьме; управление вернёт recover_at(). Огненная кузня зовёт то же
# самое, когда полёт кончился над лавой, — с оранжевым `tint`.
func fall_into_abyss(duration: float, tint := ABYSS_TINT) -> void:
	if _is_dead or _is_falling:
		return
	_clear_grab()
	untether()
	_is_falling = true
	_is_running = false
	_end_shove()
	_launch_duration = 0.0
	_launch_time = 0.0
	velocity = Vector2.ZERO
	aim_pivot.visible = false
	body_visual.fall(duration, tint)


func recover_at(point: Vector2) -> void:
	# Died on the way down (take_damage does not spare a falling player): the body stays gone.
	if not _is_falling or _is_dead:
		return
	_is_falling = false
	_clear_grab()
	untether()
	_end_shove()
	body_visual.stop_tween()
	global_position = point
	velocity = Vector2.ZERO
	body_visual.recover()
	aim_pivot.visible = true
	camera.reset_smoothing()


## `from`: world point the hit came from (for the damage vignette); INF if none.
## `piercing`: hurts even within the invulnerability after another hit (a fall: the
## hit that threw the player off the brink must not spare them the fall).
## `lingering`: a burn that ticks (a sting puddle): it gives no invulnerability, so it does
## not shield the player from the next real hit.
func take_damage(amount: float, from: Vector2 = Vector2.INF, piercing := false, lingering := false) -> void:
	if _is_dead or god_mode or rejected or held or aloft or is_flight_protected() \
			or (_invulnerability_left > 0.0 and not piercing) or amount <= 0.0:
		return
	amount *= _damage_taken_multiplier()
	health = maxf(health - amount, 0.0)
	_emit_health()
	damaged.emit(amount, from)
	if health <= 0.0:
		_die()
		return
	if not lingering:
		_invulnerability_left = stats.value(&"invulnerability")


## Health given up, not lost to a wound (Линька, GDD §3.6): no adaptation, no vignette, no
## invulnerability, past armor and god mode. Never kills: at most all but a sliver goes.
func pay_health(amount: float) -> void:
	if _is_dead or amount <= 0.0:
		return
	health = maxf(health - amount, minf(health, 1.0))
	_emit_health()


## Console: health straight to `value` (kept within 0..maximum), past armor,
## invulnerability and god mode. A loss counts as damage (the vignette, the
## adaptation meter); reaching zero kills.
func set_health(value: float) -> void:
	if _is_dead:
		return
	var target := clampf(value, 0.0, get_max_health())
	var lost := health - target
	health = target
	_emit_health()
	if lost > 0.0:
		damaged.emit(lost, Vector2.INF)
	if health <= 0.0:
		_die()


## Кровавая цена (GDD §3.5): an ability whose cooldown has just started is ready again,
## and the Wanderer pays blood_price health for every second that cooldown would have
## lasted. Not enough health (it would leave none) — the cooldown runs as usual. Held
## attacks (the shot, the swipe) report no cooldown and cost nothing. Flight's cooldown
## starts on landing: the price is paid then.
##
## Seconds are real ones: a cooldown that runs faster (attack_rate) costs less. Flight's
## timer does not follow attack_rate.
func _pay_blood_price() -> void:
	var price := stats.value(&"blood_price")
	for ability in abilities():
		var left := ability_cooldown_left(ability)
		var before: float = _cooldowns_seen.get(ability, 0.0)
		_cooldowns_seen[ability] = left
		if price <= 0.0 or left <= before + 0.001:
			continue
		var seconds := left if ability == &"flight" else left / maxf(attack_rate, 0.01)
		var cost := seconds * price
		if health <= cost:
			continue
		health -= cost
		_emit_health()
		reset_cooldown(ability)
		_cooldowns_seen[ability] = 0.0


## Кровавая цена: while the Wanderer cannot act (dead, falling, held) the cooldowns are
## only watched — one that starts then (a flight landing in a fall) runs as usual.
func _watch_cooldowns() -> void:
	for ability in abilities():
		_cooldowns_seen[ability] = ability_cooldown_left(ability)


## One ability is ready at once (Кровавая цена). Air: the wave, the compression, the flight.
func reset_cooldown(ability: StringName) -> void:
	if ability == &"flight":
		if _speed_boost_state == SpeedBoostState.COOLDOWN:
			boost_cooldown_timer.stop()
			_on_boost_cooldown_timeout()
		return
	attacks.reset_cooldown(ability)


## Console: every ability is ready at once (flight lands first if airborne).
func reset_cooldowns() -> void:
	attacks.reset_cooldowns()
	if _speed_boost_state == SpeedBoostState.COOLDOWN:
		boost_cooldown_timer.stop()
		_on_boost_cooldown_timeout()


func _damage_taken_multiplier() -> float:
	var situational := 0.0
	if is_standing_still():
		situational -= stats.value(&"still_armor")
	else:
		situational += stats.value(&"moving_vulnerability")
	var shield := 1.0 - clampf(current_armor(), 0.0, MAX_ARMOR) / 100.0
	return stats.value(&"damage_taken") * maxf(1.0 + situational / 100.0, 0.1) * shield


## The armour that counts now (percent of a hit shrugged off, before MAX_ARMOR): the stat;
## a Wanderer may add to it by the situation.
func current_armor() -> float:
	return stats.value(&"armor")


func _regenerate(delta: float) -> void:
	var regen := stats.value(&"regen")
	if regen <= 0.0 or health >= get_max_health():
		return
	health = minf(health + regen * delta, get_max_health())
	if ceili(health) != _shown_health:
		_emit_health()


func _emit_health() -> void:
	_shown_health = ceili(health)
	health_changed.emit(health, get_max_health())


func _init_stats() -> void:
	var bases := {
		&"move_speed": speed,
		&"acceleration": acceleration,
		&"max_health": max_health,
		&"invulnerability": invulnerability_duration,
		&"armor": armor,
	}
	bases.merge(_ability_stat_bases())
	for stat in bases:
		stats.set_base(stat, bases[stat])


## The stats the kit's own abilities read (mutations of them do nothing to another kit).
func kit_stats() -> Array[StringName]:
	return AIR_STATS


## True when every stat `mutation` changes does something to this Wanderer: a card of
## another kit's abilities (Air's flight for the Soul Devourer) never comes to it.
func can_mutate(mutation: NelvarMutation) -> bool:
	for modifier in mutation.modifiers:
		var stat: StringName = modifier["stat"]
		if not (stat in COMMON_STATS or stat in kit_stats()):
			return false
	return true


## Base values of the kit's own stats (mutations change them): Air's attacks and flight.
func _ability_stat_bases() -> Dictionary:
	return {
		&"primary_cooldown": attacks.primary_cooldown,
		&"primary_spread": attacks.primary_spread_degrees,
		&"wave_cooldown": attacks.wave_cooldown,
		&"compression_cooldown": attacks.compression_cooldown,
		&"flight_duration": speed_boost_duration,
		&"flight_cooldown": speed_boost_cooldown,
		&"flight_speed": speed_boost_multiplier,
	}


# A larger maximum adds the difference to health, a smaller one cuts it.
func _on_stats_changed() -> void:
	var new_max := get_max_health()
	if is_equal_approx(new_max, _max_health_now):
		return
	# Not at zero: the killing blow grows the adaptation meter (damaged), and a mutation it
	# ripens must not raise the dying Wanderer back before take_damage() sees the zero.
	if new_max > _max_health_now and not _is_dead and health > 0.0:
		health += new_max - _max_health_now
	health = minf(health, new_max)
	_max_health_now = new_max
	_emit_health()


func _check_enemy_contact() -> void:
	# Опрос каждый кадр: стоящий внутри врага игрок получает урон раз в
	# invulnerability_duration, а не только при входе.
	if _invulnerability_left > 0.0:
		return
	for body in hurtbox.get_overlapping_bodies():
		# A harmless enemy (a dazed Runner has 0) must not hide a harmful one.
		if not body.is_in_group("enemies") or not "contact_damage" in body:
			continue
		# An enemy's hit is made stronger or weaker by the cards it got (Отвергнутое).
		var enemy := body as NelvarEnemy
		var hit := enemy.hit_damage() if enemy != null else float(body.get("contact_damage"))
		if hit > 0.0:
			take_damage(hit, body.global_position)
			return


func _die() -> void:
	_clear_grab()
	untether()
	_is_dead = true
	_invulnerability_left = 0.0
	velocity = Vector2.ZERO
	body_visual.die()
	aim_pivot.visible = false
	hurtbox.set_deferred("monitoring", false)
	# What follows a death is not the player's to decide (GameFlow).
	died.emit()


func _try_speed_boost() -> void:
	# No flight in the claws or on a tongue.
	if _speed_boost_state != SpeedBoostState.READY or is_grabbed() or _tethered:
		return
	_speed_boost_state = SpeedBoostState.ACTIVE
	# В полёте мелкие валуны остаются внизу.
	set_collision_mask_value(LOW_OBSTACLE_LAYER_NUMBER, false)
	boost_duration_timer.start(stats.value(&"flight_duration"))
	# Thrown by a geyser the body is already in the air; the throw places it.
	if not is_launched():
		body_visual.lift_off(flight_height, flight_lift_duration)
	sounds.lift_sound.play()


func _on_boost_duration_timeout() -> void:
	# Над валуном не садимся — иначе смерч застрянет в камне.
	if not _is_dead and _is_over_low_obstacle():
		_landing_pending = true
		return
	_land()


func _land() -> void:
	_landing_pending = false
	_speed_boost_state = SpeedBoostState.COOLDOWN
	boost_cooldown_timer.start(stats.value(&"flight_cooldown"))
	# Still thrown by a geyser: the throw ends the landing itself.
	if is_launched():
		return
	set_collision_mask_value(LOW_OBSTACLE_LAYER_NUMBER, true)
	if not _is_dead:
		body_visual.land(flight_lift_duration)
		sounds.land_sound.play()


# Перекрывает ли след смерча мелкий валун (слой, который в полёте не мешает).
func _is_over_low_obstacle() -> bool:
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = collision_shape.shape
	query.transform = collision_shape.global_transform
	query.collision_mask = NelvarObstacle.LOW_OBSTACLE_LAYER
	query.exclude = [get_rid()]
	return not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


func _on_boost_cooldown_timeout() -> void:
	_speed_boost_state = SpeedBoostState.READY


## True when nothing on sight_mask stands between the player and `point` (always true
## without a sight_mask).
func can_see(point: Vector2) -> bool:
	return sight_clear(get_world_2d(), global_position, point, sight_mask)


## The same check from any point (the wind wave asks from where it was cast, with the
## caster's mask).
static func sight_clear(world: World2D, from: Vector2, to: Vector2, mask: int) -> bool:
	if mask == 0 or world == null:
		return true
	var query := PhysicsRayQueryParameters2D.create(from, to, mask)
	return world.direct_space_state.intersect_ray(query).is_empty()
