class_name NelvarDevourerHits
extends RefCounted
## Что общего у атак Пожирателя душ: кого задела форма (враги, хёртбокс босса, пузыри
## Свистуна — всё, что на слое ударов игрока и умеет take_damage), удар с учётом душ
## (NelvarSoulDevourer.on_hit) и где в мире лежат следы на земле.

## The layer of what the player's attacks hit (the enemies' bodies, the boss's hurtbox,
## the Whistler's bubbles).
const LAYER := 8


## Every damageable thing `shape` (placed by `xform`) touches, each once.
static func touched(world: World2D, shape: Shape2D, xform: Transform2D) -> Array[Node]:
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = xform
	query.collision_mask = LAYER
	query.collide_with_areas = true
	query.collide_with_bodies = true
	var found: Array[Node] = []
	for hit in world.direct_space_state.intersect_shape(query, 64):
		var target := hit.get("collider") as Node
		if target != null and target.has_method("take_damage") and not found.has(target):
			found.append(target)
	return found


## Everything within `radius` of `at`.
static func in_circle(world: World2D, at: Vector2, radius: float) -> Array[Node]:
	var circle := CircleShape2D.new()
	circle.radius = radius
	return touched(world, circle, Transform2D(0.0, at))


## Everything inside the ellipse `radii` around `at`: a ring on the ground, drawn squashed
## by depth as the marks are.
static func in_ellipse(world: World2D, at: Vector2, radii: Vector2) -> Array[Node]:
	var points := PackedVector2Array()
	for i in 16:
		points.append(Vector2.from_angle(TAU * i / 16.0) * radii)
	var shape := ConvexPolygonShape2D.new()
	shape.points = points
	return touched(world, shape, Transform2D(0.0, at))


## Hits `target` for `damage`; true if that killed it. An enemy hit counts for the
## Devourer (souls, burnout): `feeds` — a hit that does not kill gives half a soul.
static func strike(devourer: NelvarSoulDevourer, target: Node, damage: float, feeds: bool) -> bool:
	# Before the blow: a dying enemy leaves its group.
	var enemy := is_enemy(target)
	target.call("take_damage", damage)
	var killed := target.has_method("is_dead") and bool(target.call("is_dead"))
	if devourer != null and is_instance_valid(devourer) and enemy and target is Node2D:
		devourer.on_hit(target as Node2D, killed, feeds)
	return killed


## An enemy or the boss's hurtbox — not a bubble.
static func is_enemy(target: Node) -> bool:
	return target.is_in_group(&"enemies") or (target.get_parent() != null
		and target.get_parent().is_in_group(&"enemies"))


## High overhead (NelvarEnemy.is_overhead(), or its hurtbox's enemy): the Devourer's blows at
## arm's length and its fire on the ground do not reach it.
static func is_overhead(target: Node) -> bool:
	return target.has_method("is_overhead") and bool(target.call("is_overhead"))


## A mini-boss or its hurtbox: the Devourer neither stuns nor pushes it.
static func is_mini_boss(target: Node) -> bool:
	if target is NelvarEnemyHurtbox:
		return (target as NelvarEnemyHurtbox).enemy is NelvarMiniBoss
	return target is NelvarMiniBoss


## Where a mark on the ground goes: in the map, right before its actors — over the
## ground, under everyone standing on it.
static func lay_on_ground(world: Node, mark: Node) -> void:
	world.add_child(mark)
	var actors := world.get_node_or_null(^"Actors")
	if actors != null:
		world.move_child(mark, actors.get_index())


## Seen from `from` on a map whose walls block sight (`mask`, NelvarPlayer.sight_mask).
static func seen(world: World2D, from: Vector2, target: Node, mask: int) -> bool:
	if mask == 0 or not target is Node2D:
		return true
	return NelvarPlayer.sight_clear(world, from, (target as Node2D).global_position, mask)
