class_name NelvarSoul
extends Node2D
## Душа (GDD §2.3.2): бирюзовый огонёк с глазами (soul.png из tools/gen_devourer_attacks.py).
##
## fly() — душа убитого врага: вырывается из тела, делает петлю и, ускоряясь, влетает
## Пожирателю в грудь (его счёт душ уже пополнило само убийство, value — сверх того) и
## лечит его. drop() — выбитая ударом: отскакивает в сторону, парит DROP_LIFETIME секунд и
## мигает под конец; Пожиратель, подошедший ближе MAGNET_RANGE, втягивает её, получает
## value и лечится. Лечение — NelvarSoulDevourer.SOUL_HEAL за целую душу.
## За душой тянется след искр.

const SHEET := preload("res://attacks/soul_devourer/soul/soul.png")
const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const FRAMES := 8
const FPS := 12.0
const DROP_LIFETIME := 5.0
const MAGNET_RANGE := 80.0
## Arrival: this close to the chest the soul is taken.
const CATCH_RANGE := 14.0

var devourer: NelvarSoulDevourer
var value := 0.0
## Health it gives on arrival.
var heal := 0.0
var _flying := false
var _velocity := Vector2.ZERO
var _age := 0.0
var _sprite: Sprite2D
var _trail: NelvarCinders
var _trail_carry := 0.0


func _ready() -> void:
	z_index = 12
	_sprite = Sprite2D.new()
	_sprite.texture = SHEET
	_sprite.hframes = FRAMES
	_sprite.scale = Vector2.ONE * TEXEL
	# Ноги огонька — у точки узла.
	_sprite.offset = Vector2(0.0, -SHEET.get_height() / 2.0 + 4.0)
	add_child(_sprite)
	_trail = NelvarCinders.spawn(get_parent(), NelvarCinders.SOUL, 11)
	_trail.gravity = Vector2(0.0, -30.0)


## A killed enemy's soul: out of the body at `from`, into the Devourer's chest.
func fly(from: Vector2, soul_value: float) -> void:
	global_position = from + Vector2(0.0, -18.0)
	value = soul_value
	heal = NelvarSoulDevourer.SOUL_HEAL
	_flying = true
	# Сначала вырывается вверх и в сторону, потом его тянет к груди.
	_velocity = Vector2(randf_range(-160.0, 160.0), randf_range(-260.0, -180.0))
	_trail.burst(global_position, 10, Vector2(40.0, 120.0), Vector2(0.25, 0.5))


## A soul knocked out of the Devourer: thrown to `at`, there to be taken back.
func drop(at: Vector2, soul_value: float) -> void:
	value = soul_value
	heal = NelvarSoulDevourer.SOUL_HEAL * soul_value
	var from := devourer.get_aim_origin() if devourer != null else at
	global_position = from
	var tween := create_tween()
	tween.tween_property(self, "global_position", at, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_trail.burst(from, 12, Vector2(50.0, 150.0), Vector2(0.25, 0.55))


func _process(delta: float) -> void:
	_age += delta
	_sprite.frame = int(_age * FPS) % FRAMES
	if devourer == null or not is_instance_valid(devourer) or devourer.is_dead():
		_vanish()
		return
	var chest := devourer.get_aim_origin()
	if not _flying:
		_sprite.position.y = roundf(sin(_age * 4.0) * 1.5) * TEXEL
		# Последнюю секунду мигает.
		_sprite.visible = _age < DROP_LIFETIME - 1.0 or int(_age * 10.0) % 2 == 0
		if _age >= DROP_LIFETIME:
			_vanish()
			return
		if _age > 0.3 and global_position.distance_to(chest) < MAGNET_RANGE:
			_flying = true
			_velocity = Vector2.ZERO
		_emit_trail(delta, 6.0)
		return
	# Наводится на грудь: тяга растёт со временем, поэтому сначала петля, потом рывок.
	var to_chest := chest - global_position
	var pull := 900.0 + _age * 2600.0
	_velocity = _velocity.lerp(to_chest.normalized() * minf(pull, 1400.0), minf(delta * (2.0 + _age * 10.0), 1.0))
	global_position += _velocity * delta
	_emit_trail(delta, 40.0)
	if to_chest.length() < CATCH_RANGE + _velocity.length() * delta:
		_arrive()


func _emit_trail(delta: float, rate: float) -> void:
	_trail_carry += delta * rate
	while _trail_carry >= 1.0:
		_trail_carry -= 1.0
		_trail.emit(global_position + Vector2(randf_range(-4.0, 4.0), randf_range(-12.0, 0.0)),
			-_velocity * 0.15 + Vector2(randf_range(-20.0, 20.0), randf_range(-30.0, -5.0)),
			randf_range(0.2, 0.45))


func _arrive() -> void:
	devourer.absorb_soul(value, heal)
	_trail.burst(devourer.get_aim_origin(), 14, Vector2(60.0, 160.0), Vector2(0.15, 0.35), Vector2.ZERO, PI, 0.4)
	_trail.release()
	queue_free()


func _vanish() -> void:
	if _trail != null and is_instance_valid(_trail):
		_trail.burst(global_position + Vector2(0.0, -12.0), 8, Vector2(20.0, 70.0), Vector2(0.3, 0.6))
		_trail.release()
	queue_free()
