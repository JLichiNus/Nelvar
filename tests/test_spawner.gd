extends "res://tests/support/nelvar_test.gd"
## The spawner's crowd grows with the map's number (GDD §6.2): on map 4 the default spawner
## lets the table's max_alive live at once, spawns as often as the table says, and every
## kind's own cap grows as max_alive does.
## Run: godot --headless --path . --script tests/test_spawner.gd


func _initialize() -> void:
	var spawner := NelvarEnemySpawner.new()
	var bird := NelvarEnemyKind.new()
	bird.max_alive = 2
	var ants := NelvarEnemyKind.new()
	ants.max_alive = 12
	var hopper := NelvarEnemyKind.new()
	var first := [spawner.current_max_alive(), spawner.current_interval(), spawner.cap_of(bird)]
	spawner.location_number = 4
	var fourth := [spawner.current_max_alive(), snappedf(spawner.current_interval(), 0.01),
		spawner.cap_of(bird), spawner.cap_of(ants), spawner.cap_of(hopper)]
	_check(first == [15, 2.5, 2] and fourth == [23, 1.6, 3, 18, 0],
		"map 1 %s, map 4 %s: want [15, 2.5, 2] and [23, 1.6, 3, 18, 0]" % [first, fourth])
	spawner.free()
	_finish("%d spawner check: the crowd and the kinds' caps grow by the map's number." % _checks)
