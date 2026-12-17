class_name NelvarBladeArc
extends Node2D
## Удар клинком (ЛКМ) и Круговой разрез (ПКМ) Застывшего (GDD §2.5.3): ледяной серп по дуге
## перед ним или вокруг него.
##
## Бьёт сразу, в момент удара: всех в секторе reach × ±half_angle от точки на земле под
## Застывшим (half_angle = PI — круг), каждого раз, с правилом Стужи (NelvarFrostboundHits:
## холод, Раскол). Живых отталкивает: удар клинком — вдоль замаха, разрез — от себя;
## мини-боссов только ранит (толчок сорвал бы их атаку). Пузыри Свистуна в дуге летят
## обратно (deflect). На каждом задетом вспыхивает разрез (blade_hit.png).
## Потом доигрывает картинка на высоте груди (tools/gen_frostbound_attacks.py): удар —
## blade_slash_sheet.png, строка — угол (24 ракурса) и направление замаха, столбец — кадр;
## разрез — blade_spin_sheet.png, серп обходит полный круг. Серп масштабируется под дальность
## (мутации), кромка листа — его внешний край.

const SLASH_SHEET := preload("res://attacks/frostbound/blade_slash_sheet.png")
const SPIN_SHEET := preload("res://attacks/frostbound/blade_spin_sheet.png")
const HIT := preload("res://attacks/frostbound/blade_hit.png")
const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const VIEWS := 24
const FRAMES := 8
const HIT_FRAMES := 8
## Внешний край серпа в листе, тексели (SLASH_OUTER, SPIN_OUTER генератора).
const SLASH_OUTER := 48.0
const SPIN_OUTER := 54.0

@export var slash_time := 0.28
@export var spin_time := 0.36

var _sprite: Sprite2D
var _age := 0.0
var _duration := 0.28


## Strikes now from `origin` (the ground under the Frostbound) toward `aim`; the arc is drawn
## `lift` higher, at the chest. `sweep` ±1 picks the way the blade goes. True if it hit someone.
func strike(frostbound: NelvarFrostbound, origin: Vector2, lift: float, aim: Vector2, sweep: int, reach: float,
		half_angle: float, damage: float, chill: float, knockback: float) -> bool:
	global_position = origin
	aim = aim.normalized()
	z_index = 10
	var full := half_angle >= PI - 0.001
	_duration = spin_time if full else slash_time
	_sprite = Sprite2D.new()
	_sprite.texture = SPIN_SHEET if full else SLASH_SHEET
	_sprite.hframes = FRAMES
	_sprite.vframes = 1 if full else VIEWS * 2
	_sprite.scale = Vector2.ONE * TEXEL * reach / ((SPIN_OUTER if full else SLASH_OUTER) * TEXEL)
	if not full:
		var view := posmod(roundi(aim.angle() / TAU * VIEWS), VIEWS)
		_sprite.frame_coords = Vector2i(0, view * 2 + (0 if sweep > 0 else 1))
	_sprite.position = Vector2(0.0, -lift)
	add_child(_sprite)
	var landed := _hit(frostbound, aim, sweep, reach, half_angle, full, damage, chill, knockback)
	var world := get_parent()
	if world != null:
		var tip := aim.rotated(half_angle * 0.4 * sweep) if not full else aim
		NelvarFrostboundHits.chips(world, origin + Vector2(0.0, -lift) + tip * reach * 0.85, 10, Vector2(60.0, 200.0),
			tip.rotated(PI / 2 * sweep), 0.9)
	return landed


func _hit(frostbound: NelvarFrostbound, aim: Vector2, sweep: int, reach: float, half_angle: float, full: bool,
		damage: float, chill: float, knockback: float) -> bool:
	var shape: Shape2D
	if full:
		var circle := CircleShape2D.new()
		circle.radius = reach
		shape = circle
	else:
		var points := PackedVector2Array([Vector2.ZERO])
		for i in 11:
			points.append(Vector2.from_angle(lerpf(-half_angle, half_angle, i / 10.0)) * reach)
		var sector := ConvexPolygonShape2D.new()
		sector.points = points
		shape = sector
	var space := get_world_2d()
	var mask := frostbound.sight_mask if is_instance_valid(frostbound) else 0
	var landed := false
	var world := get_parent()
	for target in NelvarDevourerHits.touched(space, shape, Transform2D(aim.angle(), global_position)):
		if not NelvarDevourerHits.seen(space, global_position, target, mask):
			continue
		var away := aim
		if target is Node2D:
			var offset := (target as Node2D).global_position - global_position
			if full and offset.length_squared() > 1.0:
				away = offset.normalized()
		if target.has_method("deflect"):
			target.call("deflect", away, &"ice")
			continue
		if not is_instance_valid(frostbound):
			continue
		var at := (target as Node2D).global_position if target is Node2D else Vector2.INF
		var killed := NelvarFrostboundHits.strike(frostbound, target, damage, chill)
		landed = true
		if at.is_finite() and world != null:
			NelvarFlipbook.play(world, HIT, HIT_FRAMES, at + Vector2(0.0, -14.0), 0.3, 2, 0 if sweep > 0 else 1,
				false, 13)
			NelvarFrostboundHits.chips(world, at + Vector2(0.0, -16.0), 8 if killed else 5, Vector2(60.0, 200.0),
				away, 0.9)
		# Мини-босса клинок только ранит: толчок бросил бы начатую им атаку (жук), как и
		# взмах Пожирателя, он его не толкает.
		if not killed and is_instance_valid(target) and NelvarMiniBoss.of(target) == null \
				and target.has_method("apply_knockback"):
			target.call("apply_knockback", away * knockback)
	if landed and is_instance_valid(frostbound):
		frostbound.voice.slash_hit.play()
	return landed


func _process(delta: float) -> void:
	_age += delta
	var column := mini(int(_age / _duration * FRAMES), FRAMES - 1)
	_sprite.frame_coords = Vector2i(column, _sprite.frame_coords.y)
	if _age >= _duration:
		queue_free()
