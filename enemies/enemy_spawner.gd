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

@export_category("Crowd round the player")
## On a map max_alive counts only the enemies near the player: no further than this in a
## straight line and, in a maze (ground.path_distance), than near_walk on foot. The ones
## left behind wait to be recycled and hold no place in the crowd.
@export var near_distance: float = 1500.0
@export var near_walk: float = 2200.0
## All the enemies on a map at once, near or not: max_alive times this.
@export var total_scale: float = 2.0
## One of the spawner's own enemies that has stayed away from the player (not near) and
## off the screen this long leaves quietly: no kill, no Rejection share; its place goes to
## a new one by the player. 0 — never.
@export var recycle_time: float = 7.0
## The screen grown by this on each side still counts as seen.
@export var recycle_view_margin: float = 160.0
## Fewer near than this share of the crowd: the next spawn comes after catch_up_interval,
## not the threat step's interval, till the crowd is back.
@export_range(0.0, 1.0) var catch_up_share: float = 0.5
@export var catch_up_interval: float = 0.5

@export_category("Version Mark")
## A Version Mark's trial (GDD §3.7, set_focus()): the wave comes from a ring this far round
## the mark instead of round the player, no nearer to the player than focus_gap.
@export var focus_ring := Vector2(420.0, 800.0)
@export var focus_gap: float = 300.0
## The crowd near the player this many times larger while the trial holds, and the spawns
## at least this often.
@export var focus_crowd: float = 1.3
@export var focus_interval: float = 1.0
## The share of the trial's spawns that are the mark's guests (NelvarGuestKinds), when it
## brings any.
@export_range(0.0, 1.0) var guest_share: float = 0.5

@export_category("Nests")
## Гнёзда (GDD §3.8, add_nest()): while the player is within nest_reach of a whole nest, its
## kind weighs nest_weight times as much and nest_cap more of it may be alive (on a kind with
## a cap), two near ones no more than one; a broken nest's kind weighs broken_nest_weight times as much to the end of the map.
@export var nest_reach: float = 900.0
@export var nest_weight: float = 3.0
@export var nest_cap: int = 2
@export var broken_nest_weight: float = 0.5
## A whole nest's guards (call_guards()): once the player is within guard_call of it, a few of
## its kind (NelvarNest.guard) stand round it guard_ring beyond its body, waiting for them —
## off the screen, or anyway once the player is within guard_force.
@export var guard_call: float = 1300.0
@export var guard_force: float = 800.0
@export var guard_ring := Vector2(60.0, 120.0)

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
## How long each of the spawner's own enemies has been away and unseen (recycle_time).
var _away_time := {}
var _recycle_left := 0.0

const RELEASE_SHARE_USEC := 4000
## How often the enemies away are looked at (seconds).
const RECYCLE_STEP := 0.5
## Guests out of a mark's light may come past a full crowd by this many.
const GUEST_ROOM := 6
## Points tried round a nest for its guards.
const GUARD_SPOTS := 12

## Where a Version Mark's trial brings the wave (set_focus()); INF: round the player.
var _focus := Vector2.INF
## The kinds of the mark's version's reality it brings with the map's own (set_focus()).
var _guests: Array[NelvarEnemyKind] = []
## The map's nests (add_nest()), whole or broken.
var _nests: Array[NelvarNest] = []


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
	if not _open(ground):
		return
	for _i in _initial_count():
		_try_spawn()
	_go_on()


## The ground the enemies come on; false with no enemies to bring.
func _open(ground: NelvarGround) -> bool:
	if enemy_scene == null and enemy_kinds.is_empty():
		push_warning("Не назначена сцена врага для спавнера.")
		return false
	_ground = ground
	return true


## After the first wave: the rest one by one.
func _go_on() -> void:
	_spawn_time_left = next_interval()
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


## `kind`'s own cap at this threat step (0: none), nest_cap more while the player is near
## a whole nest of it.
func cap_of(kind: NelvarEnemyKind) -> int:
	var cap := NelvarThreat.cap(threat, kind.max_alive) if threat > 0 else kind.max_alive
	if cap > 0 and _near_nest_of(kind):
		cap += nest_cap
	return cap


