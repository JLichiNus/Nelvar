class_name NelvarPlayerAttacks
extends Node
## The player's three attacks (player.tscn, node Attacks): the LMB shot, the
## RMB wind wave and the R compression — their scenes, cooldowns and damage.
## The player calls it from its own _process (cool_down, then try_* on input),
## so it has no _process of its own.

## Extra projectiles of one shot spread in a fan this many degrees apart.
const FAN_STEP_DEGREES := 9.0

@export var projectile_scene: PackedScene
@export var wave_scene: PackedScene
@export var compression_scene: PackedScene
@export var primary_cooldown: float = 0.20
## Each shot leaves up to this many degrees off the aim, either side.
@export var primary_spread_degrees: float = 4.0
@export var wave_cooldown: float = 3.0
@export var compression_cooldown: float = 8.0
@export var wave_spawn_distance: float = 53.0
@export var compression_max_range: float = 650.0
@export var compression_target_radius: float = 140.0

@export_category("Damage")
## Percentages of the player's base damage (NelvarPlayer.base_damage(), RoR2-style).
@export var primary_damage_percent: float = 200.0
@export var wave_damage_percent: float = 1000.0
@export var compression_impact_percent: float = 500.0
## Every compression tick_interval while the target is squeezed.
@export var compression_tick_percent: float = 300.0

var _primary_cooldown_left := 0.0
var _wave_cooldown_left := 0.0
var _compression_cooldown_left := 0.0

@onready var _player := get_parent() as NelvarPlayer


## Cooldowns run at the player's attack_rate.
func cool_down(delta: float) -> void:
	var attack_rate := _player.attack_rate
	_primary_cooldown_left = maxf(_primary_cooldown_left - delta * attack_rate, 0.0)
	_wave_cooldown_left = maxf(_wave_cooldown_left - delta * attack_rate, 0.0)
	_compression_cooldown_left = maxf(_compression_cooldown_left - delta * attack_rate, 0.0)


## Seconds left of the wave's or the compression's cooldown (NelvarPlayer.ability_cooldown_left).
func cooldown_left(ability: StringName) -> float:
	match ability:
		&"wave":
			return _wave_cooldown_left
		&"compression":
			return _compression_cooldown_left
	return 0.0


func reset_cooldowns() -> void:
	_primary_cooldown_left = 0.0
	_wave_cooldown_left = 0.0
	_compression_cooldown_left = 0.0


# `attack_stat`: the attack's own damage multiplier (primary_damage...).
# Mutations multiply it with the common damage and the situational bonuses.
func damage(percent: float, attack_stat: StringName) -> float:
	var stats := _player.stats
	var situational := stats.value(&"air_damage") if _player.is_airborne() else stats.value(&"ground_damage")
	if _player.is_low_health():
		situational += stats.value(&"low_health_damage")
	var multiplier := stats.value(&"damage") * stats.value(attack_stat) * maxf(1.0 + situational / 100.0, 0.1)
	return _player.base_damage() * percent / 100.0 * multiplier


func try_primary() -> void:
	if _primary_cooldown_left > 0.0:
		return
	var stats := _player.stats
	# Split shot: extra projectiles fan out evenly around the aim.
	var count := maxi(roundi(stats.value(&"primary_projectiles")), 1)
	var spread_degrees := stats.value(&"primary_spread")
	var spread := deg_to_rad(randf_range(-spread_degrees, spread_degrees))
	for i in count:
		var projectile := _instantiate_attack(projectile_scene, "ЛКМ-снаряд") as NelvarWindProjectile
		if projectile == null:
			return
		var fan := deg_to_rad(FAN_STEP_DEGREES * (i - (count - 1) / 2.0))
		projectile.setup(damage(primary_damage_percent, &"primary_damage"),
			stats.value(&"projectile_speed") * _player.attack_rate, roundi(stats.value(&"projectile_pierce")))
		projectile.launch(_player.projectile_spawn.global_position, _player.aim_direction.rotated(spread + fan))
	# Напор: снаряды чаще.
	_primary_cooldown_left = stats.value(&"primary_cooldown") / _player.momentum.fire_rate()
	_player.on_attack(&"attack_primary")
	_player.sounds.feed_shot_wind()


func try_wave() -> void:
	if _wave_cooldown_left > 0.0:
		return
	var wave := _instantiate_attack(wave_scene, "ПКМ-волна") as NelvarWindWave
	if wave == null:
		return
	var stats := _player.stats
	_wave_cooldown_left = stats.value(&"wave_cooldown")
	_player.on_attack(&"attack_wave")
	_player.sounds.wave_sound.play()
	# Волна забирает весь Напор и бьёт сильнее.
	var charge := _player.momentum.release()
	var wave_damage := damage(wave_damage_percent, &"wave_damage") \
		* (1.0 + NelvarPlayerMomentum.WAVE_DAMAGE_BONUS * charge)
	var wave_size := stats.value(&"wave_size") * (1.0 + NelvarPlayerMomentum.WAVE_SIZE_BONUS * charge)
	wave.setup(wave_damage, stats.value(&"wave_range"), wave_size, _player.attack_rate)
	var aim_direction := _player.aim_direction
	var wave_origin := _player.get_aim_origin() + aim_direction * wave_spawn_distance
	if _player.sight_mask != 0:
		wave.set_sight(_player.global_position, _player.sight_mask)
	wave.cast_from = _player.global_position
	wave.launch(wave_origin, aim_direction)


func try_compression() -> void:
	if _compression_cooldown_left > 0.0:
		return
	# Без цели способность не срабатывает и кулдаун не тратится.
	var target := _find_compression_target()
	if target == null:
		return
	var compression := _instantiate_attack(compression_scene, "R-сжатие") as NelvarWindCompression
	if compression == null:
		return
	_compression_cooldown_left = _player.stats.value(&"compression_cooldown")
	_player.on_attack(&"attack_compression")
	compression.setup(damage(compression_impact_percent, &"compression_damage"),
		damage(compression_tick_percent, &"compression_damage"))
	compression.start_compression(target, _player.get_aim_origin())


# Ближайший к курсору враг в пределах compression_target_radius от курсора
# и compression_max_range от игрока.
func _find_compression_target() -> Node2D:
	var cursor := _player.get_global_mouse_position()
	var max_range := compression_max_range * _player.stats.value(&"compression_range")
	var max_range_sq := max_range * max_range
	var best_distance_sq := compression_target_radius * compression_target_radius
	var best: Node2D = null
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Node2D
		if enemy == null or (enemy is NelvarEnemy and not (enemy as NelvarEnemy).can_be_held()):
			continue
		var range_sq := _player.get_aim_origin().distance_squared_to(enemy.global_position)
		if range_sq > max_range_sq:
			continue
		var distance_sq := cursor.distance_squared_to(enemy.global_position)
		if distance_sq <= best_distance_sq and _player.can_see(enemy.global_position):
			best_distance_sq = distance_sq
			best = enemy
	return best


## The attack goes into the scene the player was placed in (a map, the arena), so it
## stays in the world while the player moves; a player added by code (no owner) puts it
## next to itself.
func _instantiate_attack(scene: PackedScene, attack_name: String) -> Node:
	if scene == null:
		push_warning("Не назначена сцена атаки: %s." % attack_name)
		return null
	var world := _player.owner if _player.owner != null else _player.get_parent()
	if world == null:
		push_warning("Невозможно создать %s: игрок не в сцене." % attack_name)
		return null
	var attack := scene.instantiate()
	world.add_child(attack)
	return attack
