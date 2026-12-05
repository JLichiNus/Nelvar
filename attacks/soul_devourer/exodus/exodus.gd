class_name NelvarExodus
extends Node2D
## Исход (R, GDD §2.3.3): замах `windup` секунд — Пожиратель сгибается (анимация тела),
## души слетаются в грудь по спирали, он замедлен и уязвим; затем он выпрямляется, звёздная
## вспышка, и целые души — не больше max_souls, остальные остаются в запасе — разом
## вылетают лучами-копьями, равномерно по кругу на земле (первый — туда, куда он смотрит).
## Земля в виде сверху под углом сжата по высоте в GROUND_SQUASH раз, поэтому на экране
## лучи расходятся эллипсом: вверх и вниз они летят медленнее и ближе, все разом долетают
## до его края. Каждый луч летит reach по земле, проходит сквозь врагов и бьёт каждого один
## раз; душ за удар не даёт, убитый лучом отдаёт душу как обычно. Стоя внутри врага, Пожиратель попадает в него
## всеми лучами.
##
## Попадание копья взрывается душой. Вспышка, копья и взрывы — листы
## tools/gen_devourer_attacks.py; хвост копья — лента текселей, которую узел рисует сам.
## Узел живёт в мире, пока летят лучи.

signal released(rays: int)

const FLASH := preload("res://attacks/soul_devourer/exodus/release_flash.png")
const BURST := preload("res://attacks/soul_devourer/exodus/soul_burst.png")
const FLASH_FRAMES := 7
const BURST_FRAMES := 8
const RAY := preload("res://attacks/soul_devourer/exodus/exodus_ray.png")
const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const VIEWS := 24
const RAY_FRAMES := 4
## Хвост копья: сколько последних точек пути и их цвета от головы к концу.
const TRAIL_POINTS := 9
const TRAIL: Array[Color] = [
	Color8(255, 226, 206), Color8(255, 128, 96), Color8(255, 128, 96), Color8(232, 58, 46),
	Color8(232, 58, 46), Color8(176, 22, 36), Color8(104, 12, 28),
]

@export var windup := 0.8
@export var speed := 950.0
@export var reach := 640.0
## Толщина луча для попаданий.
@export var ray_radius := 12.0
## Speed of the Devourer while it winds up.
@export var windup_speed_scale := 0.35

var _devourer: NelvarSoulDevourer
var _damage := 0.0
var _max_souls := 30
## Rays fly over the ground at the Devourer's chest: drawn this much higher than where
## they hit.
var _lift := 0.0
var _age := 0.0
var _fired := false
var _motes: NelvarCinders
var _sparks: NelvarCinders
# Луч: {from, dir (по экрану, единичный), scale (доля экранной длины от земной), at,
# travelled, hit (id -> true), trail (PackedVector2Array), row, done}
var _rays: Array[Dictionary] = []


## Starts the wind-up under `devourer`; the rays do `damage` each, at most `max_souls` of
## them.
func begin(devourer: NelvarSoulDevourer, world: Node, damage: float, max_souls: int) -> void:
	_devourer = devourer
	_damage = damage
	_max_souls = max_souls
	world.add_child(self)
	top_level = true
	global_position = Vector2.ZERO
	z_index = 11
	_motes = NelvarCinders.spawn(world, NelvarCinders.SOUL, 12)
	_motes.gravity = Vector2.ZERO
	_motes.drag = 0.0
	_sparks = NelvarCinders.spawn(world, NelvarCinders.SOUL, 12)
	_sparks.gravity = Vector2(0.0, -40.0)
	devourer.ability_speed_scale = windup_speed_scale


## True while it winds up (the Devourer is slowed and cannot act otherwise).
func is_winding_up() -> bool:
	return not _fired


## The Devourer died or left: everything stops at once.
func cancel() -> void:
	if is_instance_valid(_devourer):
		_devourer.ability_speed_scale = 1.0
	_finish()


func _process(delta: float) -> void:
	_age += delta
	if not _fired:
		if not is_instance_valid(_devourer) or _devourer.is_dead():
			cancel()
			return
		_wind_up(delta)
		if _age >= windup:
			_fire()
		return
	queue_redraw()
	if _rays.all(func(ray: Dictionary) -> bool: return ray.done):
		_finish()


func _physics_process(delta: float) -> void:
	if not _fired:
		return
	var world := get_world_2d()
	var mask := _devourer.sight_mask if is_instance_valid(_devourer) else 0
	for ray in _rays:
		if ray.done:
			continue
		var from: Vector2 = ray.at
		var step := minf(speed * delta, reach - ray.travelled)
		var to: Vector2 = from + ray.dir * step * ray.scale
		ray.travelled += step
		ray.at = to
		var trail: PackedVector2Array = ray.trail
		trail.insert(0, to)
		if trail.size() > TRAIL_POINTS:
			trail.resize(TRAIL_POINTS)
		ray.trail = trail
		_strike_along(ray, from, to, world, mask)
		if ray.travelled >= reach:
			ray.done = true
			_sparks.burst(to + Vector2(0.0, -_lift), 6, Vector2(30.0, 90.0), Vector2(0.2, 0.4))


