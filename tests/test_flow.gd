extends "res://tests/support/nelvar_test.gd"
## The run's flow: the run's seed reproduces its visits and its first map; GameFlow is the
## one place scenes change — a curtain, one change at a time, a visit handed to the map, the
## run carried on to the next map, the pause and /timescale left behind, a death to the
## run's summary and from it a new run or the main menu, /restart a new run on the same map,
## a map that cannot be made refused.
## The Rejection: the realities' order from the run's seed, the meter's rules, the rupture
## and the tear that carries the run on to a reality not yet seen; a map's own expulsion and
## landing round it.
## Run: godot --headless --path . --script tests/test_flow.gd

const MAP := &"air_islands"
const SEED := 20261129

## What the stand-in expulsion and landing were asked for, in order.
class Told:
	static var lines: Array[String] = []


## A map's own expulsion and landing (NelvarLocationDef), a moment long each.
class Thrower extends NelvarExpulsion:
	func throw_out() -> void:
		var player := rejection.player
		Told.lines.append("throw %s" % (player.held and player.rejected and can_process()))
		var tween := real_tween(self)
		tween.tween_interval(0.3)
		await tween.finished
		Told.lines.append("thrown")


class Lander extends NelvarLanding:
	func prepare() -> void:
		Told.lines.append("prepare %s" % (player.held and is_inside_tree()))

	func fall() -> void:
		var tween := NelvarExpulsion.real_tween(self)
		tween.tween_interval(0.3)
		await tween.finished
		Told.lines.append("fallen %s" % player.held)

	func hit() -> void:
		Told.lines.append("hit %s" % player.held)
		super()


## Untyped: GameFlow is an autoload, which a test cannot name at compile time.
var _flow


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_flow = root.get_node("GameFlow")
	_check_seeds()
	_check_route()
	await _check_flow()
	_finish("%d flow checks; seeds, visits, the route, the curtain, one change at a time, pause, the Rejection, restart, death and the summary." % _checks)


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


# --- The realities' order ----------------------------------------------------------------

func _check_route() -> void:
	var catalog := NelvarLocations.catalog()
	var orders := {}
	for run_seed in [SEED, SEED, SEED + 1, SEED + 2, SEED + 3]:
		var run := NelvarRunState.create(run_seed)
		var map := catalog.find(MAP)
		var realities: Array[StringName] = []
		for i in 4:
			NelvarVisit.next(run, map)
			realities.append(map.reality.id)
			map = run.next_location(catalog)
		var unique := {}
		for id in realities:
			unique[id] = true
		_check(unique.size() == 4, "A run went to a reality twice before the Void: %s" % [realities])
		_check(map != null and map.id == NelvarRunState.VOID, "Four Rejections did not end in the Void")
		var key := ",".join(realities)
		if orders.has(run_seed):
			_check(orders[run_seed] == key, "The same run seed took another route")
		orders[run_seed] = key
	var routes := {}
	for key: String in orders.values():
		routes[key] = true
	_check(routes.size() > 1, "Every run seed takes the same route")
	_check(not catalog.find(NelvarRunState.VOID).rejection and catalog.find(MAP).rejection,
		"The Rejection is on in the Void or off on an elemental map")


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

	# «Играть», as the Wanderer chosen on the menu: the Soul Devourer plays the whole run.
	var settings: Node = root.get_node("GameSettings")
	settings.wanderer = NelvarWanderers.SOUL_DEVOURER
	# A modified run's /seed: the run takes it, once; the mode lasts until the menu.
	var mode: Node = root.get_node("GameMode")
	mode.set_modified()
	_flow.chosen_seed = 4242
	_check(_flow.start_run(map), "start_run() refused")
	_check(_flow.chosen_seed == -1, "The chosen seed was kept for one more run")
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
	_check(run != null and run.seed == 4242, "The run did not take the seed chosen with /seed")
	settings.wanderer = NelvarWanderers.AIR
	_check(run.wanderer == NelvarWanderers.SOUL_DEVOURER and game.player is NelvarSoulDevourer,
		"«Играть» did not start as the chosen Wanderer")
	_check(game.visit.number == 0 and game.world_seed == run.seed, "The first map did not take the run's seed")
	_check(not curtain.visible and not paused, "The curtain stayed or the game stayed paused")
	_check(game.player.global_position.distance_to(game._entry_point(NelvarVisit.START)) < 4.0,
		"The player is not at the entry")

	# On to the next map, from the pause and in slow motion: the run carries, they do not.
	game.player.level = 3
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
	_check(next.player is NelvarSoulDevourer, "The next map did not take the run's Wanderer")
	_check(not paused and Engine.time_scale == 1.0, "The pause or the slow motion outlived the map")

	await _check_rejection(next, run)
	await _check_own_passage(run)

	# /restart: a new run on the same map.
	var played: NelvarLocationDef = _flow.location.definition
	_check(_flow.restart(), "restart() refused")
	var restarted = await _settled()
	_check(restarted != null and _flow.run != run and restarted.definition == played and restarted.player.level == 1,
		"restart() did not start a new run on the same map")
	if restarted == null:
		return
	_check(restarted.player is NelvarSoulDevourer, "restart() did not keep the run's Wanderer")
	_check(mode.modified, "/restart dropped the modified mode before the menu")

	# A death: the run's summary after the delay, the run over; then «Ещё раз», a won run's
	# summary and «В меню».
	var summary = await _check_death(restarted, curtain)
	if summary == null:
		return
	await _check_summary_buttons(summary, curtain)
	_check(not _flow.restart(), "restart() went somewhere from the main menu")



