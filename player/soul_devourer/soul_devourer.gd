class_name NelvarSoulDevourer
extends NelvarPlayer
## Пожиратель душ — огненный Странник ближнего боя (GDD §2.3): копит души убитых и
## выплёскивает их Исходом.
##
## Души (GDD §2.3.2) живут в забеге (NelvarPlayerProgress.souls) и переносятся между
## локациями. Убийство даёт душу, несмертельный удар Взмахом, Клеймом или Рывком —
## полдуши; каждая целая душа — +DAMAGE_PER_SOUL к урону. Душа, влетевшая в грудь (от
## убитого или подобранная), лечит на SOUL_HEAL. Удар по Пожирателю вышибает душу — не
## чаще раза в KNOCK_GAP (её можно подобрать, NelvarSoul), а если рядом враги и он долго не
## бьёт — души выгорают.
##
## Способности — узел Abilities (NelvarDevourerAbilities): Взмах пламени, Клеймо, Рывок
## сквозь пепел, Исход. Его сцена (soul_devourer.tscn) без узлов Air-набора: нет Attacks,
## Sounds и таймеров полёта, поэтому всё, что NelvarPlayer делает с ними, здесь
## переопределено.

signal souls_changed(souls: float, maximum: float)

const MAX_SOULS := 50.0
## Каждая целая душа прибавляет столько к множителю урона (0.01 — +1%).
const DAMAGE_PER_SOUL := 0.01
const KILL_SOULS := 1.0
## За несмертельный удар Взмахом, Клеймом или Рывком — за каждого задетого врага.
const HIT_SOULS := 0.5
## Удар по Пожирателю вышибает столько душ, но не чаще раза в KNOCK_GAP секунд.
const LOST_SOULS := 1.0
const KNOCK_GAP := 1.75
## Столько здоровья даёт каждая целая душа, влетевшая в грудь.
const SOUL_HEAL := 4.0
## Выгорание: враги ближе BURNOUT_RANGE, а Пожиратель BURNOUT_DELAY секунд не бьёт —
## гаснет по душе каждые BURNOUT_INTERVAL.
const BURNOUT_DELAY := 6.0
const BURNOUT_INTERVAL := 0.5
const BURNOUT_RANGE := 700.0
## Ids of the abilities, in the HUD's order (abilities()).
const ABILITY_IDS: Array[StringName] = [&"swipe", &"brand", &"dash", &"exodus"]
## Врождённое лечение за убийство (ОЗ), сверх души, которая прилетит в грудь.
const KILL_HEAL := 2.0
## Характеристики набора Пожирателя, которые меняют мутации (GDD §3.5): его способности
## и души. Мутации Воздуха (полёт, снаряды, волна, сжатие) ему не выпадают.
const KIT_STATS: Array[StringName] = [
	&"swipe_cooldown", &"swipe_damage", &"brand_cooldown", &"brand_damage", &"brand_range",
	&"dash_cooldown", &"dash_distance", &"dash_damage", &"trail_damage",
	&"exodus_cooldown", &"ray_damage", &"exodus_rays",
	&"soul_power", &"soul_heal", &"burnout_delay", &"souls_lost",
]

## Halves count; always within 0..MAX_SOULS.
var souls: float:
	get:
		return run.player.souls
	set(value):
		value = clampf(snappedf(value, 0.5), 0.0, MAX_SOULS)
		if is_equal_approx(value, run.player.souls):
			return
		run.player.souls = value
		souls_changed.emit(value, MAX_SOULS)
## Seconds since the Devourer last hit anything (burnout).
var _since_hit := 0.0
var _burnout_clock := 0.0
## Seconds till a hit may knock a soul out again.
var _knock_left := 0.0

@onready var kit: NelvarDevourerAbilities = $Abilities
@onready var voice: NelvarDevourerSounds = $Voice
## Its light, the souls circling it, sparks and how it looks hit (only the look).
@onready var aura: NelvarDevourerAura = $Aura


## The run's souls come with it to a map made ahead.
func take_run(state: NelvarRunState) -> void:
	super(state)
	souls_changed.emit(souls, MAX_SOULS)


func _ready_abilities() -> void:
	damaged.connect(_on_damaged)
	aura.setup(self)
	souls_changed.emit(souls, MAX_SOULS)


func _update_sounds(_delta: float) -> void:
	pass


func _use_abilities(delta: float) -> void:
	kit.update(delta)
	if no_cooldowns:
		kit.reset_cooldowns()
	if Input.is_action_pressed("attack_primary"):
		kit.try_swipe()
	if Input.is_action_just_pressed("attack_wave"):
		kit.try_brand()
	if Input.is_action_just_pressed("speed_boost"):
		kit.try_dash()
	if Input.is_action_just_pressed("special_compression"):
		kit.try_exodus()


func kit_stats() -> Array[StringName]:
	return KIT_STATS


func _ability_stat_bases() -> Dictionary:
	return {
		&"kill_heal": KILL_HEAL,
		&"swipe_cooldown": kit.swipe_cooldown,
		&"brand_cooldown": kit.brand_cooldown,
		&"brand_range": kit.brand_range,
		&"dash_cooldown": kit.dash_cooldown,
		&"dash_distance": kit.dash_distance,
		&"exodus_cooldown": kit.exodus_cooldown,
		&"exodus_rays": kit.exodus_max_souls,
		&"burnout_delay": BURNOUT_DELAY,
		&"souls_lost": LOST_SOULS,
	}


