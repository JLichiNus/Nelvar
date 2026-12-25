class_name NelvarSculptorAbilities
extends Node
## Способности Ваятеля (sculptor.tscn, узел Abilities; GDD §2.4.3): Молот (ЛКМ), Гряда
## шипов (ПКМ), Корни (Shift), Частокол (R) — их перезарядки, замахи, урон и запуск; сами
## атаки — attacks/sculptor/. Ещё здесь Разлом (GDD §2.4.2) — трещины на земле, которые
## кладут Молот, Гряда и Частокол, и их взрыв (detonate()), — и тряска камеры от тяжёлых
## ударов.
##
## Каждая способность сперва взрывает трещины, которые задела её форма (вместе со всей
## связанной с ними сетью), и только потом кладёт свою: её же удар её не взрывает.
##
## Ваятель зовёт update() из своего _process (перезарядки), try_* — по кнопкам; замахи
## идут в своём _physics_process. Пока идёт замах Молота, замах Гряды или стойка
## Частокола, другие способности ждут; замедление от них — speed_scale().

const GameSettingsScript := preload("res://core/game_settings.gd")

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
## Ряд стоит столько секунд, потом увядает.
@export var roots_duration := 3.0
@export var roots_length := 520.0
@export var roots_width := 70.0

@export_category("Частокол")
@export var palisade_cooldown := 13.0
@export var palisade_radius := 380.0
@export var palisade_stance := 0.6
## Урон каждого из шипов под Единственным.
@export var palisade_boss_damage_percent := 1000.0
## Шип под обычным врагом, % от базового.
@export var palisade_damage_percent := 1500.0

@export_category("Разлом")
## Трещин на земле разом; новая вытесняет самую старую.
@export var fault_limit := 8
## Шипы вдоль трещины (Гряда, Частокол) и волна по ней (Молот), % от базового.
@export var fault_spike_percent := 400.0
@export var fault_wave_percent := 300.0
## Ширина полосы, которую бьёт взрыв трещины.
@export var fault_width := 60.0
## Скорость, с которой взрыв бежит по трещине, и задержка каждой следующей ступени сети.
@export var fault_speed := 1300.0
@export var fault_step_delay := 0.12
## Дуга трещины Молота: радиус — доля размаха; полуугол, градусы.
@export var fault_arc_share := 0.6
@export var fault_arc_angle := 50.0
## Кольцо Частокола: столько точек.
const RING_POINTS := 48
## Столько микросекунд за кадр физики уходит на кольцо Частокола, пока он в стойке.
const RING_WORK := 400

var _cooldowns := {&"hammer": 0.0, &"spikes": 0.0, &"roots": 0.0, &"palisade": 0.0}
var _hammer_left := 0.0
var _spikes_left := 0.0
var _spikes_aim := Vector2.RIGHT
var _palisade: NelvarPalisade
var _roots: NelvarRootRow
var _faults: Array[NelvarFault] = []
## Кольцо Частокола, которое готовится в стойке (целиком или куски, если его режут стены).
var _ring_ahead: Array[NelvarFault] = []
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
	# Кольцо раскладывается по чуть-чуть: всё разом в кадр удара — рывок.
	for fault in _ring_ahead:
		if not fault.work(RING_WORK):
			break


## The hammer is a held attack with a rate, not a cooldown: like Air's shot it always reads
## ready (0).
func cooldown_left(ability: StringName) -> float:
	if ability == &"hammer":
		return 0.0
	return _cooldowns.get(ability, 0.0)


## Standing in the Palisade's stance: the HUD shows it dark.
func is_active(ability: StringName) -> bool:
	return ability == &"palisade" and is_standing()


