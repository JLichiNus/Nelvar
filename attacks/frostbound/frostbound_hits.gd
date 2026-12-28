class_name NelvarFrostboundHits
extends RefCounted
## Что общего у атак Застывшего (GDD §2.5): удар с правилом Стужи (strike()) и ледяная
## крошка. Кого задела форма — NelvarDevourerHits (враги, хёртбокс босса, пузыри Свистуна).
##
## Раскол (GDD §2.5.2): удар по замёрзшему врагу сильнее в Застывший.shatter_multiplier()
## раз и разбивает лёд; враг, убитый замёрзшим, разлетается осколками (NelvarShatter),
## которые ранят и охлаждают соседей — замёрзший сосед, убитый ими, разлетается тоже.
## Убитый не замёрзшим, но на холоде от chilled_shatter_threshold, разлетается слабее
## (chilled_shatter_share): иначе с ростом урона враги умирали бы, не успев замёрзнуть.
## Единственный и мини-боссы не замерзают: на полном холоде удар по ним сильнее на половину надбавки
## Раскола (Застывший.boss_shatter_multiplier()), лёд не бьётся.

## Ледяная крошка: от блика к глубине.
const ICE: Array[Color] = [
	Color8(240, 246, 255), Color8(184, 212, 255), Color8(112, 160, 240), Color8(56, 100, 206),
	Color8(30, 56, 150), Color8(18, 30, 90),
]
## Морозный пар: светлый, тает.
const MIST: Array[Color] = [Color8(232, 242, 255), Color8(190, 214, 250), Color8(140, 176, 236), Color8(96, 132, 210)]


## Hits `target` for `damage` and chills it by `chill` (0..1 of full, times the Frostbound's
## chill power); a frozen one takes the shatter bonus instead and thaws. True if it died.
static func strike(frostbound: NelvarFrostbound, target: Node, damage: float, chill: float) -> bool:
	var cold := NelvarChill.of(target, false)
	var frozen := cold != null and cold.is_frozen()
	if frozen and is_instance_valid(frostbound):
		damage *= frostbound.shatter_multiplier()
	elif cold != null and cold.is_boss() and cold.amount >= 1.0 and is_instance_valid(frostbound):
		damage *= frostbound.boss_shatter_multiplier()
	var at := (target as Node2D).global_position if target is Node2D else Vector2.INF
	var cold_before := cold.amount if cold != null else 0.0
	target.call("take_damage", damage)
	var killed := target.has_method("is_dead") and bool(target.call("is_dead"))
	if frozen:
		if killed and at.is_finite() and is_instance_valid(frostbound):
			NelvarShatter.burst(frostbound, target.get_parent(), at)
		elif is_instance_valid(cold):
			cold.shatter()
	elif killed and at.is_finite() and is_instance_valid(frostbound) \
			and cold_before >= frostbound.kit.chilled_shatter_threshold:
		NelvarShatter.burst(frostbound, target.get_parent(), at, frostbound.kit.chilled_shatter_share)
	elif not killed and chill > 0.0 and is_instance_valid(frostbound):
		var made := NelvarChill.of(target)
		if made != null:
			made.add(chill * frostbound.chill_power(), frostbound.freeze_time())
	return killed


## Ice chips thrown from `at`: they fly and fall back.
static func chips(world: Node, at: Vector2, count: int, speed: Vector2, direction := Vector2.UP,
		spread := PI) -> void:
	var cloud := chips_cloud(world)
	add_chips(cloud, at, count, speed, direction, spread)
	cloud.release()


## Cold mist from `at`: it drifts on and melts.
static func mist(world: Node, at: Vector2, count: int, speed: Vector2, direction := Vector2.ZERO,
		spread := PI) -> void:
	var cloud := mist_cloud(world)
	add_mist(cloud, at, count, speed, direction, spread)
	cloud.release()


## A cloud for chips from many places at once (add_chips()), one node for them all; release()
## it after the last.
static func chips_cloud(world: Node) -> NelvarCinders:
	var cloud := NelvarCinders.spawn(world, ICE, 15)
	cloud.gravity = Vector2(0.0, 460.0)
	cloud.drag = 1.4
	return cloud


static func add_chips(cloud: NelvarCinders, at: Vector2, count: int, speed: Vector2, direction := Vector2.UP,
		spread := PI) -> void:
	cloud.burst(at, count, speed, Vector2(0.25, 0.5), direction, spread, 0.3)


## The same for mist (add_mist()).
static func mist_cloud(world: Node) -> NelvarCinders:
	var cloud := NelvarCinders.spawn(world, MIST, 15)
	cloud.gravity = Vector2(0.0, -20.0)
	cloud.drag = 2.4
	return cloud


static func add_mist(cloud: NelvarCinders, at: Vector2, count: int, speed: Vector2, direction := Vector2.ZERO,
		spread := PI) -> void:
	cloud.burst(at, count, speed, Vector2(0.35, 0.8), direction, spread, 0.35)
