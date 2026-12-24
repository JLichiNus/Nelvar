extends "res://tests/support/nelvar_test.gd"
## Следы версий (GDD §3.7): the trial's reward makes the queue's first owner the mark's
## version (and Отвергнутое silences them); standing in the circle starts the trial, its
## timer stands while the Wanderer is out of the zone and runs on when they are back; a
## mini-boss's bar keeps it from starting. A mark brings guests of its version's reality
## (none on its own map, no pushers, nothing bound to lava, sky or ceiling), and they come out
## of its light only while its trial holds. Every map puts three, one for each version but its
## own, far from the start, the lair and each other, on open ground reached on foot: the forest at the giants'
## roots and on the clearings, the islands one an island, the volcano on the rock or a broad
## floe clear of the lava's splashes, the cave in its halls (not the start's nor the beast's).
## Run: godot --headless --path . --script tests/test_version_mark.gd -- --seeds=3

const PLAYER_SCENE := preload("res://player/player.tscn")
const RHINO_SCENE := preload("res://enemies/rhino_beetle/rhino_beetle.tscn")
## Physics frames that outlast the hold (NelvarVersionMark.HOLD_TIME) at 60 a second.
const HOLD_FRAMES := 75
## A short trial, so the test does not wait the real 30 s.
const TRIAL := 1.5
## The flood that tells the cave's floor walked to from the start.
const CAVE_CELL := 24.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _check_director()
	await _check_trial()
	await _check_fight()
	await _check_guests()
	var seeds := maxi(1, arg_int("seeds", 3))
	_check_thicket(seeds)
	_check_islands(seeds)
	_check_crater(seeds)
	_check_cave(seeds)
	_finish("%d checks; a mark's trial gives the next turn to its version, and every map places three" % _checks)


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
		var bad := data.marks.size() != NelvarVersionMarkPlaces.COUNT
		for mark in data.marks:
			versions[mark.version] = true
			bad = bad or mark.version == NelvarMutation.Version.EARTH
			var lair := data.beetle_lair
			bad = bad or mark.spot.distance_to(data.spawn_position) < config.mark_start_distance * 0.5 \
				or lair != null and mark.spot.distance_to(lair.spots[0]) < config.mark_apart * 0.5 \
				or data.is_blocked(mark.spot, mark.radius) or data.water_at(mark.spot, 0.0)
			for other in data.marks:
				bad = bad or other != mark and other.spot.distance_to(mark.spot) < config.mark_apart * 0.5
		if bad or versions.size() != data.marks.size():
			wrong.append("%d (%d marks)" % [data.world_seed, data.marks.size()])
	_check(wrong.is_empty(), "Version Marks misplaced in the forest on seeds %s" % ", ".join(wrong))


## Three, one for each version but `home`, far enough from the start, the lair and each other
## (half the distances at the least); "" when so, else what is wrong.
func _spread(marks: Array, start: Vector2, start_distance: float, apart: float, lair: Vector2,
		home: int) -> String:
	var versions := {}
	for mark: Object in marks:
		var spot: Vector2 = mark.get(&"spot")
		versions[mark.get(&"version")] = true
		if mark.get(&"version") == home:
			return "the map's own version"
		if spot.distance_to(start) < start_distance * 0.5 or lair.is_finite() and spot.distance_to(lair) < apart * 0.5:
			return "near the start or the lair"
		for other: Object in marks:
			if other != mark and spot.distance_to(other.get(&"spot")) < apart * 0.5:
				return "two together"
	if marks.size() != NelvarVersionMarkPlaces.COUNT or versions.size() != marks.size():
		return "%d marks, %d versions" % [marks.size(), versions.size()]
	return ""


