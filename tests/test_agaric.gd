extends "res://tests/support/nelvar_test.gd"
## The giant forest's own expulsion (NelvarThicketExpulsion): while the reality tears
## mushrooms come up one by one all over the map, none in the water or in a trunk, and it heals
## without a trace;
## nobody is thrown out from the water or out of Тайник's hollow; a toss cut short gives the map,
## its hazards, the Wanderer and the camera back; a whole one carries the run on to the next map
## and leaves nothing behind.
## Run: godot --headless --path . --script tests/test_agaric.gd

const MAP := &"earth_thicket"
const SEED := 20261229

## Untyped: GameFlow is an autoload, which a test cannot name at compile time.
var _flow


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_flow = root.get_node("GameFlow")
	root.get_node("GameMode").set_modified()
	_flow.chosen_seed = SEED
	_check(_flow.start_run(NelvarLocations.catalog().find(MAP)), "start_run() refused")
	if await _wait(func() -> bool: return _flow.location != null and not _flow.busy, "The forest did not open"):
		var game = _flow.location
		game.player.god_mode = true
		await _check_rupture(game)
		_check_footing(game)
		await _check_cut_short(game)
		await _check_whole(game)
	_finish("%d agaric checks; the mushrooms, the footing, a toss cut short, a whole one." % _checks)


func _check_rupture(game) -> void:
	var rejection: NelvarRejection = game.rejection
	var actors: int = _mushrooms(game)
	rejection.force_level(100.0)
	var toss := rejection.expulsion as NelvarThicketExpulsion
	_check(toss != null, "The forest tears with no agaric of its own")
	if toss == null:
		return
	var few := await _sprouts_at(toss, 0.35)
	var many := await _sprouts_at(toss, 0.9)
	_check(few > 0 and many > few * 2, "The mushrooms do not come up one by one: %d, then %d" % [few, many])
	# Another end of the forest, first seen now: they are up there too, with no growing.
	var strays := toss.mushrooms
	var here: Vector2 = game.player.global_position
	var there := Rect2(game.data.bounds.get_center() + (game.data.bounds.get_center() - here).limit_length(1800.0)
		+ Vector2(-600.0, -350.0), Vector2(1200.0, 700.0))
	strays.advance(0.0, there)
	var afar := strays.sprouts.filter(func(sprout: NelvarStrayMushrooms.Sprout) -> bool:
		return there.has_point(sprout.sprite.global_position))
	_check(afar.size() > 5 and afar.any(func(sprout: NelvarStrayMushrooms.Sprout) -> bool:
		return sprout.age >= NelvarStrayMushrooms.GROW_TIME), "No mushrooms away from the Wanderer")
	var astray := strays.sprouts.filter(func(sprout: NelvarStrayMushrooms.Sprout) -> bool:
		var at := sprout.sprite.global_position
		return game.data.pond_depth(at) > 0.0 or game.data.is_blocked(at, 0.0))
	_check(astray.is_empty(), "%d mushrooms came up in the water or in a trunk" % astray.size())
	_check(game.player.visible and not game.player.held, "The Wanderer cannot play while the reality tears")
	rejection.force_level(20.0)
	await process_frame
	await process_frame
	_check(not is_instance_valid(toss) and game.player.camera.offset == Vector2.ZERO and _mushrooms(game) == actors,
		"The healed reality kept its mushrooms or its trembling")


## The mushrooms up near the view with the rupture held at `progress`.
func _sprouts_at(toss: NelvarThicketExpulsion, progress: float) -> int:
	for i in 5:
		toss.rejection.rupture_time = NelvarRejection.RUPTURE_TIME * progress
		await process_frame
	return toss.mushrooms.sprouts.size()


func _mushrooms(game) -> int:
	return game.actors.get_children().filter(func(node: Node) -> bool:
		return node is Sprite2D and (node as Sprite2D).texture == NelvarStrayMushrooms.SHEET).size()


## On the floor they can be thrown out; from the water and the hollow's room they cannot.
func _check_footing(game) -> void:
	game.rejection._begin_expulsion()
	var toss: NelvarExpulsion = game.rejection.expulsion
	var stood: Vector2 = game.player.global_position
	_check(toss.can_throw(), "The Wanderer cannot be thrown out from the floor")
	game.inside = true
	_check(not toss.can_throw(), "The Wanderer can be thrown out of the hollow's room")
	game.inside = false
	var wet := Vector2.INF
	for pond: NelvarRadial in game.data.ponds:
		for i in 40:
			var at: Vector2 = pond.center + Vector2.from_angle(i * 2.4) * i * 5.0
			if game.data.water_at(at, game.data.now):
				wet = at
	_check(wet != Vector2.INF, "No water in the forest to look at")
	if wet != Vector2.INF:
		game.player.global_position = wet
		_check(not toss.can_throw(), "The Wanderer can be thrown out from the water")
	game.player.global_position = stood


func _check_cut_short(game) -> void:
	var toss: NelvarThicketExpulsion = game.rejection.expulsion
	toss.throw_out()
	_check(not game.player.visible and not game.is_physics_processing(),
		"The Wanderer is seen beside their copy, or a raft may still carry them off")
	await _wait(func() -> bool: return toss._sprung, "The cap did not spring")
	_check(game.player.camera.offset.y < -100.0 and game.world_layer.visible,
		"The camera did not go up with the mushroom, or the map went too early")
	await _wait(func() -> bool: return toss._is_inside, "The crowns did not cover the map")
	_check(not game.world_layer.visible and game.ground.covered and game.player.camera.offset == Vector2.ZERO,
		"The map is drawn, or the camera is away, though nothing of the map is seen")
	toss.free()
	game.rejection.expulsion = null
	_check(game.player.visible and game.player.camera.offset == Vector2.ZERO and game.is_physics_processing(),
		"A toss cut short kept the Wanderer, the camera or the hazards")
	_check(game.world_layer.visible and game.actors.visible and game.leaves.visible and not game.ground.covered
		and not game.shade.covered and not game.shine.covered, "A toss cut short kept the map hidden")


func _check_whole(game) -> void:
	var tear: CanvasLayer = _flow.get_node("Tear")
	_check(game.rejection.reject_now() and _flow.busy and not tear.visible, "The cracks did not wait for the toss")
	var toss: NelvarThicketExpulsion = game.rejection.expulsion
	if not await _wait(func() -> bool: return tear.visible, "The Void's cracks did not come after the toss"):
		return
	_check(toss._is_inside and toss._is_out and game.player.camera.offset.length() < 100.0,
		"The Void's cracks opened under the crowns, not over them")
	if not await _wait(func() -> bool: return not _flow.busy, "The Rejection did not carry the Wanderer on"):
		return
	var after = _flow.location
	_check(after != null and after.definition.id != MAP and after.player.visible and not after.player.held
		and not after.player.rejected and after.player.camera.offset == Vector2.ZERO,
		"The next map did not get its Wanderer whole")
	_check(not is_instance_valid(toss) and Engine.time_scale == 1.0 and not paused,
		"The toss, the slow motion or the pause outlived the map")


func _wait(done: Callable, complaint: String) -> bool:
	var started := Time.get_ticks_msec()
	while not done.call():
		if Time.get_ticks_msec() - started > 30000:
			_check(false, complaint)
			return false
		await process_frame
	return true
