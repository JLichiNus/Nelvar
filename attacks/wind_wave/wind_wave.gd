class_name NelvarWindWave
extends Area2D

# Спрайтшит генерирует tools/gen_attack_sprites.py: колонки — кадры расширения,
# строки — направления 0..90°, прочие квадранты получаются отражением.
# Кадры уже нарисованы нужного размера, поэтому Visual не масштабируется
# и не вращается вместе с узлом — пиксели остаются ровными и одного размера
# с пикселями игрока. При смене duration/start_size/end_size — перегенерировать.
const SHEET_TEXEL := NelvarPixelArt.FIGURE_TEXEL
## Радиус дуги в локальных координатах узла (CollisionPolygon2D) и полуугол
## серпа — с его задней кромки срываются клочья воздуха.
const ARC_RADIUS := 35.0
const ARC_HALF_ANGLE := deg_to_rad(66.0)
## Клочьев в секунду с задней кромки и до какой доли полёта они срываются (потом серп
## тает).
const AIR_RATE := 320.0
const AIR_UNTIL := 0.8
## Штрихов в секунду с передней кромки: серп тормозит, а сорванный им воздух летит
## дальше и обгоняет его — порыв не обрывается вместе с серпом.
const FRONT_RATE := 110.0
## Облачко у кулака на выходе, всплеск у задетого врага, клочья, на которые серп
## рассыпается в конце (частиц).
const LAUNCH_BURST := 9
const HIT_BURST := 7
const END_PUFFS := 14
const TRAIL_SCRIPT := preload("res://fx/wind_projectile_trail.gd")


@export var travel_distance: float = 360.0
@export var duration: float = 0.55
@export var fade_duration: float = 0.10  # текстура сама рассыпается, это лишь добивка
@export var start_size := Vector2(70.0, 70.0)
@export var end_size := Vector2(180.0, 180.0)
## Set by the player at launch from its base damage (wave_damage_percent).
@export var damage: float = 8.0
@export var knockback_force: float = 550.0
## Mutations grow or shrink the wave. The sprite stays on whole texels, so
## the size snaps to multiples of 1/SHEET_TEXEL (4/3, 5/3, 2/3...).
@export var size_multiplier: float = 1.0
## Where the player stood when they cast it: on a map with walls that block sight
## (the caster's NelvarPlayer.sight_mask, copied to sight_mask) it only reaches enemies
## seen from there. INF: no check.
var sight_from := Vector2.INF
var sight_mask := 0
## Where the player stood when they cast it: the side the wave hits from (a guarded
## enemy, the Shield Bearer, asks it). INF: the point it was launched from.
var cast_from := Vector2.INF

var direction := Vector2.RIGHT
var _hit_targets: Dictionary = {}
var _sheet_row := 0
var _visual: Sprite2D
## Клочья воздуха, сорванные волной; дотаивают и после неё.
var _air: NelvarWindProjectileTrail
var _air_carry := 0.0
var _front_carry := 0.0
var _last_progress := 0.0
# Где серп был в прошлом кадре: по разнице — его скорость (штрихи её обгоняют).
var _last_position := Vector2.INF


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)


## The player's numbers for this wave (NelvarPlayerAttacks), before launch(): ranges and
## the duration scale the scene's own; `attack_rate` speeds the wave up.
func setup(wave_damage: float, range_scale: float, size_scale: float, attack_rate: float) -> void:
	damage = wave_damage
	travel_distance *= range_scale
	size_multiplier = size_scale
	if attack_rate != 1.0:
		duration /= maxf(attack_rate, 0.05)


## Hits only what can be seen from `from` (walls on `mask` block it); mask 0: everything.
func set_sight(from: Vector2, mask: int) -> void:
	sight_from = from
	sight_mask = mask