func _check_islands(count: int) -> void:
	var config: NelvarWorldConfig = load("res://locations/air/islands/world_config.tres")
	var forest_config: NelvarForestConfig = load("res://locations/air/islands/forest_config.tres")
	var prop_config: NelvarPropConfig = load("res://locations/air/islands/prop_config.tres")
	var wrong: Array[String] = []
	for index in count:
		var world := NelvarWorldGenerator.new().generate(config, 20261127 + index * 7919)
		if world == null:
			wrong.append("no map")
			continue
		var forest := NelvarForestGenerator.new().generate(world, forest_config)
		var props := NelvarPropGenerator.new().generate(world, forest, forest_config, prop_config)
		NelvarPropGenerator.place_shed(world, forest, props, 1.0)
		NelvarPropGenerator.place_marks(world, forest, props)
		var lair := world.jelly_lair.clearing if world.jelly_lair != null else Vector2.INF
		var why := _spread(world.marks, world.spawn_position, NelvarPropGenerator.MARK_START, NelvarPropGenerator.MARK_APART, lair,
			NelvarMutation.Version.AIR)
		var islands := {world.island_at(world.spawn_position): true}
		for mark in world.marks:
			if islands.has(mark.island_id) or world.island_at(mark.spot) != mark.island_id:
				why = "two on an island or on the start's"
			islands[mark.island_id] = true
			if not world.is_firm(mark.spot, mark.radius) or not forest.has_clearance(mark.spot, mark.radius) \
					or not props.has_clearance(mark.spot, mark.radius):
				why = "not on firm open ground"
		if why != "":
			wrong.append("%d (%s)" % [world.world_seed, why])
	_check(wrong.is_empty(), "Version Marks misplaced on the islands: %s" % ", ".join(wrong))


func _check_crater(count: int) -> void:
	var config := NelvarCraterConfig.new()
	var generator := NelvarCraterGenerator.new()
	var wrong: Array[String] = []
	var on_floes := 0
	for index in count:
		var data := generator.generate(config, 20261127 + index * 7919)
		if data == null:
			wrong.append("no map")
			continue
		var lair := data.giant_lair.rest if data.giant_lair != null else Vector2.INF
		var why := _spread(data.marks, data.spawn_position, config.mark_start_distance, config.mark_apart, lair,
			NelvarMutation.Version.FIRE)
		on_floes += data.marks.filter(func(mark: NelvarCraterData.Mark) -> bool: return mark.floe != null).size()
		for mark in data.marks:
			var ground := data.is_open_ground(mark.spot, mark.radius) if mark.floe == null \
				else mark.floe.broad and not mark.floe.sinks()
			if not ground or data.hits_solid(mark.spot, mark.radius) \
					or data.land_at(mark.spot, mark.floe) < mark.radius + NelvarCraterGenerator.MARK_LAVA \
					or data.geyser_at(mark.spot, mark.radius) != null:
				why = "not on open rock or a broad floe clear of the lava"
		if why != "":
			wrong.append("%d (%s)" % [data.world_seed, why])
	_check(wrong.is_empty(), "Version Marks misplaced on the volcano: %s" % ", ".join(wrong))
	_check(on_floes > 0, "No Version Mark on a floe of the volcano in %d maps" % count)


func _check_cave(count: int) -> void:
	var config := NelvarCaveConfig.new()
	var generator := NelvarCaveGenerator.new()
	var wrong: Array[String] = []
	for index in count:
		var data := generator.generate(config, 20261127 + index * 7919)
		if data == null:
			wrong.append("no map")
			continue
		var lair := data.beast_lair
		var why := _spread(data.marks, data.spawn_position, config.mark_start_distance, config.mark_apart,
			lair.rest if lair != null else Vector2.INF, NelvarMutation.Version.ICE)
		var walked := _cave_walked(data)
		for mark in data.marks:
			if mark.hall == data.start_hall or lair != null and mark.hall == lair.hall:
				why = "in the start's or the beast's hall"
			var cell := Vector2i((mark.spot / CAVE_CELL).floor())
			if not data.has_clearance(mark.spot, mark.radius) or data.lake_depth(mark.spot) > -mark.radius \
					or not walked.has(cell):
				why = "not on open floor walked to"
		if why != "":
			wrong.append("%d (%s)" % [data.world_seed, why])
	_check(wrong.is_empty(), "Version Marks misplaced in the ice cave: %s" % ", ".join(wrong))


## The cells of the cave's floor walked to from the start (a flood over a grid of
## CAVE_CELL; melting ice, the drops and the water closed).
func _cave_walked(data: NelvarCaveData) -> Dictionary:
	var start := Vector2i((data.spawn_position / CAVE_CELL).floor())
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var i := 0
	while i < queue.size():
		var at := queue[i]
		i += 1
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := at + step
			if seen.has(next):
				continue
			var point := (Vector2(next) + Vector2(0.5, 0.5)) * CAVE_CELL
			if not data.bounds.has_point(point) or not data.has_clearance(point, NelvarPlayer.BODY_RADIUS) \
					or data.melt_depth(point) > 0.0:
				continue
			seen[next] = true
			queue.append(next)
	return seen


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