## One ability's cooldown is over at once (Кровавая цена).
func reset_cooldown(ability: StringName) -> void:
	if _cooldowns.has(ability):
		_cooldowns[ability] = 0.0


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
	_forget_ring()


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
	var origin := _sculptor.global_position
	var aim := _sculptor.aim_direction.normalized()
	var reach := _stat(&"hammer_reach")
	var blow := NelvarHammerBlow.new()
	world.add_child(blow)
	blow.strike(_sculptor, origin, aim, reach,
		_sculptor.attack_damage(hammer_damage_percent * _stat(&"hammer_damage")))
	var in_sector := func(point: Vector2) -> bool:
		var offset := point - origin
		return offset.length() <= reach and absf(aim.angle_to(offset)) <= NelvarHammerBlow.HALF_ANGLE
	detonate(in_sector, &"hammer")
	var arc := PackedVector2Array()
	var half := deg_to_rad(fault_arc_angle)
	for k in 9:
		arc.append(origin + Vector2.from_angle(aim.angle() + lerpf(-half, half, k / 8.0)) * reach * fault_arc_share)
	lay_fault(arc, false, origin, &"hammer")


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
	var from := _sculptor.global_position
	var ridge := NelvarSpikeRidge.new()
	ridge.cast(_sculptor, world, from, _spikes_aim, _stat(&"spikes_length"), spikes_width,
		_sculptor.attack_damage(spikes_damage_percent * _stat(&"spikes_damage")), _sculptor.sight_mask)
	var end := ridge.end_point()
	detonate(_along(from, end, spikes_width), &"spikes")
	# Трещина — от первого шипа до последнего.
	var start := from + _spikes_aim * minf(NelvarSpikeRidge.STEP * 0.6, from.distance_to(end))
	if start.distance_to(end) > NelvarFault.STEP_MAX:
		lay_fault(PackedVector2Array([start, end]), false, from, &"spikes")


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
	_roots.lifetime = roots_duration
	_roots.grow(_sculptor, world, _sculptor.global_position, _toward(at), _stat(&"roots_length"), roots_width,
		_sculptor.sight_mask)
	var ends := _roots.ends()
	detonate(_along(ends[0], ends[1], roots_width), &"roots")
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
		_sculptor.attack_damage(palisade_damage_percent), _sculptor.attack_damage(palisade_boss_damage_percent))
	_forget_ring()
	for run in _seen_runs(_palisade_ring(), _palisade.global_position):
		_ring_ahead.append(NelvarFault.prepare(run, run.size() == RING_POINTS))
	_cooldowns[&"palisade"] = _stat(&"palisade_cooldown")
	_sculptor.on_attack(&"palisade")
	_sculptor.voice.palisade_stance.play()


func _on_palisade_released(_spikes: int) -> void:
	_sculptor.voice.palisade_stance.stop()
	_sculptor.on_attack(&"palisade_release")
	if not is_instance_valid(_palisade):
		return
	var center := _palisade.global_position
	var radii := palisade_radii()
	detonate(func(point: Vector2) -> bool: return ((point - center) / radii).length_squared() <= 1.0, &"spikes")
	lay_fault(_palisade_ring(), true, center, &"palisade")
	_forget_ring()


func _palisade_ring() -> PackedVector2Array:
	var radii := palisade_radii()
	var ring := PackedVector2Array()
	for k in RING_POINTS:
		ring.append(_palisade.global_position + Vector2.from_angle(TAU * k / RING_POINTS) * radii)
	return ring


# Что из заготовленного не легло на землю, не нужно.
func _forget_ring() -> void:
	for fault in _ring_ahead:
		fault.free()
	_ring_ahead.clear()


# Заготовленная трещина точно по `run`; иначе (стена открылась, кольцо стало больше) — новая.
func _made_fault(run: PackedVector2Array, closed: bool) -> NelvarFault:
	for fault in _ring_ahead:
		if fault.closed == closed and fault.path == run:
			_ring_ahead.erase(fault)
			return fault
	return NelvarFault.prepare(run, closed)


# --- Разлом -------------------------------------------------------------------------

## The cracks on the ground now that can still be touched, oldest first.
func faults() -> Array[NelvarFault]:
	var live: Array[NelvarFault] = []
	for fault in _faults:
		if is_instance_valid(fault) and fault.is_alive():
			live.append(fault)
	_faults = live
	return live.duplicate()


