class_name NelvarSharkBoil
extends Node2D
## The lava boiling round the Fire Shark before it strikes (NelvarShark): a ring of
## bubbles swells up round the fin, more and bigger as the strike nears, and bursts into
## sparks. Before a bite the ring is drawn out toward the victim (`stretch`). A child of
## the shark on the lava, z -1; pixels on the world grid.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL

## 0..1 through the boil (the shark sets it each frame).
var progress := 0.0
## Toward the victim before a bite (unit), or zero: round.
var stretch := Vector2.ZERO
var radius := 36.0
var bubble := Color("ffe9a8")
var rim := Color("8a2c10")
var spark_colors: Array[Color] = []

var _active := false
var _debt := 0.0
## Bubbles: pos (the shark's space), age, life, size (texels).
var _bubbles: Array[Dictionary] = []
var _dust: NelvarRunnerDust


func setup(shark: NelvarShark, dust: NelvarRunnerDust) -> void:
	radius = shark.boil_radius
	bubble = shark.bubble_color
	rim = shark.bubble_rim
	spark_colors = [shark.fin_glow, shark.seam_color, shark.mouth_color]
	_dust = dust


func _ready() -> void:
	z_index = -1
	set_process(false)


func start(toward: Vector2) -> void:
	_active = true
	stretch = toward
	progress = 0.0
	set_process(true)


## No more bubbles; those up burst on.
func stop() -> void:
	_active = false


func is_active() -> bool:
	return _active


func _process(delta: float) -> void:
	if _active:
		_debt += delta * lerpf(14.0, 40.0, progress)
		while _debt >= 1.0:
			_debt -= 1.0
			_bubbles.append({"pos": _spot(), "age": 0.0, "life": randf_range(0.25, 0.45),
				"size": 1 + int(randf() * (1.0 + progress * 2.0))})
	var alive := 0
	for item in _bubbles:
		item.age += delta
		if item.age >= item.life:
			if _dust != null and randf() < 0.45:
				_dust.emit(global_position + (item.pos as Vector2), Vector2(randf_range(-30, 30), randf_range(-110, -50)),
					spark_colors[randi() % spark_colors.size()], randf_range(0.3, 0.6), 1, -60.0)
			continue
		_bubbles[alive] = item
		alive += 1
	_bubbles.resize(alive)
	if not _active and _bubbles.is_empty():
		set_process(false)
	queue_redraw()


# A point in the ring (more to its rim), drawn out toward the victim.
func _spot() -> Vector2:
	var way := Vector2.from_angle(randf() * TAU)
	var at := way * radius * sqrt(randf_range(0.15, 1.0))
	if stretch != Vector2.ZERO:
		at += stretch * maxf(0.0, at.dot(stretch)) * 1.3
	return at * Vector2(1.0, 0.6)


func _draw() -> void:
	if _active:
		# The ring's edge: a faint dark ripple, where not to stand.
		var steps := 28
		for i in steps:
			if (i + int(progress * 20.0)) % 4 == 0:
				continue
			var way := Vector2.from_angle(TAU * i / steps)
			var at := way * radius
			if stretch != Vector2.ZERO:
				at += stretch * maxf(0.0, at.dot(stretch)) * 1.3
			_cell(at * Vector2(1.0, 0.6), Color(rim, 0.35 + 0.4 * progress))
	for item in _bubbles:
		var t: float = item.age / item.life
		var size: int = item.size if t < 0.7 else item.size + 1
		var at: Vector2 = item.pos
		for y in range(-size, size + 1):
			for x in range(-size, size + 1):
				var d := Vector2(x, y).length()
				if d > size + 0.3:
					continue
				var color := rim if d > size - 0.7 else bubble
				if t > 0.7:
					color = Color(bubble, 1.0 - (t - 0.7) / 0.3) if d > size - 0.7 else Color.TRANSPARENT
				_cell(at + Vector2(x, y) * TEXEL, color)


func _cell(at: Vector2, tint: Color) -> void:
	if tint.a <= 0.0:
		return
	var cell := ((global_position + at) / TEXEL).floor() * TEXEL - global_position
	draw_rect(Rect2(cell, Vector2(TEXEL, TEXEL)), tint)
