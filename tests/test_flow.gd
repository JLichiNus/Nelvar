extends "res://tests/support/nelvar_test.gd"
## The run's flow: the run's seed reproduces its visits and its first map; GameFlow is the
## one place scenes change — a curtain, one change at a time, a visit handed to the map, the
## run carried on to the next map, the pause and /timescale left behind, a death back to
## the main menu, /restart a new run on the same map, a map that cannot be made refused.
## Run: godot --headless --path . --script tests/test_flow.gd

const MAP := &"air_islands"
const SEED := 20261129

## Untyped: GameFlow is an autoload, which a test cannot name at compile time.
var _flow


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_flow = root.get_node("GameFlow")
	_check_seeds()
	await _check_flow()
	_finish("%d flow checks; seeds, visits, the curtain, one change at a time, pause, death, restart." % _checks)


# --- Seeds and visits ------------------------------------------------------------------

func _check_seeds() -> void:
	var catalog := NelvarLocations.catalog()
	var map := catalog.find(MAP)
	var run := NelvarRunState.create(SEED)
	var first := NelvarVisit.next(run, map)
	var second := NelvarVisit.next(run, catalog.find(&"void"))
	_check(first.seed == SEED and first.number == 0, "The first visit does not take the run's seed")
	_check(second.number == 1 and second.seed != SEED, "The next visit has no seed of its own")
	_check(run.visits.size() == 2 and run.visits[1].seed == second.seed and run.visits[1].id == &"void",
		"The run does not remember its visits")
	var again := NelvarRunState.create(SEED)
	NelvarVisit.next(again, map)
	_check(NelvarVisit.next(again, catalog.find(&"void")).seed == second.seed,
		"The same run seed gives other visit seeds")
	var other := NelvarRunState.create(SEED + 1)
	NelvarVisit.next(other, map)
	_check(NelvarVisit.next(other, catalog.find(&"void")).seed != second.seed,
		"Another run seed gives the same visit seeds")
	_check(catalog.start_location(&"", run.start_rng()) == catalog.start_location(&"", again.start_rng()),
		"The run's seed does not pick its first map")
	var picked := {}
	for i in 40:
		picked[catalog.start_location(&"", NelvarRunState.create(i).start_rng()).id] = true
	_check(picked.size() > 1, "Every run seed picks the same first map")
	var alone := NelvarVisit.standalone(map, 5)
	_check(alone.seed == 5 and alone.run.seed == 5 and alone.location == map and alone.entry == NelvarVisit.START,
		"A standalone visit does not take its explicit seed")


# --- GameFlow --------------------------------------------------------------------------

func _check_flow() -> void:
	var catalog := NelvarLocations.catalog()
	var map := catalog.find(MAP)
	var curtain: CanvasItem = _flow.get_node("Curtain").get_child(0)

	# A map by hand (a test) is not adopted: no run, nothing watched.
	var by_hand = (load(map.scene) as PackedScene).instantiate()
	root.add_child(by_hand)
	await process_frame
	_check(_flow.location == null and _flow.run == null, "A map added by hand was taken for the one played")
	by_hand.queue_free()
	await process_frame

	_check(not _flow.enter(&"no_such_map"), "enter() without a run went somewhere")
	var broken := NelvarLocationDef.new()
	broken.id = &"broken"
	broken.scene = "res://no/such/scene.tscn"
	_check(not _flow.start_run(broken) and not _flow.busy, "A map that cannot be made was not refused")

	# A scene that is there but is no map: found out under the curtain, nothing changes.
	var not_a_map := NelvarLocationDef.new()
	not_a_map.id = &"not_a_map"
	not_a_map.scene = _flow.MENU_SCENE
	var failed := [false]
	_flow.change_failed.connect(func() -> void: failed[0] = true, CONNECT_ONE_SHOT)
	_check(_flow.start_run(not_a_map), "A scene to be made was refused at once")
	var waited := Time.get_ticks_msec()
	while _flow.busy and Time.get_ticks_msec() - waited < 10000:
		await process_frame
	_check(failed[0] and not _flow.busy and current_scene == null and _flow.run == null and not paused,
		"A scene that is no map was not refused, or the refusal left something behind")

	# «Играть».
	_check(_flow.start_run(map), "start_run() refused")
	_check(_flow.busy and not _flow.start_run(map) and not _flow.to_menu() and not _flow.restart(),
		"A second change was let through during the first")
	_check(curtain.visible and paused, "The curtain is not down or the game runs under it")
	await process_frame
	_check(current_scene == null, "The scene changed before the curtain was down")
	var game = await _settled()
	_check(game != null and game == current_scene and game.definition == map, "start_run() did not open the map")
	if game == null:
		return
	var run: NelvarRunState = _flow.run
	_check(run != null and game.visit.run == run and game.player.run == run, "The map or its player is not on the run")
	_check(game.visit.number == 0 and game.world_seed == run.seed, "The first map did not take the run's seed")
	_check(not curtain.visible and not paused, "The curtain stayed or the game stayed paused")
	_check(game.player.global_position.distance_to(game._entry_point(NelvarVisit.START)) < 4.0,
		"The player is not at the entry")

	# On to the next map, from the pause and in slow motion: the run carries, they do not.
	game.player.set_level(3)
	paused = true
	Engine.time_scale = 0.5
	_check(_flow.enter(MAP), "enter() refused")
	var next = await _settled()
	_check(next != null and next != game and next.visit.run == run and next.visit.number == 1,
		"enter() did not open the run's next visit")
	if next == null:
		return
	_check(next.world_seed == run.seed_for_visit(MAP, 1) and run.visits.size() == 2,
		"The next visit's seed is not the run's")
	_check(next.player.level == 3, "The player's level did not carry to the next map")
	_check(not paused and Engine.time_scale == 1.0, "The pause or the slow motion outlived the map")

	# /restart: a new run on the same map.
	_check(_flow.restart(), "restart() refused")
	var restarted = await _settled()
	_check(restarted != null and _flow.run != run and restarted.definition == map and restarted.player.level == 1,
		"restart() did not start a new run on the same map")
	if restarted == null:
		return

	# A death: back to the main menu after the delay, the run over.
	restarted.player.set_health(0.0)
	await create_timer(_flow.DEATH_DELAY * 0.5).timeout
	_check(current_scene == restarted, "A death left the map before its delay")
	var started := Time.get_ticks_msec()
	while (_flow.busy or current_scene == restarted) and Time.get_ticks_msec() - started < 10000:
		await process_frame
	_check(current_scene != null and current_scene.scene_file_path == _flow.MENU_SCENE,
		"A death did not go back to the main menu")
	_check(_flow.run == null and _flow.location == null and not _flow.busy, "The run outlived the death")
	_check(not curtain.visible and not paused, "The menu came up under the curtain or paused")
	_check(not _flow.restart(), "restart() went somewhere from the main menu")



## The map GameFlow is changing to, once it is activated and the curtain is up; null if
## that took too long.
func _settled():
	var activated := [null]
	var on_activated := func(map) -> void: activated[0] = map
	_flow.location_activated.connect(on_activated)
	var started := Time.get_ticks_msec()
	while (activated[0] == null or _flow.busy) and Time.get_ticks_msec() - started < 30000:
		await process_frame
	_flow.location_activated.disconnect(on_activated)
	_check(activated[0] != null and not _flow.busy, "The change did not finish")
	return activated[0] if not _flow.busy else null