## Lays a crack along `path` (a ring if `closed`): only where it is seen from `origin` — a
## wall cuts it into pieces. `source` — the ability that laid it. The oldest cracks past
## fault_limit fade.
func lay_fault(path: PackedVector2Array, closed: bool, origin: Vector2, source := &"") -> void:
	var world := _sculptor.world_node()
	if world == null or path.size() < 2:
		return
	var runs := _seen_runs(path, origin)
	var whole := runs.size() == 1 and runs[0].size() == path.size()
	for run in runs:
		var fault := _made_fault(run, closed and whole)
		fault.place(world)
		fault.source = source
		_faults.append(fault)
	var live := faults()
	while live.size() > fault_limit:
		var oldest: NelvarFault = live.pop_front()
		oldest.vanish()
		_faults.erase(oldest)


# Куски `path`, которые видно из `origin`: стена режет его.
func _seen_runs(path: PackedVector2Array, origin: Vector2) -> Array[PackedVector2Array]:
	var mask := _sculptor.sight_mask
	var space := _sculptor.get_world_2d()
	var runs: Array[PackedVector2Array] = []
	var current := PackedVector2Array()
	for point in path:
		if mask == 0 or NelvarPlayer.sight_clear(space, origin, point, mask):
			current.append(point)
			continue
		if current.size() >= 2:
			runs.append(current)
		current = PackedVector2Array()
	if current.size() >= 2:
		runs.append(current)
	return runs


## Blows up every crack `touch` (Callable(Vector2) -> bool) holds for at one of its points,
## and every crack joined to those through crossings: spikes run along them (`kind`
## &"spikes"), a shock wave (&"hammer") or the roots of the row (&"roots"). Returns how
## many cracks went. The hammer does not set off a crack of its own blows by touching it
## (otherwise every blow in place would burst the last one): only through the network.
func detonate(touch: Callable, kind: StringName) -> int:
	var live := faults()
	var queue: Array = []
	var taken := {}
	for fault in live:
		if kind == &"hammer" and fault.source == &"hammer":
			continue
		var index := fault.touched_at(touch)
		if index >= 0:
			queue.append([fault, index, 0])
			taken[fault] = true
	var head := 0
	while head < queue.size():
		var entry: Array = queue[head]
		head += 1
		for other in live:
			if taken.has(other):
				continue
			var index := (entry[0] as NelvarFault).meets(other)
			if index >= 0:
				taken[other] = true
				queue.append([other, index, entry[2] + 1])
	if queue.is_empty():
		return 0
	var world := _sculptor.world_node()
	var hit := {}
	for entry: Array in queue:
		var fault: NelvarFault = entry[0]
		if world != null:
			for run in fault.runs_from(entry[1]):
				_blast(kind, world, run, entry[2] * fault_step_delay, hit)
		fault.burst()
		_faults.erase(fault)
	shake(6.0, 0.3)
	return queue.size()


func _blast(kind: StringName, world: Node, run: PackedVector2Array, delay: float, hit: Dictionary) -> void:
	match kind:
		&"spikes":
			NelvarSpikeRidge.new().erupt(_sculptor, world, run, fault_width,
				_sculptor.attack_damage(fault_spike_percent), fault_speed, delay, hit)
		&"hammer":
			NelvarFaultWave.new().run(_sculptor, world, run, fault_width,
				_sculptor.attack_damage(fault_wave_percent), 220.0, fault_speed, delay, hit)
		&"roots":
			var row := root_row()
			if row != null:
				row.spread(run, fault_speed, delay)


# Касание полосы шириной `width` от `from` до `to`.
static func _along(from: Vector2, to: Vector2, width: float) -> Callable:
	return func(point: Vector2) -> bool:
		return point.distance_to(Geometry2D.get_closest_point_to_segment(point, from, to)) <= width * 0.5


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
	var power := _shake * _shake_left / _shake_time * GameSettingsScript.camera_shake_scale()
	camera.offset = Vector2(randf_range(-power, power), randf_range(-power, power)).round()
