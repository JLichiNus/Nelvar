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
## The crowd on the run's first map; later maps grow it by the tables below.
@export var initial_count: int = 25
@export var max_alive: int = 15
@export var spawn_interval: float = 2.5
@export var min_distance_from_player: float = 450.0
@export var spawn_area := Rect2(80, 80, 3296, 1784)
@export var spawn_attempts: int = 10

@export_category("Growth by map")
## The crowd grows with the map's number (GDD §6.2), whatever the reality: entry n−1 is map
## n, the last holds past the end. Each table is read as a share of its first entry, which
## scales the spawner's own number (max_alive, spawn_interval, initial_count): the default
## spawner gets the very numbers in the tables. Every kind's own cap grows as max_alive.
@export var max_alive_by_map := PackedInt32Array([15, 17, 20, 23])
@export var spawn_interval_by_map := PackedFloat32Array([2.5, 2.2, 1.9, 1.6])
@export var initial_count_by_map := PackedInt32Array([25, 27, 30, 33])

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
## The map's number in the run, from 1 (the map sets it from its visit, the console's /map);
## 0: the player's run counts it. Its enemies get it (NelvarEnemy.location_number).
var location_number := 0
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
	for _i in roundi(initial_count * _growth_of(initial_count_by_map)):
		_try_spawn()
	_spawn_time_left = current_interval()
	set_process(true)


## The map's number in the run, from 1: as the map set it, else the player's run's.
func map_number() -> int:
	if location_number > 0:
		return location_number
	return NelvarRunState.map_number_of(player)


## How many may be alive at once on this map, before a mini-boss's limit_scale.
func current_max_alive() -> int:
	return roundi(max_alive * _crowd_growth())


## Seconds between spawns on this map.
func current_interval() -> float:
	return spawn_interval * _growth_of(spawn_interval_by_map)


## `kind`'s own cap on this map (0: none): it grows as max_alive does, or the whole growth
## would go to the kinds with no cap of their own (the Hopper).
func cap_of(kind: NelvarEnemyKind) -> int:
	if kind.max_alive <= 0:
		return 0
	return maxi(roundi(kind.max_alive * _crowd_growth()), kind.max_alive)


func _crowd_growth() -> float:
	return _growth_of(max_alive_by_map)


## The table's entry for this map as a share of its first (1 for an empty table).
func _growth_of(table: Variant) -> float:
	var size: int = table.size()
	if size == 0 or float(table[0]) <= 0.0:
		return 1.0
	return float(table[clampi(map_number() - 1, 0, size - 1)]) / float(table[0])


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
		var enemy := _spawn_one(kind.scene, at)
		if enemy == null:
			break
		group.append(enemy)
	if group.size() > 1:
		group[0].gather(group)
	return group


func _spawn_one(scene: PackedScene, point: Vector2) -> NelvarEnemy:
	var node := scene.instantiate()
	var enemy := node as NelvarEnemy
	if enemy == null:
		push_warning("Сцена врага должна начинаться с NelvarEnemy.")
		node.free()
		return null
	enemy.position = to_local(point)
	enemy.ground = _ground
	enemy.location_number = map_number()
	add_child(enemy)
	enemy.play_spawn_animation(appear_duration)
	return enemy


## A kind by weight among those with room for their least group: below their own cap by
## that many and the whole spawner by `room`.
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
