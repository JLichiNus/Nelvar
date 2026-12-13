class_name NelvarFrostbound
extends NelvarPlayer
## Застывший — ледяной Странник (GDD §2.5): элементаль из парящих кристаллов, ничем не
## связанных; вместо рук — два ледяных клинка. Фехтовальщик ближней дистанции: рубит,
## замораживает толпу и раскалывает замёрзших.
##
## Стужа (GDD §2.5.2): его удары охлаждают врагов, полный холод их замораживает, а удар по
## замёрзшему раскалывает лёд — правило на врагах (NelvarChill), удар — NelvarFrostboundHits.
##
## Свой лёд: на скользком льду он не скользит (sure_footed в сцене) и идёт по нему на
## ICE_SPEED быстрее.
##
## Способности — узел Abilities (NelvarFrostboundAbilities): Удар клинком, Круговой разрез,
## Скольжение, Ледяная гробница. Его сцена (frostbound.tscn) без узлов Air-набора: нет Attacks,
## Sounds и таймеров полёта, поэтому всё, что NelvarPlayer делает с ними, здесь переопределено.

## На льду он быстрее во столько раз.
const ICE_SPEED := 1.3
## Ids of the abilities, in the HUD's order (abilities()).
const ABILITY_IDS: Array[StringName] = [&"slash", &"spin", &"slide", &"tomb"]
## Характеристики набора Застывшего, которые меняют мутации (GDD §3.5): его способности и
## Стужа. Мутации Воздуха, Пожирателя и Ваятеля ему не выпадают.
const KIT_STATS: Array[StringName] = [
	&"slash_cooldown", &"slash_damage", &"slash_reach",
	&"spin_cooldown", &"spin_damage", &"spin_radius",
	&"slide_cooldown", &"slide_distance",
	&"tomb_cooldown", &"tomb_range",
	&"chill_power", &"freeze_time", &"shatter_damage",
]

@onready var kit: NelvarFrostboundAbilities = $Abilities
@onready var voice: NelvarFrostboundSounds = $Voice


func _ready_abilities() -> void:
	damaged.connect(_on_damaged)


func _update_sounds(_delta: float) -> void:
	pass


func _use_abilities(delta: float) -> void:
	kit.update(delta)
	body_visual.set_attack_rate(attack_rate)
	if no_cooldowns:
		kit.reset_cooldowns()
	if Input.is_action_pressed("attack_primary"):
		kit.try_slash()
	if Input.is_action_just_pressed("attack_wave"):
		kit.try_spin()
	if Input.is_action_just_pressed("speed_boost"):
		kit.try_slide()
	if Input.is_action_just_pressed("special_compression"):
		kit.try_tomb()


func kit_stats() -> Array[StringName]:
	return KIT_STATS


func _ability_stat_bases() -> Dictionary:
	return {
		&"slash_cooldown": kit.slash_cooldown,
		&"slash_reach": kit.slash_reach,
		&"spin_cooldown": kit.spin_cooldown,
		&"spin_radius": kit.spin_radius,
		&"slide_cooldown": kit.slide_cooldown,
		&"slide_distance": kit.slide_distance,
		&"tomb_cooldown": kit.tomb_cooldown,
		&"tomb_range": kit.tomb_range,
		&"freeze_time": kit.freeze_time,
	}


func abilities() -> Array[StringName]:
	return ABILITY_IDS


func ability_cooldown_left(ability: StringName) -> float:
	return kit.cooldown_left(ability)


func is_ability_active(ability: StringName) -> bool:
	return kit.is_active(ability)


func reset_cooldown(ability: StringName) -> void:
	kit.reset_cooldown(ability)


func reset_cooldowns() -> void:
	kit.reset_cooldowns()


## Damage of an attack doing `percent`% of the base damage: the common multiplier and the
## low-health mutation.
func attack_damage(percent: float) -> float:
	var situational := stats.value(&"low_health_damage") if is_low_health() else 0.0
	return base_damage() * percent / 100.0 * stats.value(&"damage") * maxf(1.0 + situational / 100.0, 0.1)


## How much harder a blow is on a frozen enemy (Раскол): the mutations change the bonus.
func shatter_multiplier() -> float:
	return 1.0 + (kit.shatter_multiplier - 1.0) * stats.value(&"shatter_damage")


## How much harder a blow is on the Only One at full cold: a share of the shatter bonus.
func boss_shatter_multiplier() -> float:
	return 1.0 + (shatter_multiplier() - 1.0) * kit.boss_shatter_share


## How much its blows chill, as a share of their own cold.
func chill_power() -> float:
	return stats.value(&"chill_power")


## How long full cold freezes an enemy.
func freeze_time() -> float:
	return stats.value(&"freeze_time")


## How high above its ground point the chest is.
func chest_lift() -> float:
	return global_position.y - get_aim_origin().y


## Where its attacks go: the scene it was placed in (a map), or its parent.
func world_node() -> Node:
	return owner if owner != null else get_parent()


## On slippery ice (the map's).
func on_ice() -> bool:
	return traction < 1.0


## On ice it goes faster. The Slide carries the body itself.
func _physics_process(delta: float) -> void:
	if is_dead() or is_falling() or held:
		super(delta)
		return
	ability_speed_scale = ICE_SPEED if on_ice() else 1.0
	if kit.is_sliding():
		_slide(delta)
		return
	super(delta)


## The Slide carries it like a throw: unhurt, over hazards; falls wait till it stops.
func is_airborne() -> bool:
	return kit.is_sliding() or super()


# Скольжение: несётся само, его не ранят; докатившись, он идёт своим шагом.
func _slide(delta: float) -> void:
	_invulnerability_left = maxf(_invulnerability_left - delta, 0.0)
	velocity = kit.slide_velocity()
	move_and_slide()
	kit.slide_moved(delta)
	if not kit.is_sliding():
		velocity = velocity.limit_length(stats.value(&"move_speed"))
	_update_animation(velocity.normalized())


# Удар — лёд звенит, кристаллы расходятся и светлеют.
func _on_damaged(_amount: float, _from: Vector2) -> void:
	if is_dead():
		return
	body_visual.play_attack(&"hurt")
	(body_visual as NelvarFrostboundBody).flash(Color(0.86, 0.94, 1.0), 0.7)


func _die() -> void:
	kit.cancel()
	super()
