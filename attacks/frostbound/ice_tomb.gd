class_name NelvarIceTomb
extends Node2D
## Ледяная гробница (R Застывшего, GDD §2.5.3): волна стужи веером к курсору. Всех в секторе
## по земле (length, ±half_angle от направления на курсор; глубина по земле — вдвое, как у
## всех следов на земле, за стеной не задевает) сразу ранит и замораживает — даже только что
## оттаявших; Единственного и мини-боссов держит на полном холоде. Пузыри Свистуна лопаются. Без врагов в
## секторе не срабатывает (targets() пусто — способность не тратится).
##
## Картинка — иней веером по земле: фронт расходится за SPREAD секунд, потом иней тает за
## MELT. Один прямоугольник, тексели инея считает шейдер (ice_tomb.gdshader): на процессоре
## картинка стоила бы кадра прямо в момент применения.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const SPREAD := 0.22
const MELT := 0.6
const SOUND := preload("res://assets/audio/sfx/frostbound_tomb.tres")
const SHADER := preload("res://attacks/frostbound/ice_tomb.gdshader")
const FROST := Color8(214, 236, 255)
const DEEP := Color8(150, 196, 246)
const SPIKE := Color8(255, 255, 255)

var _material: ShaderMaterial
var _length := 0.0
var _age := 0.0


## What the cone from `origin` (a ground point) toward `aim`, `length` far, catches: enemies,
## the boss's hurtbox and bubbles, seen from the Frostbound.
static func targets(frostbound: NelvarFrostbound, origin: Vector2, aim: Vector2, length: float,
		half_angle: float) -> Array[Node]:
	var found: Array[Node] = []
	var space := frostbound.get_world_2d()
	var ground_aim := Vector2(aim.x, aim.y * 2.0).normalized()
	for target in NelvarDevourerHits.in_ellipse(space, origin, Vector2(length, length * 0.5)):
		if not target is Node2D:
			continue
		var offset := (target as Node2D).global_position - origin
		var ground := Vector2(offset.x, offset.y * 2.0)
		if ground.length() > length:
			continue
		if ground.length() > 1.0 and absf(ground_aim.angle_to(ground)) > half_angle:
			continue
		if not NelvarDevourerHits.seen(space, origin, target, frostbound.sight_mask):
			continue
		found.append(target)
	return found


## Whether any enemy (not just a bubble) is among `found`.
static func has_enemy(found: Array[Node]) -> bool:
	return found.any(func(target: Node) -> bool: return NelvarDevourerHits.is_enemy(target))


## The wave from `origin` toward `aim` in `world`: hurts and freezes `caught` now.
static func cast(frostbound: NelvarFrostbound, world: Node, origin: Vector2, aim: Vector2, length: float,
		half_angle: float, caught: Array[Node], damage: float, freeze: float) -> NelvarIceTomb:
	var tomb := NelvarIceTomb.new()
	NelvarDevourerHits.lay_on_ground(world, tomb)
	tomb.global_position = origin
	tomb._lay(aim, length, half_angle)
	for target in caught:
		if not is_instance_valid(target):
			continue
		if not NelvarDevourerHits.is_enemy(target):
			target.call("take_damage", 1.0)
			continue
		if NelvarFrostboundHits.strike(frostbound, target, damage, 0.0):
			continue
		var cold := NelvarChill.of(target)
		if cold != null:
			cold.freeze(freeze, true)
	var ground_aim := Vector2(aim.x, aim.y * 2.0).normalized()
	var mist := NelvarFrostboundHits.mist_cloud(world)
	for k in 6:
		var direction := ground_aim.rotated(lerpf(-half_angle, half_angle, k / 5.0)) * length * randf_range(0.4, 0.9)
		NelvarFrostboundHits.add_mist(mist, origin + Vector2(direction.x, direction.y * 0.5), 4, Vector2(20.0, 70.0))
	mist.release()
	NelvarFrostboundHits.chips(world, origin + Vector2(0.0, -30.0) + aim * 30.0, 16, Vector2(120.0, 320.0), aim, 0.7)
	NelvarOneShotSound.play(world, SOUND, origin, -2.0, randf_range(0.95, 1.05))
	return tomb


# Сектор отдан шейдеру; узор инея каждый раз свой.
func _lay(aim: Vector2, length: float, half_angle: float) -> void:
	_length = length
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"texel", TEXEL)
	_material.set_shader_parameter(&"reach", length)
	_material.set_shader_parameter(&"aim", Vector2(aim.x, aim.y * 2.0).normalized())
	_material.set_shader_parameter(&"half_cos", cos(half_angle))
	_material.set_shader_parameter(&"pattern", randi() & 0xFFFF)
	_material.set_shader_parameter(&"frost", FROST)
	_material.set_shader_parameter(&"deep", DEEP)
	_material.set_shader_parameter(&"spike", SPIKE)
	material = _material


func _draw() -> void:
	# По глубине сектор вдвое ниже.
	var half := Vector2(_length, _length * 0.5) + Vector2.ONE * TEXEL
	draw_rect(Rect2(-half, half * 2.0), Color.WHITE)


func _process(delta: float) -> void:
	_age += delta
	_material.set_shader_parameter(&"progress", clampf(_age / SPREAD, 0.0, 1.0) * 1.02)
	_material.set_shader_parameter(&"fade", 1.0 - clampf((_age - SPREAD) / MELT, 0.0, 1.0))
	if _age >= SPREAD + MELT:
		queue_free()
