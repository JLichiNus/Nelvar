extends "res://tests/support/nelvar_test.gd"
## The spawner's numbers follow the threat step (NelvarThreat, GDD §6.2): at step 2 the
## scene's own, at step 4 the crowd, the pace and every kind's own cap grow, and the
## enemies get the step as the map's number (late moves from step 3).
## Run: godot --headless --path . --script tests/test_spawner.gd


func _initialize() -> void:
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
	_finish("%d spawner check: the crowd, the pace and the map's number follow the threat step." % _checks)