## Monitoring and monitorable stay as wind_wave.tscn has them: the wave finds what it
## hits, nothing needs to find the wave.
func launch(origin: Vector2, launch_direction: Vector2) -> void:
	global_position = origin
	if launch_direction.length_squared() > 0.0001:
		direction = launch_direction.normalized()
	rotation = direction.angle()
	var size := _snapped_size()
	scale = Vector2.ONE * size
	modulate.a = 1.0
	_hit_targets.clear()
	if not cast_from.is_finite():
		cast_from = origin - direction * 20.0
	_setup_visual()
	_setup_air()

	var tween := create_tween().set_parallel(true)
	tween.tween_property(
		self,
		"global_position",
		origin + direction * travel_distance,
		duration
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(
		self,
		"scale",
		end_size / start_size * size,
		duration
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(
		self,
		"modulate:a",
		0.0,
		minf(fade_duration, duration)
	).set_delay(maxf(duration - fade_duration, 0.0))
	# Последним в том же tween — чтобы спрайт брал уже обновлённый масштаб узла.
	tween.tween_method(_update_visual, 0.0, 1.0, duration)
	tween.chain().tween_callback(_finish)


# Воздух — сосед волны, а не ребёнок: волна исчезает, а сорванные клочья
# дотаивают сами. Добавлен перед волной, поэтому рисуется под ней.
func _setup_air() -> void:
	var parent := get_parent()
	if parent == null or _air != null:
		return
	_air = TRAIL_SCRIPT.new()
	_air.lifetime = Vector2(0.28, 0.6)
	_air.curl_radius = 3.8
	parent.add_child(_air)
	parent.move_child(_air, get_index())
	# Порыв срывается с кулака облачком, которое уносит вслед за серпом.
	_air.burst_at(global_position - direction * 20.0, LAUNCH_BURST, Vector2(40.0, 110.0), direction * 140.0)


# Клочья срываются с задней кромки серпа, чаще у кончиков, и уносятся
# назад и прочь от оси — за волной остаётся рваное облачко завитков.
func _emit_air(progress: float) -> void:
	var step := progress - _last_progress
	_last_progress = progress
	if _air == null or not is_instance_valid(_air):
		return
	var delta := get_process_delta_time()
	var wave_velocity := Vector2.ZERO
	if _last_position.is_finite() and delta > 0.0:
		wave_velocity = (global_position - _last_position) / delta
	_last_position = global_position
	_emit_front(step, wave_velocity)
	if progress > AIR_UNTIL:
		return
	_air_carry += step * duration * AIR_RATE
	while _air_carry >= 1.0:
		_air_carry -= 1.0
		var side := 1.0 if randf() < 0.5 else -1.0
		var angle := ARC_HALF_ANGLE * sqrt(randf()) * side
		var at := to_global(Vector2.from_angle(angle) * ARC_RADIUS * randf_range(0.8, 0.95))
		var away := direction.orthogonal() * -side
		var velocity := (
			-direction * randf_range(40.0, 120.0)
			+ away * randf_range(30.0, 110.0) * absf(angle) / ARC_HALF_ANGLE
		)
		_air.emit_puff(at, velocity, direction)


# Штрихи с передней кромки: летят вперёд быстрее серпа, который тормозит, и
# закручиваются уже перед ним.
func _emit_front(step: float, velocity: Vector2) -> void:
	_front_carry += step * duration * FRONT_RATE
	var speed := velocity.length()
	while _front_carry >= 1.0:
		_front_carry -= 1.0
		var angle := ARC_HALF_ANGLE * randf_range(-0.85, 0.85)
		var at := to_global(Vector2.from_angle(angle) * ARC_RADIUS * randf_range(0.97, 1.05))
		var ahead := maxf(speed, 160.0) * randf_range(1.05, 1.35)
		var spread := direction.orthogonal() * signf(angle) * randf_range(0.0, 40.0)
		_air.emit_puff(at, direction * ahead + spread, direction)


# Серп рассыпается: вдоль всей дуги клочья срываются наружу и вперёд.
func _finish() -> void:
	if _air != null and is_instance_valid(_air):
		for i in END_PUFFS:
			var angle := ARC_HALF_ANGLE * lerpf(-1.0, 1.0, (i + randf() * 0.8) / END_PUFFS)
			var out := Vector2.from_angle(rotation + angle)
			var at := to_global(Vector2.from_angle(angle) * ARC_RADIUS * randf_range(0.85, 1.0))
			_air.emit_puff(at, out * randf_range(40.0, 90.0) + direction * 50.0, out)
		_air.release(global_position, direction, 0)
	queue_free()


func _setup_visual() -> void:
	# launch() может прийти раньше _ready, поэтому без @onready.
	_visual = $Visual
	_sheet_row = NelvarWindSheet.aim(_visual, direction)
	_update_visual(0.0)


func _update_visual(progress: float) -> void:
	var column := mini(int(progress * _visual.hframes), _visual.hframes - 1)
	_visual.frame_coords = Vector2i(column, _sheet_row)
	_visual.global_rotation = 0.0
	var texel := SHEET_TEXEL * _snapped_size()
	_visual.global_scale = Vector2(texel, texel)
	_emit_air(progress)


func _snapped_size() -> float:
	return maxf(roundf(SHEET_TEXEL * size_multiplier), 1.0) / SHEET_TEXEL


func _on_body_entered(body: Node) -> void:
	_hit(body)


func _on_area_entered(area: Area2D) -> void:
	_hit(area)


func _hit(target: Node) -> void:
	var collision_object := target as CollisionObject2D
	if collision_object == null or collision_object.collision_layer & 8 == 0:
		return
	var target_id := target.get_instance_id()
	if _hit_targets.has(target_id):
		return
	# Behind a wall: out of reach.
	if sight_from.is_finite() and target is Node2D \
			and not NelvarPlayer.sight_clear(get_world_2d(), sight_from, (target as Node2D).global_position,
				sight_mask):
		return
	_hit_targets[target_id] = true
	# Enemy projectiles that can be turned back (a Whistler's bubble) are sent
	# the way the wave goes instead of being hit.
	if target.has_method("deflect"):
		target.call("deflect", direction)
		return
	if target.has_method("take_damage"):
		target.call("take_damage", damage, cast_from)
		# Воздух бьёт о врага и разлетается, его самого сносит дальше.
		if _air != null and is_instance_valid(_air) and target is Node2D:
			_air.burst_at((target as Node2D).global_position, HIT_BURST, Vector2(50.0, 130.0), direction * 160.0)
	# A mini-boss is moved, but its attack is not broken off.
	var boss := NelvarMiniBoss.of(target)
	if boss != null:
		boss.wind_push(direction * knockback_force)
	elif target.has_method("apply_knockback"):
		target.call("apply_knockback", direction * knockback_force)
