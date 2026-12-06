class_name NelvarCinders
extends Node2D
## Искры и пепел: пиксельные частицы на сетке мира (TEXEL, как у игрока и атак), каждая
## тлеет по своей рампе — от яркого конца к тёмному — и тает. Огонь Пожирателя душ,
## души, обломки Клейма.
##
## Узел живёт сам по себе в мире (top_level, мировые координаты), чтобы частицы дотлели
## и после того, кто их выпустил; release() — больше не нужен: освободится, когда
## погаснет последняя. Рисуется одним _draw, без CPUParticles2D.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
## Огонь: от белого жара к багровому краю.
const FIRE: Array[Color] = [
	Color8(255, 244, 204), Color8(255, 204, 96), Color8(248, 136, 44), Color8(206, 72, 30),
	Color8(130, 32, 26), Color8(60, 14, 22),
]
## Души: багровое пламя — от розово-белого ядра к запёкшейся крови.
const SOUL: Array[Color] = [
	Color8(255, 226, 206), Color8(255, 128, 96), Color8(232, 58, 46), Color8(176, 22, 36),
	Color8(104, 12, 28), Color8(46, 6, 18),
]
## Пепел и дым.
const ASH: Array[Color] = [Color8(84, 70, 76), Color8(54, 42, 50), Color8(30, 22, 30)]

## Ускорение, world-единиц/с²: отрицательный y — искры поднимаются.
var gravity := Vector2(0.0, -60.0)
## Торможение: доля скорости, теряемая за секунду.
var drag := 1.8
var ramp: Array[Color] = FIRE
# Частица: [позиция, скорость, возраст, срок, размер в текселях]
var _parts: Array = []
var _released := false


## A new ember cloud in `parent` (the map), drawn at `z` over the world.
static func spawn(parent: Node, colors: Array[Color], z := 15) -> NelvarCinders:
	var embers := NelvarCinders.new()
	embers.ramp = colors
	embers.z_index = z
	parent.add_child(embers)
	return embers


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO


func emit(at: Vector2, velocity: Vector2, life: float, size := 1) -> void:
	_parts.append([at, velocity, 0.0, maxf(life, 0.05), size])


## `count` embers from `at`: speeds in `speed` (min, max), lives in `life`, thrown along
## `direction` within ±`spread` radians (Vector2.ZERO: every way).
func burst(at: Vector2, count: int, speed: Vector2, life: Vector2, direction := Vector2.ZERO,
		spread := PI, big_share := 0.2) -> void:
	for i in count:
		var angle := randf() * TAU if direction == Vector2.ZERO \
			else direction.angle() + randf_range(-spread, spread)
		emit(at, Vector2.from_angle(angle) * randf_range(speed.x, speed.y), randf_range(life.x, life.y),
			2 if randf() < big_share else 1)


## Nothing more will be emitted: the node frees itself once the last ember is out.
func release() -> void:
	_released = true


func is_empty() -> bool:
	return _parts.is_empty()


func _process(delta: float) -> void:
	var damping := maxf(1.0 - drag * delta, 0.0)
	var i := 0
	while i < _parts.size():
		var part: Array = _parts[i]
		part[2] += delta
		if part[2] >= part[3]:
			_parts.remove_at(i)
			continue
		part[1] = (part[1] as Vector2) * damping + gravity * delta
		part[0] = (part[0] as Vector2) + (part[1] as Vector2) * delta
		i += 1
	if _released and _parts.is_empty():
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var last := ramp.size() - 1
	for part: Array in _parts:
		var share: float = part[2] / part[3]
		var color := ramp[mini(int(share * (last + 1)), last)]
		var size: int = part[4] if share < 0.5 else 1
		var cell := ((part[0] as Vector2) / TEXEL).floor() * TEXEL
		draw_rect(Rect2(cell, Vector2.ONE * TEXEL * size), color)
