class_name NelvarFrostboundAbilities
extends Node
## Способности Застывшего (frostbound.tscn, узел Abilities; GDD §2.5.3): Удар клинком (ЛКМ),
## Круговой разрез (ПКМ), Скольжение (Shift), Ледяная гробница (R) — их перезарядки, урон и
## запуск; сами атаки — attacks/frostbound/. Ещё здесь числа Стужи (GDD §2.5.2): заморозка
## и Раскол — правило живёт на врагах (NelvarChill), удар — NelvarFrostboundHits.
##
## Застывший зовёт update() из своего _process (перезарядки), try_* — по кнопкам. Пока идёт
## Скольжение, другие способности ждут; Скольжение ведёт тело само (NelvarFrostbound ведёт
## его по slide_velocity()), а когда оно кончилось, вдоль пути вырываются кристаллы.

const GameSettingsScript := preload("res://core/game_settings.gd")

@export_category("Удар клинком")
@export var slash_cooldown := 0.35
@export var slash_damage_percent := 220.0
## Дуга перед ним: радиус и полуугол.
@export var slash_reach := 150.0
@export var slash_half_angle := deg_to_rad(65.0)
@export var slash_chill := 0.5
@export var slash_knockback := 140.0

@export_category("Круговой разрез")
@export var spin_cooldown := 4.0
@export var spin_damage_percent := 450.0
@export var spin_radius := 170.0
@export var spin_chill := 0.67
@export var spin_knockback := 320.0

@export_category("Скольжение")
@export var slide_cooldown := 6.0
@export var slide_distance := 240.0
@export var slide_time := 0.2
## Кристаллы вдоль пути: урон, полуширина полосы по земле, заморозка.
@export var crystal_damage_percent := 250.0
@export var crystal_half_width := 60.0
@export var slide_freeze := 2.0

@export_category("Ледяная гробница")
@export var tomb_cooldown := 13.0
## Длина веера по земле и его полуугол.
@export var tomb_range := 420.0
@export var tomb_half_angle := deg_to_rad(55.0)
@export var tomb_damage_percent := 300.0
@export var tomb_freeze := 3.0

@export_category("Стужа")
## Заморозка от полного холода, секунды.
@export var freeze_time := 2.0
## Во сколько раз удар по замёрзшему сильнее.
@export var shatter_multiplier := 2.0
## Единственный и мини-боссы на полном холоде: какая доля надбавки Раскола достаётся им.
@export var boss_shatter_share := 0.5
## Осколки убитого замёрзшим: урон, радиус на земле, холод.
@export var shatter_percent := 200.0
@export var shatter_radius := 110.0
@export var shatter_chill := 0.34
## Враг, убитый не замёрзшим, но на холоде не ниже этого, тоже разлетается — осколками
## в эту долю силы (урон и холод).
@export var chilled_shatter_threshold := 0.5
@export var chilled_shatter_share := 0.5

var _cooldowns := {&"slash": 0.0, &"spin": 0.0, &"slide": 0.0, &"tomb": 0.0}
## Удары клинком чередуют руку: 1 — правый, −1 — левый.
var _sweep := 1
var _slide_left := 0.0
var _slide_direction := Vector2.RIGHT
var _slide_from := Vector2.ZERO
var _shake := 0.0
var _shake_left := 0.0
var _shake_time := 0.0

@onready var _frostbound := get_parent() as NelvarFrostbound


func _ready() -> void:
	# Under the curtain, not at the end of the first slide.
	NelvarSlideCrystals.paint_looks()


## Every frame: cooldowns run at the attack rate, the camera settles.
func update(delta: float) -> void:
	var rate := _frostbound.attack_rate
	for ability: StringName in _cooldowns:
		# Перезарядка Скольжения идёт после него.
		if ability == &"slide" and is_sliding():
			continue
		_cooldowns[ability] = maxf(_cooldowns[ability] - delta * rate, 0.0)
	_update_shake(delta)


## The slash is a held attack with a rate: like the Devourer's swipe it always reads ready.
func cooldown_left(ability: StringName) -> float:
	if ability == &"slash":
		return 0.0
	return _cooldowns.get(ability, 0.0)


## Sliding: the HUD shows it dark.
func is_active(ability: StringName) -> bool:
	return ability == &"slide" and is_sliding()


## One ability's cooldown is over at once (Кровавая цена).
func reset_cooldown(ability: StringName) -> void:
	if _cooldowns.has(ability):
		_cooldowns[ability] = 0.0


func reset_cooldowns() -> void:
	for ability: StringName in _cooldowns:
		_cooldowns[ability] = 0.0


## Death or leaving: the slide is called off (no crystals).
func cancel() -> void:
	_slide_left = 0.0


# --- Удар клинком --------------------------------------------------------------------

## A blade slash toward the cursor; `at` (a test) aims there instead.
func try_slash(at := Vector2.INF) -> void:
	if _cooldowns[&"slash"] > 0.0 or is_sliding():
		return
	var world := _frostbound.world_node()
	if world == null:
		return
	var aim := _toward(at)
	var arc := NelvarBladeArc.new()
	world.add_child(arc)
	arc.strike(_frostbound, _frostbound.global_position, _frostbound.chest_lift(), aim, _sweep,
		_stat(&"slash_reach"), slash_half_angle,
		_frostbound.attack_damage(slash_damage_percent * _stat(&"slash_damage")), slash_chill, slash_knockback)
	_frostbound.on_attack(&"slash_r" if _sweep > 0 else &"slash_l")
	_sweep = -_sweep
	_cooldowns[&"slash"] = _stat(&"slash_cooldown")
	_frostbound.voice.slash.play()


