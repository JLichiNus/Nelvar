extends "res://tests/support/nelvar_test.gd"
## The ice cave's own expulsion (NelvarCaveExpulsion): the reality tears with cracks running over
## the floor toward the Wanderer, none of them in a wall or over a drop, and it heals without a
## trace; nobody is thrown out from over a drop; a freeze cut short gives the map, its hazards, the
## Wanderer and the camera back; a whole one, from melting ice too, carries the run on to the
## next map and leaves nothing behind.
## Run: godot --headless --path . --script tests/test_crystal.gd

const MAP := &"ice_cave"
const SEED := 20261228

## Untyped: GameFlow is an autoload, which a test cannot name at compile time.
var _flow


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_flow = root.get_node("GameFlow")
	root.get_node("GameMode").set_modified()
	_flow.chosen_seed = SEED
	_check(_flow.start_run(NelvarLocations.catalog().find(MAP)), "start_run() refused")
	if await _wait(func() -> bool: return _flow.location != null and not _flow.busy, "The cave did not open"):
		var game = _flow.location
		game.player.god_mode = true
		await _check_rupture(game)
		_check_footing(game)
		await _check_cut_short(game)
		await _check_whole(game)
	_finish("%d crystal checks; the cracks, the footing, a freeze cut short, a whole one." % _checks)


func _check_rupture(game) -> void:
	var rejection: NelvarRejection = game.rejection
	rejection.force_level(100.0)
	var freeze := rejection.expulsion as NelvarCaveExpulsion
	_check(freeze != null, "The cave tears with no crystal of its own")
	if freeze == null:
		return
	# Held there: the last cracks still run as the reality throws the Wanderer out.
	await _wait(func() -> bool:
		rejection.rupture_time = NelvarRejection.RUPTURE_TIME * 0.8
		return freeze.fissures.size() >= 4 and freeze.fissures.all(
			func(fissure: NelvarIceFissure) -> bool: return fissure.reach >= 1.0), "The cracks did not run")
	_check(freeze.fissures.size() >= 4, "Only %d cracks ran toward the Wanderer" % freeze.fissures.size())
	const STEP := NelvarCaveExpulsion.STEP
	for fissure in freeze.fissures:
		if not NelvarCaveExpulsion.is_floor(game.data, fissure.from) \
				or fissure.to.distance_to(fissure.from) < NelvarCaveExpulsion.SHORTEST * 0.5 \
				or fissure.tip().distance_to(fissure.to) > STEP * 4.0:
			_check(false, "The crack from %s to %s started off the floor or stopped at %s" % [fissure.from, fissure.to, fissure.tip()])
			break
	_check(game.player.visible and not game.player.held, "The Wanderer cannot play while the reality tears")
	rejection.force_level(20.0)
	await process_frame
	await process_frame
	_check(not is_instance_valid(freeze) and game.player.camera.offset == Vector2.ZERO,
		"The healed reality kept its cracks or its trembling")


## On the floor they can be thrown out; over a chasm they cannot.
func _check_footing(game) -> void:
	game.rejection._begin_expulsion()
	var freeze: NelvarExpulsion = game.rejection.expulsion
	var stood: Vector2 = game.player.global_position
	_check(freeze.can_throw(), "The Wanderer cannot be thrown out from the floor")
	var over := Vector2.INF
	for chasm: NelvarCaveData.Chasm in game.data.chasms:
		for point in chasm.points:
			if game.data.fall_kind(point) == NelvarIceData.Fall.CHASM:
				over = point
	_check(over != Vector2.INF, "No chasm in the cave to look at")
	if over != Vector2.INF:
		game.player.global_position = over
		_check(not freeze.can_throw(), "The Wanderer can be thrown out from over a chasm")
	game.player.global_position = stood


func _check_cut_short(game) -> void:
	var freeze: NelvarCaveExpulsion = game.rejection.expulsion
	freeze.throw_out()
	_check(not game.player.visible and not game.is_physics_processing(),
		"The Wanderer is seen beside their copy, or the ice may still give under them")
	await _wait(func() -> bool: return freeze._out.has(freeze._great) and freeze._at > NelvarCaveExpulsion.GROW, "The crystal did not grow")
	_check(freeze._out.size() == NelvarCaveExpulsion.AROUND + 1 and game.world_layer.visible,
		"Only %d crystals came out, or the map went too early" % freeze._out.size())
	await _wait(func() -> bool: return freeze._broken, "The crystal did not break")
	_check(freeze._crystal_sprites.all(func(sprite: Sprite2D) -> bool: return not sprite.visible),
		"The crystal stands though it broke")
	await _wait(func() -> bool: return freeze._is_inside, "The floor did not go")
	_check(not game.world_layer.visible and game.ground.covered and game.player.camera.offset == Vector2.ZERO,
		"The map is drawn, or the camera moves, though nothing of it is seen")
	freeze.free()
	game.rejection.expulsion = null
	_check(game.player.visible and game.player.camera.offset == Vector2.ZERO and game.is_physics_processing(),
		"A freeze cut short kept the Wanderer, the camera or the hazards")
	_check(game.world_layer.visible and game.actors.visible and game.depths.visible and not game.ground.covered
		and not game.shade.covered and not game.abyss.covered, "A freeze cut short kept the map hidden")


## From melting ice, which gives under who stands still.
func _check_whole(game) -> void:
	var melting := Vector2.INF
	for l in game.data.lakes.size():
		var center: Vector2 = game.data.lakes[l].shape.center
		if game.data.pools[l] == NelvarCaveData.Pool.MELT and game.data.ice_at(center) == NelvarIceData.Surface.MELT \
				and game.data.fall_kind(center) == NelvarIceData.Fall.NONE:
			melting = center
	_check(melting != Vector2.INF, "No melting ice in the cave to stand on")
	if melting != Vector2.INF:
		game.player.global_position = melting
		game.player.camera.reset_smoothing()
	var breaks: int = game.breaks
	var tear: CanvasLayer = _flow.get_node("Tear")
	_check(game.rejection.reject_now() and _flow.busy and not tear.visible, "The Void's cracks did not wait for the crystal")
	var freeze: NelvarCaveExpulsion = game.rejection.expulsion
	if not await _wait(func() -> bool: return tear.visible, "The Void's cracks did not come after the crystal"):
		return
	_check(freeze._is_inside and game.breaks == breaks and not game.player.is_falling(),
		"The Void's cracks opened over the floor, or the ice gave by itself meanwhile")
	if not await _wait(func() -> bool: return not _flow.busy, "The Rejection did not carry the Wanderer on"):
		return
	var after = _flow.location
	_check(after != null and after.definition.id != MAP and after.player.visible and not after.player.held
		and not after.player.rejected and after.player.camera.offset == Vector2.ZERO,
		"The next map did not get its Wanderer whole")
	_check(not is_instance_valid(freeze) and Engine.time_scale == 1.0 and not paused,
		"The crystal, the slow motion or the pause outlived the map")


func _wait(done: Callable, complaint: String) -> bool:
	var started := Time.get_ticks_msec()
	while not done.call():
		if Time.get_ticks_msec() - started > 30000:
			_check(false, complaint)
			return false
		await process_frame
	return true
