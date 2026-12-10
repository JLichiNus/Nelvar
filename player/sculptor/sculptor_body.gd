class_name NelvarSculptorBody
extends NelvarWandererBody
## Тело Ваятеля (sculptor.tscn, узел Body): один спрайт — элементаль земли, глыбы на
## корнях, парящие над своей тенью (тень — в листах же), из объёмной модели (tools/gen_sculptor_sprites.py). Каждая анимация
## есть в VIEWS ракурсах (idle_0 … idle_23). Тело не отражается, а смотрит на курсор
## ближайшим ракурсом.
## Стоя — ожидание (сжат); двигаясь в любую сторону — ход (move): глыбы
## расходятся. Атаки (play_attack()) играют поверх и
## возвращаются к ним, доиграв: Молот (hammer), Гряда шипов (spikes), Корни (roots),
## стойка Частокола (palisade — держит последний кадр) и удар (palisade_release); удар по
## нему — отдача (hurt), её прерывает любая атака. Смерть — осыпается на землю грудой (death).
##
## Листы — по одному на анимацию, строка — ракурс, столбец — кадр. SpriteFrames
## собираются из них при первой нужде (frames()) и живут, пока жива игра.
##
## Вспышка (flash()) — шейдер спрайта, а не modulate: modulate мигает при мутациях.

## Анимация атаки с большим приоритетом не прерывается меньшей.
const ATTACK_PRIORITY := {
	&"hurt": 0, &"hammer": 1, &"spikes": 2, &"roots": 2, &"palisade": 4, &"palisade_release": 4,
}
## Анимации без атаки: ожидание, шаг и смерть.
const BASES: Array[StringName] = [&"idle", &"move", &"death"]
## Кадры и скорость каждой анимации — как в генераторе (FRAMES, FPS, LOOPS).
const FRAMES := {
	&"idle": 12, &"move": 12, &"hammer": 9, &"spikes": 7, &"roots": 6, &"palisade": 6,
	&"palisade_release": 6, &"hurt": 4, &"death": 12,
}
const FPS := {
	&"idle": 8.0, &"move": 10.0, &"hammer": 12.0, &"spikes": 12.0, &"roots": 14.0, &"palisade": 10.0,
	&"palisade_release": 14.0, &"hurt": 16.0, &"death": 10.0,
}
const LOOPS: Array[StringName] = [&"idle", &"move"]
## Кадр на листе, пиксели.
const FRAME_SIZE := Vector2i(44, 48)
const SHEET_DIR := "res://player/sculptor/sprites/sculptor_%s.png"
## Смерть гасит тело до цвета камня за столько секунд.
const DEATH_FADE := 1.1
const FLASH_SHADER := preload("res://player/sculptor/sculptor_flash.gdshader")
## Эти атаки ускоряются вместе со скоростью атак; стойка длится сколько длится.
const RATE_SCALED: Array[StringName] = [&"hammer", &"spikes", &"roots"]

## Все анимации, на всю игру; null — ещё не собраны.
static var _frames: SpriteFrames

## Текущая анимация атаки; пусто — ожидание.
var attack := &""
var _attack_rate := 1.0
var _dead := false
var _flash_tween: Tween
var _material: ShaderMaterial

@onready var sprite: AnimatedSprite2D = $Sprite


## Every animation in every view, cut from the sheets.
static func frames() -> SpriteFrames:
	if _frames != null:
		return _frames
	var built := SpriteFrames.new()
	built.remove_animation(&"default")
	for base: StringName in FRAMES:
		var sheet := load(SHEET_DIR % base) as Texture2D
		var count: int = FRAMES[base]
		for view_index in VIEWS:
			var animation := StringName("%s_%d" % [base, view_index])
			built.add_animation(animation)
			built.set_animation_speed(animation, FPS[base])
			built.set_animation_loop(animation, base in LOOPS)
			var row := view_index
			for i in count:
				var atlas := AtlasTexture.new()
				atlas.atlas = sheet
				atlas.region = Rect2(Vector2(i * FRAME_SIZE.x, row * FRAME_SIZE.y), FRAME_SIZE)
				built.add_frame(animation, atlas)
	_frames = built
	return built


func sprites() -> Array[AnimatedSprite2D]:
	return [sprite]


func _ready() -> void:
	super()
	sprite.sprite_frames = frames()
	sprite.animation_finished.connect(_on_animation_finished)
	_material = ShaderMaterial.new()
	_material.shader = FLASH_SHADER
	sprite.material = _material
	_play(&"idle")


func animate(direction: Vector2, aim_direction: Vector2, _airborne: bool, _running: bool) -> void:
	if _dead:
		return
	if aim_direction.length_squared() > 0.0001:
		view = view_for(aim_direction)
	if attack != &"":
		_play(attack)
		return
	_play(&"move" if direction.length_squared() > 0.01 else &"idle")


## The sprite flares `color` and fades back over `time` (a hit taken, a layer grown).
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


func play_attack(animation_name: StringName) -> void:
	if _dead or not ATTACK_PRIORITY.has(animation_name):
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


## Back to idle at once (the stance was called off).
func stop_attack() -> void:
	attack = &""
	sprite.speed_scale = 1.0
	_play(&"idle")


func die() -> void:
	attack = &""
	_dead = true
	sprite.speed_scale = 1.0
	_play(&"death", true)
	stop_tween()
	position = rest_position
	scale = _rest_scale
	_restart_tween().tween_property(self, "modulate", DEAD_COLOR, DEATH_FADE) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func recover() -> void:
	_dead = false
	super()


# Анимация `base` в текущем ракурсе. Смена ракурса продолжает с того же кадра; другая
# анимация (или `restart`) начинается с начала.
func _play(base: StringName, restart := false) -> void:
	var animation := StringName("%s_%d" % [base, view])
	if sprite.animation == animation and not restart:
		if sprite.is_playing() or not base in LOOPS:
			return
	var current := String(sprite.animation)
	var current_base := StringName(current.substr(0, current.rfind("_")))
	# Та же анимация в другом ракурсе; ожидание и шаг — один цикл: переход между ними не
	# сбивает фазу.
	var same := current_base == base or (base in LOOPS and current_base in LOOPS)
	var frame := sprite.frame
	var progress := sprite.frame_progress
	sprite.play(animation)
	if restart:
		sprite.set_frame_and_progress(0, 0.0)
	elif same:
		sprite.set_frame_and_progress(mini(frame, FRAMES[base] - 1), progress)


# Атака доиграла: к ожиданию. Стойка Частокола ждёт удара на последнем кадре.
func _on_animation_finished() -> void:
	if attack != &"" and attack != &"palisade":
		stop_attack()
