class_name NelvarChill
extends Node2D
## Стужа (GDD §2.5.2): холод Застывшего на одном враге или на Единственном — ребёнок того,
## кого охладили (of() находит его или заводит). Атаки Застывшего охлаждают (add()); чем
## холоднее враг, тем он медленнее: его ход, рывок и прыжок умножаются на cold_scale
## (1 − SLOW × холод). На полном холоде враг замерзает (freeze()): ледяная глыба, удержание
## (apply_hold) — ни шага, ни атаки. Заморозка кончается сама или от удара Застывшего
## (shatter(), NelvarFrostboundHits); после неё враг GUARD секунд не охлаждается. Без новых
## попаданий холод спадает: через DECAY_DELAY — на DECAY в секунду. Последний холод сошёл —
## узел уходит.
##
## Единственного и мини-боссов холод только замедляет: на полном холоде они идут вдвое
## медленнее, но не замерзают; «заморозка» Айсберга держит их на полном холоде.
##
## Видно на самом враге: он синеет с холодом, вокруг него иней; замёрзший — в глыбе льда.
## Шкал нет. Время — кадры физики: на паузе холод стоит.

const NODE_NAME := &"Chill"
## На полном холоде от скорости остаётся 1 − SLOW.
const SLOW := 0.5
## Холод держится столько секунд после последнего попадания, потом спадает на DECAY в секунду.
const DECAY_DELAY := 1.5
const DECAY := 0.25
## После заморозки враг столько секунд не охлаждается.
const GUARD := 2.0
const TEXEL := NelvarPixelArt.FIGURE_TEXEL
## Оттенок врага на полном холоде (модуляция) и в глыбе.
const COLD_TINT := Color(0.62, 0.8, 1.18)
const FROZEN_TINT := Color(0.55, 0.74, 1.3)
## Глыба: заливка, глубина, грань и блик; иней.
const ICE_FILL := Color(0.3, 0.5, 1.0, 0.38)
const ICE_DEEP := Color(0.14, 0.24, 0.72, 0.55)
const ICE_EDGE := Color(0.8, 0.9, 1.0, 0.95)
const ICE_GLINT := Color(1.0, 1.0, 1.0, 1.0)
const FROST := Color(0.88, 0.94, 1.0, 0.9)
const FREEZE_SOUND := preload("res://assets/audio/sfx/frostbound_freeze.tres")
## Обломки глыбы: от блика к глубине.
const SHARDS: Array[Color] = [
	Color8(236, 244, 255), Color8(176, 206, 255), Color8(104, 152, 238), Color8(50, 92, 200),
	Color8(28, 50, 140),
]

## Глыбы, уже нарисованные, по размеру (_half): картинка и её левая верхняя клетка.
static var _blocks := {}

## 0..1: насколько враг охлаждён.
var amount := 0.0
var _host: Node2D
var _frozen_until := -INF
var _guard_until := -INF
## Холод не спадает до этого времени (последнее попадание + DECAY_DELAY; «заморозка» босса).
var _still_until := -INF
var _block := false
## Сколько инея нарисовано (ступени по 0.25): перерисовка — только когда меняется.
var _shown := -1
var _half := Vector2(24.0, 60.0)


## The thing the cold lives on: an enemy, or the Only One (its body or its hurtbox); null
## for anything else (a bubble) or a dead one.
static func host_of(target: Node) -> Node2D:
	if target is NelvarBossHurtbox:
		target = (target as NelvarBossHurtbox).boss
	if target is NelvarTheOne:
		var boss := target as NelvarTheOne
		return boss if not boss.dead else null
	var enemy := target as NelvarEnemy
	return enemy if enemy != null and not enemy.is_dead() else null


## The cold on `target`, made if it has none and `make`; null if it cannot be chilled.
static func of(target: Node, make := true) -> NelvarChill:
	if target == null or not is_instance_valid(target):
		return null
	var host := host_of(target)
	if host == null:
		return null
	var found := host.get_node_or_null(NodePath(NODE_NAME)) as NelvarChill
	if found != null or not make:
		return found
	found = NelvarChill.new()
	found.name = NODE_NAME
	found._host = host
	host.add_child(found)
	return found


