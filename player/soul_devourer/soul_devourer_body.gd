class_name NelvarSoulDevourerBody
extends NelvarWandererBody
## Тело Пожирателя душ (soul_devourer.tscn, узел Body): один спрайт — призрак-демон на
## столбе огня из объёмной модели (tools/gen_devourer_sprites.py). Каждая анимация есть в
## VIEWS ракурсах (idle_0 … idle_23): тело не отражается, а смотрит на курсор тем
## ракурсом, что ближе всего. Стоя — ожидание; в полёте вперёд, туда, куда он смотрит,
## — полёт (move: клонится, столб хлещет хвостом, пламя сносит назад), пятясь — снова
## ожидание. Атаки (play_attack()) играют поверх и возвращаются к ним, доиграв: Взмах —
## правой или левой лапой (swipe_r, swipe_l), Клеймо — лапы вверх, Рывок — нырок вперёд
## (смотрит по ходу рывка), Исход — клубок на замахе (держит последний кадр) и раскрытие
## на выплеске (exodus_release); удар по нему — отдача (hurt), её прерывает любая атака.
## Смерть — оседает в свой столб и гаснет (death).
##
## Вспышка (flash()) — шейдер спрайта, а не modulate: modulate мигает при мутациях.

## Ракурсов у каждой анимации (VIEWS генератора): ракурс 0 смотрит вправо по экрану,
## следующие — по часовой стрелке через 360 / VIEWS градусов.
const VIEWS := 24
## Глубина по земле в спрайте сжата во столько раз (GROUND_SQUASH генератора): взгляд
## вниз по экрану на 45° — это ракурс, повёрнутый к камере сильнее, чем на 45°.
const GROUND_SQUASH := 0.5
## Анимация атаки с большим приоритетом не прерывается меньшей.
const ATTACK_PRIORITY := {
	&"hurt": 0, &"swipe_r": 1, &"swipe_l": 1, &"brand": 2, &"dash": 3, &"exodus": 4, &"exodus_release": 4,
}
## Анимации без атаки: ожидание, полёт и смерть (каждая тоже в VIEWS ракурсах).
const BASES: Array[StringName] = [&"idle", &"move", &"death"]
## Полёт играет, если он движется не дальше этого угла от взгляда, иначе — ожидание.
const MOVE_CONE := deg_to_rad(100.0)
## Смерть гасит тело до цвета углей за столько секунд (её анимация — 1.2 с).
const DEATH_FADE := 1.1
const FLASH_SHADER := preload("res://player/soul_devourer/devourer_flash.gdshader")
## Эти атаки ускоряются вместе со скоростью атак; замах Исхода и рывок длятся сколько длятся.
const RATE_SCALED: Array[StringName] = [&"swipe_r", &"swipe_l", &"brand"]

## Текущий ракурс; сначала — лицом к камере.
var view := VIEWS / 4
## Текущая анимация атаки; пусто — ожидание.
var attack := &""
var _attack_rate := 1.0
var _dead := false
var _flash_tween: Tween
var _material: ShaderMaterial

@onready var sprite: AnimatedSprite2D = $Sprite


## The view whose facing, drawn on the screen, is closest to `aim` (a screen direction).
static func view_for(aim: Vector2) -> int:
	var angle := atan2(aim.y / GROUND_SQUASH, aim.x)
	return posmod(roundi(angle / TAU * VIEWS), VIEWS)


func sprites() -> Array[AnimatedSprite2D]:
	return [sprite]


func _ready() -> void:
	super()
	sprite.animation_finished.connect(_on_animation_finished)
	_material = ShaderMaterial.new()
	_material.shader = FLASH_SHADER
	sprite.material = _material


# Рывок смотрит по ходу, всё остальное — на курсор.
func animate(direction: Vector2, aim_direction: Vector2, _airborne: bool, _running: bool) -> void:
	if _dead:
		return
	var facing := direction if attack == &"dash" else aim_direction
	if facing.length_squared() > 0.0001:
		view = view_for(facing)
	if attack != &"":
		_play(attack)
		return
	var forward := direction.length_squared() > 0.01 and (aim_direction.length_squared() < 0.0001
		or absf(direction.angle_to(aim_direction)) <= MOVE_CONE)
	_play(&"move" if forward else &"idle")


## The sprite flares `color` and fades back over `time` (a hit taken, a soul swallowed,
## Exodus): drawn by its shader, `strength` 0..1 of the way to the colour.
func flash(color: Color, strength := 1.0, time := 0.18) -> void:
	if _material == null:
		return
	if _flash_tween != null:
		_flash_tween.kill()
	_material.set_shader_parameter(&"flash_color", color)
	_material.set_shader_parameter(&"flash", strength)
	_flash_tween = create_tween()
	_flash_tween.tween_method(func(value: float) -> void: _material.set_shader_parameter(&"flash", value),
		strength, 0.0, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## How hot the body glows (0..1), for the shader: its cracks and fire brighten with souls.
func set_heat(heat: float) -> void:
	if _material != null:
		_material.set_shader_parameter(&"heat", heat)


func play_attack(animation_name: StringName) -> void:
	if not ATTACK_PRIORITY.has(animation_name):
		return
	if attack != &"" and ATTACK_PRIORITY[attack] > ATTACK_PRIORITY[animation_name]:
		return
	attack = animation_name
	sprite.speed_scale = _attack_rate if attack in RATE_SCALED else 1.0
	_play(attack, true)


func set_attack_rate(rate: float) -> void:
	_attack_rate = rate
	if attack in RATE_SCALED:
		sprite.speed_scale = rate


## Back to idle at once (Exodus was called off before its release).
func stop_attack() -> void:
	attack = &""
	sprite.speed_scale = 1.0
	_play(&"idle")


# Оседает в столб и гаснет; тело темнеет до цвета мёртвого постепенно.
func die() -> void:
	attack = &""
	_dead = true
	sprite.speed_scale = 1.0
	_play(&"death", true)
	stop_tween()
	position = rest_position
	# A death in the middle of a fall: whole again, the fall's tint fades on.
	scale = _rest_scale
	_restart_tween().tween_property(self, "modulate", DEAD_COLOR, DEATH_FADE) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## Back on the ground after a fall: alive again.
func recover() -> void:
	_dead = false
	super()


# Анимация `base` в текущем ракурсе. Смена ракурса продолжает с того же кадра, чтобы
# поворот не сбивал её; другая анимация (или `restart`) начинается с начала.
func _play(base: StringName, restart := false) -> void:
	var animation := StringName("%s_%d" % [base, view])
	if sprite.animation == animation and not restart:
		# Доигравшая атака (замах Исхода) и смерть стоят на последнем кадре.
		if sprite.is_playing() or not base in [&"idle", &"move"]:
			return
	var same := String(sprite.animation).begins_with(String(base) + "_") \
		and String(sprite.animation).trim_prefix(String(base) + "_").is_valid_int()
	# Ожидание и полёт — один цикл: переход между ними не сбивает фазу.
	var current := String(sprite.animation).get_slice("_", 0)
	if not same and base in [&"idle", &"move"] and current in ["idle", "move"]:
		same = true
	var frame := sprite.frame
	var progress := sprite.frame_progress
	sprite.play(animation)
	# play() не перезапускает ту же анимацию, если она ещё не доиграла.
	if restart:
		sprite.set_frame_and_progress(0, 0.0)
	elif same:
		sprite.set_frame_and_progress(frame, progress)


# Атака доиграла: к ожиданию. Замах Исхода ждёт выплеска на последнем кадре.
func _on_animation_finished() -> void:
	if attack != &"" and attack != &"exodus":
		stop_attack()
