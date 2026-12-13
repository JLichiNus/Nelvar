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
## The crowd at threat step 2 (NelvarThreat): the other steps scale it.
@export var initial_count: int = 25
@export var max_alive: int = 15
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

## The share of max_alive allowed at once: a mini-boss's fight halves the crowd round it.
var limit_scale := 1.0
## Where and what appears. The map seeds it from its visit (NelvarLocation), random otherwise.
var rng := RandomNumberGenerator.new()
var _spawn_time_left := 0.0
## Земля карты; null — тестовая сцена без карты.
var _ground: NelvarGround
## enemy_scene as a kind, when enemy_kinds is empty.
var _single_kind: NelvarEnemyKind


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
	_spawn_time_left = current_interval()
	set_process(true)


## The map's number in the run, from 1, as its enemies get it (NelvarEnemy.location_number):
## the threat step, else the player's run's visits (1 outside a run).
func map_number() -> int:
	if threat > 0:
		return threat
	return NelvarRunState.map_number_of(player)


func _initial_count() -> int:
	return NelvarThreat.count(threat, initial_count) if threat > 0 else initial_count


## How many may be alive at once at this threat step, before a mini-boss's limit_scale.
func current_max_alive() -> int:
	return NelvarThreat.count(threat, max_alive) if threat > 0 else max_alive


## Seconds between spawns at this threat step.
func current_interval() -> float:
	return NelvarThreat.interval(threat, spawn_interval) if threat > 0 else spawn_interval


## `kind`'s own cap at this threat step (0: none).
func cap_of(kind: NelvarEnemyKind) -> int:
	return NelvarThreat.cap(threat, kind.max_alive) if threat > 0 else kind.max_alive


## The map's ground its enemies get (null in the test arena).
func get_ground() -> NelvarGround:
	return _ground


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
	_spawn_time_left = current_interval()
	_try_spawn()


func _try_spawn() -> void:
	var room := roundi(current_max_alive() * limit_scale) - _alive_count()
	if room <= 0:
		return
	var kind := _pick_kind(room)
	if kind == null:
		return
	var point: Variant = _pick_spawn_point(kind)
	if point == null:
		return
	var count := mini(rng.randi_range(kind.group.x, maxi(kind.group.x, kind.group.y)), room)
	var cap := cap_of(kind)
	if cap > 0:
		count = mini(count, cap - _alive_of(kind.scene))
	_spawn_group_at(kind, point, count)


## A group of `kind` (its own group size) at a spawn point round the player, past the
## caps: what a map calls in (the thicket's enraged ants). Empty when no point fitted.
func spawn_group(kind: NelvarEnemyKind) -> Array[NelvarEnemy]:
	var point: Variant = _pick_spawn_point(kind)
	if point == null:
		return []
	return _spawn_group_at(kind, point, rng.randi_range(kind.group.x, maxi(kind.group.x, kind.group.y)))


## Brings `count` of `kind` at `point`, gathered into one group.
func _spawn_group_at(kind: NelvarEnemyKind, point: Vector2, count: int) -> Array[NelvarEnemy]:
	# A group stands in a line running away from the player, the first nearest.
	var away := Vector2.from_angle(rng.randf() * TAU)
	if is_instance_valid(player) and point != player.global_position:
		away = player.global_position.direction_to(point)
	var group: Array[NelvarEnemy] = []
	for i in count:
		var at := point + away * kind.group_spacing * i
		if i > 0 and _ground != null and not _fits(kind, at):
			break
		var enemy := _spawn_one(kind, at)
		if enemy == null:
			break
		group.append(enemy)
	if group.size() > 1:
		group[0].gather(group)
	return group


func _spawn_one(kind: NelvarEnemyKind, point: Vector2) -> NelvarEnemy:
	var node := kind.scene.instantiate()
	var enemy := node as NelvarEnemy
	if enemy == null:
		push_warning("Сцена врага должна начинаться с NelvarEnemy.")
		node.free()
		return null
	enemy.position = to_local(point)
	enemy.ground = _ground
	enemy.location_number = map_number()
	dress(enemy, kind)
	add_child(enemy)
	enemy.play_spawn_animation(appear_duration)
	return enemy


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