## Frozen solid right now.
static func frozen(target: Node) -> bool:
	var cold := of(target, false)
	return cold != null and cold.is_frozen()


func is_frozen() -> bool:
	return _now() < _frozen_until


## Seconds of the freeze left; 0 — not frozen.
func frozen_left() -> float:
	return maxf(_frozen_until - _now(), 0.0)


## The Only One or a mini-boss: slowed, never frozen.
func is_boss() -> bool:
	return _host is NelvarTheOne or _host is NelvarMiniBoss


## Cold `value` (0..1 of full); full cold freezes it for `freeze_time` seconds. Nothing
## while it is frozen or just thawed (GUARD).
func add(value: float, freeze_time: float) -> void:
	var now := _now()
	if value <= 0.0 or is_frozen() or now < _guard_until:
		return
	amount = minf(amount + value, 1.0)
	_still_until = maxf(_still_until, now + DECAY_DELAY)
	if amount >= 1.0:
		freeze(freeze_time)


## Frozen for `duration` seconds; `force` (the Iceberg, the Grip) even right after a thaw. The Only One
## is only held at full cold that long.
func freeze(duration: float, force := false) -> void:
	var now := _now()
	if duration <= 0.0 or (not force and now < _guard_until):
		return
	amount = 1.0
	if is_boss():
		_still_until = maxf(_still_until, now + duration)
		return
	if not is_frozen():
		NelvarOneShotSound.play(_host.get_parent(), FREEZE_SOUND, _host.global_position, -10.0,
			randf_range(0.9, 1.1))
	_frozen_until = maxf(_frozen_until, now + duration)
	_guard_until = -INF
	if _host.has_method("apply_hold"):
		_host.call("apply_hold", _frozen_until - now)
	_block = true
	_measure()
	_apply_look()
	queue_redraw()


## The Frostbound's blow breaks the ice: it thaws now, with a spray of shards.
func shatter() -> void:
	if not is_frozen():
		return
	_frozen_until = _now()
	if _host.has_method("release_hold"):
		_host.call("release_hold")
	_break(true)


func _ready() -> void:
	_measure()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_host) or host_of(_host) == null:
		queue_free()
		return
	var now := _now()
	if _block and not is_frozen():
		_break(false)
	if not is_frozen() and now >= _still_until:
		amount = maxf(amount - DECAY * delta, 0.0)
	_apply_look()
	if amount <= 0.0 and not is_frozen() and now >= _guard_until:
		_restore()
		queue_free()
		return
	var level := ceili(amount * 4.0) if not _block else -2
	if level != _shown:
		_shown = level
		queue_redraw()


func _exit_tree() -> void:
	_restore()


# Лёд сошёл: холод снят, GUARD секунд новый не берётся; глыба осыпается.
func _break(by_blow: bool) -> void:
	_block = false
	amount = 0.0
	_still_until = -INF
	_guard_until = _now() + GUARD
	_shown = -1
	queue_redraw()
	var world := _host.get_parent()
	if world == null:
		return
	var chips := NelvarCinders.spawn(world, SHARDS, 16)
	chips.gravity = Vector2(0.0, 480.0)
	chips.drag = 1.0
	var center := _host.global_position + Vector2(0.0, -_half.y * 0.5)
	chips.burst(center, 26 if by_blow else 12, Vector2(80.0, 260.0) if by_blow else Vector2(30.0, 110.0),
		Vector2(0.3, 0.6), Vector2.UP, PI, 0.35)
	chips.release()


func _apply_look() -> void:
	var scale_left := 0.0 if is_frozen() else 1.0 - SLOW * amount
	_host.set(&"cold_scale", scale_left)
	var tint := FROZEN_TINT if is_frozen() else Color.WHITE.lerp(COLD_TINT, amount)
	_host.modulate = Color(tint.r, tint.g, tint.b, _host.modulate.a)


func _restore() -> void:
	if not is_instance_valid(_host):
		return
	_host.set(&"cold_scale", 1.0)
	_host.modulate = Color(1.0, 1.0, 1.0, _host.modulate.a)


