class_name NelvarDevourerAbilities
extends Node
## Способности Пожирателя душ (soul_devourer.tscn, узел Abilities; GDD §2.3.3): Взмах
## пламени (ЛКМ), Клеймо (ПКМ), Рывок сквозь пепел (Shift), Исход (R) — их перезарядки,
## урон и запуск; сами атаки — attacks/soul_devourer/. Ещё здесь движение рывка
## (NelvarSoulDevourer ведёт тело по dash_velocity()) и тряска камеры от тяжёлых ударов.
##
## Пожиратель зовёт update() из своего _process, try_* — по кнопкам.

const GameSettingsScript := preload("res://core/game_settings.gd")

@export_category("Взмах пламени")
@export var swipe_cooldown := 0.35
@export var swipe_damage_percent := 250.0

@export_category("Клеймо")
@export var brand_cooldown := 4.0
@export var brand_damage_percent := 800.0
## Дальше этого от Пожирателя печать не встаёт.
@export var brand_range := 350.0

@export_category("Рывок сквозь пепел")
@export var dash_cooldown := 4.0
@export var dash_distance := 220.0
@export var dash_time := 0.18
@export var dash_damage_percent := 150.0
## Задевает тех, кто ближе этого к телу на пути.
@export var dash_hit_radius := 30.0
## Урон огня следа за каждый тик (NelvarAshTrail.TICK).
@export var trail_damage_percent := 60.0
## Послеобразы тела: через столько секунд рывка.
@export var afterimage_every := 0.03

## Огненная вспышка на земле в начале и в конце рывка, хвост кометы за телом.
const IGNITE := preload("res://attacks/soul_devourer/ash_dash/ignite.png")
const IGNITE_FRAMES := 9
## Строка земли в кадре вспышки.
const IGNITE_GROUND := 32.0
const STREAK := preload("res://attacks/soul_devourer/ash_dash/dash_streak.png")
const STREAK_FRAMES := 4
const STREAK_VIEWS := 24

@export_category("Исход")
@export var exodus_cooldown := 15.0
@export var ray_damage_percent := 300.0
## Больше стольких душ один Исход не выпускает: остальные остаются в запасе.
@export var exodus_max_souls := 30

var _cooldowns := {&"swipe": 0.0, &"brand": 0.0, &"dash": 0.0, &"exodus": 0.0}
var _sweep := 1
var _dash_left := 0.0
var _dash_direction := Vector2.RIGHT
var _dash_hit := {}
var _afterimage_clock := 0.0
var _trail: NelvarAshTrail
## The comet's tail behind the body while it dashes.
var _streak: Sprite2D
var _exodus: NelvarExodus
var _shake := 0.0
var _shake_left := 0.0
var _shake_time := 0.0

@onready var _devourer := get_parent() as NelvarSoulDevourer


## Every frame: cooldowns run at the attack rate, the camera settles.
func update(delta: float) -> void:
	var rate := _devourer.attack_rate
	for ability: StringName in _cooldowns:
		# Перезарядка Рывка идёт после него, Исхода — после выплеска.
		if (ability == &"dash" and is_dashing()) or (ability == &"exodus" and _winding_up()):
			continue
		_cooldowns[ability] = maxf(_cooldowns[ability] - delta * rate, 0.0)
	_update_shake(delta)


## The swipe is a held attack with a rate, not a cooldown: like Air's shot it always reads
## ready (0).
func cooldown_left(ability: StringName) -> float:
	if ability == &"swipe":
		return 0.0
	return _cooldowns.get(ability, 0.0)


## Dashing or winding up Exodus: the HUD shows it dark.
func is_active(ability: StringName) -> bool:
	return (ability == &"dash" and is_dashing()) or (ability == &"exodus" and _winding_up())


## One ability's cooldown is over at once (Кровавая цена).
func reset_cooldown(ability: StringName) -> void:
	if _cooldowns.has(ability):
		_cooldowns[ability] = 0.0


func reset_cooldowns() -> void:
	for ability: StringName in _cooldowns:
		_cooldowns[ability] = 0.0


# --- Взмах пламени ---------------------------------------------------------------

