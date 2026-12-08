class_name NelvarSpikeRidge
extends Node2D
## Гряда шипов (ПКМ, GDD §2.4.3): от Ваятеля к курсору по земле один за другим вырываются
## каменные шипы — ряд длиной length и шириной width вырастает за GROW_TIME. Шип бьёт
## тех, кто рядом с ним, когда вырос; каждый враг задет один раз за гряду. Ряд обрывается
## у стены (на картах, где стены закрывают вид). Пузыри Свистуна шипы лопают.
##
## Тот же ряд бежит и по трещине Разлома (erupt(), GDD §2.4.2): вдоль пути, со своей
## скоростью и задержкой; враги, задетые одним взрывом сети, — общие (hit).
##
## Шип — лист spike.png (tools/gen_sculptor_attacks.py): 3 строки — формы, 8 кадров:
## 0–3 растёт, 3 стоит, 4–7 крошится. Шипы стоят среди персонажей карты (Actors) и
## сортируются с ними по низу.

const SHEET := preload("res://attacks/sculptor/spikes/spike.png")
const SOUND := preload("res://assets/audio/sfx/sculptor_spikes.tres")
const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const FRAMES := 8
const SHAPES := 3
## Низ шипа на листе: строка 31 из 34.
const FOOT := 31.0
## Шип через столько единиц ряда.
const STEP := 30.0
## Весь ряд вырастает за столько секунд; каждый шип растёт за SPIKE_GROW.
const GROW_TIME := 0.35
const SPIKE_GROW := 0.12
## Сколько шип стоит целым и за сколько крошится.
const HOLD := 0.55
const CRUMBLE := 0.3

var _sculptor: NelvarSculptor
var _damage := 0.0
var _width := 60.0
var _from := Vector2.ZERO
var _direction := Vector2.RIGHT
## Путь ряда: от начала до конца, и длина пути до каждой его точки.
var _path := PackedVector2Array()
var _dists := PackedFloat32Array()
var _length := 0.0
var _grow_time := GROW_TIME
var _mask := 0
var _age := 0.0
var _spawned := 0
var _debris := 5
## [Sprite2D, age]
var _spikes: Array = []
var _hit := {}


## Raises the ridge in `world` from `from` along `direction`, `length` long (cut at a
## wall on `mask`).
func cast(sculptor: NelvarSculptor, world: Node, from: Vector2, direction: Vector2, length: float, width: float,
		damage: float, mask: int) -> void:
	_sculptor = sculptor
	_damage = damage
	_width = width
	_from = from
	_direction = direction.normalized()
	_length = length
	_mask = mask
	world.add_child(self)
	global_position = from
	if mask != 0:
		var query := PhysicsRayQueryParameters2D.create(from, from + _direction * length, mask)
		var hit := get_world_2d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			_length = maxf(from.distance_to(hit.position) - 12.0, 0.0)
	_set_path(PackedVector2Array([from, from + _direction * maxf(_length, 0.01)]))
	NelvarOneShotSound.play(world, SOUND, from + _direction * _length * 0.4, -6.0)


## Spikes along a crack of the Fault: `path` from where it was touched, `speed` units a
## second, after `delay` seconds; `hit` is shared by the whole blast (each enemy once).
func erupt(sculptor: NelvarSculptor, world: Node, path: PackedVector2Array, width: float, damage: float,
		speed: float, delay: float, hit: Dictionary) -> void:
	_sculptor = sculptor
	_damage = damage
	_width = width
	_hit = hit
	_debris = 3
	world.add_child(self)
	_set_path(path)
	global_position = path[0]
	_from = path[0]
	_direction = (path[path.size() - 1] - path[0]).normalized()
	_grow_time = maxf(_length / speed, 0.05)
	_age = -delay
	if delay <= 0.05:
		NelvarOneShotSound.play(world, SOUND, path[0], -10.0)


## Where the ridge ends (cut at a wall).
func end_point() -> Vector2:
	return _point_at(_length)


func _set_path(path: PackedVector2Array) -> void:
	_path = path
	_dists.resize(path.size())
	_length = 0.0
	for i in path.size():
		if i > 0:
			_length += path[i - 1].distance_to(path[i])
		_dists[i] = _length


func _point_at(along: float) -> Vector2:
	for i in range(1, _path.size()):
		if along <= _dists[i] or i == _path.size() - 1:
			var span := maxf(_dists[i] - _dists[i - 1], 0.001)
			return _path[i - 1].lerp(_path[i], clampf((along - _dists[i - 1]) / span, 0.0, 1.0))
	return _path[0]


func _count() -> int:
	return maxi(ceili(_length / STEP), 1)


func _process(delta: float) -> void:
	_age += delta
	var count := _count()
	while _spawned < count and _age >= _grow_time * _spawned / count:
		_raise(_spawned)
		_spawned += 1
	var i := 0
	while i < _spikes.size():
		var entry: Array = _spikes[i]
		var sprite: Sprite2D = entry[0]
		entry[1] += delta
		var age: float = entry[1]
		var column := 3
		if age < SPIKE_GROW:
			column = int(age / SPIKE_GROW * 4.0)
		elif age > SPIKE_GROW + HOLD:
			column = 4 + int((age - SPIKE_GROW - HOLD) / CRUMBLE * 4.0)
		if column >= FRAMES:
			sprite.queue_free()
			_spikes.remove_at(i)
			continue
		sprite.frame_coords = Vector2i(column, sprite.frame_coords.y)
		i += 1
	if _spawned >= count and _spikes.is_empty():
		queue_free()


# Шип `index`: на ряду с небольшим разбросом вбок; бьёт всех рядом с собой.
func _raise(index: int) -> void:
	var along := minf(STEP * (index + 0.6), _length)
	var heading := (_point_at(along + 1.0) - _point_at(along - 1.0)).normalized()
	var side := (heading if heading != Vector2.ZERO else _direction).orthogonal() * randf_range(-6.0, 6.0)
	var at := _point_at(along) + side
	var world := get_parent()
	if world == null:
		return
	var sprite := Sprite2D.new()
	sprite.texture = SHEET
	sprite.hframes = FRAMES
	sprite.vframes = SHAPES
	sprite.frame_coords = Vector2i(0, randi() % SHAPES)
	sprite.scale = Vector2.ONE * TEXEL
	sprite.offset = Vector2(0.0, SHEET.get_height() / float(SHAPES) / 2.0 - FOOT)
	sprite.flip_h = randf() < 0.5
	NelvarSculptorHits.stand(world, sprite, at)
	_spikes.append([sprite, 0.0])
	NelvarSculptorHits.debris(world, at + Vector2(0.0, -4.0), _debris, Vector2(80.0, 200.0), Vector2.UP, 0.9)
	var mask := _mask if is_instance_valid(_sculptor) else 0
	var space := get_world_2d()
	for target in NelvarDevourerHits.in_circle(space, at, _width * 0.5):
		var id := target.get_instance_id()
		if _hit.has(id) or not NelvarDevourerHits.seen(space, _from, target, mask):
			continue
		_hit[id] = true
		NelvarSculptorHits.strike(target, _damage)
	if index == 0 and is_instance_valid(_sculptor):
		_sculptor.kit.shake(3.0, 0.3)