## A kind by weight among those with room for their least group: below their own cap by
## that many and the whole spawner by `room`, and not of a later threat step.
func _pick_kind(room: int) -> NelvarEnemyKind:
	if enemy_kinds.is_empty():
		if _single_kind == null or _single_kind.scene != enemy_scene:
			_single_kind = NelvarEnemyKind.new()
			_single_kind.scene = enemy_scene
		return _single_kind if enemy_scene != null else null
	var alive := {}
	for enemy in get_tree().get_nodes_in_group("enemies"):
		var path: String = enemy.scene_file_path
		alive[path] = int(alive.get(path, 0)) + _heads(enemy)
	var open: Array[NelvarEnemyKind] = []
	var total := 0.0
	for kind in enemy_kinds:
		if kind == null or kind.scene == null or kind.weight <= 0.0:
			continue
		if threat > 0 and threat < kind.min_threat:
			continue
		var least := maxi(kind.group.x, 1)
		if least > room:
			continue
		var cap := cap_of(kind)
		if cap > 0 and int(alive.get(kind.scene.resource_path, 0)) + least > cap:
			continue
		open.append(kind)
		total += kind.weight
	var roll := rng.randf() * total
	for kind in open:
		roll -= kind.weight
		if roll <= 0.0:
			return kind
	return open.back() if not open.is_empty() else null


func _alive_of(scene: PackedScene) -> int:
	var count := 0
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy.scene_file_path == scene.resource_path:
			count += _heads(enemy)
	return count


## Enemies alive, by head_count(): a clump of three Snowballs is three, so breaking it
## takes nobody over max_alive.
func _alive_count() -> int:
	# Мёртвый враг сразу выходит из группы, поэтому его место освобождается.
	var count := 0
	for enemy in get_tree().get_nodes_in_group("enemies"):
		count += _heads(enemy)
	return count


static func _heads(node: Node) -> int:
	var enemy := node as NelvarEnemy
	return enemy.head_count() if enemy != null else 1


func _pick_spawn_point(kind: NelvarEnemyKind) -> Variant:
	if _ground != null:
		return _pick_world_spawn_point(kind)
	# The test scene has no lava to swim in and no sky past an edge.
	if kind.swims or kind.sky:
		return null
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


## Room for one of `kind` at the point: land, or lava for a swimmer, the open sky for
## one that lives past the edge; land under a dark ceiling for one that lives on it.
func _fits(kind: NelvarEnemyKind, point: Vector2) -> bool:
	if kind.swims:
		return _ground.can_swim_at(point, spawn_clearance)
	if kind.sky:
		var gap := _ground.sky_gap(point, kind.sky_room.y)
		return gap >= kind.sky_room.x and gap < kind.sky_room.y
	if kind.ceiling and _ground.ceiling_at(point) < 0:
		return false
	return _ground.can_spawn_at(point, maxf(spawn_clearance, kind.spawn_room))


func _pick_world_spawn_point(kind: NelvarEnemyKind) -> Variant:
	var center := _ground.spawn_position
	if is_instance_valid(player):
		center = player.global_position
	var max_distance := maxf(max_distance_from_player, min_distance_from_player)
	for _attempt in maxi(world_spawn_attempts, 1):
		var point := center + Vector2.from_angle(rng.randf() * TAU) \
			* rng.randf_range(min_distance_from_player, max_distance)
		if not _fits(kind, point):
			continue
		if is_instance_valid(player) and not kind.swims and not kind.sky:
			var walk := _ground.path_distance(point)
			if walk >= 0.0 and (walk > max_path_distance
					or walk > point.distance_to(player.global_position) * max_path_ratio):
				continue
		return point
	return null