# --- The end of a run --------------------------------------------------------------------

## `game`'s player kills, gains a mutation, plays a moment and dies: after the delay the run's
## summary shows what the run was. The summary, or null if it did not come.
func _check_death(game, curtain: CanvasItem):
	var run: NelvarRunState = _flow.run
	var director: NelvarMutationDirector = game.player.get_node("Mutations")
	var gained: StringName = director.catalog()[0].id
	# The meter stays where it is: on a slow machine the kills and the seconds below would
	# ripen a mutation of their own, a second tile under the map.
	director.threshold = 1e9
	_check(director.grant(gained, 1), "A mutation could not be granted")
	for i in 3:
		game.player.register_kill()
	var time_before := run.time
	await create_timer(0.3).timeout
	_check(run.time > time_before and is_equal_approx(run.time, run.visits[-1].time + _earlier_time(run)),
		"The run's clock or the visit's did not run on the map")
	game.player.set_health(0.0)
	var time_at_death := run.time
	await create_timer(_flow.DEATH_DELAY * 0.5).timeout
	_check(current_scene == game, "A death left the map before its delay")
	_check(is_equal_approx(run.time, time_at_death), "The run's clock ran on after the death")
	var started := Time.get_ticks_msec()
	while (_flow.busy or current_scene == game) and Time.get_ticks_msec() - started < 10000:
		await process_frame
	var summary := current_scene as NelvarRunSummary
	_check(summary != null, "A death did not show the run's summary")
	_check(_flow.run == null and _flow.location == null and not _flow.busy, "The run outlived the death")
	_check(not curtain.visible and not paused, "The summary came up under the curtain or paused")
	if summary == null:
		return null
	_check(summary.run == run and not summary.won, "The summary is not of the run just lost")
	_check(run.player.kills == 3, "The run did not count its kills (%d)" % run.player.kills)
	_check(int(run.visits[-1].stages.get(gained, 0)) == 1, "The last visit did not keep its mutations")
	# One map passed through, three realities not reached, the Void.
	_check(summary.shards.size() == 5 and summary.ended_shard == summary.shards[0],
		"The route is wrong: %d stops" % summary.shards.size())
	_check(summary.tiles.size() == 1, "The mutation gained is not under its map: %d tiles, %s"
		% [summary.tiles.size(), run.visits.map(func(visit): return visit.get("stages", {}))])
	_check(not summary.is_revealed() and summary.again_button.focus_mode == Control.FOCUS_NONE,
		"The buttons took keys before the summary was up")
	summary.skip_reveal()
	_check(summary.is_revealed() and summary.again_button.has_focus() and summary.ended_shard.crack == 1.0,
		"Skipping did not show the whole summary with «Ещё раз» in focus")
	_check(NelvarRunSummary.format_time(3701.0) == "1:01:41" and NelvarRunSummary.format_time(61.9) == "1:01",
		"The time is not written as m:ss or h:mm:ss")
	return summary


