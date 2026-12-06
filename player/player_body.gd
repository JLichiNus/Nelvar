class_name NelvarPlayerBody
extends NelvarWandererBody
## Тело Вихря (player.tscn, узел Body): два спрайта объёмной модели
## (tools/gen_vortex_sprites.py) в VIEWS ракурсах — смерч и торс над ним. Слоя два, чтобы
## атаки торса не останавливали смерч. Оба смотрят на курсор (view), не отражаясь.
##
## Смерч играет ожидание или ход: вперёд, назад, вправо или влево от взгляда (move_f,
## move_b, move_r, move_l, в полёте fly_*) — хвост тянется против хода, так что Вихрь,
## который пятится и стреляет, выглядит пятящимся. Бег и Напор раскручивают смерч.
## Торс играет ожидание, ход вперёд (move), полёт (fly) — кадр в кадр со смерчем — или
## атаку поверх них; доиграв её, возвращается к ним. Тычки ЛКМ чередуют кулаки
## (attack_primary_r, attack_primary_l). Корпус парит над смерчем, качаясь на тексель.

## Анимация атаки с большим приоритетом не прерывается меньшей.
const ATTACK_PRIORITY := {
	&"attack_primary": 1,
	&"attack_wave": 2,
	&"attack_compression": 3,
}
## Ход вперёд — не дальше этого угла от взгляда, назад — не ближе 180° минус он;
## остальное — шаг вбок.
const FORWARD_CONE := deg_to_rad(55.0)
## Смерч на бегу крутится во столько раз быстрее (в генераторе — шаг 12 к/с, бег 16).
const RUN_SPIN := 4.0 / 3.0

# Покачивание корпуса над смерчем: на сколько текселей и с каким периодом.
@export var hover_bob_texels: float = 1.0
@export var hover_bob_period: float = 1.3
## Shown while running or flying (the player's WindTrail).
@export var wind_trail: CPUParticles2D

# Текущая анимация атаки корпуса (attack_primary_l, не attack_primary); пусто — корпус
# повторяет локомоцию.
var _attack_animation := &""
# Атака, которую она играет (ключ ATTACK_PRIORITY).
var _attack := &""
# Следующий тычок — левым.
var _left_jab := false
var _hover_time := 0.0
var _momentum := 0.0
var _running := false

@onready var vortex_sprite: AnimatedSprite2D = $Vortex
@onready var torso_sprite: AnimatedSprite2D = $Torso


func _ready() -> void:
	super()
	torso_sprite.animation_finished.connect(_on_torso_animation_finished)


# Корпус парит над смерчем, покачиваясь на целый тексель — пиксели остаются на сетке.
# Смерч не качается: его кончик касается земли.
func hover(delta: float) -> void:
	_hover_time = fmod(_hover_time + delta, hover_bob_period)
	var up := sin(_hover_time / hover_bob_period * TAU) > 0.0
	torso_sprite.position.y = -hover_bob_texels if up else 0.0


## The way of a move relative to the facing: &"f", &"b", &"r" or &"l".
static func way_of(direction: Vector2, aim_direction: Vector2) -> StringName:
	var turn := angle_difference(ground_angle(aim_direction), ground_angle(direction))
	if absf(turn) <= FORWARD_CONE:
		return &"f"
	if absf(turn) >= PI - FORWARD_CONE:
		return &"b"
	# По часовой стрелке от взгляда — правая рука персонажа.
	return &"r" if turn > 0.0 else &"l"


func animate(direction: Vector2, aim_direction: Vector2, airborne: bool, running: bool) -> void:
	if aim_direction.length_squared() > 0.0001:
		view = view_for(aim_direction)
	var moving := direction.length_squared() > 0.0001
	var way := way_of(direction, aim_direction) if moving else &"f"
	var vortex_base := &"idle"
	if airborne:
		vortex_base = StringName("fly_" + way)
	elif moving:
		vortex_base = StringName("move_" + way)
	_running = running and moving
	_play_synced(vortex_sprite, vortex_base)
	_update_spin()
	wind_trail.emitting = moving and (running or airborne)

	if _attack_animation != &"":
		_play_synced(torso_sprite, _attack_animation)
		return
	var torso_base := &"idle"
	if airborne:
		torso_base = &"fly"
	elif moving and way == &"f":
		torso_base = &"move"
	_play_synced(torso_sprite, torso_base)
	torso_sprite.set_frame_and_progress(vortex_sprite.frame, vortex_sprite.frame_progress)


func play_attack(animation_name: StringName) -> void:
	if _attack != &"" and ATTACK_PRIORITY[_attack] > ATTACK_PRIORITY[animation_name]:
		return
	_attack = animation_name
	_attack_animation = animation_name
	if animation_name == &"attack_primary":
		_attack_animation = &"attack_primary_l" if _left_jab else &"attack_primary_r"
		_left_jab = not _left_jab
	torso_sprite.play(StringName("%s_%d" % [_attack_animation, view]))
	# play() не перезапускает ту же анимацию, если она ещё не доиграла.
	torso_sprite.set_frame_and_progress(0, 0.0)


func sprites() -> Array[AnimatedSprite2D]:
	return [vortex_sprite, torso_sprite]


func set_attack_rate(rate: float) -> void:
	torso_sprite.speed_scale = rate


## Напор (0..1): the vortex spins faster, up to twice at full.
func set_momentum(share: float) -> void:
	_momentum = share
	_update_spin()


func fall(duration: float, tint: Color) -> void:
	wind_trail.emitting = false
	super(duration, tint)


func die() -> void:
	_attack = &""
	_attack_animation = &""
	for sprite: AnimatedSprite2D in [vortex_sprite, torso_sprite]:
		sprite.play(StringName("idle_%d" % view))
		sprite.stop()
	torso_sprite.position.y = 0.0
	wind_trail.emitting = false
	super()


func _update_spin() -> void:
	vortex_sprite.speed_scale = (1.0 + _momentum) * (RUN_SPIN if _running else 1.0)


# Анимация `base` в текущем ракурсе. Смена ракурса или вида хода продолжает с того же
# кадра — у всех циклов кадров поровну, и поворот не сбивает вращение смерча; атака при
# повороте тоже продолжается с того же кадра.
func _play_synced(sprite: AnimatedSprite2D, base: StringName) -> void:
	var animation := StringName("%s_%d" % [base, view])
	if sprite.animation == animation:
		return
	var frame := sprite.frame
	var progress := sprite.frame_progress
	sprite.play(animation)
	sprite.set_frame_and_progress(frame, progress)


func _on_torso_animation_finished() -> void:
	if String(torso_sprite.animation).begins_with(String(_attack_animation) + "_"):
		_attack = &""
		_attack_animation = &""
