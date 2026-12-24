class_name NelvarPalisade
extends Node2D
## Частокол (R, GDD §2.4.3): Ваятель встаёт в стойку на STANCE секунд — неподвижен и
## уязвим, по земле от него трещинами расходится кольцо радиуса. Потом он бьёт кулаками в
## землю, и под каждым врагом внутри кольца (не за стеной) из земли вырывается огромный
## шип и ранит его на damage (мини-босс, в которого бьют через его хёртбокс, — такой же
## враг: один шип). Под Единственным — BOSS_SPIKES шипов разом, каждый с уроном
## boss_damage. Пузыри Свистуна шипы лопают.
##
## Кольцо — эллипс на земле (радиусы radii: на экране вдвое ниже, чем шире, как все следы
## на земле). Картинки (tools/gen_sculptor_attacks.py): stance_ring.png — кольцо (0–3
## трещины расходятся, 4–5 мерцают), palisade_spike.png — шип (2 формы, 9 кадров: 0
## трещины, 1–3 вырывается, 4–5 стоит, 6–8 оседает), release_burst.png — волна пыли
## под Ваятелем.

signal released(spikes: int)

const RING := preload("res://attacks/sculptor/palisade/stance_ring.png")
const SPIKE := preload("res://attacks/sculptor/palisade/palisade_spike.png")
const BURST := preload("res://attacks/sculptor/palisade/release_burst.png")
const SPIKE_SOUND := preload("res://assets/audio/sfx/sculptor_palisade.tres")
const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const RING_FRAMES := 6
## Радиус кольца на листе (127 пикселей).
const RING_RADIUS := 380.0
const SPIKE_FRAMES := 9
const SPIKE_SHAPES := 2
const SPIKE_FOOT := 54.0
const BURST_FRAMES := 7
const BOSS_SPIKES := 5
## Шип вырывается за RISE, стоит HOLD, оседает за SINK.
const RISE := 0.16
const HOLD := 0.55
const SINK := 0.3

var _sculptor: NelvarSculptor
var _world: Node
var _radii := Vector2(380.0, 190.0)
var _damage := 0.0
var _boss_damage := 0.0
var _stance := 0.6
var _age := 0.0
var _released := false
var _ring: Sprite2D
## [Sprite2D, age]
var _spikes: Array = []


## Any target of the Palisade around `at` within `radii`, seen from there on `mask`.
static func targets(world: World2D, at: Vector2, radii: Vector2, mask: int) -> Array[Node]:
	var found: Array[Node] = []
	for target in NelvarDevourerHits.in_ellipse(world, at, radii):
		if NelvarDevourerHits.seen(world, at, target, mask):
			found.append(target)
	return found


## The stance begins at the Sculptor's feet; the spikes go up after `stance` seconds.
func begin(sculptor: NelvarSculptor, world: Node, radius: float, stance: float, damage: float,
		boss_damage: float) -> void:
	_sculptor = sculptor
	_world = world
	_radii = Vector2(radius, radius * 0.5)
	_stance = stance
	_damage = damage
	_boss_damage = boss_damage
	world.add_child(self)
	global_position = sculptor.global_position
	_ring = Sprite2D.new()
	_ring.texture = RING
	_ring.hframes = RING_FRAMES
	_ring.scale = Vector2.ONE * TEXEL * radius / RING_RADIUS
	NelvarDevourerHits.lay_on_ground(world, _ring)
	_ring.global_position = global_position


func is_standing() -> bool:
	return not _released and is_instance_valid(_sculptor)


## The stance is broken off (death, the map left): nothing goes up.
func cancel() -> void:
	_released = true
	if is_instance_valid(_ring):
		_ring.queue_free()
	queue_free()


