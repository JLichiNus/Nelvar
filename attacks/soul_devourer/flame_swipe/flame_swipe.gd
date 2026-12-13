class_name NelvarFlameSwipe
extends Node2D
## Взмах пламени (ЛКМ, GDD §2.3.3): три огненных следа когтей по дуге перед Пожирателем.
##
## Бьёт сразу, в момент взмаха: всех в секторе REACH x ±HALF_ANGLE от груди, каждого раз,
## несмертельный удар даёт полдуши. Удар оглушает (apply_hold на STUN: рывок Бегуна, вдох
## Свистуна, прыжок Попрыгуна обрываются), но одного врага — не чаще раза в STUN_GAP; в
## остальное время он лишь отталкивает. Мини-боссов не оглушает и не отталкивает — только
## ранит. Пузыри Свистуна в секторе не лопаются, а летят обратно, подожжённые (deflect).
## Потом только догорает
## картинка: лист flame_swipe_sheet.png (tools/gen_devourer_attacks.py), строка — угол
## (24 ракурса) и направление замаха, столбец — кадр. Взмахи чередуют направление. На
## каждом задетом враге вспыхивают огненные разрезы когтей (swipe_hit.png), за дугой
## поднимается пламя.

const SHEET := preload("res://attacks/soul_devourer/flame_swipe/flame_swipe_sheet.png")
const HIT := preload("res://attacks/soul_devourer/flame_swipe/swipe_hit.png")
const HIT_FRAMES := 8
const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const VIEWS := 24
const FRAMES := 8
## Дуга листа: внешний край пламени (SWIPE_OUTER * SWIPE_SCALE генератора, 44.4 текселя)
## и полуугол замаха.
const REACH := 133.0
const HALF_ANGLE := deg_to_rad(70.0)
## Оглушение ударом и как часто один враг может быть оглушён (секунды игры).
const STUN := 0.4
const STUN_GAP := 1.5

@export var duration := 0.3
@export var knockback := 170.0

var _sprite: Sprite2D
var _age := 0.0
var _embers: NelvarCinders
var _aim := Vector2.RIGHT
var _sweep := 1


## Strikes now from `origin` (the ground under the Devourer: enemies stand on ground points)
## toward `aim`; the claws are drawn `lift` higher, at the chest. `sweep` ±1 picks the
## swing's side.
func strike(devourer: NelvarSoulDevourer, origin: Vector2, lift: float, aim: Vector2, sweep: int,
		damage: float) -> void:
	global_position = origin
	_aim = aim.normalized()
	_sweep = sweep
	z_index = 10
	_sprite = Sprite2D.new()
	_sprite.texture = SHEET
	_sprite.hframes = FRAMES
	_sprite.vframes = VIEWS * 2
	_sprite.scale = Vector2.ONE * TEXEL
	var view := posmod(roundi(_aim.angle() / TAU * VIEWS), VIEWS)
	_sprite.frame_coords = Vector2i(0, view * 2 + (0 if sweep > 0 else 1))
	_sprite.position = Vector2(0.0, -lift)
	add_child(_sprite)
	_embers = NelvarCinders.spawn(get_parent(), NelvarCinders.FIRE)
	_hit(devourer, damage)
	# Искры срываются с кончика когтей по ходу замаха.
	var tip := _aim.rotated(HALF_ANGLE * 0.4 * sweep)
	_embers.burst(origin + Vector2(0.0, -lift) + tip * REACH * 0.85, 10, Vector2(60.0, 200.0), Vector2(0.2, 0.5),
		tip.rotated(PI / 2 * sweep), 0.9)


func _hit(devourer: NelvarSoulDevourer, damage: float) -> void:
	var points := PackedVector2Array([Vector2.ZERO])
	for i in 9:
		points.append(Vector2.from_angle(lerpf(-HALF_ANGLE, HALF_ANGLE, i / 8.0)) * REACH)
	var sector := ConvexPolygonShape2D.new()
	sector.points = points
	var world := get_world_2d()
	var mask := devourer.sight_mask if devourer != null else 0
	var bit := false
	for target in NelvarDevourerHits.touched(world, sector, Transform2D(_aim.angle(), global_position)):
		if not NelvarDevourerHits.seen(world, global_position, target, mask):
			continue
		# Высоко над головой (Небесная медуза на газе): когти не достают.
		if NelvarDevourerHits.is_overhead(target):
			continue
		if target.has_method("deflect"):
			target.call("deflect", _aim, &"fire")
			continue
		var killed := NelvarDevourerHits.strike(devourer, target, damage, true)
		bit = true
		if target is Node2D:
			var at := (target as Node2D).global_position + Vector2(0.0, -14.0)
			NelvarFlipbook.play(get_parent(), HIT, HIT_FRAMES, at, 0.32, 2, 0 if _sweep > 0 else 1, false, 13)
			_embers.burst(at, 10 if killed else 6, Vector2(60.0, 200.0), Vector2(0.2, 0.5),
				(at - global_position).normalized(), 0.8, 0.35)
		# Мини-босса взмах только ранит: и толчок для него — что волна (жук от него
		# кренится, переворачивается, бросает начатое, падает с воздуха).
		if killed or NelvarDevourerHits.is_mini_boss(target):
			continue
		if target.has_method("apply_hold") and _may_stun(target):
			target.call("apply_hold", STUN)
		elif target.has_method("apply_knockback"):
			target.call("apply_knockback", _aim * knockback)
	# Укус когтей — один на взмах, сколько бы врагов он ни задел.
	if bit and devourer != null and is_instance_valid(devourer):
		devourer.voice.swipe_hit.play()


# Оглушить можно, если с прошлого оглушения прошло STUN_GAP; время — кадры физики, на
# паузе оно стоит.
static func _may_stun(target: Node) -> bool:
	var now := float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second
	if now < float(target.get_meta(&"swipe_stun_until", -INF)):
		return false
	target.set_meta(&"swipe_stun_until", now + STUN_GAP)
	return true


func _process(delta: float) -> void:
	_age += delta
	# За головой дуги остаётся пламя: языки-искры поднимаются с пройденного пути.
	if _age < duration * 0.6:
		var share := clampf(_age / (duration * 0.45), 0.0, 1.0)
		for i in 3:
			var angle := lerpf(-HALF_ANGLE, HALF_ANGLE, share * randf()) * _sweep
			var at := global_position + _sprite.position + _aim.rotated(angle) * randf_range(REACH * 0.45, REACH * 0.85)
			_embers.emit(at, Vector2(randf_range(-20.0, 20.0), randf_range(-140.0, -60.0)), randf_range(0.25, 0.5),
				2 if randf() < 0.3 else 1)
	var column := mini(int(_age / duration * FRAMES), FRAMES - 1)
	_sprite.frame_coords = Vector2i(column, _sprite.frame_coords.y)
	if _age >= duration:
		_embers.release()
		queue_free()
