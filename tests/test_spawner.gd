extends "res://tests/support/nelvar_test.gd"
## The spawner's numbers follow the threat step (NelvarThreat, GDD §6.2): at step 2 the
## scene's own, at step 4 the crowd, the pace and every kind's own cap grow, and the
## enemies get the step as the map's number (late moves from step 3). On a map the crowd
## is the enemies near the player: one left far and off the screen holds no place, the
## next spawn hurries while the crowd is thin, and past recycle_time it leaves.
## Run: godot --headless --path . --script tests/test_spawner.gd

const HOPPER := preload("res://enemies/hopper/hopper.tscn")


## Open ground everywhere.
class OpenGround extends NelvarGround:
	func fall_at(_point: Vector2) -> int:
		return NO_DROP

	func is_safe_landing(_point: Vector2) -> bool:
		return true

	func can_spawn_at(_point: Vector2, _radius: float) -> bool:
		return true


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var spawner := NelvarEnemySpawner.new()
	var bird := NelvarEnemyKind.new()
	bird.max_alive = 2
	var ants := NelvarEnemyKind.new()
	ants.max_alive = 12
	var hopper := NelvarEnemyKind.new()
	spawner.threat = 2
	var second := [spawner.map_number(), spawner.current_max_alive(), spawner.current_interval(),
		spawner.cap_of(bird)]
	spawner.threat = 4
	var fourth := [spawner.map_number(), spawner.current_max_alive(),
		snappedf(spawner.current_interval(), 0.01), spawner.cap_of(bird), spawner.cap_of(ants),
		spawner.cap_of(hopper)]
	_check(second == [2, 15, 2.5, 2] and fourth == [4, 21, 1.8, 2, 16, 0],
		"step 2 %s, step 4 %s: want [2, 15, 2.5, 2] and [4, 21, 1.8, 2, 16, 0]" % [second, fourth])
	spawner.free()
	await _check_crowd()
	_finish("%d spawner checks: the crowd, the pace and the map's number follow the threat step; the ones left behind are recycled." % _checks)


func _check_crowd() -> void:
	var player := Node2D.new()
	root.add_child(player)
	var spawner := NelvarEnemySpawner.new()
	spawner.enemy_scene = HOPPER
	spawner.player = player
	spawner.auto_start = false
	spawner.initial_count = 0
	root.add_child(spawner)
	spawner.start(OpenGround.new())
	spawner.set_process(false)
	var near := HOPPER.instantiate() as NelvarEnemy
	near.position = Vector2(300, 300)
	spawner.add_child(near)
	var far := HOPPER.instantiate() as NelvarEnemy
	far.position = Vector2(-4000, 0)
	spawner.add_child(far)
	await physics_frame
	var counts := [spawner.near_count(), spawner.free_room(), spawner.next_interval()]
	spawner.recycle(spawner.recycle_time - 0.1)
	var waited := far.is_in_group(&"enemies")
	spawner.recycle(0.2)
	await process_frame
	_check(counts == [1, 14, 0.5] and waited and not is_instance_valid(far) and is_instance_valid(near),
		"near/room/next %s (want [1, 14, 0.5]); far waited %s, then gone %s; near kept %s" % [
		counts, waited, not is_instance_valid(far), is_instance_valid(near)])
	spawner.queue_free()
	player.queue_free()
	await process_frame
