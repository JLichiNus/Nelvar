class_name NelvarPlayerBody
extends NelvarWandererBody
## The Air Wanderer's visible body (player.tscn, node Body): the vortex and the torso
## floating above it. Adds to NelvarWandererBody the two layers' locomotion and attack
## animations, the hover bob and the wind trail.

# Анимация атаки с большим приоритетом не прерывается меньшей.
const ATTACK_PRIORITY := {
	&"attack_primary": 1,
	&"attack_wave": 2,
	&"attack_compression": 3,
}

# Покачивание корпуса над смерчем: на сколько текселей и с каким периодом.
@export var hover_bob_texels: float = 1.0
@export var hover_bob_period: float = 1.3
# Сколько персонаж ещё смотрит на курсор после атаки — без этого при зажатой
# ЛКМ спиной вперёд он дёргался бы между выстрелами.
@export var attack_facing_hold: float = 0.25
## Shown while running or flying (the player's WindTrail).
@export var wind_trail: CPUParticles2D

# Текущая анимация атаки корпуса; пусто — корпус повторяет локомоцию ног.
var _attack_animation := &""
var _attack_facing_left := 0.0
var _hover_time := 0.0

@onready var vortex_sprite: AnimatedSprite2D = $Vortex
@onready var torso_sprite: AnimatedSprite2D = $Torso


func _ready() -> void:
	super()
	torso_sprite.animation_finished.connect(_on_torso_animation_finished)


# Корпус парит над смерчем, покачиваясь на целый тексель — пиксели
# остаются на сетке. Смерч не качается: его кончик касается земли.
func hover(delta: float) -> void:
	_hover_time = fmod(_hover_time + delta, hover_bob_period)
	var up := sin(_hover_time / hover_bob_period * TAU) > 0.0
	torso_sprite.position.y = -hover_bob_texels if up else 0.0


## Every physics frame: the time the body keeps facing the cursor after an attack runs out.
func hold_facing(delta: float) -> void:
	_attack_facing_left = maxf(_attack_facing_left - delta, 0.0)


# Спрайт из двух слоёв: смерч всегда играет локомоцию, корпус — локомоцию
# синхронно со смерчем или анимацию атаки поверх неё.
# Во время атаки персонаж смотрит на курсор, иначе — по ходу движения
# (а без горизонтального движения — тоже на курсор).
func animate(direction: Vector2, aim_direction: Vector2, airborne: bool, running: bool) -> void:
	var facing_aim := _attack_animation != &"" or _attack_facing_left > 0.0
	var facing_x := aim_direction.x if facing_aim else direction.x
	if absf(facing_x) < 0.01:
		facing_x = aim_direction.x
	_face(facing_x)

	var locomotion := &"idle"
	if airborne:
		locomotion = &"fly"
	elif direction != Vector2.ZERO:
		locomotion = &"run" if running else &"walk"
	# Хвост смерча тянется против хода: спиной вперёд (атака против хода)
	# смерч играет *_back с хвостом в другую сторону, а корпус не
	# наклоняется вперёд и играет idle.
	var moving_backwards := (
		locomotion != &"idle"
		and absf(direction.x) >= 0.01
		and (direction.x < 0.0) != _facing_left
	)
	var vortex_animation := locomotion
	var torso_locomotion := locomotion
	if moving_backwards:
		vortex_animation = StringName(String(locomotion) + "_back")
		torso_locomotion = &"idle"
	if vortex_sprite.animation != vortex_animation:
		# Кадров у всех анимаций смерча поровну — продолжаем с того же
		# кадра, чтобы вращение не дёргалось при смене анимации.
		var frame := vortex_sprite.frame
		var progress := vortex_sprite.frame_progress
		vortex_sprite.play(vortex_animation)
		vortex_sprite.set_frame_and_progress(frame, progress)
	wind_trail.emitting = (
		direction != Vector2.ZERO
		and (locomotion == &"run" or locomotion == &"fly")
	)

	if _attack_animation != &"":
		return
	if torso_sprite.animation != torso_locomotion:
		torso_sprite.play(torso_locomotion)
	torso_sprite.set_frame_and_progress(
		vortex_sprite.frame,
		vortex_sprite.frame_progress
	)


func play_attack(animation_name: StringName) -> void:
	_attack_facing_left = attack_facing_hold
	if _attack_animation != &"" \
			and ATTACK_PRIORITY[_attack_animation] > ATTACK_PRIORITY[animation_name]:
		return
	_attack_animation = animation_name
	torso_sprite.play(animation_name)
	# play() не перезапускает ту же анимацию, если она ещё не доиграла.
	torso_sprite.set_frame_and_progress(0, 0.0)


func sprites() -> Array[AnimatedSprite2D]:
	return [vortex_sprite, torso_sprite]


func set_attack_rate(rate: float) -> void:
	torso_sprite.speed_scale = rate


## Напор (0..1): the vortex spins faster, up to twice at full.
func set_momentum(share: float) -> void:
	vortex_sprite.speed_scale = 1.0 + share


func _on_torso_animation_finished() -> void:
	if torso_sprite.animation == _attack_animation:
		_attack_animation = &""


func fall(duration: float, tint: Color) -> void:
	wind_trail.emitting = false
	super(duration, tint)


func die() -> void:
	_attack_animation = &""
	for sprite: AnimatedSprite2D in [vortex_sprite, torso_sprite]:
		sprite.play(&"idle")
		sprite.stop()
	torso_sprite.position.y = 0.0
	wind_trail.emitting = false
	super()