# Всех, кого луч задел на отрезке from-to, — кроме уже задетых этим лучом.
func _strike_along(ray: Dictionary, from: Vector2, to: Vector2, world: World2D, mask: int) -> void:
	var capsule := CapsuleShape2D.new()
	capsule.radius = ray_radius
	capsule.height = from.distance_to(to) + ray_radius * 2.0
	var xform := Transform2D((to - from).angle() + PI / 2, (from + to) / 2)
	for target in NelvarDevourerHits.touched(world, capsule, xform):
		var id := target.get_instance_id()
		if ray.hit.has(id) or not NelvarDevourerHits.seen(world, ray.from, target, mask):
			continue
		ray.hit[id] = true
		NelvarDevourerHits.strike(_devourer, target, _damage, false)
		if target is Node2D:
			var at := (target as Node2D).global_position + Vector2(0.0, -16.0)
			NelvarFlipbook.play(get_parent(), BURST, BURST_FRAMES, at, 0.36, 1, 0, false, 13)
			_sparks.burst(at, 9, Vector2(60.0, 200.0), Vector2(0.2, 0.5), ray.dir, 0.8, 0.4)


func _wind_up(delta: float) -> void:
	var share := clampf(_age / windup, 0.0, 1.0)
	var chest := _devourer.get_aim_origin()
	# Души слетаются в грудь по спирали: рождаются на кругу и летят по касательной внутрь.
	var rate := 40.0 + 120.0 * share
	if randf() < delta * rate:
		var angle := randf() * TAU
		var at := chest + Vector2.from_angle(angle) * Vector2(90.0, 45.0) * randf_range(0.8, 1.1)
		var inward := (chest - at)
		var swirl := inward.orthogonal() * 0.9
		var life := randf_range(0.2, 0.32)
		_motes.emit(at, (inward + swirl) / life, life, 2 if randf() < 0.3 else 1)


func _fire() -> void:
	_fired = true
	_devourer.ability_speed_scale = 1.0
	var count := mini(int(floorf(_devourer.souls)), _max_souls)
	_devourer.souls -= count
	var origin := _devourer.global_position
	var chest := _devourer.get_aim_origin()
	_lift = _devourer.chest_lift()
	# Лучи идут от точки на земле (там стоят враги), рисуются на уровне груди; равномерно
	# по кругу на земле — на экране по эллипсу; первый — туда, куда смотрит Пожиратель.
	var aim := _devourer.aim_direction
	var first := atan2(aim.y / NelvarSoulDevourerBody.GROUND_SQUASH, aim.x)
	for i in count:
		var angle := first + TAU * i / count
		var screen := Vector2(cos(angle), sin(angle) * NelvarSoulDevourerBody.GROUND_SQUASH)
		var dir := screen.normalized()
		var view := posmod(roundi(dir.angle() / TAU * VIEWS), VIEWS)
		_rays.append({"from": origin, "dir": dir, "scale": screen.length(), "at": origin,
			"travelled": 0.0, "hit": {}, "trail": PackedVector2Array([origin]), "row": view,
			"done": false})
	_sparks.burst(chest, 40, Vector2(80.0, 320.0), Vector2(0.25, 0.7), Vector2.ZERO, PI, 0.45)
	NelvarFlipbook.play(get_parent(), FLASH, FLASH_FRAMES, chest, 0.32, 1, 0, false, 14)
	_devourer.kit.shake(10.0, 0.35)
	released.emit(count)


func _finish() -> void:
	if _motes != null and is_instance_valid(_motes):
		_motes.release()
	if _sparks != null and is_instance_valid(_sparks):
		_sparks.release()
	queue_free()


func _draw() -> void:
	var frame_w := RAY.get_width() / RAY_FRAMES
	var frame_h := RAY.get_height() / VIEWS
	var flicker := int(_age * 20.0) % RAY_FRAMES
	for ray in _rays:
		if ray.done:
			continue
		# Хвост: тексели по последним точкам пути, от светлого к тёмному.
		var trail: PackedVector2Array = ray.trail
		var up := Vector2(0.0, -_lift)
		for k in range(trail.size() - 1):
			var a := trail[k] + up
			var b := trail[k + 1] + up
			var color := TRAIL[mini(k * TRAIL.size() / TRAIL_POINTS, TRAIL.size() - 1)]
			var steps := maxi(int(a.distance_to(b) / TEXEL), 1)
			var wide := k < 5
			for s in steps:
				var cell := (a.lerp(b, float(s) / steps) / TEXEL).floor() * TEXEL
				draw_rect(Rect2(cell, Vector2.ONE * TEXEL), color)
				if wide:
					draw_rect(Rect2(cell + ray.dir.orthogonal().round() * TEXEL, Vector2.ONE * TEXEL), color)
		var head := (((ray.at as Vector2) + up) / TEXEL).floor() * TEXEL
		var rect := Rect2(head - Vector2(frame_w, frame_h) * TEXEL * 0.5, Vector2(frame_w, frame_h) * TEXEL)
		draw_texture_rect_region(RAY, rect, Rect2(flicker * frame_w, ray.row * frame_h, frame_w, frame_h))