## A nest of the map (NelvarNest): its kind comes as nest_weight and nest_cap say while the
## player is near it whole, and broken_nest_weight once it is broken.
func add_nest(nest: NelvarNest) -> void:
	if not _nests.has(nest):
		_nests.append(nest)


func nests() -> Array[NelvarNest]:
	var kept: Array[NelvarNest] = []
	for nest in _nests:
		if is_instance_valid(nest):
			kept.append(nest)
	_nests = kept
	return kept


## How many times its own weight `kind` weighs now: nest_weight near a whole nest of it
## (once, however many are near), broken_nest_weight for each broken one.
func nest_scale(kind: NelvarEnemyKind) -> float:
	var factor := 1.0
	for nest in nests():
		if nest.breeds() != kind.scene.resource_path:
			continue
		if nest.broken:
			factor *= broken_nest_weight
	return factor * nest_weight if _near_nest_of(kind) else factor


## A nest's defenders: `count` of its kind at `point`, past a full crowd but under the
## kind's cap (cap_of(): nest_cap more by the nest). Empty when none fits there.
func spawn_from_nest(nest: NelvarNest, point: Vector2, count: int) -> Array[NelvarEnemy]:
	var kind := nest.kind
	if kind == null or kind.scene == null:
		return []
	var cap := cap_of(kind)
	if cap > 0:
		count = mini(count, cap - _alive_of(kind.scene))
	if count <= 0 or _ground != null and not _fits(kind, point):
		return []
	return _spawn_group_at(kind, point, count)


## The guards of every whole nest the player has come within guard_call of, once a nest:
## when its ring is off the screen, or the player is within guard_force.
func call_guards() -> void:
	if not is_instance_valid(player):
		return
	var view := Rect2()
	for nest in nests():
		if nest.broken or nest.guarded or nest.held:
			continue
		var distance := player.global_position.distance_to(nest.global_position)
		if distance > guard_call:
			continue
		if distance > guard_force:
			if not view.has_area():
				view = _seen_rect()
			if view.grow(nest.radius + guard_ring.y).has_point(nest.global_position):
				continue
		place_guards(nest)


## A nest's guards: NelvarNest.guard of its kind, spread round it on the ground they fit
## (lava for the sharks), past a full crowd and the kind's cap, waiting for the player
## (NelvarEnemy.guarding) and gathered as one group. The nest has them in its guards.
func place_guards(nest: NelvarNest) -> Array[NelvarEnemy]:
	nest.guarded = true
	var kind := nest.kind
	var guards: Array[NelvarEnemy] = []
	if kind == null or kind.scene == null:
		return guards
	var count := nest.guard
	var spots := _guard_spots(nest, kind)
	# As evenly round as the spots that fit allow.
	var step := float(spots.size()) / maxf(count, 1.0)
	for i in mini(count, spots.size()):
		var enemy := _spawn_one(kind, spots[floori(i * step)])
		if enemy == null:
			break
		enemy.guarding = true
		guards.append(enemy)
	if guards.size() > 1:
		guards[0].gather(guards)
	nest.guards = guards
	return guards


## Twelve points round the nest (each the first of three distances in guard_ring that fits),
## in turn round it from a random side.
func _guard_spots(nest: NelvarNest, kind: NelvarEnemyKind) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	var base := rng.randf() * TAU
	var middle := (guard_ring.x + guard_ring.y) * 0.5
	for i in GUARD_SPOTS:
		var out := Vector2.from_angle(base + TAU * i / GUARD_SPOTS)
		for gap: float in [middle, guard_ring.x, guard_ring.y]:
			var point := nest.global_position + out * (nest.radius + gap)
			if _ground == null or _fits(kind, point):
				spots.append(point)
				break
	return spots


## What the camera shows, grown by recycle_view_margin.
func _seen_rect() -> Rect2:
	var viewport := get_viewport()
	return (viewport.get_canvas_transform().affine_inverse() * viewport.get_visible_rect()) \
		.grow(recycle_view_margin)


