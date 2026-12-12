class_name NelvarSculptorHits
extends RefCounted
## Что общего у атак Ваятеля (GDD §2.4.3): кого задела форма — через NelvarDevourerHits
## (враги, хёртбокс босса, пузыри Свистуна на слое ударов игрока), удар, кто босс, где
## в мире стоят те, кто растёт из земли (шипы, корни), и пыль с каменной крошкой.

## Каменная крошка и пыль: от светлого скола к земле.
const STONE: Array[Color] = [
	Color8(214, 206, 184), Color8(168, 162, 146), Color8(122, 118, 108), Color8(84, 80, 74),
	Color8(54, 50, 46),
]
const DUST: Array[Color] = [Color8(150, 128, 96), Color8(118, 98, 72), Color8(86, 70, 54), Color8(58, 46, 38)]


## Hits `target` for `damage`; true if that killed it.
static func strike(target: Node, damage: float) -> bool:
	target.call("take_damage", damage)
	return target.has_method("is_dead") and bool(target.call("is_dead"))


## The Only One (its body or its hurtbox): nothing holds it and nothing kills it at once.
static func is_boss(target: Node) -> bool:
	return target is NelvarBossHurtbox or target is NelvarTheOne


## A living enemy on the ground that roots and spikes can take (not the boss, not a
## bubble, not one in the air).
static func is_ground_enemy(target: Node) -> bool:
	var enemy := target as NelvarEnemy
	return enemy != null and not enemy.is_dead() and not enemy.is_airborne()


## Where something that grows out of the ground stands: among the map's actors, sorted by
## its foot with them (a spike in front of an enemy covers it, behind it is covered); a
## world with no Actors takes it as it is.
static func stand(world: Node, thing: Node2D, at: Vector2) -> void:
	var actors := world.get_node_or_null(^"Actors")
	(actors if actors != null else world).add_child(thing)
	thing.global_position = at


## Stone chips and dust thrown from `at`: they fly up and fall back.
static func debris(world: Node, at: Vector2, count: int, speed: Vector2, direction := Vector2.UP, spread := PI,
		colors: Array[Color] = STONE) -> void:
	var chips := NelvarCinders.spawn(world, colors, 14)
	chips.gravity = Vector2(0.0, 520.0)
	chips.drag = 1.2
	chips.burst(at, count, speed, Vector2(0.3, 0.6), direction, spread, 0.35)
	chips.release()


## A cloud of dust from the ground at `at`: it hangs and drifts up a little.
static func dust(world: Node, at: Vector2, count: int, radius: float) -> void:
	var cloud := NelvarCinders.spawn(world, DUST, 13)
	cloud.gravity = Vector2(0.0, -25.0)
	cloud.drag = 3.0
	for i in count:
		var spot := Vector2.from_angle(randf() * TAU) * Vector2(1.0, 0.5) * radius * sqrt(randf())
		cloud.emit(at + spot, Vector2.from_angle(randf() * TAU) * randf_range(20.0, 70.0) + Vector2(0.0, -20.0),
			randf_range(0.4, 0.8), 2 if randf() < 0.4 else 1)
	cloud.release()
