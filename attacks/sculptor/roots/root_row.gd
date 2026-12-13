class_name NelvarRootRow
extends Node2D
## Корни (Shift, GDD §2.4.3): ряд корней от Ваятеля к курсору, length в длину и width в
## ширину; обрывается у стены. Пока ряд стоит, враги на земле в нём обездвижены
## (NelvarEnemy.apply_root: не ходят и не делают атак с перемещением, но атакуют с места)
## и раз в TICK получают урон. Враг, зашедший в ряд позже, тоже схвачен. Ряд стоит
## lifetime секунд и увядает; ряд один: новый заменяет старый (wither()); с картой уходит и он. Единственного корни не держат и не
## ранят; мини-босса (он слишком велик для них) не держат и не оплетают, но ранят.
##
## Корни, задевшие трещину Разлома (GDD §2.4.2), прорастают и вдоль неё (spread()): эти
## побеги — часть ряда, держат и ранят так же и увядают вместе с ним.
##
## Картинка (tools/gen_sculptor_attacks.py): по ряду на земле — клубки корней
## (root_clump.png: 4 формы, 0–3 вырастают, 4–5 шевелятся), кое-где над землёй торчат
## побеги (root_tendril.png, среди персонажей карты), на ногах схваченного — кольца
## (root_grip.png: 0–3 оплетают, 4–5 сжимают), поверх него.

const CLUMP := preload("res://attacks/sculptor/roots/root_clump.png")
const TENDRIL := preload("res://attacks/sculptor/roots/root_tendril.png")
const GRIP := preload("res://attacks/sculptor/roots/root_grip.png")
const SOUND := preload("res://assets/audio/sfx/sculptor_roots.tres")
const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const FRAMES := 6
const CLUMP_SHAPES := 4
const TENDRIL_SHAPES := 3
## Низ побега и кольца на листах.
const TENDRIL_FOOT := 23.0
const GRIP_FOOT := 16.0
## Клубок через столько единиц ряда, побег — через TENDRIL_STEP.
const CLUMP_STEP := 22.0
const TENDRIL_STEP := 48.0
## Ряд вырастает за GROW_TIME; шевелится со скоростью LOOP_FPS.
const GROW_TIME := 0.3
const LOOP_FPS := 4.0
## Урон раз в TICK секунд; хватка держит столько после последнего кадра в ряду.
const TICK := 0.5
const HOLD := 0.15
const WITHER_TIME := 0.4

## Урон за тик, % от базового (NelvarSculptor.attack_damage): считается в момент тика.
var damage_percent := 100.0
## Ряд стоит столько секунд, потом увядает сам.
var lifetime := 3.0
var _sculptor: NelvarSculptor
var _from := Vector2.ZERO
var _to := Vector2.ZERO
## Побеги вдоль трещин: пути по земле.
var _spreads: Array[PackedVector2Array] = []
var _width := 70.0
var _age := 0.0
var _tick := 0.0
var _withering := -1.0
## [Sprite2D, grows at]
var _parts: Array = []
## enemy instance id -> [NelvarEnemy, Sprite2D grip, age]
var _held := {}


## Grows the row in `world` from `from` along `direction`, `length` long (cut at a wall on
## `mask`), `width` wide.
func grow(sculptor: NelvarSculptor, world: Node, from: Vector2, direction: Vector2, length: float, width: float,
		mask: int) -> void:
	_sculptor = sculptor
	_width = width
	direction = direction.normalized()
	world.add_child(self)
	global_position = from
	if mask != 0:
		var query := PhysicsRayQueryParameters2D.create(from, from + direction * length, mask)
		var hit := get_world_2d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			length = maxf(from.distance_to(hit.position) - 12.0, 0.0)
	_from = from
	_to = from + direction * length
	var side := direction.orthogonal()
	var clumps := maxi(ceili(length / CLUMP_STEP), 1)
	for i in clumps:
		var t := (i + 0.5) / clumps
		var at := from.lerp(_to, t) + side * randf_range(-width * 0.25, width * 0.25)
		var clump := _sprite(CLUMP, CLUMP_SHAPES, -1.0)
		NelvarDevourerHits.lay_on_ground(world, clump)
		clump.global_position = at
		_parts.append([clump, GROW_TIME * t])
	var tendrils := maxi(floori(length / TENDRIL_STEP), 1)
	for i in tendrils:
		var t := (i + randf_range(0.3, 0.7)) / tendrils
		var at := from.lerp(_to, t) + side * randf_range(-width * 0.35, width * 0.35)
		var tendril := _sprite(TENDRIL, TENDRIL_SHAPES, TENDRIL_FOOT)
		NelvarSculptorHits.stand(world, tendril, at)
		_parts.append([tendril, GROW_TIME * t])
	NelvarOneShotSound.play(world, SOUND, from.lerp(_to, 0.3), -5.0)
	NelvarSculptorHits.dust(world, from.lerp(_to, 0.5), 18, length * 0.45)


## Roots grow along a crack of the Fault too: `path` from where the row touched it,
## `speed` units a second, after `delay` seconds.
func spread(path: PackedVector2Array, speed: float, delay: float) -> void:
	if _withering >= 0.0 or path.size() < 2:
		return
	var world := get_parent()
	if world == null:
		return
	_spreads.append(path)
	var along := 0.0
	var last := -INF
	for i in path.size():
		if i > 0:
			along += path[i - 1].distance_to(path[i])
		if along - last < CLUMP_STEP:
			continue
		last = along
		var clump := _sprite(CLUMP, CLUMP_SHAPES, -1.0)
		NelvarDevourerHits.lay_on_ground(world, clump)
		clump.global_position = path[i] + Vector2(randf_range(-6.0, 6.0), randf_range(-3.0, 3.0))
		_parts.append([clump, _age + delay + along / speed])
		if int(along / CLUMP_STEP) % 3 == 1:
			var tendril := _sprite(TENDRIL, TENDRIL_SHAPES, TENDRIL_FOOT)
			NelvarSculptorHits.stand(world, tendril, path[i])
			_parts.append([tendril, _age + delay + along / speed])


