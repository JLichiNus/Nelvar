class_name NelvarSculptorAbilities
extends Node
## Способности Ваятеля (sculptor.tscn, узел Abilities; GDD §2.4.3): Молот (ЛКМ), Гряда
## шипов (ПКМ), Корни (Shift), Частокол (R) — их перезарядки, замахи, урон и запуск; сами
## атаки — attacks/sculptor/. Ещё здесь тряска камеры от тяжёлых ударов.
##
## Ваятель зовёт update() из своего _process (перезарядки), try_* — по кнопкам; замахи
## идут в своём _physics_process. Пока идёт замах Молота, замах Гряды или стойка
## Частокола, другие способности ждут; замедление от них — speed_scale().

@export_category("Молот")
## Пауза между ударами, считая замах.
@export var hammer_cooldown := 1.0
@export var hammer_damage_percent := 600.0
@export var hammer_windup := 0.35
## Радиус взмаха.
@export var hammer_reach := 170.0
## Скорость Ваятеля в замахе.
@export var hammer_slow := 0.5

@export_category("Гряда шипов")
@export var spikes_cooldown := 4.0
@export var spikes_damage_percent := 700.0
@export var spikes_windup := 0.25
@export var spikes_length := 450.0
@export var spikes_width := 60.0
@export var spikes_slow := 0.25

@export_category("Корни")
@export var roots_cooldown := 6.0
## Урон раз в NelvarRootRow.TICK.
@export var roots_damage_percent := 100.0
@export var roots_length := 520.0
@export var roots_width := 70.0

@export_category("Частокол")
@export var palisade_cooldown := 13.0
@export var palisade_radius := 380.0
@export var palisade_stance := 0.6
## Урон каждого из шипов под Единственным.
@export var palisade_boss_damage_percent := 1000.0

var _cooldowns := {&"hammer": 0.0, &"spikes": 0.0, &"roots": 0.0, &"palisade": 0.0}
var _hammer_left := 0.0
var _spikes_left := 0.0
var _spikes_aim := Vector2.RIGHT
var _palisade: NelvarPalisade
var _roots: NelvarRootRow
var _shake := 0.0
var _shake_left := 0.0
var _shake_time := 0.0

@onready var _sculptor := get_parent() as NelvarSculptor


## Every frame: cooldowns run at the attack rate, the camera settles.
func update(delta: float) -> void:
	var rate := _sculptor.attack_rate
	for ability: StringName in _cooldowns:
		# Перезарядка Частокола идёт после удара.
		if ability == &"palisade" and is_standing():
			continue
		_cooldowns[ability] = maxf(_cooldowns[ability] - delta * rate, 0.0)
	_update_shake(delta)


# Замахи идут сами, по кадрам физики: удар падает, даже если ввод не опрашивается.
func _physics_process(delta: float) -> void:
	if not is_instance_valid(_sculptor) or _sculptor.is_dead():
		return
	var rate := _sculptor.attack_rate
	if _hammer_left > 0.0:
		_hammer_left -= delta * rate
		if _hammer_left <= 0.0:
			_strike()
	if _spikes_left > 0.0:
		_spikes_left -= delta * rate
		if _spikes_left <= 0.0:
			_raise_ridge()


## The hammer is a held attack with a rate, not a cooldown: like Air's shot it always reads
## ready (0).
func cooldown_left(ability: StringName) -> float:
	if ability == &"hammer":
		return 0.0
	return _cooldowns.get(ability, 0.0)


## Standing in the Palisade's stance: the HUD shows it dark.
func is_active(ability: StringName) -> bool:
	return ability == &"palisade" and is_standing()


func reset_cooldowns() -> void:
	for ability: StringName in _cooldowns:
		_cooldowns[ability] = 0.0


## The Sculptor's speed now: slowed in a windup, rooted to the spot in the stance.
func speed_scale() -> float:
	if is_standing():
		return 0.0
	if _spikes_left > 0.0:
		return spikes_slow
	if _hammer_left > 0.0:
		return hammer_slow
	return 1.0


## The row of roots on the map now; null if none.
func root_row() -> NelvarRootRow:
	return _roots if is_instance_valid(_roots) else null


## Death or leaving: windups and the stance are called off.
func cancel() -> void:
	_hammer_left = 0.0
	_spikes_left = 0.0
	if is_standing():
		_palisade.cancel()
	_palisade = null


# --- Молот -----------------------------------------------------------------------

func try_hammer() -> void:
	if _cooldowns[&"hammer"] > 0.0 or _busy():
		return
	_hammer_left = hammer_windup
	_cooldowns[&"hammer"] = _stat(&"hammer_cooldown")
	_sculptor.on_attack(&"hammer")
	_sculptor.voice.hammer_swing.play()


func is_winding_up() -> bool:
	return _hammer_left > 0.0 or _spikes_left > 0.0


