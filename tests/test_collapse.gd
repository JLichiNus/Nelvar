extends "res://tests/support/nelvar_test.gd"
## The islands' own expulsion (NelvarIslandsExpulsion): while the reality tears the islands fall
## one by one, the farthest first, with their currents, never the one the Wanderer stands on nor
## the one they step onto as it shakes; it heals with every island back; nobody is thrown out
## from over the sky or from Тайник's upper island; a fall cut short gives the map, the Wanderer
## and the camera back; a whole one carries the run on to the next map and leaves nothing behind.
## Run: godot --headless --path . --script tests/test_collapse.gd

const MAP := &"air_islands"
const SEED := 20261230

## Untyped: GameFlow is an autoload, which a test cannot name at compile time.
var _flow


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_flow = root.get_node("GameFlow")
	root.get_node("GameMode").set_modified()
	_flow.chosen_seed = SEED
	_check(_flow.start_run(NelvarLocations.catalog().find(MAP)), "start_run() refused")
	if await _wait(func() -> bool: return _flow.location != null and not _flow.busy, "The islands did not open"):
		var game = _flow.location
		game.player.god_mode = true
		_check(game.lair_node != null and game.lair_node.z_as_relative and game.lair_node.z_index > 0,
			"The Sky Jelly's furrows lie under the islands' art")
		await _check_rupture(game)
		_check_footing(game)
		await _check_cut_short(game)
		await _check_whole(game)
	_finish("%d collapse checks; the islands, the footing, a fall cut short, a whole one." % _checks)


func _check_rupture(game) -> void:
	var rejection: NelvarRejection = game.rejection
	var data: NelvarWorldData = game.world_data
	var before := _look(game)
	var here := data.island_at(game.player.global_position)
	rejection.force_level(100.0)
	var collapse := rejection.expulsion as NelvarIslandsExpulsion
	_check(collapse != null, "The islands tear with no collapse of their own")
	if collapse == null:
		return
	await _hold(collapse, 0.3, func() -> bool: return data.fallen.size() >= 2)
	var few := data.fallen.size()
	var nearest_gone := INF
	for id: int in data.fallen:
		nearest_gone = minf(nearest_gone, collapse._distance(id))
	var farther := collapse._others().filter(func(id: int) -> bool:
		return id != here and collapse._distance(id) > nearest_gone)
	_check(few >= 2 and few < data.islands.size() / 2 and farther.is_empty(),
		"Not one by one from the far ones: %d fell, %d farther ones stand" % [few, farther.size()])
	var gone: int = data.fallen.keys()[0]
	_check(data.island_at(data.islands[gone].center) < 0 and not game.world_view.shows(gone),
		"A fallen island still holds, or the map still draws it")
	_check(game.currents.all(func(current: NelvarWindCurrent) -> bool:
		return current.held == (data.fallen.has(current.island_a) or data.fallen.has(current.island_b))),
		"A current blows to a fallen island, or one between standing ones died")
	await _check_stepped_on(game, collapse)
	await _hold(collapse, 0.99, func() -> bool: return data.fallen.size() >= data.islands.size() - (2 if data.cache != null else 1))
	here = data.island_at(game.player.global_position)
	_check(here >= 0 and collapse._others() == Array([here], TYPE_INT, &"", null), "The Wanderer's island is not the last: %s stand" % [collapse._others()])
	_check(game.player.visible and not game.player.held and not game.player.is_falling(),
		"The Wanderer cannot play while the reality tears")
	rejection.force_level(20.0)
	await process_frame
	await process_frame
	_check(not is_instance_valid(collapse) and game.player.camera.offset == Vector2.ZERO and data.fallen.is_empty(),
		"The healed reality kept its fallen islands or its trembling")
	_check(_look(game) == before, "The healed reality did not put back all that stood on the islands")


