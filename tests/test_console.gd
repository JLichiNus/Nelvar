extends "res://tests/support/nelvar_test.gd"
## Developer console: the hints follow the command trees, bad input is
## reported instead of run, and the commands really change mutations, health,
## level, abilities and enemies on the test arena.
## Run: godot --headless --path . --script tests/test_console.gd

# Loaded at run time: the arena's scripts use autoloads, which a preload
# here would compile before they exist.
const ARENA := "res://tests/test_arena.tscn"

var _tree: NelvarCommandTree
var _errors: Array[String] = []
var _infos: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arena := (load(ARENA) as PackedScene).instantiate()
	root.add_child(arena)
	current_scene = arena
	await process_frame
	await process_frame
	_tree = NelvarCommandTree.new()
	_tree.printed.connect(func(text: String, kind: int) -> void:
		if kind == NelvarCommandTree.Output.ERROR:
			_errors.append(text)
		elif kind == NelvarCommandTree.Output.INFO:
			_infos.append(text))
	NelvarConsoleCommands.new(_tree, self).register()

	_check_hints()
	_check_errors()
	_check_mode_lock()
	_check_before_run()
	var player := get_first_node_in_group(&"player") as NelvarPlayer
	_check(player != null, "No player on the arena")
	if player != null:
		_check_mutations(player)
		_check_player(player)
		await _check_alt_click(player)
		await _check_enemies(player)
	Engine.time_scale = 1.0
	_tree.clear()
	arena.queue_free()
	await process_frame
	_finish("%d console checks; hints, errors, mutations, health, level, enemies." % _checks)


func _check_hints() -> void:
	var all := _texts(_tree.suggest("/"))
	for word in ["help", "mutation", "hp", "spawn", "kill", "god"]:
		_check(all.has(word), "/ does not suggest %s" % word)
	_check(_texts(_tree.suggest("/mu")) == ["mutation"], "/mu does not narrow to mutation")
	_check(_texts(_tree.suggest("/mutation up")) == ["upgrade"], "Subcommand prefix")
	var by_title := _texts(_tree.suggest("/mutation give лёг"))
	_check(by_title.has("light_body"), "A mutation is not found by its Russian title")
	var hp := _tree.suggest("/hp add ")
	_check(hp["expected"] == PackedStringArray(["<amount>"]), "Number argument not hinted")
	_check(hp["start"] == "/hp add ".length(), "Word start is off")
	_check(not _tree.suggest("/nothing ")["error"].is_empty(), "Unknown command not flagged in hints")
	var spawn := _tree.suggest("/spawn ")
	_check(_texts(spawn).has("runner") and spawn["candidates"][0]["more"], "Enemy kinds not suggested")


func _check_errors() -> void:
	_check(not _tree.execute("/nothing").is_empty(), "Unknown command ran")
	_check(not _tree.execute("/hp add abc").is_empty(), "A word passed as a number")
	_check(not _tree.execute("/hp add").is_empty(), "A missing argument ran")
	_check(not _tree.execute("/mutation give nope").is_empty(), "An unknown mutation was given")
	_check(not _tree.execute("/timescale 500").is_empty(), "A value out of range ran")
	_check(not _tree.execute("/god on off").is_empty(), "An extra word ran")
	_check(not _tree.execute("/rejection 150").is_empty(), "The meter was set past 100")
	_errors.clear()
	_tree.execute("/rejection")
	_check(not _errors.is_empty(), "/rejection ran where there is no Rejection (the arena)")


