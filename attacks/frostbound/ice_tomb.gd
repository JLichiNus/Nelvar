class_name NelvarIceTomb
extends Node2D
## Ледяная гробница (R Застывшего, GDD §2.5.3): волна стужи веером к курсору. Всех в секторе
## по земле (length, ±half_angle от направления на курсор; глубина по земле — вдвое, как у
## всех следов на земле, за стеной не задевает) сразу ранит и замораживает — даже только что
## оттаявших; Единственного и мини-боссов держит на полном холоде. Пузыри Свистуна лопаются. Без врагов в
## секторе не срабатывает (targets() пусто — способность не тратится).
##
## Картинка — иней веером по земле: фронт расходится за SPREAD секунд, потом иней тает за
## MELT. Один спрайт с текстурой сектора; что уже покрыто — решает шейдер по расстоянию,
## записанному в альфе текстуры.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const SPREAD := 0.22
const MELT := 0.6
const SOUND := preload("res://assets/audio/sfx/frostbound_tomb.tres")
const FROST := Color8(214, 236, 255)
const DEEP := Color8(150, 196, 246)
const SPIKE := Color8(255, 255, 255)
const SHADER := """
shader_type canvas_item;
uniform float progress = 0.0;
uniform float fade = 1.0;
void fragment() {
	vec4 cell = texture(TEXTURE, UV);
	float reach = cell.a;
	if (cell.a <= 0.0 || reach > progress) {
		COLOR = vec4(0.0);
	} else {
		float front = 1.0 - smoothstep(0.0, 0.06, progress - reach);
		vec3 color = mix(cell.rgb, vec3(1.0), front * 0.8);
		COLOR = vec4(color, (0.3 + 0.6 * front) * fade);
	}
}
"""

static var _shader: Shader

var _sprite: Sprite2D
var _material: ShaderMaterial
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
	tomb._paint(aim, length, half_angle)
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
	for k in 6:
		var direction := ground_aim.rotated(lerpf(-half_angle, half_angle, k / 5.0)) * length * randf_range(0.4, 0.9)
		NelvarFrostboundHits.mist(world, origin + Vector2(direction.x, direction.y * 0.5), 4, Vector2(20.0, 70.0))
	NelvarFrostboundHits.chips(world, origin + Vector2(0.0, -30.0) + aim * 30.0, 16, Vector2(120.0, 320.0), aim, 0.7)
	NelvarOneShotSound.play(world, SOUND, origin, -2.0, randf_range(0.95, 1.05))
	return tomb


# Текстура сектора по сетке текселей: в цвете — иней с редкими шипами, в альфе — расстояние
# от Застывшего (доля длины), по которому шейдер открывает иней.
func _paint(aim: Vector2, length: float, half_angle: float) -> void:
	var span := ceili(length / TEXEL) + 1
	# По глубине сектор вдвое ниже: картинке хватает половины высоты.
	var rows := ceili(span * 0.5) + 1
	var image := Image.create(span * 2, rows * 2, false, Image.FORMAT_RGBA8)
	var ground_aim := Vector2(aim.x, aim.y * 2.0).normalized()
	var random := RandomNumberGenerator.new()
	random.seed = hash(Vector2i(global_position))
	for cy in rows * 2:
		for cx in span * 2:
			var local := (Vector2(cx - span, cy - rows) + Vector2.ONE * 0.5) * TEXEL
			var ground := Vector2(local.x, local.y * 2.0)
			var reach := ground.length() / length
			if reach > 1.0 or (ground.length() > TEXEL * 2.0 and absf(ground_aim.angle_to(ground)) > half_angle):
				continue
			var roll := random.randf()
			var color := SPIKE if roll < 0.05 else (DEEP if roll < 0.2 else FROST)
			# Ближе к краю веера иней редеет.
			if roll > 0.97 - reach * 0.35:
				continue
			image.set_pixel(cx, cy, Color(color, maxf(reach, 0.004)))
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	_material = ShaderMaterial.new()
	_material.shader = _shader
	_sprite = Sprite2D.new()
	_sprite.texture = ImageTexture.create_from_image(image)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = Vector2.ONE * TEXEL
	_sprite.material = _material
	add_child(_sprite)


func _process(delta: float) -> void:
	_age += delta
	_material.set_shader_parameter(&"progress", clampf(_age / SPREAD, 0.0, 1.0) * 1.02)
	_material.set_shader_parameter(&"fade", 1.0 - clampf((_age - SPREAD) / MELT, 0.0, 1.0))
	if _age >= SPREAD + MELT:
		queue_free()