## The Wanderer steps onto an island as it shakes: it holds, the others go on.
func _check_stepped_on(game, collapse: NelvarIslandsExpulsion) -> void:
	var data: NelvarWorldData = game.world_data
	var shaking := func() -> NelvarFallingIsland:
		for island: NelvarFallingIsland in collapse.islands.values():
			if island.state == NelvarFallingIsland.State.SHAKES and not island.ripe():
				return island
		return null
	await _hold(collapse, 0.45, func() -> bool: return shaking.call() != null)
	var island: NelvarFallingIsland = shaking.call()
	_check(island != null, "No island shook before it fell")
	if island == null:
		return
	game.player.global_position = data.islands[island.id].center
	game.guard.safe_position = game.player.global_position
	await _hold(collapse, 0.6, func() -> bool: return island.state == NelvarFallingIsland.State.STANDS)
	for i in 90:
		collapse.rejection.rupture_time = NelvarRejection.RUPTURE_TIME * 0.6
		await process_frame
	_check(island.state == NelvarFallingIsland.State.STANDS and not data.fallen.has(island.id)
		and not game.player.is_falling(), "The island fell under the Wanderer")


## Every tree, prop and current as it stands and is drawn, and which islands the map draws.
func _look(game) -> Array:
	var found := []
	for node: Node2D in game.tree_nodes + game.prop_nodes + game.nests + game.currents:
		found.append([node.transform, node.z_index, node.modulate, node.visible, node.process_mode])
	for id in game.world_data.islands.size():
		found.append(game.world_view.shows(id))
	return found


## The rupture held at `progress` till `done`.
func _hold(collapse: NelvarIslandsExpulsion, progress: float, done: Callable) -> void:
	await _wait(func() -> bool:
		collapse.rejection.rupture_time = NelvarRejection.RUPTURE_TIME * progress
		return done.call(), "Nothing came of the rupture at %.2f" % progress)


## On an island they can be thrown out; over the sky and on the upper island they cannot.
func _check_footing(game) -> void:
	game.rejection._begin_expulsion()
	var collapse: NelvarExpulsion = game.rejection.expulsion
	var stood: Vector2 = game.player.global_position
	_check(collapse.can_throw(), "The Wanderer cannot be thrown out from an island")
	game.up = true
	_check(not collapse.can_throw(), "The Wanderer can be thrown out from the upper island")
	game.up = false
	game.player.global_position = game.world_data.bounds.position - Vector2(3000.0, 3000.0)
	_check(not collapse.can_throw(), "The Wanderer can be thrown out from over the sky")
	game.player.global_position = stood


func _check_cut_short(game) -> void:
	var before := _look(game)
	var fall: NelvarIslandsExpulsion = game.rejection.expulsion
	fall.throw_out()
	_check(not game.player.visible and not game.is_physics_processing() and game.cloud_sea.covered,
		"The Wanderer is seen beside their copy, or the map may still drop them")
	await _wait(func() -> bool: return fall._broken, "The island did not break")
	_check(not game.world_view.visible and not fall.pieces.pieces.is_empty() and game.actors.visible,
		"The island is drawn whole beside its pieces")
	for i in 5:
		await process_frame
	fall.free()
	game.rejection.expulsion = null
	_check(game.player.visible and game.player.camera.offset == Vector2.ZERO and game.is_physics_processing(),
		"A fall cut short kept the Wanderer, the camera or the map's step")
	_check(game.world_view.visible and not game.cloud_sea.covered and game.world_data.fallen.is_empty() and _look(game) == before,
		"A fall cut short kept the islands, or what stood on them")


func _check_whole(game) -> void:
	var tear: CanvasLayer = _flow.get_node("Tear")
	_check(game.rejection.reject_now() and _flow.busy and not tear.visible, "The cracks did not wait for the fall")
	var fall: NelvarIslandsExpulsion = game.rejection.expulsion
	if not await _wait(func() -> bool: return tear.visible, "The Void's cracks did not come after the fall"):
		return
	_check(fall._broken and fall._air >= NelvarIslandsExpulsion.IN_CLOUDS.y and not game.player.is_falling(),
		"The Void's cracks opened over the island, not in the clouds")
	if not await _wait(func() -> bool: return not _flow.busy, "The Rejection did not carry the Wanderer on"):
		return
	var after = _flow.location
	_check(after != null and after.definition.id != MAP and after.player.visible and not after.player.held
		and not after.player.rejected and after.player.camera.offset == Vector2.ZERO,
		"The next map did not get its Wanderer whole")
	_check(not is_instance_valid(fall) and Engine.time_scale == 1.0 and not paused,
		"The fall, the slow motion or the pause outlived the map")


func _wait(done: Callable, complaint: String) -> bool:
	var started := Time.get_ticks_msec()
	while not done.call():
		if Time.get_ticks_msec() - started > 30000:
			_check(false, complaint)
			return false
		await process_frame
	return true