## A standard run has only /help and /modified; /modified opens everything until the main
## menu.
func _check_mode_lock() -> void:
	var mode: Node = root.get_node("GameMode")
	_check(not mode.modified, "The tests' run is not standard")
	_tree.unlocked = false
	_check(_texts(_tree.suggest("/")) == ["help", "modified"], "A standard run is offered %s"
		% [_texts(_tree.suggest("/"))])
	_errors.clear()
	_check(not _tree.execute("/hp full").is_empty(), "A standard run ran a locked command")
	_check(not _errors.is_empty() and _errors[0].contains("/modified"),
		"A locked command does not say how to open it: %s" % [_errors])
	_run_ok("help")
	_check(not _tree.execute("/modified now").is_empty(), "/modified took a stray word")
	_check(not mode.modified, "A refused /modified changed the mode")
	_run_ok("modified")
	_check(mode.modified and not mode.counts(), "/modified did not make the run modified")
	_run_ok("modified")
	_check(mode.modified, "/modified again took the mode off")
	mode.reset()
	_check(not mode.modified and mode.counts(), "The main menu did not make the run standard again")
	# The settings' «Команды консоли без /modified»: everything offered, the first closed
	# command makes the run modified before it answers; an open one does not.
	_tree.auto_unlock = true
	_check(_texts(_tree.suggest("/")).has("hp"), "With auto_unlock a standard run is not offered /hp")
	_run_ok("help")
	_check(not mode.modified, "An open command made the run modified")
	_check(not _tree.execute("/hp add abc").is_empty() and not mode.modified,
		"A closed command that did not parse made the run modified")
	_infos.clear()
	_run_ok("hp full")
	_check(mode.modified and not mode.counts(), "A closed command did not make the run modified")
	_check(not _infos.is_empty() and _infos[0].contains("Модифицированный"),
		"The console did not warn first: %s" % [_infos])
	_tree.auto_unlock = false
	mode.reset()
	_tree.unlocked = true


## On the Wanderer choice: the start's commands, none of the run's.
func _check_before_run() -> void:
	var flow: Node = root.get_node("GameFlow")
	_tree.place = NelvarCommandTree.Place.MENU
	var offered := _texts(_tree.suggest("/"))
	for word in ["help", "modified", "start", "seed"]:
		_check(offered.has(word), "Before a run /%s is not offered" % word)
	_check(not offered.has("hp") and not offered.has("spawn"), "Before a run the run's commands are offered")
	_errors.clear()
	_check(not _tree.execute("/hp full").is_empty() and _errors[0].contains("в забеге"),
		"A run's command before a run is not refused as such: %s" % [_errors])
	_check(_texts(_tree.suggest("/start fire")) == ["fire_crater"], "/start does not offer the maps")
	_run_ok("start fire_crater")
	_check(flow.chosen_start == &"fire_crater", "/start did not choose the map")
	_run_ok("start")
	_run_ok("start random")
	_check(flow.chosen_start.is_empty(), "/start random did not go back to a random map")
	_run_ok("seed 123456")
	_check(flow.chosen_seed == 123456, "/seed did not choose the seed")
	_run_ok("seed")
	_run_ok("seed random")
	_check(flow.chosen_seed == -1, "/seed random did not go back to a random seed")
	_check(not _tree.execute("/seed -5").is_empty(), "A negative seed was taken")
	_tree.place = NelvarCommandTree.Place.RUN
	_errors.clear()
	_check(not _tree.execute("/start void").is_empty() and _errors[0].contains("выборе Странника"),
		"/start ran during a run")


