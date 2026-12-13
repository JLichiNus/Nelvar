class_name NelvarEnemyHurtbox
extends Area2D
## The body an enemy is hit by, when its own collider is only its feet (a long mini-boss:
## a shot into its horn or its rear must land). On the Enemies layer, it hands every hit
## to `enemy`: the player's shots, waves and blows find it, compression finds the enemy
## itself (it picks from the "enemies" group), so nothing is hit twice. The enemy's own
## body is then off the Enemies layer.

const LAYER := 8

var enemy: NelvarEnemy


func _init() -> void:
	collision_layer = LAYER
	collision_mask = 0
	monitoring = false


func take_damage(amount: float, from: Vector2 = Vector2.INF) -> void:
	if is_instance_valid(enemy):
		enemy.take_damage(amount, from)


func take_shot(amount: float, from: Vector2, direction: Vector2) -> void:
	if is_instance_valid(enemy):
		enemy.take_shot(amount, from, direction)


func is_overhead() -> bool:
	return is_instance_valid(enemy) and enemy.is_overhead()


func apply_knockback(force: Vector2) -> void:
	if is_instance_valid(enemy):
		enemy.apply_knockback(force)


func apply_hold(duration: float) -> void:
	if is_instance_valid(enemy):
		enemy.apply_hold(duration)


func guards_from(from: Vector2) -> bool:
	return is_instance_valid(enemy) and enemy.has_method(&"guards_from") and enemy.call(&"guards_from", from)


func is_dead() -> bool:
	return not is_instance_valid(enemy) or enemy.is_dead()
