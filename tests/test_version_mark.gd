extends "res://tests/support/nelvar_test.gd"
## Следы версий (GDD §3.7): the trial's reward makes the queue's first owner the mark's
## version (and Отвергнутое silences them); standing in the circle starts the trial, its
## timer stands while the Wanderer is out of the zone and runs on when they are back; a
## mini-boss's bar keeps it from starting. A mark brings guests of its version's reality
## (none on its own map, no pushers, nothing bound to lava, sky or ceiling), and they come out
## of its light only while its trial holds. The forest puts four, one a version, far from the
## start, the lair and each other, on open dry floor.
## Run: godot --headless --path . --script tests/test_version_mark.gd -- --seeds=3

const PLAYER_SCENE := preload("res://player/player.tscn")
const RHINO_SCENE := preload("res://enemies/rhino_beetle/rhino_beetle.tscn")
## Physics frames that outlast the hold (NelvarVersionMark.HOLD_TIME) at 60 a second.
const HOLD_FRAMES := 75
## A short trial, so the test does not wait the real 20 s.
const TRIAL := 1.5


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _check_director()
	await _check_trial()
	await _check_fight()
	await _check_guests()
	_check_thicket(maxi(1, arg_int("seeds", 3)))
	_finish("%d checks; a mark's trial gives the next turn to its version, and the forest places four" % _checks)


func _check_director() -> void:
	var player: NelvarPlayer = PLAYER_SCENE.instantiate()
	root.add_child(player)
	await process_frame
	var director: NelvarMutationDirector = player.get_node("Mutations")
	var other := (director.player_version + 1) % NelvarMutation.Version.size()
	var heard: Array[int] = []
	director.turn_claimed.connect(func(version: int) -> void: heard.append(version))
	var rest := director.upcoming_owners().slice(1)
	_check(director.claim_turn(other) and director.upcoming_owners()[0] == other
		and director.upcoming_owners().slice(1) == rest and heard == [other],
		"The claim did not make the first owner %d: %s" % [other, director.upcoming_owners()])
	director.grant(&"forsaken", 1)
	_check(not director.can_claim_turn(other) and not director.claim_turn(director.player_version),
		"A mark can claim the turn under Отвергнутое")
	player.queue_free()
	await process_frame


func _check_trial() -> void:
	var player: NelvarPlayer = PLAYER_SCENE.instantiate()
	root.add_child(player)
	await process_frame
	var director: NelvarMutationDirector = player.get_node("Mutations")
	director.per_second = 0.0
	var version := (director.player_version + 2) % NelvarMutation.Version.size()
	var mark := _put_mark(player, version)
	await _frames(HOLD_FRAMES)
	_check(mark.active and not mark.spent, "Standing in the circle did not start the trial")

	# Out of the zone the time stands, and is not reset.
	await _frames(20)
	player.global_position = mark.global_position + Vector2(mark.zone + 120.0, 0.0)
	await _frames(2)
	var left := mark.time_left
	await _frames(60)
	_check(mark.active and mark.time_left == left and left < TRIAL,
		"Out of the zone the trial's time ran or was reset: %.2f, was %.2f" % [mark.time_left, left])

	# Back in, it runs out: the turn is the version's.
	player.global_position = mark.global_position + Vector2(mark.zone * 0.5, 0.0)
	await _frames(ceili(left * 60.0) + 10)
	_check(mark.spent and not mark.active and director.upcoming_owners()[0] == version,
		"The trial did not give the next turn to %d: %s, spent %s" % [version, director.upcoming_owners(), mark.spent])

	# Spent, it never starts again.
	player.global_position = mark.global_position
	await _frames(HOLD_FRAMES)
	_check(not mark.active, "A spent mark started again")
	mark.queue_free()
	player.queue_free()
	await process_frame