func _process(delta: float) -> void:
	_age += delta
	if not _released:
		if is_instance_valid(_ring):
			var share := _age / _stance
			_ring.frame = mini(int(share * 4.0), 3) if share < 1.0 else 4 + int(_age * 8.0) % 2
		if _age >= _stance:
			_release()
		return
	var i := 0
	while i < _spikes.size():
		var entry: Array = _spikes[i]
		var sprite: Sprite2D = entry[0]
		entry[1] += delta
		var age: float = entry[1]
		var column := 4 if age < RISE + HOLD * 0.3 else 5
		if age < RISE:
			column = maxi(int(age / RISE * 4.0), 0)
		elif age > RISE + HOLD:
			column = 6 + int((age - RISE - HOLD) / SINK * 3.0)
		if column >= SPIKE_FRAMES:
			sprite.queue_free()
			_spikes.remove_at(i)
			continue
		sprite.frame_coords = Vector2i(column, sprite.frame_coords.y)
		i += 1
	if _spikes.is_empty():
		queue_free()


func _release() -> void:
	_released = true
	if is_instance_valid(_ring):
		_ring.queue_free()
	var mask := _sculptor.sight_mask if is_instance_valid(_sculptor) else 0
	var count := 0
	var bosses := {}
	var struck := {}
	for target in targets(get_world_2d(), global_position, _radii, mask):
		if not is_instance_valid(target):
			continue
		# A mini-boss is hit through its hurtbox: it is one enemy, one spike under its feet.
		var mini_boss := NelvarMiniBoss.of(target)
		if mini_boss != null:
			if mini_boss.is_dead() or struck.has(mini_boss):
				continue
			struck[mini_boss] = true
			_raise(mini_boss.global_position)
			target.call("take_damage", _damage)
			count += 1
			continue
		if NelvarSculptorHits.is_boss(target):
			var boss: Node = target
			if target is NelvarBossHurtbox and is_instance_valid((target as NelvarBossHurtbox).boss):
				boss = (target as NelvarBossHurtbox).boss
			# Тело и хёртбокс одного босса — один босс.
			if bosses.has(boss):
				continue
			bosses[boss] = true
			var at := (boss as Node2D).global_position if boss is Node2D else global_position
			for k in BOSS_SPIKES:
				var around := Vector2.from_angle(TAU * k / BOSS_SPIKES + 0.3) * Vector2(26.0, 13.0)
				_raise(at + around)
				target.call("take_damage", _boss_damage)
			count += BOSS_SPIKES
		elif target is NelvarEnemy:
			var enemy := target as NelvarEnemy
			if enemy.is_dead():
				continue
			_raise(enemy.global_position)
			enemy.take_damage(_damage)
			count += 1
		else:
			# Пузыри и прочее, что можно ударить: лопаются.
			target.call("take_damage", 1.0)
	NelvarFlipbook.play(_world, BURST, BURST_FRAMES, global_position, 0.45, 1, 0, true)
	NelvarSculptorHits.dust(_world, global_position, 26, 70.0)
	NelvarSculptorHits.debris(_world, global_position + Vector2(0.0, -6.0), 24, Vector2(140.0, 320.0), Vector2.UP, 1.3)
	NelvarOneShotSound.play(_world, SPIKE_SOUND, global_position, -3.0)
	if is_instance_valid(_sculptor):
		_sculptor.kit.shake(10.0 if count > 0 else 6.0, 0.4)
	released.emit(count)


func _raise(at: Vector2) -> void:
	var sprite := Sprite2D.new()
	sprite.texture = SPIKE
	sprite.hframes = SPIKE_FRAMES
	sprite.vframes = SPIKE_SHAPES
	sprite.frame_coords = Vector2i(0, randi() % SPIKE_SHAPES)
	sprite.scale = Vector2.ONE * TEXEL
	sprite.offset = Vector2(0.0, SPIKE.get_height() / float(SPIKE_SHAPES) / 2.0 - SPIKE_FOOT)
	sprite.flip_h = randf() < 0.5
	# Шип стоит чуть впереди врага, чтобы прокалывать его, а не прятаться за ним.
	NelvarSculptorHits.stand(_world, sprite, at + Vector2(0.0, 2.0))
	_spikes.append([sprite, randf_range(-0.05, 0.0)])
	NelvarSculptorHits.debris(_world, at + Vector2(0.0, -6.0), 8, Vector2(100.0, 260.0), Vector2.UP, 1.0)