# Боёк падает: удар туда, куда Ваятель смотрит сейчас (за замах можно довернуть).
func _strike() -> void:
	_hammer_left = 0.0
	var world := _sculptor.world_node()
	if world == null:
		return
	var blow := NelvarHammerBlow.new()
	world.add_child(blow)
	blow.strike(_sculptor, _sculptor.global_position, _sculptor.aim_direction, _stat(&"hammer_reach"),
		_sculptor.attack_damage(hammer_damage_percent * _stat(&"hammer_damage")))


# --- Гряда шипов ----------------------------------------------------------------

## Toward the cursor; `at` (a test) aims there instead.
func try_spikes(at := Vector2.INF) -> void:
	if _cooldowns[&"spikes"] > 0.0 or _busy():
		return
	_spikes_aim = _toward(at)
	_spikes_left = spikes_windup
	_cooldowns[&"spikes"] = _stat(&"spikes_cooldown")
	_sculptor.on_attack(&"spikes")


func _raise_ridge() -> void:
	_spikes_left = 0.0
	var world := _sculptor.world_node()
	if world == null:
		return
	var ridge := NelvarSpikeRidge.new()
	ridge.cast(_sculptor, world, _sculptor.global_position, _spikes_aim, _stat(&"spikes_length"), spikes_width,
		_sculptor.attack_damage(spikes_damage_percent * _stat(&"spikes_damage")), _sculptor.sight_mask)


# --- Корни ------------------------------------------------------------------------

## Toward the cursor; `at` (a test) aims there instead. The old row withers.
func try_roots(at := Vector2.INF) -> void:
	if _cooldowns[&"roots"] > 0.0 or _busy():
		return
	var world := _sculptor.world_node()
	if world == null:
		return
	if is_instance_valid(_roots):
		_roots.wither()
	_roots = NelvarRootRow.new()
	_roots.damage_percent = roots_damage_percent * _stat(&"roots_damage")
	_roots.grow(_sculptor, world, _sculptor.global_position, _toward(at), _stat(&"roots_length"), roots_width,
		_sculptor.sight_mask)
	_cooldowns[&"roots"] = _stat(&"roots_cooldown")
	_sculptor.on_attack(&"roots")
	shake(3.0, 0.2)


# --- Частокол ---------------------------------------------------------------------

func is_standing() -> bool:
	return _palisade != null and is_instance_valid(_palisade) and _palisade.is_standing()


func palisade_radii() -> Vector2:
	var radius := _stat(&"palisade_radius")
	return Vector2(radius, radius * 0.5)


func try_palisade() -> void:
	# Без врагов в радиусе не срабатывает, перезарядка не тратится.
	if _cooldowns[&"palisade"] > 0.0 or _busy():
		return
	var world := _sculptor.world_node()
	if world == null:
		return
	var found := NelvarPalisade.targets(_sculptor.get_world_2d(), _sculptor.global_position, palisade_radii(),
		_sculptor.sight_mask)
	if not found.any(func(target: Node) -> bool: return NelvarDevourerHits.is_enemy(target)):
		return
	_palisade = NelvarPalisade.new()
	_palisade.released.connect(_on_palisade_released)
	_palisade.begin(_sculptor, world, _stat(&"palisade_radius"), palisade_stance,
		_sculptor.attack_damage(palisade_boss_damage_percent))
	_cooldowns[&"palisade"] = _stat(&"palisade_cooldown")
	_sculptor.on_attack(&"palisade")
	_sculptor.voice.palisade_stance.play()


func _on_palisade_released(_spikes: int) -> void:
	_sculptor.voice.palisade_stance.stop()
	_sculptor.on_attack(&"palisade_release")


# Во время замахов и стойки другие способности ждут.
func _busy() -> bool:
	return _hammer_left > 0.0 or _spikes_left > 0.0 or is_standing()


func _exit_tree() -> void:
	cancel()


# The ability's numbers after mutations: the exports above are their bases
# (NelvarSculptor._ability_stat_bases), the damage stats multiply the percents.
func _stat(stat: StringName) -> float:
	return _sculptor.stats.value(stat)


# Направление на курсор (или на `at`) от Ваятеля.
func _toward(at: Vector2) -> Vector2:
	var target := at if at.is_finite() else _sculptor.get_global_mouse_position()
	var offset := target - _sculptor.global_position
	return offset.normalized() if offset.length_squared() > 1.0 else _sculptor.aim_direction


# --- тряска камеры ----------------------------------------------------------------

## Shakes the camera by up to `strength` world units, settling over `time` seconds.
func shake(strength: float, time: float) -> void:
	if strength >= _shake * (_shake_left / maxf(_shake_time, 0.001)):
		_shake = strength
		_shake_left = time
		_shake_time = time


func _update_shake(delta: float) -> void:
	var camera := _sculptor.camera
	if _shake_left <= 0.0:
		camera.offset = Vector2.ZERO
		return
	_shake_left = maxf(_shake_left - delta, 0.0)
	var power := _shake * _shake_left / _shake_time
	camera.offset = Vector2(randf_range(-power, power), randf_range(-power, power)).round()