# Размер глыбы — по телу врага (его круг столкновений).
func _measure() -> void:
	var radius := 18.0
	var shape_node := _host.get_node_or_null(^"CollisionShape2D") as CollisionShape2D
	if shape_node != null and shape_node.shape is CircleShape2D:
		radius = (shape_node.shape as CircleShape2D).radius
	var half_width := clampf(radius * 1.7, 24.0, 54.0)
	_half = Vector2(half_width, half_width * 2.3)


static func _now() -> float:
	return float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second


func _draw() -> void:
	if _block:
		_draw_block()
	elif amount > 0.0:
		_draw_frost()


# Глыба льда вокруг врага — готовая картинка: рисовать её по клеткам на каждом замёрзшем
# стоило бы кадра, когда замерзает толпа.
func _draw_block() -> void:
	if not _blocks.has(_half):
		_blocks[_half] = _paint_block(_half)
	var block: Array = _blocks[_half]
	var texture: ImageTexture = block[0]
	draw_texture_rect(texture, Rect2(Vector2(block[1]) * TEXEL, texture.get_size() * TEXEL), false)


# [картинка, её левая верхняя клетка] глыбы размером `half`: многоугольник по сетке
# текселей — заливка, тёмная глубина снизу, светлая грань по контуру и блик.
static func _paint_block(half: Vector2) -> Array:
	var w := half.x
	var h := half.y
	var outline := PackedVector2Array([
		Vector2(-w, 0.0), Vector2(-w * 1.05, -h * 0.62), Vector2(-w * 0.55, -h), Vector2(w * 0.2, -h * 0.9),
		Vector2(w * 0.95, -h * 0.68), Vector2(w, -h * 0.1), Vector2(w * 0.6, h * 0.12), Vector2(-w * 0.7, h * 0.1),
	])
	var cells := {}
	var from := Vector2i(floori(-w * 1.1 / TEXEL), floori(-h * 1.05 / TEXEL))
	var to := Vector2i(ceili(w * 1.1 / TEXEL), ceili(h * 0.2 / TEXEL))
	for cy in range(from.y, to.y + 1):
		for cx in range(from.x, to.x + 1):
			if Geometry2D.is_point_in_polygon(Vector2(cx + 0.5, cy + 0.5) * TEXEL, outline):
				cells[Vector2i(cx, cy)] = true
	var image := Image.create(to.x - from.x + 1, to.y - from.y + 1, false, Image.FORMAT_RGBA8)
	for cell: Vector2i in cells:
		var edge := not (cells.has(cell + Vector2i.LEFT) and cells.has(cell + Vector2i.RIGHT)
			and cells.has(cell + Vector2i.UP) and cells.has(cell + Vector2i.DOWN))
		image.set_pixelv(cell - from, ICE_EDGE if edge else (ICE_DEEP if cell.y * TEXEL > -h * 0.3 else ICE_FILL))
	# Блик — косая черта в верхней левой части.
	for k in 4:
		var cell := Vector2i(floori(-w * 0.55 / TEXEL) + k, floori(-h * 0.78 / TEXEL) + k)
		if cells.has(cell):
			image.set_pixelv(cell - from, ICE_GLINT)
	return [ImageTexture.create_from_image(image), from]


# Иней: светлые тексели вокруг врага, тем больше, чем он холоднее; узор постоянный.
func _draw_frost() -> void:
	var count := ceili(amount * 4.0) * 3
	var random := RandomNumberGenerator.new()
	random.seed = get_instance_id()
	for i in count:
		var angle := random.randf() * TAU
		var spot := Vector2(cos(angle) * _half.x * random.randf_range(0.7, 1.05),
			-_half.y * 0.45 + sin(angle) * _half.y * 0.5 * random.randf_range(0.6, 1.0))
		var cell := (spot / TEXEL).floor() * TEXEL
		draw_rect(Rect2(cell, Vector2.ONE * TEXEL), FROST)
		if i % 3 == 0:
			draw_rect(Rect2(cell + Vector2(TEXEL, 0.0), Vector2.ONE * TEXEL), Color(FROST, 0.6))
