class_name NelvarIceSpikes
extends Node2D
## A ring of sharp ice an ice hopper's landing raised (NelvarSpikesLanding): `count` spikes
## shoot up round the hopper in GROW_TIME, stand for stand_time and sink back into the
## floor in SINK_TIME. A player on foot inside `radius` while they shoot up is hurt once;
## in the air nothing touches them, and enemies are left alone. Pixels on the world grid.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const GROW_TIME := 0.1
const SINK_TIME := 0.3
## Spike height and half width at the base, in texels.
const HEIGHT := 7.0
const HALF_WIDTH := 2.0
const OUTLINE := Color("0a2a44")
const SHADE := Color("5fa8d8")
const BODY := Color("aee0f7")
const SHINE := Color("f2fcff")
const FROST := Color(0.85, 0.96, 1.0, 0.45)

var radius := 48.0
var damage := 8.0
var count := 8
var stand_time := 0.6

var _age := 0.0
var _hit := false
## Height of each spike (0.7..1), the same through its life.
var _sizes: PackedFloat32Array = []


func _ready() -> void:
	for i in count:
		_sizes.append(randf_range(0.7, 1.0))


func _physics_process(delta: float) -> void:
	_age += delta
	if not _hit and _age <= GROW_TIME + 0.05:
		var player := NelvarHopperLanding.player_on_ground_near(self, global_position, radius)
		if player != null:
			_hit = true
			player.take_damage(damage, global_position)
	if _age >= GROW_TIME + stand_time + SINK_TIME:
		queue_free()


func _process(_delta: float) -> void:
	queue_redraw()


## How far up the spikes are now, 0..1.
func rise() -> float:
	if _age < GROW_TIME:
		return _age / GROW_TIME
	return clampf(1.0 - (_age - GROW_TIME - stand_time) / SINK_TIME, 0.0, 1.0)


func _cell(x: float, y: float, tint: Color) -> void:
	draw_rect(Rect2(Vector2(floorf(x), floorf(y)) * TEXEL, Vector2.ONE * TEXEL), tint)


func _draw() -> void:
	var r := radius / TEXEL
	var up := rise()
	# Frost on the floor along the ring.
	for i in count * 3:
		var at := Vector2.from_angle(TAU * i / (count * 3.0)) * r
		_cell(at.x, at.y * 0.9, Color(FROST, FROST.a * up))
	# Back spikes first, so the front ones stand over them.
	var order: Array[int] = []
	for i in count:
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		return sin(TAU * a / count) < sin(TAU * b / count))
	for i in order:
		var base := Vector2.from_angle(TAU * i / count + 0.2) * r
		base.y *= 0.9
		_spike(base.round(), roundf(HEIGHT * _sizes[i] * up))


# A shard: a column narrowing to a point, outlined, lit on its left side.
func _spike(base: Vector2, height: float) -> void:
	if height < 1.0:
		return
	for h in int(height):
		var half := roundf(HALF_WIDTH * (1.0 - h / height))
		for x in range(-int(half) - 1, int(half) + 2):
			var edge := absf(x) > half
			var color := OUTLINE if edge else (SHINE if x == -int(half) and h > 0 else (BODY if x <= 0 else SHADE))
			_cell(base.x + x, base.y - h, color)
	_cell(base.x, base.y - height, OUTLINE)
