class_name NelvarSoulDevourerBody
extends NelvarWandererBody
## Тело Пожирателя душ (soul_devourer.tscn, узел Body): один спрайт — призрак-демон на
## столбе огня из объёмной модели (tools/gen_devourer_sprites.py). Каждая анимация есть в
## VIEWS ракурсах (idle_0 … idle_23): тело не отражается, а смотрит на курсор тем
## ракурсом, что ближе всего. Ожидание играет и на ходу; атаки (play_attack()) играют
## поверх него и возвращаются к нему, доиграв: Взмах — правой или левой лапой (swipe_r,
## swipe_l), Клеймо — лапы вверх, Рывок — нырок вперёд (смотрит по ходу рывка), Исход —
## клубок на замахе (держит последний кадр) и раскрытие на выплеске (exodus_release).

## Ракурсов у каждой анимации (VIEWS генератора): ракурс 0 смотрит вправо по экрану,
## следующие — по часовой стрелке через 360 / VIEWS градусов.
const VIEWS := 24
## Глубина по земле в спрайте сжата во столько раз (GROUND_SQUASH генератора): взгляд
## вниз по экрану на 45° — это ракурс, повёрнутый к камере сильнее, чем на 45°.
const GROUND_SQUASH := 0.5
## Анимация атаки с большим приоритетом не прерывается меньшей.
const ATTACK_PRIORITY := {
	&"swipe_r": 1, &"swipe_l": 1, &"brand": 2, &"dash": 3, &"exodus": 4, &"exodus_release": 4,
}
## Эти атаки ускоряются вместе со скоростью атак; замах Исхода и рывок длятся сколько длятся.
const RATE_SCALED: Array[StringName] = [&"swipe_r", &"swipe_l", &"brand"]

## Текущий ракурс; сначала — лицом к камере.
var view := VIEWS / 4
## Текущая анимация атаки; пусто — ожидание.
var attack := &""
var _attack_rate := 1.0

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


# Рывок смотрит по ходу, всё остальное — на курсор.
func animate(direction: Vector2, aim_direction: Vector2, _airborne: bool, _running: bool) -> void:
	var facing := direction if attack == &"dash" else aim_direction
	if facing.length_squared() > 0.0001:
		view = view_for(facing)
	_play(attack if attack != &"" else &"idle")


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


func die() -> void:
	attack = &""
	sprite.speed_scale = 1.0
	_play(&"idle")
	sprite.stop()
	super()


# Анимация `base` в текущем ракурсе. Смена ракурса продолжает с того же кадра, чтобы
# поворот не сбивал её; другая анимация (или `restart`) начинается с начала.
func _play(base: StringName, restart := false) -> void:
	var animation := StringName("%s_%d" % [base, view])
	if sprite.animation == animation and not restart:
		# Доигравшая атака (замах Исхода) стоит на последнем кадре.
		if sprite.is_playing() or base != &"idle":
			return
	var same := String(sprite.animation).begins_with(String(base) + "_") \
		and String(sprite.animation).trim_prefix(String(base) + "_").is_valid_int()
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
