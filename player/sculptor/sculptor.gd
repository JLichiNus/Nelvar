class_name NelvarSculptor
extends NelvarPlayer
## Ваятель — земляной Странник (GDD §2.4): парящий элементаль земли, живой обвал;
## Молот — два сцепленных кулака. Медленный и тяжёлый: держит толпу Корнями, бьёт Молотом
## тех, кто дошёл, и прокалывает всех вокруг
## Частоколом.
##
## Твердь (GDD §2.4.2): чем медленнее он идёт, тем крепче стоит — к броне прибавляется до
## FIRM_ARMOR: всё стоя на месте, ничего на полной скорости шага и быстрее, между ними —
## поровну (firmness()). Замедление от замахов и стойки тоже считается: в стойке
## Частокола он неподвижен и крепок.
##
## Способности — узел Abilities (NelvarSculptorAbilities): Молот, Гряда шипов, Корни,
## Частокол. Его сцена (sculptor.tscn) без узлов Air-набора: нет Attacks, Sounds и
## таймеров полёта, поэтому всё, что NelvarPlayer делает с ними, здесь переопределено.

## Брони прибавляется стоя на месте (проценты, как у брони).
const FIRM_ARMOR := 40.0
## Врождённое восстановление (ОЗ/с): земля держит его на ногах.
const REGEN := 0.5
## Ids of the abilities, in the HUD's order (abilities()).
const ABILITY_IDS: Array[StringName] = [&"hammer", &"spikes", &"roots", &"palisade"]
## Характеристики набора Ваятеля, которые меняют мутации (GDD §3.5): его способности.
## Мутации Воздуха и Пожирателя ему не выпадают.
const KIT_STATS: Array[StringName] = [
	&"hammer_cooldown", &"hammer_damage", &"hammer_reach",
	&"spikes_cooldown", &"spikes_damage", &"spikes_length",
	&"roots_cooldown", &"roots_damage", &"roots_length",
	&"palisade_cooldown", &"palisade_radius",
]

@onready var kit: NelvarSculptorAbilities = $Abilities
@onready var voice: NelvarSculptorSounds = $Voice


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
		kit.try_hammer()
	if Input.is_action_just_pressed("attack_wave"):
		kit.try_spikes()
	if Input.is_action_just_pressed("speed_boost"):
		kit.try_roots()
	if Input.is_action_just_pressed("special_compression"):
		kit.try_palisade()


func kit_stats() -> Array[StringName]:
	return KIT_STATS


func _ability_stat_bases() -> Dictionary:
	return {
		&"regen": REGEN,
		&"hammer_cooldown": kit.hammer_cooldown,
		&"hammer_reach": kit.hammer_reach,
		&"spikes_cooldown": kit.spikes_cooldown,
		&"spikes_length": kit.spikes_length,
		&"roots_cooldown": kit.roots_cooldown,
		&"roots_length": kit.roots_length,
		&"palisade_cooldown": kit.palisade_cooldown,
		&"palisade_radius": kit.palisade_radius,
	}


func abilities() -> Array[StringName]:
	return ABILITY_IDS


func ability_cooldown_left(ability: StringName) -> float:
	return kit.cooldown_left(ability)


func is_ability_active(ability: StringName) -> bool:
	return kit.is_active(ability)


func reset_cooldowns() -> void:
	kit.reset_cooldowns()


## How firmly it stands, 0..1: 1 standing still, 0 at its full walking speed or faster.
func firmness() -> float:
	if is_dead():
		return 0.0
	var top := stats.value(&"move_speed") * move_scale
	if top <= 0.0:
		return 1.0
	return clampf(1.0 - velocity.length() / top, 0.0, 1.0)


## Its armour now: Твердь adds up to FIRM_ARMOR the slower it goes.
func current_armor() -> float:
	return super() + FIRM_ARMOR * firmness()


## Damage of an attack doing `percent`% of the base damage: the common multiplier and the
## low-health mutation.
func attack_damage(percent: float) -> float:
	var situational := stats.value(&"low_health_damage") if is_low_health() else 0.0
	return base_damage() * percent / 100.0 * stats.value(&"damage") * maxf(1.0 + situational / 100.0, 0.1)


## How high above its ground point the chest is.
func chest_lift() -> float:
	return global_position.y - get_aim_origin().y


## Where its attacks go: the scene it was placed in (a map), or its parent.
func world_node() -> Node:
	return owner if owner != null else get_parent()


## Its abilities slow it down (the windups) or hold it still (the stance).
func _physics_process(delta: float) -> void:
	if not (is_dead() or is_falling() or held):
		ability_speed_scale = kit.speed_scale()
	super(delta)


# Удар качает его и бросает в лицо каменную крошку.
func _on_damaged(_amount: float, _from: Vector2) -> void:
	if is_dead():
		return
	body_visual.play_attack(&"hurt")
	(body_visual as NelvarSculptorBody).flash(Color(1.0, 0.92, 0.8), 0.7)


func _die() -> void:
	kit.cancel()
	super()