func _check_mutations(player: NelvarPlayer) -> void:
	var director: NelvarMutationDirector = player.get_node("Mutations")
	var base_speed := player.stats.base(&"move_speed")
	_run_ok("mutation give light_body")
	_check(director.stage_of(&"light_body") == 1, "give did not give stage I")
	_check(player.stats.value(&"move_speed") > base_speed, "A given mutation does not change stats")
	_run_ok("mutation upgrade light_body")
	_check(director.stage_of(&"light_body") == 2, "upgrade did not raise the stage")
	_errors.clear()
	_tree.execute("/mutation upgrade light_body")
	_check(director.stage_of(&"light_body") == 2 and not _errors.is_empty(), "upgrade went past the last stage")
	_run_ok("mutation give fury 2 fire")
	var fury := director.owned().filter(func(e: Dictionary) -> bool: return e["mutation"].id == &"fury")
	_check(fury.size() == 1 and fury[0]["owners"] == [NelvarMutation.Version.FIRE, NelvarMutation.Version.FIRE],
		"give with a stage and owner")
	_check(director.mutation_count == 4, "Mutation count off after give: %d" % director.mutation_count)
	_run_ok("mutation give split_shot ice")
	_check(director.owned().back()["owners"] == [NelvarMutation.Version.ICE], "give with an owner only")
	_run_ok("mutation upgrade all")
	_check(director.stage_of(&"split_shot") == 2, "upgrade all")
	_run_ok("mutation remove light_body")
	_check(director.stage_of(&"light_body") == 0 and is_equal_approx(player.stats.value(&"move_speed"), base_speed),
		"remove left the mutation or its stats")
	_run_ok("mutation remove all")
	_check(director.owned().is_empty() and director.mutation_count == 0, "remove all")
	_run_ok("mutation ripen air")
	_check(director.has_pending(), "ripen air did not give the player a choice")
	director.choose(0)
	# Fire may take the card the player just took (a second stage), so count its stages.
	var fire_stages := func() -> int:
		return director.owned().reduce(func(n: int, e: Dictionary) -> int:
			return n + e["owners"].count(NelvarMutation.Version.FIRE), 0)
	_run_ok("mutation ripen fire")
	_check(fire_stages.call() == 1 and director.mutation_count == 2, "ripen fire")
	_run_ok("mutation adapt 5")
	_run_ok("mutation list")
	_run_ok("mutation remove all")


func _check_player(player: NelvarPlayer) -> void:
	_run_ok("hp set 40")
	_check(is_equal_approx(player.health, 40.0), "hp set")
	_run_ok("hp add 15")
	_check(is_equal_approx(player.health, 55.0), "hp add")
	_run_ok("hp remove 5")
	_check(is_equal_approx(player.health, 50.0), "hp remove")
	_run_ok("hp max 250")
	_run_ok("hp full")
	_check(is_equal_approx(player.health, 250.0) and is_equal_approx(player.get_max_health(), 250.0), "hp max / full")
	_run_ok("god on")
	player.take_damage(30.0)
	_check(is_equal_approx(player.health, 250.0), "God mode still takes damage")
	_run_ok("god")
	_check(not player.god_mode, "god does not toggle")
	_run_ok("level set 6")
	_check(player.level == 6, "level set")
	_run_ok("level add 2")
	_check(player.level == 8, "level add")
	_run_ok("cooldowns off")
	_check(player.no_cooldowns, "cooldowns off")
	_run_ok("cooldowns on")
	_run_ok("zoom on")
	_check(player.free_zoom, "zoom on")
	for i in 40:
		player.adjust_zoom(0.8)
	_check(player.camera.zoom.x < player.zoom_min, "free zoom stops at zoom_min")
	_run_ok("zoom")
	_check(not player.free_zoom and is_equal_approx(player.camera.zoom.x, player.zoom_min),
		"zoom does not toggle or keeps the free zoom")
	_run_ok("tp 300 200")
	_check(player.global_position.is_equal_approx(Vector2(300, 200)), "tp to a point")
	# A point in an answer reads "x, y" and its link is what /tp takes (a click runs it).
	var line := "Гнездо: %s — рядом." % NelvarCommandTree.point(Vector2(-12.5, 40))
	var link: Array = NelvarCommandTree.pieces(line).filter(func(p: Dictionary) -> bool:
		return not p["point"].is_empty())
	_check(NelvarCommandTree.plain(line) == "Гнездо: -12.5, 40 — рядом." and link.size() == 1
		and link[0]["text"] == "-12.5, 40", "A point does not read as x, y: %s" % [link])
	if link.size() == 1:
		_run_ok("tp " + link[0]["point"])
	_check(player.global_position.is_equal_approx(Vector2(-12.5, 40)), "The point's link does not tp there")
	_run_ok("timescale 2")
	_check(is_equal_approx(Engine.time_scale, 2.0), "timescale")
	_run_ok("stats all")
	_run_ok("help")
	_run_ok("help mutation")


