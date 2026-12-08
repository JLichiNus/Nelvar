class_name NelvarHammerBlow
extends Node2D
## Удар Молота (ЛКМ, GDD §2.4.3): сцепленные кулаки падают перед Ваятелем, по земле расходится
## ударная волна пыли и каменной крошки.
##
## Бьёт сразу, в момент удара (замах — NelvarSculptorAbilities): всех в секторе
## reach x ±HALF_ANGLE от точки на земле под Ваятелем, каждого раз. Удар оглушает (apply_hold на STUN: рывок Бегуна,
## вдох Свистуна, прыжок Попрыгуна обрываются), но одного врага — не чаще раза в STUN_GAP;
## в остальное время он лишь отталкивает. Пузыри Свистуна в секторе летят обратно.
##
## Картинка — лист hammer_arc.png (tools/gen_sculptor_attacks.py): строка — угол (24
## ракурса по экрану), столбец — кадр; волна нарисована на радиус ARC_REACH, длиннее
## удар (мутации) — лист растягивается. В точке удара остаётся трещина в земле.

const SHEET := preload("res://attacks/sculptor/hammer/hammer_arc.png")
const CRACK := preload("res://attacks/sculptor/hammer/hammer_crack.png")
const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const VIEWS := 24
const FRAMES := 7
## Радиус волны на листе (57 пикселей) и полуугол сектора.
const ARC_REACH := 170.0
const HALF_ANGLE := deg_to_rad(80.0)
## Боёк падает на эту долю радиуса перед Ваятелем.
const IMPACT := 0.55
## Оглушение ударом и как часто один враг может быть оглушён (секунды игры).
const STUN := 0.6
const STUN_GAP := 1.5

@export var duration := 0.42
@export var knockback := 220.0
@export var crack_time := 1.6

var _sprite: Sprite2D
var _crack: Sprite2D
var _age := 0.0


## Strikes now from `origin` (the ground under the Sculptor) toward `aim`, `reach` far.
func strike(sculptor: NelvarSculptor, origin: Vector2, aim: Vector2, reach: float, damage: float) -> void:
	global_position = origin
	aim = aim.normalized()
	z_index = 9
	_sprite = Sprite2D.new()
	_sprite.texture = SHEET
	_sprite.hframes = FRAMES
	_sprite.vframes = VIEWS
	_sprite.scale = Vector2.ONE * TEXEL * reach / ARC_REACH
	_sprite.frame_coords = Vector2i(0, posmod(roundi(aim.angle() / TAU * VIEWS), VIEWS))
	add_child(_sprite)
	var world := get_parent()
	var impact := origin + aim * reach * IMPACT
	_crack = Sprite2D.new()
	_crack.texture = CRACK
	_crack.scale = Vector2.ONE * TEXEL
	NelvarDevourerHits.lay_on_ground(world, _crack)
	_crack.global_position = impact
	_hit(sculptor, aim, reach, damage)
	NelvarSculptorHits.debris(world, impact + Vector2(0.0, -6.0), 22, Vector2(120.0, 300.0), Vector2.UP, 1.2)
	NelvarSculptorHits.dust(world, impact, 16, 40.0)


func _hit(sculptor: NelvarSculptor, aim: Vector2, reach: float, damage: float) -> void:
	var points := PackedVector2Array([Vector2.ZERO])
	for i in 11:
		points.append(Vector2.from_angle(lerpf(-HALF_ANGLE, HALF_ANGLE, i / 10.0)) * reach)
	var sector := ConvexPolygonShape2D.new()
	sector.points = points
	var world := get_world_2d()
	var mask := sculptor.sight_mask if sculptor != null else 0
	var landed := false
	for target in NelvarDevourerHits.touched(world, sector, Transform2D(aim.angle(), global_position)):
		if not NelvarDevourerHits.seen(world, global_position, target, mask):
			continue
		if target.has_method("deflect"):
			target.call("deflect", aim, &"earth")
			continue
		var killed := NelvarSculptorHits.strike(target, damage)
		landed = true
		if killed:
			continue
		if target.has_method("apply_hold") and _may_stun(target):
			target.call("apply_hold", STUN)
		elif target.has_method("apply_knockback") and target is Node2D:
			var away := ((target as Node2D).global_position - global_position).normalized()
			target.call("apply_knockback", (away if away != Vector2.ZERO else aim) * knockback)
	if sculptor != null and is_instance_valid(sculptor):
		if landed:
			sculptor.voice.hammer_hit.play()
		sculptor.kit.shake(6.0 if landed else 4.0, 0.22)


# Оглушить можно, если с прошлого оглушения прошло STUN_GAP; время — кадры физики, на
# паузе оно стоит.
static func _may_stun(target: Node) -> bool:
	var now := float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second
	if now < float(target.get_meta(&"hammer_stun_until", -INF)):
		return false
	target.set_meta(&"hammer_stun_until", now + STUN_GAP)
	return true


func _process(delta: float) -> void:
	_age += delta
	if _sprite != null:
		var column := int(_age / duration * FRAMES)
		if column >= FRAMES:
			_sprite.queue_free()
			_sprite = null
		else:
			_sprite.frame_coords = Vector2i(column, _sprite.frame_coords.y)
	# Трещина держится, потом тает.
	if is_instance_valid(_crack):
		_crack.modulate.a = clampf((crack_time - _age) / (crack_time * 0.4), 0.0, 1.0)
	if _age >= crack_time:
		if is_instance_valid(_crack):
			_crack.queue_free()
		queue_free()
