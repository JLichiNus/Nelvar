class_name NelvarEnemySpawner
extends Node2D
## Без карты враги появляются в spawn_area (тестовая сцена). Карта передаёт
## start(ground) — свою землю (NelvarGround): враги появляются в кольце вокруг
## игрока там, где ground.can_spawn_at, и получают её как свою (NelvarEnemy.ground).


## The only kind when enemy_kinds is empty.
@export var enemy_scene: PackedScene
## Several kinds: each spawn picks one by weight among those below their cap.
@export var enemy_kinds: Array[NelvarEnemyKind] = []
@export var player: Node2D
# false — ждать вызова start(), например пока генерируется мир.
@export var auto_start: bool = true
## The map is made ahead (NelvarVisit.preview): start() brings no enemies until release().
var held := false
var _start_asked := false
var _held_ground: NelvarGround
@export var initial_count: int = 25
@export var max_alive: int = 25
@export var spawn_interval: float = 2.5
@export var min_distance_from_player: float = 450.0
@export var spawn_area := Rect2(80, 80, 3296, 1784)
@export var spawn_attempts: int = 10
## The threat step (NelvarThreat, GDD §6.2) the map sets from its visit before start():
## it scales the counts, the interval and the kinds' caps above, raises the enemies'
## health, holds back the kinds of later steps and tempers some. 0 — the numbers as set
## (the test arena).
@export_range(0, 4, 1) var threat := 0

@export_category("Generated world")
@export var max_distance_from_player: float = 1100.0
@export var world_spawn_attempts: int = 30
# Свободное место вокруг точки появления (радиус тела врага + запас).
@export var spawn_clearance: float = 28.0
# Лабиринт (ground.path_distance(point) не -1): путь пешком от игрока не длиннее
# прямой во столько раз и не длиннее max_path_distance — иначе прыгун окажется
# за стеной в соседнем ходе и не дойдёт.
@export var max_path_ratio: float = 1.6
@export var max_path_distance: float = 1700.0

@export_category("Visual")
@export var appear_duration: float = 0.3

## Where and what appears. The map seeds it from its visit (NelvarLocation), random otherwise.
var rng := RandomNumberGenerator.new()
var _spawn_time_left := 0.0
## Земля карты; null — тестовая сцена без карты.
var _ground: NelvarGround


func _init() -> void:
	rng.randomize()


func _ready() -> void:
	set_process(false)
	if auto_start:
		start()


func start(ground: NelvarGround = null) -> void:
	if held:
		_start_asked = true
		_held_ground = ground
		return
	if enemy_scene == null and enemy_kinds.is_empty():
		push_warning("Не назначена сцена врага для спавнера.")
		return
	_ground = ground
	for _i in _initial_count():
		_try_spawn()
	_spawn_time_left = _spawn_interval()
	set_process(true)


## The map made ahead is the one played now: the enemies come, as start() asked.
func release() -> void:
	held = false
	if _start_asked:
		_start_asked = false
		start(_held_ground)
		_held_ground = null


func _process(delta: float) -> void:
	_spawn_time_left -= delta
	if _spawn_time_left > 0.0:
		return
	_spawn_time_left = _spawn_interval()
	_try_spawn()


func _try_spawn() -> void:
	if _alive_count() >= _max_alive():
		return
	var kind := _pick_kind()
	# Every kind closed (at its cap or of a later step): none comes.
	if kind == null and not enemy_kinds.is_empty():
		return
	var scene := kind.scene if kind != null else enemy_scene
	if scene == null:
		return
	var point: Variant = _pick_spawn_point()
	if point == null:
		return
	var node := scene.instantiate()
	var enemy := node as NelvarEnemy
	if enemy == null:
		push_warning("Сцена врага должна начинаться с NelvarEnemy.")
		node.free()
		return
	enemy.position = to_local(point)
	enemy.ground = _ground
	dress(enemy, kind)
	add_child(enemy)
	enemy.play_spawn_animation(appear_duration)


## Makes `enemy` (not yet in the tree) as the threat step has it: more health and, for
## a `kind` with a tempered move, tempered by the step's share. The console dresses the
## enemies it calls up with no kind: health only.
func dress(enemy: NelvarEnemy, kind: NelvarEnemyKind = null) -> void:
	if threat <= 0:
		return
	enemy.max_health *= NelvarThreat.health(threat)
	if kind == null or not kind.tempered_move:
		return
	var share := NelvarThreat.tempered_share(threat)
	# The roll only where it can come out: the rest of the visit spawns as before.
	if share > 0.0 and rng.randf() < share:
		enemy.tempered = true


func _initial_count() -> int:
	return NelvarThreat.count(threat, initial_count) if threat > 0 else initial_count


func _max_alive() -> int:
	return NelvarThreat.count(threat, max_alive) if threat > 0 else max_alive


func _spawn_interval() -> float:
	return NelvarThreat.interval(threat, spawn_interval) if threat > 0 else spawn_interval


func _cap(kind: NelvarEnemyKind) -> int:
	return NelvarThreat.cap(threat, kind.max_alive) if threat > 0 else kind.max_alive


## null with no kinds: enemy_scene comes.
func _pick_kind() -> NelvarEnemyKind:
	if enemy_kinds.is_empty():
		return null
	var alive := {}
	for enemy in get_tree().get_nodes_in_group("enemies"):
		var path: String = enemy.scene_file_path
		alive[path] = int(alive.get(path, 0)) + 1
	var open: Array[NelvarEnemyKind] = []
	var total := 0.0
	for kind in enemy_kinds:
		if kind == null or kind.scene == null or kind.weight <= 0.0:
			continue
		if threat > 0 and threat < kind.min_threat:
			continue
		var cap := _cap(kind)
		if cap > 0 and int(alive.get(kind.scene.resource_path, 0)) >= cap:
			continue
		open.append(kind)
		total += kind.weight
	var roll := rng.randf() * total
	for kind in open:
		roll -= kind.weight
		if roll <= 0.0:
			return kind
	return open.back() if not open.is_empty() else null


func _alive_count() -> int:
	# Мёртвый враг сразу выходит из группы, поэтому его место освобождается.
	return get_tree().get_nodes_in_group("enemies").size()


func _pick_spawn_point() -> Variant:
	if _ground != null:
		return _pick_world_spawn_point()
	for _attempt in maxi(spawn_attempts, 1):
		var point := Vector2(
			rng.randf_range(spawn_area.position.x, spawn_area.end.x),
			rng.randf_range(spawn_area.position.y, spawn_area.end.y)
		)
		if (
			not is_instance_valid(player)
			or point.distance_to(player.global_position) >= min_distance_from_player
		):
			return point
	return null


func _pick_world_spawn_point() -> Variant:
	var center := _ground.spawn_position
	if is_instance_valid(player):
		center = player.global_position
	var max_distance := maxf(max_distance_from_player, min_distance_from_player)
	for _attempt in maxi(world_spawn_attempts, 1):
		var point := center + Vector2.from_angle(rng.randf() * TAU) \
			* rng.randf_range(min_distance_from_player, max_distance)
		if not _ground.can_spawn_at(point, spawn_clearance):
			continue
		if is_instance_valid(player):
			var walk := _ground.path_distance(point)
			if walk >= 0.0 and (walk > max_path_distance
					or walk > point.distance_to(player.global_position) * max_path_ratio):
				continue
		return point
	return null