func _near_nest_of(kind: NelvarEnemyKind) -> bool:
	if kind == null or kind.scene == null:
		return false
	for nest in nests():
		if not nest.broken and nest.breeds() == kind.scene.resource_path and _near_nest(nest):
			return true
	return false


func _near_nest(nest: NelvarNest) -> bool:
	return is_instance_valid(player) \
		and player.global_position.distance_squared_to(nest.global_position) <= nest_reach * nest_reach


## The map's ground its enemies get (null in the test arena).
func get_ground() -> NelvarGround:
	return _ground


## The map made ahead is the one played now: the enemies come, as start() asked, the first
## wave over a few frames (the maps are changing: RELEASE_SHARE_USEC of each at most).
func release() -> void:
	held = false
	if not _start_asked:
		return
	_start_asked = false
	var ground := _held_ground
	_held_ground = null
	if not _open(ground):
		return
	var since := Time.get_ticks_usec()
	for _i in _initial_count():
		_try_spawn()
		if Time.get_ticks_usec() - since >= RELEASE_SHARE_USEC:
			await get_tree().process_frame
			since = Time.get_ticks_usec()
	_go_on()


func _process(delta: float) -> void:
	_recycle_left -= delta
	if _recycle_left <= 0.0:
		_recycle_left = RECYCLE_STEP
		var since := Time.get_ticks_usec()
		recycle(RECYCLE_STEP)
		call_guards()
		NelvarFrameSpans.spent(&"recycle and guards", since)
	_spawn_time_left -= delta
	if _spawn_time_left > 0.0:
		return
	_try_spawn()
	_spawn_time_left = next_interval()


## A Version Mark's trial (GDD §3.7): the enemies come from round `point` (focus_ring), the
## crowd larger and quicker (focus_crowd, focus_interval) until clear_focus(); `guests`
## (NelvarGuestKinds) come as guest_share of them, by weight among themselves, under their
## own caps. The next spawn comes soon.
func set_focus(point: Vector2, guests: Array[NelvarEnemyKind] = []) -> void:
	var fresh := not has_focus()
	_focus = point
	_guests = guests
	if fresh:
		_spawn_time_left = minf(_spawn_time_left, catch_up_interval)


func clear_focus() -> void:
	_focus = Vector2.INF
	_guests = []


## A group of the trial's guests that comes out at `point` (the mark's light), past a full
## crowd (by up to GUEST_ROOM) but under the guests' own caps; nothing when no trial holds,
## it brings no guests, or none fits there.
func spawn_guests_at(point: Vector2) -> Array[NelvarEnemy]:
	var room := maxi(free_room(), GUEST_ROOM)
	if not has_focus() or _guests.is_empty():
		return []
	var kind := _pick_from(_guests, room)
	if kind == null or _ground != null and not _fits(kind, point):
		return []
	return _spawn_group_at(kind, point, _group_count(kind, room))


func has_focus() -> bool:
	return _focus != Vector2.INF


## Seconds to the next spawn: catch_up_interval while the crowd round the player is thin
## (catch_up_share), else the threat step's interval (focus_interval at most in a trial).
func next_interval() -> float:
	var interval := current_interval()
	if has_focus():
		interval = minf(interval, focus_interval)
	var crowd := current_max_alive() * limit_scale * _crowd_scale()
	if crowd > 0.0 and near_count() < crowd * catch_up_share:
		return minf(catch_up_interval, interval)
	return interval


## Room for new enemies: the crowd near the player below max_alive (by limit_scale) and
## everyone on the map below its total. Without a map (the test arena) everyone is near.
func free_room() -> int:
	var crowd := roundi(current_max_alive() * limit_scale * _crowd_scale())
	if _ground == null:
		return crowd - _alive_count()
	var total := roundi(current_max_alive() * total_scale)
	return mini(crowd - near_count(), total - _alive_count())


## Enemies near the player (near_distance, near_walk), by head_count(); without a map,
## all of them.
func near_count() -> int:
	if _ground == null or not is_instance_valid(player):
		return _alive_count()
	var count := 0
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if _is_near(enemy as Node2D):
			count += _heads(enemy)
	return count


func _crowd_scale() -> float:
	return focus_crowd if has_focus() else 1.0


