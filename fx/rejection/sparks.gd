class_name NelvarSparks
extends Node2D
## Square art-pixel particles of the Rejection, drawn by hand: sparks off the cracks' tips,
## chips off their edges, motes rising, a burst on arrival. Each has its own size (a streak
## is taller than wide), colour that fades to `fade`, drag and gravity.
##
## With `real_time` on they move in real seconds, whatever Engine.time_scale says (the
## tear, which slows time down itself).

const MAX := 500

## World or screen units per art pixel; positions snap to it.
@export var pixel := 4.0
@export var real_time := false

var _items: Array[Dictionary] = []


func _ready() -> void:
	if real_time:
		process_mode = Node.PROCESS_MODE_ALWAYS


## One particle at `at` moving at `velocity`, living `life` seconds.
func emit(at: Vector2, velocity: Vector2, color: Color, life: float, fade := Color(0, 0, 0, 0),
		size := Vector2.ONE, gravity := 0.0, drag := 0.0) -> void:
	if _items.size() >= MAX:
		_items.pop_front()
	_items.append({pos = at, vel = velocity, color = color, fade = fade, life = life, left = life,
		size = size, gravity = gravity, drag = drag})


## `count` particles flung out of `at` in every direction (within `spread` radians of
## `direction` if given), `speed` (min, max) units a second.
func burst(at: Vector2, count: int, speed: Vector2, color: Color, life: Vector2, fade := Color(0, 0, 0, 0),
		gravity := 0.0, direction := Vector2.ZERO, spread := PI, size := Vector2.ONE) -> void:
	for i in count:
		var angle := randf_range(-spread, spread) + (direction.angle() if direction != Vector2.ZERO else 0.0)
		emit(at, Vector2.from_angle(angle) * randf_range(speed.x, speed.y), color,
			randf_range(life.x, life.y), fade, size, gravity, 1.2)


func clear() -> void:
	_items.clear()
	queue_redraw()


func is_empty() -> bool:
	return _items.is_empty()


func _process(delta: float) -> void:
	if real_time:
		delta /= maxf(Engine.time_scale, 0.001)
	var i := 0
	while i < _items.size():
		var item := _items[i]
		item.left -= delta
		if item.left <= 0.0:
			_items.remove_at(i)
			continue
		item.vel.y += item.gravity * delta
		item.vel *= maxf(1.0 - item.drag * delta, 0.0)
		item.pos += item.vel * delta
		i += 1
	queue_redraw()


func _draw() -> void:
	for item in _items:
		var k: float = 1.0 - item.left / item.life
		var color: Color = (item.color as Color).lerp(item.fade, k * k)
		var size: Vector2 = item.size * pixel
		var at: Vector2 = ((item.pos as Vector2) / pixel).floor() * pixel
		draw_rect(Rect2(at - (size / 2.0).floor(), size), color)