## Alt+LMB puts the player where it is clicked, without an attack, in a modified run only.
func _check_alt_click(player: NelvarPlayer) -> void:
	var mode := root.get_node(^"GameMode")
	var was_modified: bool = mode.modified
	for modified: bool in [false, true]:
		mode.modified = modified
		var before := player.global_position
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.alt_pressed = true
		click.pressed = true
		click.position = root.get_final_transform() * (root.get_visible_rect().size * 0.25)
		click.global_position = click.position
		var target := player.get_canvas_transform().affine_inverse() * (root.get_visible_rect().size * 0.25)
		Input.parse_input_event(click)
		Input.flush_buffered_events()
		_check(target.distance_to(before) > 10.0, "The click is on the player: it proves nothing")
		_check(player.global_position.distance_to(target if modified else before) < 1.0,
			"Alt+LMB, modified %s: the player is at %s" % [modified, player.global_position])
		_check(Input.is_action_pressed(&"attack_primary") != modified,
			"Alt+LMB, modified %s: the attack is wrong" % modified)
		var let_go := click.duplicate() as InputEventMouseButton
		let_go.pressed = false
		Input.parse_input_event(let_go)
		Input.flush_buffered_events()
		await process_frame
	mode.modified = was_modified


func _check_enemies(_player: NelvarPlayer) -> void:
	_run_ok("spawner off")
	_run_ok("kill")
	var before := get_nodes_in_group(&"enemies").size()
	_run_ok("spawn hopper 3")
	_run_ok("spawn runner")
	await process_frame
	_check(get_nodes_in_group(&"enemies").size() == before + 4, "spawn did not bring 4 enemies")
	_run_ok("kill hopper")
	await process_frame
	var left := get_nodes_in_group(&"enemies")
	_check(left.size() == before + 1 and left.all(func(e: Node) -> bool:
		return e.scene_file_path.ends_with("runner.tscn")), "kill hopper killed the wrong ones")
	_run_ok("kill")
	await process_frame
	_check(get_nodes_in_group(&"enemies").is_empty(), "kill left enemies")
	# A mini-boss: in its fight at once, spared by a bare /kill, killed by /miniboss kill.
	_run_ok("spawn rhino")
	_run_ok("kill")
	_run_ok("miniboss")
	await process_frame
	var bosses := get_nodes_in_group(&"enemies").filter(func(e: Node) -> bool: return e is NelvarMiniBoss)
	_check(bosses.size() == 1 and bosses[0].fighting() and not bosses[0].is_dead(),
		"/spawn rhino then /kill: %d mini-bosses, not in its fight or dead" % bosses.size())
	_run_ok("miniboss kill")
	_check(bosses.size() == 1 and bosses[0].is_dead(), "/miniboss kill did not kill it")
	# Up on its gas the jelly takes no hit: the console kills it all the same.
	_run_ok("spawn jelly")
	await process_frame
	var jellies := get_nodes_in_group(&"enemies").filter(func(e: Node) -> bool: return e is NelvarMiniBoss)
	_check(jellies.size() == 1 and not jellies[0].is_dead(), "/spawn jelly: %d mini-bosses" % jellies.size())
	_run_ok("kill jelly")
	_check(jellies.size() == 1 and jellies[0].is_dead(), "/kill jelly did not kill it up on its gas")


func _run_ok(line: String) -> void:
	_errors.clear()
	var error := _tree.execute("/" + line)
	_check(error.is_empty() and _errors.is_empty(), "/%s failed: %s %s" % [line, error, _errors])


func _texts(hint: Dictionary) -> Array:
	return hint["candidates"].map(func(c: Dictionary) -> String: return c["text"])
