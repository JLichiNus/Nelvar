extends "res://tests/support/nelvar_test.gd"
## The volcano's own expulsion (NelvarCraterExpulsion): the reality tears with a boiling lake,
## rocking floes and cracks in the rock, no shore moves, and it heals without a trace; nobody is
## thrown out from over the lava; the slab under the Wanderer is ground, all of it; an eruption
## cut short gives the map, the Wanderer and the camera back; a whole one carries the run on to
## the next map and leaves nothing behind.
## Run: godot --headless --path . --script tests/test_eruption.gd

const MAP := &"fire_crater"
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
	if await _wait(func() -> bool: return _flow.location != null and not _flow.busy, "The volcano did not open"):
		var game = _flow.location
		game.player.god_mode = true
		await _check_rupture(game)
		_check_footing(game)
		await _check_cut_short(game)
		await _check_whole(game)
	_finish("%d eruption checks; the cracks, the lava, an eruption cut short, a whole one." % _checks)


func _check_rupture(game) -> void:
	var rejection: NelvarRejection = game.rejection
	rejection.force_level(100.0)
	var eruption := rejection.expulsion as NelvarCraterExpulsion
	_check(eruption != null, "The volcano tears with no eruption of its own")
	if eruption == null:
		return
	rejection.rupture_time = NelvarRejection.RUPTURE_TIME * 0.8
	await _wait(func() -> bool: return eruption.cracks.size() >= 4 and eruption.cracks.all(
		func(crack: NelvarEruptionCrack) -> bool: return crack.reach >= 1.0), "The cracks did not open")
	_check(eruption.cracks.size() >= 4, "Only %d cracks opened round the Wanderer" % eruption.cracks.size())
	_check(eruption.cracks.all(func(crack: NelvarEruptionCrack) -> bool:
		return game.data.lava_depth_at(crack.position, game.data.now) <= 0.0 and crack.mouth() != Vector2.INF),
		"A crack opened over the lava, or stayed shut")
	_check(game.player.visible and not game.player.held, "The Wanderer cannot play while the reality tears")
	_check(game.unrest > 0.7, "The lake lies still while the reality tears (%.2f)" % game.unrest)
	_check_floes(game)
	rejection.force_level(20.0)
	await _frames(2)
	_check(not is_instance_valid(eruption) and game.player.camera.offset == Vector2.ZERO,
		"The healed reality kept its cracks or its trembling")
	_check(game.unrest == 0.0 and game.data.floes.all(func(floe: NelvarCraterData.Isle) -> bool: return floe.quake == null),
		"The healed reality kept its lake boiling or its floes rocking")


## The floes rock all as one, so no gap between them changes, and are drawn where they are.
func _check_floes(game) -> void:
	var data: NelvarCraterData = game.data
	var a: NelvarCraterData.Isle = data.floes[0]
	_check(a.quake != null and data.floes.all(func(floe: NelvarCraterData.Isle) -> bool: return floe.quake == a.quake),
		"The floes do not rock as one")
	var seen := 0
	for node: NelvarCraterIsland in game.isle_nodes:
		if node.isle.center.distance_to(game.player.global_position) < 700.0:
			seen += 1
			node.sync(data.now, 0.0)
			_check(node.position.distance_to(node.isle.position_at(data.now)) <= NelvarCraterExpulsion.STEP,
				"A rocking floe is drawn away from where it is")
	_check(seen > 0, "No floe near the start to look at")


## On the rock they can be thrown out; over the lava they cannot.
func _check_footing(game) -> void:
	game.rejection._begin_expulsion()
	var eruption: NelvarExpulsion = game.rejection.expulsion
	var stood: Vector2 = game.player.global_position
	_check(eruption.can_throw(), "The Wanderer cannot be thrown out from the rim")
	game.player.global_position = game.data.vent
	_check(not eruption.can_throw(), "The Wanderer can be thrown out from over the lava")
	game.player.global_position = stood


func _check_cut_short(game) -> void:
	var eruption: NelvarCraterExpulsion = game.rejection.expulsion
	eruption.throw_out()
	_check(not game.player.visible, "The Wanderer is seen on the ground beside their copy on the slab")
	_check_slab(game, eruption)
	await _wait(func() -> bool: return eruption._air > 0.1, "The volcano did not erupt")
	_check(eruption._is_flooded and not game.world_layer.visible and game.ground.covered,
		"The volcano erupted before the lava had covered the map")
	_check(game.player.camera.offset == Vector2.ZERO, "The camera moves though nothing of the map is seen")
	eruption.free()
	game.rejection.expulsion = null
	_check(game.player.visible and game.player.camera.offset == Vector2.ZERO,
		"An eruption cut short kept the Wanderer or the camera")
	_check(game.world_layer.visible and game.actors.visible and game.heat_haze.visible and not game.ground.covered
		and not game.glow.covered and game.unrest == 0.0, "An eruption cut short kept the map hidden or the lake boiling")


## The slab is cut out of the ground, none of it out of the lava, and wide enough to stand on.
func _check_slab(game, eruption: NelvarCraterExpulsion) -> void:
	var radii: PackedFloat32Array = eruption._slab.get_shader_parameter(&"radii")
	var foot: Vector2 = (game.player.global_position / NelvarCraterExpulsion.STEP).floor()
	var wide := 0.0
	for i in radii.size():
		wide = maxf(wide, radii[i])
		var at := (foot + Vector2.from_angle(TAU * i / radii.size()) * radii[i]) * NelvarCraterExpulsion.STEP
		if radii[i] > 5.0 and game.data.lava_depth_at(at, game.data.now) > NelvarCraterExpulsion.STEP:
			_check(false, "The slab reaches out over the lava")
			return
	_check(wide > 15.0, "The slab is only %.1f art pixels wide" % wide)


func _check_whole(game) -> void:
	var tear: CanvasLayer = _flow.get_node("Tear")
	_check(game.rejection.reject_now() and _flow.busy and not tear.visible, "The cracks did not wait for the eruption")
	var eruption: NelvarCraterExpulsion = game.rejection.expulsion
	if not await _wait(func() -> bool: return tear.visible, "The Void's cracks did not come after the eruption"):
		return
	_check(eruption._smoke_material.get_shader_parameter(&"cover") >= 1.0 and not eruption._under.visible,
		"The Void's cracks opened over the lava, not the smoke")
	if not await _wait(func() -> bool: return not _flow.busy, "The Rejection did not carry the Wanderer on"):
		return
	var after = _flow.location
	_check(after != null and after.definition.id != MAP and after.player.visible and not after.player.held
		and not after.player.rejected and after.player.camera.offset == Vector2.ZERO,
		"The next map did not get its Wanderer whole")
	_check(not is_instance_valid(eruption) and Engine.time_scale == 1.0 and not paused,
		"The eruption, the slow motion or the pause outlived the map")


func _wait(done: Callable, complaint: String) -> bool:
	var started := Time.get_ticks_msec()
	while not done.call():
		if Time.get_ticks_msec() - started > 30000:
			_check(false, complaint)
			return false
		await process_frame
	return true


func _frames(count: int) -> void:
	for i in count:
		await process_frame