# --- Круговой разрез -----------------------------------------------------------------

## Both blades all around; `at` (a test) aims where the turn starts.
func try_spin(at := Vector2.INF) -> void:
	if _cooldowns[&"spin"] > 0.0 or is_sliding():
		return
	var world := _frostbound.world_node()
	if world == null:
		return
	var arc := NelvarBladeArc.new()
	world.add_child(arc)
	var landed := arc.strike(_frostbound, _frostbound.global_position, _frostbound.chest_lift(), _toward(at), 1,
		_stat(&"spin_radius"), PI,
		_frostbound.attack_damage(spin_damage_percent * _stat(&"spin_damage")), spin_chill, spin_knockback)
	_cooldowns[&"spin"] = _stat(&"spin_cooldown")
	_frostbound.on_attack(&"spin")
	_frostbound.voice.spin.play()
	if landed:
		shake(4.0, 0.2)


# --- Скольжение ----------------------------------------------------------------------

func is_sliding() -> bool:
	return _slide_left > 0.0


## Slides the way it moves (standing — toward the cursor): unhurt while it goes.
func try_slide(direction := Vector2.ZERO) -> void:
	if _cooldowns[&"slide"] > 0.0 or is_sliding():
		return
	if _frostbound.world_node() == null:
		return
	var input := direction
	if input == Vector2.ZERO:
		input = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	_slide_direction = input.normalized() if input != Vector2.ZERO else _frostbound.aim_direction.normalized()
	_slide_left = slide_time
	_slide_from = _frostbound.global_position
	_cooldowns[&"slide"] = _stat(&"slide_cooldown")
	_frostbound.on_attack(&"slide")
	_frostbound.voice.slide.play()


func slide_velocity() -> Vector2:
	return _slide_direction * _stat(&"slide_distance") / slide_time


## The body moved one physics step of the slide; at its end the crystals burst out.
func slide_moved(delta: float) -> void:
	_slide_left -= delta
	var world := _frostbound.world_node()
	if world != null:
		NelvarFrostboundHits.mist(world, _frostbound.global_position + Vector2(0.0, -4.0), 2,
			Vector2(10.0, 40.0), -_slide_direction, 0.8)
	if _slide_left > 0.0:
		return
	_slide_left = 0.0
	if world == null:
		return
	var freeze := slide_freeze * _frostbound.freeze_time() / freeze_time
	NelvarSlideCrystals.erupt(_frostbound, world, _slide_from, _frostbound.global_position, crystal_half_width,
		_frostbound.attack_damage(crystal_damage_percent), freeze)
	shake(5.0, 0.25)


# --- Ледяная гробница ----------------------------------------------------------------

## The cold wave toward the cursor; `at` (a test) aims there. With no enemy in the cone it
## does nothing and the cooldown is not spent.
func try_tomb(at := Vector2.INF) -> void:
	if _cooldowns[&"tomb"] > 0.0 or is_sliding():
		return
	var world := _frostbound.world_node()
	if world == null:
		return
	var aim := _toward(at)
	var origin := _frostbound.global_position
	var length := _stat(&"tomb_range")
	var caught := NelvarIceTomb.targets(_frostbound, origin, aim, length, tomb_half_angle)
	if not NelvarIceTomb.has_enemy(caught):
		return
	var freeze := tomb_freeze * _frostbound.freeze_time() / freeze_time
	NelvarIceTomb.cast(_frostbound, world, origin, aim, length, tomb_half_angle, caught,
		_frostbound.attack_damage(tomb_damage_percent), freeze)
	_cooldowns[&"tomb"] = _stat(&"tomb_cooldown")
	_frostbound.on_attack(&"tomb")
	shake(8.0, 0.35)


func _exit_tree() -> void:
	cancel()


# The ability's numbers after mutations: the exports above are their bases
# (NelvarFrostbound._ability_stat_bases), the damage stats multiply the percents.
func _stat(stat: StringName) -> float:
	return _frostbound.stats.value(stat)


# Направление на курсор (или на `at`) от Застывшего.
func _toward(at: Vector2) -> Vector2:
	var target := at if at.is_finite() else _frostbound.get_global_mouse_position()
	var offset := target - _frostbound.global_position
	return offset.normalized() if offset.length_squared() > 1.0 else _frostbound.aim_direction.normalized()


# --- тряска камеры ----------------------------------------------------------------

## Shakes the camera by up to `strength` world units, settling over `time` seconds.
func shake(strength: float, time: float) -> void:
	if strength >= _shake * (_shake_left / maxf(_shake_time, 0.001)):
		_shake = strength
		_shake_left = time
		_shake_time = time


func _update_shake(delta: float) -> void:
	var camera := _frostbound.camera
	if _shake_left <= 0.0:
		camera.offset = Vector2.ZERO
		return
	_shake_left = maxf(_shake_left - delta, 0.0)
	var power := _shake * _shake_left / _shake_time * GameSettingsScript.camera_shake_scale()
	camera.offset = Vector2(randf_range(-power, power), randf_range(-power, power)).round()