## Seconds of `run` before its last visit.
func _earlier_time(run: NelvarRunState) -> float:
	var total := 0.0
	for i in run.visits.size() - 1:
		total += float(run.visits[i].time)
	return total


## «Ещё раз» starts a new run of the same Wanderer; a won run's summary; «В меню».
func _check_summary_buttons(summary: NelvarRunSummary, curtain: CanvasItem) -> void:
	var lost: NelvarRunState = summary.run
	summary.again_button.pressed.emit()
	var again = await _settled()
	_check(again != null and _flow.run != lost and _flow.run.wanderer == lost.wanderer and again.player.level == 1,
		"«Ещё раз» did not start a new run of the same Wanderer")
	if again == null:
		return
	var mode: Node = root.get_node("GameMode")
	_check(mode.modified, "«Ещё раз» dropped the modified mode before the menu")
	_check(_flow.finish_run(true), "finish_run() refused")
	var started := Time.get_ticks_msec()
	while (_flow.busy or current_scene == again) and Time.get_ticks_msec() - started < 10000:
		await process_frame
	var victory := current_scene as NelvarRunSummary
	_check(victory != null and victory.won and victory.ended_shard == null
		and victory.shards[0].look == NelvarRouteShard.Look.WON, "A won run did not show its summary as won")
	if victory == null:
		return
	victory.skip_reveal()
	victory.menu_button.pressed.emit()
	started = Time.get_ticks_msec()
	while (_flow.busy or current_scene == victory) and Time.get_ticks_msec() - started < 10000:
		await process_frame
	_check(current_scene != null and current_scene.scene_file_path == _flow.MENU_SCENE,
		"«В меню» did not go back to the main menu")
	_check(_flow.run == null and not _flow.busy, "A run is going in the main menu")
	_check(not mode.modified, "The modified mode outlived the way back to the main menu")
	_check(not curtain.visible and not paused, "The menu came up under the curtain or paused")