func try_swipe() -> void:
	if _cooldowns[&"swipe"] > 0.0 or _busy():
		return
	var world := _devourer.world_node()
	if world == null:
		return
	var swipe := NelvarFlameSwipe.new()
	world.add_child(swipe)
	swipe.strike(_devourer, _devourer.global_position, _devourer.chest_lift(), _devourer.aim_direction, _sweep,
		_devourer.attack_damage(swipe_damage_percent * _stat(&"swipe_damage")))
	# Замах слева направо (sweep +1) — левой лапой, справа налево — правой.
	_devourer.on_attack(&"swipe_l" if _sweep > 0 else &"swipe_r")
	_sweep = -_sweep
	_cooldowns[&"swipe"] = _stat(&"swipe_cooldown")
	_devourer.voice.swipe.play()


# --- Клеймо ---------------------------------------------------------------------

## At the cursor; `at` (a test) puts it there instead, within the same limits.
func try_brand(at := Vector2.INF) -> void:
	if _cooldowns[&"brand"] > 0.0 or _busy():
		return
	var world := _devourer.world_node()
	if world == null:
		return
	var brand := NelvarBrand.new()
	brand.cast(_devourer, world, _brand_point(at), _devourer.attack_damage(brand_damage_percent * _stat(&"brand_damage")))
	_cooldowns[&"brand"] = _stat(&"brand_cooldown")
	_devourer.voice.brand_cast.play()
	_devourer.on_attack(&"brand")


# Курсор, но не дальше brand_range и не за стеной (на картах, где стены закрывают вид).
func _brand_point(at: Vector2) -> Vector2:
	var from := _devourer.global_position
	var offset := (at if at.is_finite() else _devourer.get_global_mouse_position()) - from
	var target := from + offset.limit_length(_stat(&"brand_range"))
	if _devourer.sight_mask != 0:
		var query := PhysicsRayQueryParameters2D.create(from, target, _devourer.sight_mask)
		var hit := _devourer.get_world_2d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			target = hit.position - offset.normalized() * 12.0
	return target


# --- Рывок сквозь пепел -----------------------------------------------------------

func is_dashing() -> bool:
	return _dash_left > 0.0


## Not on a tongue (NelvarPlayer.tether): it holds the Devourer on the ground.
func try_dash() -> void:
	if _cooldowns[&"dash"] > 0.0 or _busy() or _devourer.is_tethered():
		return
	var world := _devourer.world_node()
	if world == null:
		return
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	_dash_direction = input.normalized() if input != Vector2.ZERO else _devourer.aim_direction
	_dash_left = dash_time
	_dash_hit.clear()
	_afterimage_clock = 0.0
	_trail = NelvarAshTrail.new()
	_trail.devourer = _devourer
	_trail.damage = _devourer.attack_damage(trail_damage_percent * _stat(&"trail_damage"))
	NelvarDevourerHits.lay_on_ground(world, _trail)
	_trail.trace(_devourer.global_position)
	_ignite(world)
	_streak = Sprite2D.new()
	_streak.texture = STREAK
	_streak.hframes = STREAK_FRAMES
	_streak.vframes = STREAK_VIEWS
	_streak.scale = Vector2.ONE * NelvarPixelArt.FIGURE_TEXEL
	var view := posmod(roundi(_dash_direction.angle() / TAU * STREAK_VIEWS), STREAK_VIEWS)
	_streak.frame_coords = Vector2i(0, view)
	NelvarDevourerHits.lay_on_ground(world, _streak)
	_streak.global_position = _devourer.get_aim_origin()
	_cooldowns[&"dash"] = _stat(&"dash_cooldown")
	_devourer.voice.dash.play()
	_devourer.on_attack(&"dash")


func dash_velocity() -> Vector2:
	return _dash_direction * _stat(&"dash_distance") / dash_time


## The body moved one physics step of the dash: the trail, the hits, the afterimages.
func dash_moved(delta: float) -> void:
	_dash_left -= delta
	if _trail != null and is_instance_valid(_trail):
		_trail.trace(_devourer.global_position)
	var world := _devourer.get_world_2d()
	var damage := _devourer.attack_damage(dash_damage_percent * _stat(&"dash_damage"))
	for target in NelvarDevourerHits.in_circle(world, _devourer.global_position, dash_hit_radius):
		var id := target.get_instance_id()
		if _dash_hit.has(id):
			continue
		_dash_hit[id] = true
		NelvarDevourerHits.strike(_devourer, target, damage, true)
	_afterimage_clock -= delta
	if _afterimage_clock <= 0.0:
		_afterimage_clock = afterimage_every
		_leave_afterimage()
	if _streak != null:
		_streak.global_position = _devourer.get_aim_origin()
		_streak.frame_coords = Vector2i(int(_dash_left * 40.0) % STREAK_FRAMES, _streak.frame_coords.y)
	if _dash_left <= 0.0:
		_dash_left = 0.0
		_devourer.velocity *= 0.2
		if _streak != null:
			_streak.queue_free()
			_streak = null
		var map := _devourer.world_node()
		if map != null:
			_ignite(map)
		if _trail != null and is_instance_valid(_trail):
			_trail.trace(_devourer.global_position)
			_trail.release()
		_trail = null