func _check_fight() -> void:
	var player: NelvarPlayer = PLAYER_SCENE.instantiate()
	root.add_child(player)
	await process_frame
	var beetle := RHINO_SCENE.instantiate() as NelvarRhinoBeetle
	beetle.position = player.global_position + Vector2(5000.0, 0.0)
	beetle.location_number = 1
	root.add_child(beetle)
	beetle.begin_fight()
	beetle.process_mode = Node.PROCESS_MODE_DISABLED
	var mark := _put_mark(player, 0)
	await _frames(HOLD_FRAMES)
	_check(not mark.active and mark.state(player) == NelvarVersionMark.State.FIGHT,
		"A mark started while a mini-boss's bar was up")
	mark.queue_free()
	beetle.queue_free()
	player.queue_free()
	await process_frame


func _check_guests() -> void:
	var wrong: Array[String] = []
	for version in NelvarMutation.Version.size():
		if not NelvarGuestKinds.for_mark(version, version).is_empty():
			wrong.append("%d brings guests home" % version)
		var kinds := NelvarGuestKinds.for_mark(version, -1)
		if kinds.is_empty():
			wrong.append("%d brings none" % version)
		for kind in kinds:
			var path := kind.scene.resource_path
			if kind.swims or kind.sky or kind.ceiling or path.contains("butterfly") \
					or path.contains("salamander") or path.contains("shield"):
				wrong.append(path)
	_check(wrong.is_empty(), "Wrong guests: %s" % ", ".join(wrong))

	var player: NelvarPlayer = PLAYER_SCENE.instantiate()
	root.add_child(player)
	var spawner := NelvarEnemySpawner.new()
	spawner.auto_start = false
	spawner.player = player
	spawner.max_alive = 0
	root.add_child(spawner)
	await process_frame
	var guests := NelvarGuestKinds.for_mark(NelvarMutation.Version.ICE, -1)
	var point := player.global_position + Vector2(300.0, 0.0)
	var before := spawner.spawn_guests_at(point)
	spawner.set_focus(point, guests)
	var came := spawner.spawn_guests_at(point)
	var theirs := not came.is_empty() and came.all(func(enemy: NelvarEnemy) -> bool:
		return guests.any(func(kind: NelvarEnemyKind) -> bool: return kind.scene.resource_path == enemy.scene_file_path))
	spawner.clear_focus()
	_check(before.is_empty() and theirs and spawner.spawn_guests_at(point).is_empty(),
		"Guests out of the light: %d before the trial, %d in it (theirs: %s), after it some" % [before.size(), came.size(), theirs])
	spawner.queue_free()
	player.queue_free()
	await process_frame


func _put_mark(player: NelvarPlayer, version: int) -> NelvarVersionMark:
	var mark := NelvarVersionMark.new()
	mark.version = version
	mark.trial_time = TRIAL
	root.add_child(mark)
	mark.global_position = player.global_position
	return mark


func _check_thicket(count: int) -> void:
	var config := NelvarThicketConfig.new()
	var generator := NelvarThicketGenerator.new()
	var wrong: Array[String] = []
	for index in count:
		var data := generator.generate(config, 20261127 + index * 7919)
		if data == null:
			wrong.append("no map")
			continue
		var versions := {}
		var bad := data.marks.size() != NelvarMutation.Version.size()
		for mark in data.marks:
			versions[mark.version] = true
			var lair := data.beetle_lair
			bad = bad or mark.spot.distance_to(data.spawn_position) < config.mark_start_distance * 0.5 \
				or lair != null and mark.spot.distance_to(lair.spots[0]) < config.mark_apart * 0.5 \
				or data.is_blocked(mark.spot, mark.radius) or data.water_at(mark.spot, 0.0)
			for other in data.marks:
				bad = bad or other != mark and other.spot.distance_to(mark.spot) < config.mark_apart * 0.5
		if bad or versions.size() != data.marks.size():
			wrong.append("%d (%d marks)" % [data.world_seed, data.marks.size()])
	_check(wrong.is_empty(), "Version Marks misplaced in the forest on seeds %s" % ", ".join(wrong))


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