# The meter on `game` grows by its rules, tears at full and the tear carries the run on.
func _check_rejection(game, run: NelvarRunState) -> void:
	var rejection = game.rejection
	_check(rejection != null and game.ui.get_node_or_null("HUD/IntoleranceBar") != null,
		"An elemental map has no Rejection or no meter")
	if rejection == null:
		return
	# The enemies and the hazards must not hurt the idle Wanderer (the health is checked), and
	# no mutation may ripen: set_health() and a kill grow the meter, and another version's
	# ripening could give the granted mutation a second stage. The meter is the run's.
	game.player.god_mode = true
	var director = game.player.get_node("Mutations")
	director.threshold = 1e9
	var level: float = run.rejection.level
	game.player.register_kill()
	_check(is_equal_approx(run.rejection.level, level + rejection.PER_KILL), "A kill did not make the reality more intolerant")
	var mutation = director.catalog()[0]
	var mutations: NelvarMutationState = director.state
	level = run.rejection.level
	director.grant(mutation.id, 1)
	_check(is_equal_approx(run.rejection.level, level + rejection.PER_MUTATION),
		"A mutation did not make the reality more intolerant")
	level = run.rejection.level
	await create_timer(0.5).timeout
	_check(run.rejection.level > level, "Time on the map did not make the reality more intolerant")
	game.player.set_health(30.0)
	var player_level: int = game.player.level

	# The console's /rejection: the meter, the rupture, the heal, the Rejection itself.
	var console := NelvarCommandTree.new()
	NelvarConsoleCommands.new(console, self).register()
	_check(console.execute("/rejection 40").is_empty() and is_equal_approx(run.rejection.level, 40.0),
		"/rejection 40 did not set the meter")
	_check(not _flow.has_preview(), "The next map was made ahead before 90%")

	# From 90% the next map is made ahead, to be seen through the cracks: no enemies, nobody
	# finds its player, the very map the Rejection will go to.
	_check(console.execute("/rejection 91").is_empty(), "/rejection 91 refused")
	var asked := Time.get_ticks_msec()
	var building := 0
	var seen := false
	while not _flow.has_preview() and Time.get_ticks_msec() - asked < 15000:
		await process_frame
		if is_instance_valid(_flow._preview_coming):
			building += 1
			seen = seen or get_nodes_in_group(&"player") != [game.player]
	_check(building >= 5 and not seen,
		"The next map was not built a little a frame (%d frames), or its player was found meanwhile" % building)
	var preview = _flow._preview
	_check(preview != null and preview.visit.preview and not preview.player.visible, "No next map was made ahead at 90%")
	var preview_seed := -1
	if preview != null:
		preview.player.god_mode = true
		preview_seed = preview.world_seed
		var target := run.next_location(NelvarLocations.catalog())
		_check(preview.definition == target and preview_seed == run.seed_for_visit(target.id, run.visits.size()),
			"The map made ahead is not the run's next visit")
		_check(get_nodes_in_group(&"player") == [game.player], "The map made ahead has a player others can find")
		_check(not get_nodes_in_group(&"enemies").any(func(enemy: Node) -> bool: return preview.is_ancestor_of(enemy))
			and preview.find_children("*", "NelvarEnemy", true, false).is_empty(), "The map made ahead has enemies")
		_check(preview.ui.find_children("*", "CanvasLayer", true, false).size() == 1, "The map made ahead built a whole interface")
		_check(preview.rejection == null and run.visits.size() == 2, "The map made ahead counts for the run")
		_check(preview.player is NelvarSoulDevourer, "The map made ahead did not take the run's Wanderer")
		while preview.is_painting() and Time.get_ticks_msec() - asked < 25000:
			await process_frame
		await process_frame
		_check(not preview.can_process(), "The map made ahead runs on unseen, all painted")
		_check(not preview.is_physics_processing(),
			"Seen through the cracks, the map made ahead would throw this map's enemies off its islands")
	# The rifts, as on a map with no expulsion of its own; every map has one, the catalog gets it back.
	var here: NelvarLocationDef = game.definition
	var own := here.expulsion
	here.expulsion = null
	_check(console.execute("/rejection 100").is_empty(), "/rejection 100 refused")
	_check(rejection.phase == rejection.Phase.RUPTURE and rejection.expulsion is NelvarRifts,
		"A full meter did not tear the reality")
	rejection.add(5.0)
	_check(run.rejection.level == rejection.FULL, "The meter went past full")
	await create_timer(0.6).timeout
	_check(not rejection.expulsion.rifts.is_empty() and not _flow.busy, "No rift opened, or the Rejection came at once")
	_check(_flow.location == game, "The reality threw the Wanderer out before its rupture was over")
	var rifts: Node = rejection.expulsion
	_check(console.execute("/rejection 20").is_empty() and rejection.phase == rejection.Phase.GROWING
		and is_equal_approx(run.rejection.level, 20.0), "/rejection 20 did not heal the torn reality")
	await process_frame
	_check(not is_instance_valid(rifts), "The rifts stayed open after the reality healed")

	var from: StringName = game.reality.id
	var tear: CanvasLayer = _flow.get_node("Tear")
	_check(console.execute("/rejection").is_empty() and _flow.busy and game.player.rejected and tear.visible,
		"/rejection did not begin the Rejection with its tear")
	var refused := [false]
	console.printed.connect(func(_text: String, kind: int) -> void:
		refused[0] = refused[0] or kind == NelvarCommandTree.Output.ERROR)
	console.execute("/rejection")
	_check(refused[0], "A second /rejection was let through")
	# The commands and the tree hold each other: cleared, they are freed.
	console.clear()
	var after = await _settled()
	here.expulsion = own
	_check(after != null and after != game, "The Rejection did not carry the Wanderer on")
	if after == null:
		return
	_check(after.reality.id != from and after.visit.run == run and after.visit.number == 2,
		"The Rejection did not go on to another reality of the same run")
	_check(after.world_seed == preview_seed, "The map played is not the one seen through the cracks")
	_check(after == preview, "The map seen through the cracks was made again instead of played")
	_check(after.player is NelvarSoulDevourer, "The Rejection changed the run's Wanderer")
	_check(after.can_process() and after.is_physics_processing(), "The map made ahead stands still once it is played")
	_check(get_nodes_in_group(&"player") == [after.player] and after.player.visible
		and after.player.can_process(), "The map made ahead woke with no player to play")
	_check(after.ui.get_node("HUD/HealthBar").get(&"player") == after.player and after.ui.process_mode != Node.PROCESS_MODE_DISABLED
		and after.ui.get_node("HUD").visible, "The map made ahead woke with no interface")
	_check(after.enemy_spawner == null or (not after.enemy_spawner.held
		and not get_nodes_in_group(&"enemies").is_empty()), "The enemies did not come with the Rejection")
	_check(run.rejection.passed.size() == 1 and run.rejection.passed[0] == from and run.rejection.level < 1.0,
		"The left reality's meter did not go into the run's sum, or the next one did not start empty")
	_check(is_equal_approx(after.player.health, after.player.get_max_health()), "The next map did not start with full health")
	_check(after.player.level == player_level and mutations == run.mutations
		and after.player.get_node("Mutations").stage_of(mutation.id) == 1,
		"The level or the mutations did not carry through the Rejection")
	_check(after.rejection != null and after.rejection.phase == after.rejection.Phase.GROWING
		and not after.player.rejected, "The next map's reality is torn already or its Wanderer cannot be hurt")
	var waited := Time.get_ticks_msec()
	while tear.visible and Time.get_ticks_msec() - waited < 4000:
		await process_frame
	_check(not tear.visible and not paused and Engine.time_scale == 1.0,
		"The tear, the pause or the slow motion outlived the Rejection")
	_check(not _flow.has_preview() and _flow.get_node_or_null("Preview") == null,
		"The next map seen through the cracks outlived the Rejection")