# Огненное кольцо на земле под телом, искры брызгами.
func _ignite(world: Node) -> void:
	var at := _devourer.global_position
	NelvarFlipbook.play(world, IGNITE, IGNITE_FRAMES, at, 0.4, 1, 0, true, 0, IGNITE_GROUND)
	var sparks := NelvarCinders.spawn(world, NelvarCinders.FIRE)
	sparks.burst(at + Vector2(0.0, -8.0), 22, Vector2(80.0, 260.0), Vector2(0.25, 0.55), Vector2.UP, 1.3, 0.35)
	sparks.release()
	shake(4.0, 0.15)


# Послеобраз: копия кадра тела, раскалённая, тает в пепел.
func _leave_afterimage() -> void:
	var world := _devourer.world_node()
	var sprite := (_devourer.body_visual as NelvarSoulDevourerBody).sprite
	var texture := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	if world == null or texture == null:
		return
	var ghost := Sprite2D.new()
	ghost.texture = texture
	ghost.offset = sprite.offset
	NelvarDevourerHits.lay_on_ground(world, ghost)
	ghost.global_transform = sprite.global_transform
	ghost.modulate = Color(2.2, 1.0, 0.45, 0.85)
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate", Color(0.35, 0.25, 0.3, 0.0), 0.32)
	tween.tween_callback(ghost.queue_free)


# --- Исход ----------------------------------------------------------------------

func try_exodus() -> void:
	# Без душ не срабатывает, перезарядка не тратится.
	if _cooldowns[&"exodus"] > 0.0 or _busy() or _devourer.souls < 1.0:
		return
	var world := _devourer.world_node()
	if world == null:
		return
	_exodus = NelvarExodus.new()
	_exodus.begin(_devourer, world, _devourer.attack_damage(ray_damage_percent * _stat(&"ray_damage")),
		roundi(_stat(&"exodus_rays")))
	_exodus.released.connect(_on_exodus_released)
	_cooldowns[&"exodus"] = _stat(&"exodus_cooldown")
	_devourer.voice.exodus_gather.play()
	_devourer.on_attack(&"exodus")


func _on_exodus_released(_rays: int) -> void:
	_devourer.on_attack(&"exodus_release")
	_devourer.voice.release_exodus()


func _winding_up() -> bool:
	return _exodus != null and is_instance_valid(_exodus) and _exodus.is_winding_up()


# Во время рывка и замаха Исхода другие способности ждут.
func _busy() -> bool:
	return is_dashing() or _winding_up()


func _exit_tree() -> void:
	if _winding_up():
		_exodus.cancel()
		(_devourer.body_visual as NelvarSoulDevourerBody).stop_attack()
		_devourer.voice.cancel_exodus()


# The ability's numbers after mutations: the exports above are their bases
# (NelvarSoulDevourer._ability_stat_bases), the damage stats multiply the percents.
func _stat(stat: StringName) -> float:
	return _devourer.stats.value(stat)


# --- тряска камеры ----------------------------------------------------------------

## Shakes the camera by up to `strength` world units, settling over `time` seconds.
func shake(strength: float, time: float) -> void:
	if strength >= _shake * (_shake_left / maxf(_shake_time, 0.001)):
		_shake = strength
		_shake_left = time
		_shake_time = time


func _update_shake(delta: float) -> void:
	var camera := _devourer.camera
	if _shake_left <= 0.0:
		camera.offset = Vector2.ZERO
		return
	_shake_left = maxf(_shake_left - delta, 0.0)
	var power := _shake * _shake_left / _shake_time * GameSettingsScript.camera_shake_scale()
	camera.offset = Vector2(randf_range(-power, power), randf_range(-power, power)).round()