func abilities() -> Array[StringName]:
	return ABILITY_IDS


func ability_cooldown_left(ability: StringName) -> float:
	return kit.cooldown_left(ability)


func is_ability_active(ability: StringName) -> bool:
	return kit.is_active(ability)


func reset_cooldowns() -> void:
	kit.reset_cooldowns()


## The dash carries it over the ground like a throw: hazards and falls wait till it lands.
func is_airborne() -> bool:
	return kit.is_dashing() or super()


## True while souls are going out (enemies near, no hits for burnout_delay — BURNOUT_DELAY
## before mutations): the HUD flickers the last one.
func is_burning_out() -> bool:
	return souls > 0.0 and _since_hit >= stats.value(&"burnout_delay") and _enemies_near()


## Damage of an attack doing `percent`% of the base damage: the common multiplier, the
## souls' bonus and the low-health mutation.
func attack_damage(percent: float) -> float:
	var situational := stats.value(&"low_health_damage") if is_low_health() else 0.0
	var soul_bonus := 1.0 + DAMAGE_PER_SOUL * stats.value(&"soul_power") * floorf(souls)
	return base_damage() * percent / 100.0 * stats.value(&"damage") * soul_bonus \
		* maxf(1.0 + situational / 100.0, 0.1)


## An attack of the Devourer hit `target`: burnout starts over; a kill sends a soul flying
## to it (the kill itself counted it, register_kill()), a hit that did not kill gives
## half a soul when `feeds` (Взмах, Клеймо, Рывок — not Исход or the burning trail).
func on_hit(target: Node2D, killed: bool, feeds: bool) -> void:
	_since_hit = 0.0
	if killed:
		_send_soul(target.global_position, 0.0)
	elif feeds:
		souls += HIT_SOULS


## Called by an enemy when it dies (through the "player" group); one of a crowd (an
## ant) gives its share of a soul.
func register_kill(share: float = 1.0, toward_rejection := true) -> void:
	if is_dead():
		return
	super(share, toward_rejection)
	souls += KILL_SOULS * share


## The camera shakes through the kit, which already shakes it for the Devourer's blows.
func shake_camera(strength: float, time: float) -> void:
	kit.shake(strength, time)


## How high above its ground point the chest is (attacks are drawn there).
func chest_lift() -> float:
	return global_position.y - get_aim_origin().y


## Where its attacks and souls go: the scene it was placed in (a map), or its parent.
func world_node() -> Node:
	return owner if owner != null else get_parent()


## A dropped or flying soul reached the Devourer: `value` souls more and `heal` health
## (times the soul_heal mutations).
func absorb_soul(value: float, heal_amount := 0.0) -> void:
	if is_dead():
		return
	souls += value
	heal(heal_amount * stats.value(&"soul_heal"))


func _physics_process(delta: float) -> void:
	if is_dead() or is_falling() or held:
		super(delta)
		return
	_since_hit += delta
	_knock_left = maxf(_knock_left - delta, 0.0)
	_burn_out(delta)
	if kit.is_dashing():
		_dash(delta)
		return
	super(delta)


func _dash(delta: float) -> void:
	_invulnerability_left = maxf(_invulnerability_left - delta, 0.0)
	velocity = kit.dash_velocity()
	move_and_slide()
	kit.dash_moved(delta)
	_update_animation(velocity.normalized())


func _burn_out(delta: float) -> void:
	if not is_burning_out():
		_burnout_clock = 0.0
		return
	_burnout_clock += delta
	if _burnout_clock >= BURNOUT_INTERVAL:
		_burnout_clock -= BURNOUT_INTERVAL
		souls -= 1.0


func _enemies_near() -> bool:
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Node2D
		if enemy != null and enemy.global_position.distance_squared_to(global_position) \
				< BURNOUT_RANGE * BURNOUT_RANGE:
			return true
	return false


# Удар вышибает душу: она падает в стороне от удара, её можно подобрать.
func _on_damaged(_amount: float, from: Vector2) -> void:
	var lost := minf(floorf(stats.value(&"souls_lost")), souls)
	if lost <= 0.0 or is_dead() or _knock_left > 0.0:
		return
	_knock_left = KNOCK_GAP
	souls -= lost
	voice.soul_lost.play()
	var away := Vector2.from_angle(randf() * TAU)
	if from.is_finite() and not from.is_equal_approx(global_position):
		away = (global_position - from).normalized().rotated(randf_range(-0.6, 0.6))
	_drop_soul(global_position + away * randf_range(46.0, 70.0), lost)


func _drop_soul(at: Vector2, value: float) -> void:
	var soul := _make_soul()
	if soul != null:
		soul.drop(at, value)


## A soul leaves `from` and flies into the Devourer's chest; `value` souls on arrival.
func _send_soul(from: Vector2, value: float) -> void:
	var soul := _make_soul()
	if soul != null:
		soul.fly(from, value)


func _make_soul() -> NelvarSoul:
	var world := world_node()
	if world == null:
		return null
	var soul := NelvarSoul.new()
	soul.devourer = self
	world.add_child(soul)
	return soul