func _is_near(enemy: Node2D) -> bool:
	if enemy == null:
		return true
	var point := enemy.global_position
	if point.distance_squared_to(player.global_position) > near_distance * near_distance:
		return false
	var walk := _ground.path_distance(point)
	return walk < 0.0 or walk <= near_walk


## The spawner's own enemies that are not near the player and off the screen add `delta`
## to their time away; past recycle_time they leave quietly (no kill: _die() is not
## called). A near or seen one starts again from 0. Only on a map.
func recycle(delta: float) -> void:
	if _ground == null or recycle_time <= 0.0 or not is_instance_valid(player):
		_away_time.clear()
		return
	var view := _seen_rect()
	var away := {}
	for child in get_children():
		var enemy := child as NelvarEnemy
		# A mini-boss is never recycled (the console puts one here).
		# Nor is a nest's guard still waiting for the player.
		if enemy == null or enemy is NelvarMiniBoss or enemy.is_dead() or enemy.guarding \
				or not enemy.is_in_group(&"enemies"):
			continue
		if _is_near(enemy) or view.has_point(enemy.global_position):
			continue
		var time: float = _away_time.get(enemy, 0.0) + delta
		if time < recycle_time:
			away[enemy] = time
			continue
		enemy.remove_from_group(&"enemies")
		enemy.queue_free()
	_away_time = away


func _try_spawn() -> void:
	var since := Time.get_ticks_usec()
	_spawn_next()
	NelvarFrameSpans.spent(&"spawn", since)


func _spawn_next() -> void:
	var room := free_room()
	if room <= 0:
		return
	var kind: NelvarEnemyKind = null
	if has_focus() and not _guests.is_empty() and rng.randf() < guest_share:
		kind = _pick_from(_guests, room)
	if kind == null:
		kind = _pick_kind(room)
	if kind == null:
		return
	var point: Variant = _pick_spawn_point(kind)
	if point == null:
		return
	_spawn_group_at(kind, point, _group_count(kind, room))


## How many of `kind` come at once: its group size, within `room` and its own cap.
func _group_count(kind: NelvarEnemyKind, room: int) -> int:
	var count := mini(rng.randi_range(kind.group.x, maxi(kind.group.x, kind.group.y)), room)
	var cap := cap_of(kind)
	if cap > 0:
		count = mini(count, cap - _alive_of(kind.scene))
	return count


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
	return _pick_from(enemy_kinds, room)


## A kind of `kinds` by weight, as _pick_kind() says.
func _pick_from(kinds: Array[NelvarEnemyKind], room: int) -> NelvarEnemyKind:
	var alive := {}
	for enemy in get_tree().get_nodes_in_group("enemies"):
		var path: String = enemy.scene_file_path
		alive[path] = int(alive.get(path, 0)) + _heads(enemy)
	var open: Array[NelvarEnemyKind] = []
	var total := 0.0
	for kind in kinds:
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
		total += kind.weight * nest_scale(kind)
	var roll := rng.randf() * total
	for kind in open:
		roll -= kind.weight * nest_scale(kind)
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


## A nest's guard still waiting (NelvarEnemy.guarding) is no one yet: not in the crowd, not
## in its kind's cap.
static func _heads(node: Node) -> int:
	var enemy := node as NelvarEnemy
	if enemy == null:
		return 1
	return 0 if enemy.guarding else enemy.head_count()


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
	var ring := Vector2(min_distance_from_player, maxf(max_distance_from_player, min_distance_from_player))
	if has_focus():
		center = _focus
		ring = focus_ring
	for _attempt in maxi(world_spawn_attempts, 1):
		var point := center + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(ring.x, ring.y)
		if not _fits(kind, point):
			continue
		if has_focus() and is_instance_valid(player) \
				and point.distance_to(player.global_position) < focus_gap:
			continue
		if is_instance_valid(player) and not kind.swims and not kind.sky:
			var walk := _ground.path_distance(point)
			if walk >= 0.0 and (walk > max_path_distance
					or walk > point.distance_to(player.global_position) * max_path_ratio):
				continue
		return point
	return null
