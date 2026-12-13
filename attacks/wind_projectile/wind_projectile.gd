class_name NelvarWindProjectile
extends Area2D

# Спрайтшит генерирует tools/gen_attack_sprites.py: колонки — кадры завитка
# внутри шарика, строки — направления 0..90°, прочие квадранты получаются
# отражением. Visual не вращается вместе с узлом — пиксели остаются
# ровными и одного размера с пикселями игрока.
const SHEET_TEXEL := NelvarPixelArt.FIGURE_TEXEL
const TRAIL_SCRIPT := preload("res://fx/wind_projectile_trail.gd")
## Частицы, разлетающиеся при попадании и при исчезновении в конце полёта.
const HIT_BURST := 7
const FADE_BURST := 4


@export var speed: float = 900.0
## Set by the player at launch from its base damage (primary_damage_percent).
@export var damage: float = 5.0
## Distance the shot flies before it fades out (the same reach as R).
@export var max_range: float = 650.0
@export var frame_duration: float = 0.07

## Enemies the projectile flies through before it stops (mutations).
@export var pierce: int = 0

var direction := Vector2.RIGHT
## Where the shot was a physics step ago: the side a hit comes from (a guarded enemy,
## the Shield Bearer, asks it).
var _last_position := Vector2.INF
var _hit_targets: Dictionary = {}
var _sheet_row := 0
var _anim_time := 0.0
var _visual: Sprite2D
var _trail: NelvarWindProjectileTrail
var _finished := false
var _travelled := 0.0


func _ready() -> void:
	# Enemies that see shots coming (a Butterfly dodges them from afar) look for them here.
	add_to_group(&"player_shots")
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)


## The player's numbers for this shot (NelvarPlayerAttacks), before launch().
func setup(shot_damage: float, speed_scale: float, pierce_count: int) -> void:
	damage = shot_damage
	speed *= speed_scale
	pierce = pierce_count


func launch(origin: Vector2, launch_direction: Vector2) -> void:
	global_position = origin
	if launch_direction.length_squared() > 0.0001:
		direction = launch_direction.normalized()
	rotation = direction.angle()
	_setup_visual()
	_setup_trail()


## Turns the shot by `angle` radians on its way (an air hopper's gust bends it).
func turn(angle: float) -> void:
	direction = direction.rotated(angle)
	rotation = direction.angle()
	if _visual != null:
		_sheet_row = NelvarWindSheet.aim(_visual, direction)
		_update_visual()


func _physics_process(delta: float) -> void:
	_last_position = global_position
	var step := minf(speed * delta, max_range - _travelled)
	global_position += direction * step
	_travelled += step
	_anim_time += delta
	_update_visual()
	if _trail != null:
		_trail.follow(global_position, direction)
	if _travelled >= max_range:
		_finish(FADE_BURST)


func _setup_visual() -> void:
	# launch() может прийти раньше _ready, поэтому без @onready.
	_visual = $Visual
	_sheet_row = NelvarWindSheet.aim(_visual, direction)
	_update_visual()


# Шлейф — сосед снаряда, а не ребёнок: после попадания он дотаивает сам.
# Добавлен перед снарядом, поэтому рисуется под шариком.
func _setup_trail() -> void:
	var parent := get_parent()
	if parent == null or _trail != null:
		return
	_trail = TRAIL_SCRIPT.new()
	parent.add_child(_trail)
	parent.move_child(_trail, get_index())
	_trail.follow(global_position, direction)


func _finish(burst: int) -> void:
	if _finished:
		return
	_finished = true
	if _trail != null and is_instance_valid(_trail):
		_trail.release(global_position, direction, burst)
	queue_free()


func _update_visual() -> void:
	if _visual == null:
		return
	var column := int(_anim_time / maxf(frame_duration, 0.01)) % _visual.hframes
	_visual.frame_coords = Vector2i(column, _sheet_row)
	_visual.global_rotation = 0.0
	_visual.global_scale = Vector2(SHEET_TEXEL, SHEET_TEXEL)


func _on_body_entered(body: Node) -> void:
	_hit(body)


func _on_area_entered(area: Area2D) -> void:
	_hit(area)


func _hit(target: Node) -> void:
	# queue_free отложенный: в том же физическом кадре могут прийти ещё сигналы.
	if _finished:
		return
	# A gust lets the shot through and bends it (NelvarHopperGust).
	if target.has_method("bend_shot"):
		target.call("bend_shot", self)
		return
	var collision_object := target as CollisionObject2D
	var is_enemy := (
		collision_object != null
		and collision_object.collision_layer & 8 != 0
		and target.has_method("take_damage")
	)
	if not is_enemy:
		_finish(HIT_BURST)
		return
	var target_id := target.get_instance_id()
	if _hit_targets.has(target_id):
		return
	_hit_targets[target_id] = true
	var from := _last_position if _last_position.is_finite() else global_position - direction * 12.0
	# A pointed hit: an enemy that cares where its line goes is told.
	if target.has_method("take_shot"):
		target.call("take_shot", damage, from, direction)
	else:
		target.call("take_damage", damage, from)
	# A guard took it (a shield): the shot stops there, as on a wall.
	if pierce <= 0 or (target.has_method("guards_from") and target.call("guards_from", from)):
		_finish(HIT_BURST)
		return
	pierce -= 1
