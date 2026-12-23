class_name NelvarEmberFruit
extends Node2D
## The Источник of the volcano's Тайник (NelvarSpring.look, GDD §3.9): fruit fallen from the
## living tree on the islet, lying in the shade of its crown — round fruit glowing deep red
## and orange like embers, among dark fallen leaves. As the spring gives (set_level) the fruit
## goes out one by one; while it heals (set_healing) the glowing ones pulse; spent
## (set_spent), only dark husks are left.

const STEP := NelvarFireData.PIXEL
## Its oval: as wide as the spring's circle, SQUASH as tall.
const SQUASH := 0.55
const FRUIT := 12
const LEAF := Color8(70, 24, 22)
const LEAF_DARK := Color8(44, 16, 18)
const SHADE := Color(0.08, 0.02, 0.04, 0.35)
const GLOW: Array[Color] = [Color8(170, 34, 30), Color8(226, 72, 40), Color8(255, 150, 70)]
const HUSK := Color8(52, 30, 30)
const OUTLINE := Color8(30, 10, 14)

var radius := 60.0
var level := 1.0
var healing := false
var spent := false

var _fruit: Array[Vector2i] = []
var _leaves: Array[Vector2i] = []
var _time := 0.0


func setup(circle_radius: float, seed_value: int) -> void:
	radius = circle_radius
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var half := Vector2(radius, radius * SQUASH) / STEP
	_fruit.clear()
	_leaves.clear()
	for _try in 400:
		if _fruit.size() >= FRUIT:
			break
		var at := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 0.85
		var cell := Vector2i(roundi(at.x * half.x), roundi(at.y * half.y))
		var apart := true
		for other in _fruit:
			if absi(other.x - cell.x) < 4 and absi(other.y - cell.y) < 4:
				apart = false
				break
		if apart:
			_fruit.append(cell)
	for i in 40:
		var at := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf())
		_leaves.append(Vector2i(roundi(at.x * half.x), roundi(at.y * half.y)))


func set_level(left: float) -> void:
	level = clampf(left, 0.0, 1.0)
	queue_redraw()


func set_healing(on: bool) -> void:
	healing = on
	queue_redraw()


func set_spent() -> void:
	spent = true
	level = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	if healing:
		_time += delta
		queue_redraw()


func _px(cell: Vector2i, color: Color) -> void:
	draw_rect(Rect2(Vector2(cell) * STEP, Vector2(STEP, STEP)), color)


func _draw() -> void:
	var half := Vector2(radius, radius * SQUASH)
	var shade := PackedVector2Array()
	for i in 32:
		shade.append(Vector2.from_angle(TAU * i / 32.0) * half)
	draw_colored_polygon(shade, SHADE)
	for i in _leaves.size():
		_px(_leaves[i], LEAF if i % 3 else LEAF_DARK)
	var lit := ceili(_fruit.size() * level) if not spent else 0
	var pulse := 0.5 + 0.5 * sin(_time * 6.0) if healing else 0.0
	for i in _fruit.size():
		var cell := _fruit[i]
		# A round fruit two pixels across, outlined, lit from the upper right.
		for d: Vector2i in [Vector2i(-1, 0), Vector2i(2, 0), Vector2i(0, -1), Vector2i(1, -1), Vector2i(0, 2), Vector2i(1, 2)]:
			_px(cell + d, OUTLINE)
		if i < lit:
			var hot := 1 if pulse > 0.5 or i % 2 == 0 else 0
			_px(cell, GLOW[hot])
			_px(cell + Vector2i(1, 0), GLOW[hot + 1])
			_px(cell + Vector2i(0, 1), GLOW[0])
			_px(cell + Vector2i(1, 1), GLOW[hot])
		else:
			for d: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				_px(cell + d, HUSK)