## A map with an expulsion of its own throws the Wanderer out before the cracks, one with a
## landing takes them in after; on the way to the Void there is no expulsion but the rifts.
func _check_own_passage(run: NelvarRunState) -> void:
	var catalog := NelvarLocations.catalog()
	var game = _flow.location
	var from: NelvarLocationDef = game.definition
	var to := run.next_location(catalog)
	# The catalog is the game's own: what its maps have goes back.
	var was := [from.expulsion, to.landing]
	from.expulsion = Thrower
	to.landing = Lander
	var tear: CanvasLayer = _flow.get_node("Tear")
	_check(game.rejection.reject_now() and game.rejection.expulsion is Thrower and not tear.visible,
		"The map's own expulsion did not begin, or the cracks did not wait for it")
	var after = await _settled()
	_check(", ".join(Told.lines) == "throw true, thrown, prepare true, fallen true, hit false",
		"The map's own expulsion and landing went wrong: %s" % [Told.lines])
	_check(after != null and after.definition == to and not after.player.held and not after.player.rejected
		and after.find_children("*", "NelvarLanding", true, false).is_empty()
		and Engine.time_scale == 1.0 and not paused, "The landing left something behind")
	from.expulsion = was[0]
	to.landing = was[1]

	var last := NelvarRunState.create(SEED)
	var visit: NelvarVisit = null
	for map in catalog.random_starts():
		visit = NelvarVisit.next(last, map)
		var own := map.expulsion
		map.expulsion = Thrower
		_check(NelvarRejection.expulsion_of(visit) == (null if last.next_location(catalog).id == &"void" else Thrower),
			"The expulsion from map %d of the run is not its own, or the way to the Void has one" % last.visits.size())
		map.expulsion = own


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