## The paths the row covers: its own line and the cracks it spread along.
func paths() -> Array[PackedVector2Array]:
	var all: Array[PackedVector2Array] = [PackedVector2Array([_from, _to])]
	all.append_array(_spreads)
	return all


func _sprite(sheet: Texture2D, rows: int, foot: float) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = sheet
	sprite.hframes = FRAMES
	sprite.vframes = rows
	sprite.frame_coords = Vector2i(0, randi() % rows)
	sprite.scale = Vector2.ONE * TEXEL
	sprite.flip_h = randf() < 0.5
	sprite.visible = false
	if foot >= 0.0:
		sprite.offset = Vector2(0.0, sheet.get_height() / float(rows) / 2.0 - foot)
	return sprite


## How far `point` is from the row (its line or a crack it spread along).
func distance_to(point: Vector2) -> float:
	var best := point.distance_to(Geometry2D.get_closest_point_to_segment(point, _from, _to))
	for path in _spreads:
		for i in range(1, path.size()):
			best = minf(best, point.distance_to(Geometry2D.get_closest_point_to_segment(point, path[i - 1], path[i])))
	return best


## Where the row starts and ends (cut at a wall).
func ends() -> PackedVector2Array:
	return PackedVector2Array([_from, _to])


## True if `point` is within the row.
func covers(point: Vector2) -> bool:
	return _withering < 0.0 and distance_to(point) <= _width * 0.5


## Enemies the row holds now.
func held_count() -> int:
	return _held.size()


## A new row took its place: it lets go and withers into the ground.
func wither() -> void:
	if _withering >= 0.0:
		return
	_withering = 0.0
	for entry: Array in _held.values():
		if is_instance_valid(entry[1]):
			(entry[1] as Node).queue_free()
	_held.clear()


func _physics_process(delta: float) -> void:
	if _withering >= 0.0 or _age < GROW_TIME * 0.5:
		return
	var tree := get_tree()
	var seen := {}
	for node in tree.get_nodes_in_group(&"enemies"):
		if not NelvarSculptorHits.is_ground_enemy(node):
			continue
		var enemy := node as NelvarEnemy
		if not covers(enemy.global_position):
			continue
		var boss := enemy is NelvarMiniBoss
		if not boss:
			enemy.apply_root(HOLD)
		var id := enemy.get_instance_id()
		seen[id] = true
		if not _held.has(id):
			_catch(enemy, not boss)
	# Ушли из ряда, умерли или исчезли — кольца долой.
	for id: int in _held.keys():
		var entry: Array = _held[id]
		if seen.has(id) and is_instance_valid(entry[0]):
			continue
		if is_instance_valid(entry[1]):
			(entry[1] as Node).queue_free()
		_held.erase(id)
	_tick += delta
	if _tick >= TICK:
		_tick -= TICK
		_hurt_held()


## In the row: hurt every TICK; `gripped` — held, with the rings on its feet.
func _catch(enemy: NelvarEnemy, gripped: bool) -> void:
	if not gripped:
		_held[enemy.get_instance_id()] = [enemy, null, 0.0]
		return
	var grip := Sprite2D.new()
	grip.texture = GRIP
	grip.hframes = FRAMES
	grip.scale = Vector2.ONE * TEXEL
	grip.offset = Vector2(0.0, GRIP.get_height() / 2.0 - GRIP_FOOT)
	grip.z_index = 1
	enemy.add_child(grip)
	_held[enemy.get_instance_id()] = [enemy, grip, 0.0]


func _hurt_held() -> void:
	if not is_instance_valid(_sculptor) or _held.is_empty():
		return
	var damage := _sculptor.attack_damage(damage_percent)
	for entry: Array in _held.values().duplicate():
		var enemy: NelvarEnemy = entry[0]
		if is_instance_valid(enemy) and not enemy.is_dead():
			enemy.take_damage(damage)


func _process(delta: float) -> void:
	_age += delta
	if _withering < 0.0 and _age >= lifetime:
		wither()
	var loop := 4 + int(_age * LOOP_FPS) % 2
	for entry: Array in _parts:
		var sprite: Sprite2D = entry[0]
		if not is_instance_valid(sprite):
			continue
		var since: float = _age - entry[1]
		if since < 0.0:
			continue
		sprite.visible = true
		var column := mini(int(since / 0.25 * 4.0), 3) if since < 0.25 else loop
		sprite.frame_coords = Vector2i(column, sprite.frame_coords.y)
	for entry: Array in _held.values():
		var grip := entry[1] as Sprite2D
		if not is_instance_valid(grip):
			continue
		entry[2] += delta
		var held: float = entry[2]
		grip.frame = mini(int(held / 0.2 * 4.0), 3) if held < 0.2 else loop
	if _withering < 0.0:
		return
	_withering += delta
	var fade := clampf(1.0 - _withering / WITHER_TIME, 0.0, 1.0)
	for entry: Array in _parts:
		if is_instance_valid(entry[0]):
			(entry[0] as CanvasItem).modulate = Color(0.75, 0.7, 0.6, fade)
	if _withering >= WITHER_TIME:
		queue_free()


func _exit_tree() -> void:
	for entry: Array in _parts:
		if is_instance_valid(entry[0]):
			(entry[0] as Node).queue_free()
	for entry: Array in _held.values():
		if is_instance_valid(entry[1]):
			(entry[1] as Node).queue_free()
	_parts.clear()
	_held.clear()
