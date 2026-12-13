class_name NelvarShatter
extends Node2D
## Раскол (GDD §2.5.2): враг, убитый замёрзшим, разлетается ледяными осколками (убитый на
## сильном холоде — тоже, но осколки слабее: power). Через DELAY
## они ранят всех в эллипсе вокруг (на земле — вдвое ниже, чем шире) и охлаждают их —
## каждого раз; замёрзший сосед, убитый ими, разлетается сам: цепь идёт по толпе. За
## стеной не задевает.

## Осколки долетают через столько секунд: цепь видно звено за звеном.
const DELAY := 0.08
const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const SOUND := preload("res://assets/audio/sfx/frostbound_shatter.tres")
## Вспышка кольца: столько секунд.
const FLARE := 0.22

var _frostbound: NelvarFrostbound
var _damage := 0.0
var _chill := 0.0
var _radii := Vector2(110.0, 55.0)
var _mask := 0
var _age := 0.0
var _done := false


## Shards fly from `at` in `world` (where the dead enemy stood); `power` scales their damage
## and cold.
static func burst(frostbound: NelvarFrostbound, world: Node, at: Vector2, power := 1.0) -> void:
	if world == null or not is_instance_valid(frostbound):
		return
	var shatter := NelvarShatter.new()
	var kit := frostbound.kit
	shatter._frostbound = frostbound
	shatter._damage = frostbound.attack_damage(kit.shatter_percent) * power
	shatter._chill = kit.shatter_chill * power
	var radius := kit.shatter_radius
	shatter._radii = Vector2(radius, radius * 0.5)
	shatter._mask = frostbound.sight_mask
	shatter.z_index = 14
	world.add_child(shatter)
	shatter.global_position = at
	NelvarFrostboundHits.chips(world, at + Vector2(0.0, -16.0), 30, Vector2(120.0, 340.0))
	NelvarFrostboundHits.mist(world, at + Vector2(0.0, -10.0), 10, Vector2(20.0, 80.0))
	NelvarOneShotSound.play(world, SOUND, at, -8.0, randf_range(0.92, 1.1))


func _physics_process(delta: float) -> void:
	_age += delta
	if not _done and _age >= DELAY:
		_done = true
		_hit()
	queue_redraw()
	if _age >= DELAY + FLARE:
		queue_free()


func _hit() -> void:
	if not is_instance_valid(_frostbound):
		return
	var world := get_world_2d()
	for target in NelvarDevourerHits.in_ellipse(world, global_position, _radii):
		if not NelvarDevourerHits.seen(world, global_position, target, _mask):
			continue
		NelvarFrostboundHits.strike(_frostbound, target, _damage, _chill)


# Кольцо осколков расходится по земле и гаснет.
func _draw() -> void:
	var t := clampf(_age / (DELAY + FLARE), 0.0, 1.0)
	var radii := _radii * lerpf(0.3, 1.0, sqrt(t))
	var color := Color(0.86, 0.93, 1.0, 1.0 - t)
	var steps := 28
	for i in steps:
		var point := Vector2.from_angle(TAU * i / steps) * radii
		draw_rect(Rect2((point / TEXEL).floor() * TEXEL, Vector2.ONE * TEXEL), color)
