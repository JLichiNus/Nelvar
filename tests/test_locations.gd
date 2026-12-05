extends "res://tests/support/nelvar_test.gd"
## The locations: the catalog (locations/) knows every map and «Играть» starts where it
## should; the developer start is one setting (old saved flags carry over) shown as one
## option per map. Every map builds on the shared frame (NelvarLocation) and gets the
## shared interface (ui/location_ui/location_ui.tscn) bound to its own player — health,
## abilities, level, the damage vignette, the mutations, the pause menu and the cursor of
## its reality, the info panel's title with the seed; F3 and the wheel are handled. A run of
## another Wanderer (the Soul Devourer) swaps it in for the map's own player, and the
## developer menu picks which Wanderer «Играть» starts as.
## Run: godot --headless --path . --script tests/test_locations.gd

## Maps without a debug view on F3.
const NO_DEBUG: Array[StringName] = [&"void"]
## The maps «Играть» picks among.
const RANDOM_STARTS: Array[StringName] = [&"air_islands", &"fire_crater", &"ice_cave", &"earth_thicket"]
const SEED := 20261128


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var catalog := NelvarLocations.catalog()
	_check_catalog(catalog)
	await _check_dev_start(catalog)
	await _check_dev_wanderer()
	for location in catalog.locations:
		await _check_location(location)
		await _check_wanderer_swap(location)
	_finish("%d location checks; the catalog, the developer start and Wanderer and %d maps on the shared frame and interface." % [
		_checks, catalog.locations.size()])


## Untyped: the locations and their interface use autoloads, which a test cannot name at
## compile time.
func _check_location(location: NelvarLocationDef) -> void:
	var path := location.scene
	var game = (load(path) as PackedScene).instantiate()
	game.visit = NelvarVisit.standalone(game.definition, SEED)
	root.add_child(game)
	for frame in 3:
		await process_frame
	var name := path.get_file()
	_check(_extends(game.get_script(), "res://core/location.gd"), "%s is not a NelvarLocation" % name)
	_check(game.world_seed == SEED, "%s did not take the seed" % name)
	_check(game.definition == location, "%s does not point back to its catalog entry" % name)
	var player: NelvarPlayer = game.player
	var ui = game.ui
	_check(player != null and ui != null, "%s has no player or no interface" % name)
	if player == null or ui == null:
		game.queue_free()
		await process_frame
		return
	for widget in [^"HUD/DamageVignette", ^"HUD/HealthBar", ^"HUD/AbilityBar", ^"HUD/SoulBar", ^"HUD/LevelLine", ^"MutationHud"]:
		_check(ui.get_node(widget).get(&"player") == player, "%s: %s is not bound to the player" % [name, widget])
	_check((ui.get_node(^"HUD/AbilityBar") as Control).visible and player.abilities().size() == 4, "%s: Air ability bar" % name)
	_check(not (ui.get_node(^"HUD/SoulBar") as Control).visible, "%s: Air soul bar visible" % name)
	# The Rejection and its meter on the elemental maps, neither in the Void.
	var bar: Node = ui.get_node_or_null(^"HUD/IntoleranceBar")
	if location.rejection:
		_check(game.rejection != null and bar != null and bar.get(&"rejection") == game.rejection,
			"%s: no Rejection or no meter bound to it" % name)
	else:
		_check(game.rejection == null and bar == null, "%s: a Rejection or a meter where there should be none" % name)
	var mutations: NelvarMutationHud = ui.get_node(^"MutationHud")
	_check(mutations.visible and mutations.process_mode != Node.PROCESS_MODE_DISABLED,
		"%s: the mutations are not shown" % name)
	_check(game.reality != null and ui.get_node(^"PauseMenu").get(&"reality") == game.reality,
		"%s: the pause menu does not know the reality" % name)
	_check(game.reality != null and (ui.get_node(^"LocationCursor") as NelvarLocationCursor).cursor == game.reality.cursor,
		"%s: the cursor is not the reality's" % name)
	_check(ui.seed_label.text == "%s · СИД %d" % [game.title, SEED], "%s: the panel's title is «%s»" % [name, ui.seed_label.text])
	_check(not ui.controls_label.text.is_empty(), "%s: no controls on the panel" % name)
	game.say("проверка")
	await process_frame
	_check(ui.message.text == "проверка", "%s: say() shows nothing" % name)
	var key := InputEventKey.new()
	key.keycode = KEY_F3
	key.pressed = true
	game._unhandled_input(key)
	_check(game.show_debug == not NO_DEBUG.has(location.id), "%s: F3 does not toggle the debug view as it should" % name)
	var zoom: Vector2 = player.camera.zoom
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	game._unhandled_input(wheel)
	_check(player.camera.zoom != zoom, "%s: the wheel does not zoom" % name)
	game.queue_free()
	await process_frame
	await process_frame


# --- The catalog and the developer start ---------------------------------------------

func _check_catalog(catalog: NelvarLocationCatalog) -> void:
	var ids := {}
	for location in catalog.locations:
		_check(not ids.has(location.id), "Two maps are called %s" % location.id)
		ids[location.id] = true
		_check(ResourceLoader.exists(location.scene), "%s: no scene at %s" % [location.id, location.scene])
		_check(location.reality != null and not location.title.is_empty() and not location.dev_label.is_empty()
			and not location.dev_hint.is_empty(), "%s: reality, title or developer option missing" % location.id)
	for path in _scenes_under("res://locations"):
		_check(catalog.locations.any(func(location: NelvarLocationDef) -> bool: return location.scene == path),
			"%s is not in the catalog" % path)
	var random := catalog.random_starts().map(func(location: NelvarLocationDef) -> StringName: return location.id)
	_check(random == RANDOM_STARTS, "«Играть» picks among %s" % [random])
	_check(catalog.start_location(&"ice_cave").id == &"ice_cave", "The developer start is not where «Играть» opens")
	for dev_start: StringName in [&"", &"no_such_map"]:
		for i in 20:
			_check(RANDOM_STARTS.has(catalog.start_location(dev_start).id),
				"Without a developer start «Играть» opened a map off the random list")


## Every scene under `folder`, its subfolders too: each is a map.
func _scenes_under(folder: String) -> Array[String]:
	var found: Array[String] = []
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".tscn"):
			found.append(folder.path_join(file))
	for sub in DirAccess.get_directories_at(folder):
		found.append_array(_scenes_under(folder.path_join(sub)))
	return found


## One setting, any map of the catalog; the old flags carry over; the developer menu shows
## one option per map and they exclude each other. The player's settings file stays as it was
## (tests/support/nelvar_test.gd: GameSettings writes nothing in a test).
func _check_dev_start(catalog: NelvarLocationCatalog) -> void:
	var settings: Node = root.get_node("GameSettings")
	var path: String = settings.PATH
	var saved := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
	var was: StringName = settings.dev_start
	for location in catalog.locations:
		settings.set_dev_start(location.id)
		_check(settings.dev_start == location.id, "The developer start did not take %s" % location.id)
	var legacy := ConfigFile.new()
	legacy.set_value("dev", "start_in_air", false)
	legacy.set_value("dev", "start_on_ice2", true)
	_check(settings._load_dev_start(legacy) == &"ice_cave", "An old saved start flag did not carry over")
	var gone := ConfigFile.new()
	gone.set_value("dev", "start_on_earth", true)
	_check(settings._load_dev_start(gone).is_empty(), "The flag of a removed map still starts somewhere")
	var panel: Control = load("res://ui/settings/settings_panel.tscn").instantiate()
	root.add_child(panel)
	await process_frame
	var page: Node = panel.get_node("%DevPage")
	var checks := page.get_children().filter(func(child: Node) -> bool: return child is CheckButton)
	_check(checks.size() == catalog.locations.size(), "The developer menu has %d start options" % checks.size())
	var crater: CheckButton = page.get_node_or_null("Start_fire_crater")
	var cave: CheckButton = page.get_node_or_null("Start_ice_cave")
	if crater != null and cave != null:
		cave.button_pressed = true
		crater.button_pressed = true
		_check(settings.dev_start == &"fire_crater" and crater.button_pressed and not cave.button_pressed,
			"The developer start options do not exclude each other")
		_check(crater.get_meta(&"hint") == catalog.find(&"fire_crater").dev_hint, "A start option has no hint")
		crater.button_pressed = false
		_check(settings.dev_start.is_empty(), "Turning the option off did not go back to a random map")
	else:
		_check(false, "The developer menu has no crater or cave start")
	panel.queue_free()
	await process_frame
	settings.dev_start = was
	var now := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
	_check(now == saved, "A test wrote the player's settings file %s" % path)


## «Странник» on the developer page: one row over the Wanderers, tied to dev_wanderer both
## ways; the settings file stays as it was.
func _check_dev_wanderer() -> void:
	var settings: Node = root.get_node("GameSettings")
	var path: String = settings.PATH
	var saved := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
	var was: StringName = settings.dev_wanderer
	_check(was == NelvarWanderers.AIR, "A test does not start as the Air Wanderer")
	settings.set_dev_wanderer(&"no_such_wanderer")
	_check(settings.dev_wanderer == was, "An unknown Wanderer was taken")
	var panel: Control = load("res://ui/settings/settings_panel.tscn").instantiate()
	root.add_child(panel)
	await process_frame
	var row := panel.get_node("%DevPage").get_node_or_null("Wanderer") as NelvarOptionRow
	_check(row != null and row.options.size() == NelvarWanderers.ALL.size(), "The developer menu has no Wanderer row")
	if row != null:
		row._step(1, false)
		_check(settings.dev_wanderer == NelvarWanderers.SOUL_DEVOURER, "The row did not pick the Soul Devourer")
		settings.set_dev_wanderer(NelvarWanderers.AIR)
		_check(row.index == 0, "The row did not follow the setting")
	panel.queue_free()
	await process_frame
	settings.dev_wanderer = was
	var now := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
	_check(now == saved, "A test wrote the player's settings file %s" % path)


# --- Every map -------------------------------------------------------------------------

## A Soul Devourer run: the map's own Air player is gone, the Devourer stands in its place,
## the interface and the spawner know it, it has no Air abilities on the HUD and walks.
func _check_wanderer_swap(location: NelvarLocationDef) -> void:
	var game = (load(location.scene) as PackedScene).instantiate()
	game.visit = NelvarVisit.standalone(game.definition, SEED)
	game.visit.run.wanderer = NelvarWanderers.SOUL_DEVOURER
	root.add_child(game)
	for frame in 3:
		await process_frame
	var name := location.scene.get_file()
	var player := game.player as NelvarPlayer
	_check(player is NelvarSoulDevourer and player.name == &"Player", "%s did not swap in the Soul Devourer" % name)
	_check(get_nodes_in_group(&"player").size() == 1, "%s: %d players" % [name, get_nodes_in_group(&"player").size()])
	if not player is NelvarSoulDevourer:
		game.queue_free()
		await process_frame
		return
	for widget in [^"HUD/DamageVignette", ^"HUD/HealthBar", ^"HUD/AbilityBar", ^"HUD/SoulBar", ^"HUD/LevelLine", ^"MutationHud"]:
		_check(game.ui.get_node(widget).get(&"player") == player, "%s: %s is not bound to the Devourer" % [name, widget])
	_check((game.ui.get_node(^"HUD/AbilityBar") as CanvasItem).visible and player.abilities() == [&"swipe", &"brand", &"dash", &"exodus"], "%s: Devourer ability bar" % name)
	_check((game.ui.get_node(^"HUD/SoulBar") as CanvasItem).visible, "%s: Devourer soul bar hidden" % name)
	if game.enemy_spawner != null:
		_check(game.enemy_spawner.player == player, "%s: the spawner hunts someone else" % name)
	_check((player.get_node(^"Mutations") as NelvarMutationDirector).player_version == NelvarMutation.Version.FIRE,
		"%s: the Devourer's version is not Fire" % name)
	_check(is_equal_approx(player.get_max_health(), 120.0), "%s: the Devourer has %s HP" % [name, player.get_max_health()])
	# It turns to the cursor through its views instead of mirroring.
	var body := player.body_visual as NelvarSoulDevourerBody
	# Idle, flight, death and every attack (a hit taken too), each in all its views.
	var frames := body.sprite.sprite_frames
	var bases: Array = NelvarSoulDevourerBody.BASES + NelvarSoulDevourerBody.ATTACK_PRIORITY.keys()
	var missing := bases.filter(func(base: StringName) -> bool:
		return range(NelvarSoulDevourerBody.VIEWS).any(func(v: int) -> bool:
			return not frames.has_animation(StringName("%s_%d" % [base, v]))))
	_check(missing.is_empty() and frames.get_animation_names().size() == bases.size() * NelvarSoulDevourerBody.VIEWS,
		"%s: the Devourer lacks views of %s (%d animations)" % [name, missing, frames.get_animation_names().size()])
	for aim: Vector2 in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		body.animate(Vector2.ZERO, aim, false, false)
		var expected := StringName("idle_%d" % NelvarSoulDevourerBody.view_for(aim))
		_check(body.sprite.animation == expected and body.scale.x > 0.0,
			"%s: looking %s the Devourer plays %s" % [name, aim, body.sprite.animation])
	_check(NelvarSoulDevourerBody.view_for(Vector2.DOWN) == 6 and NelvarSoulDevourerBody.view_for(Vector2.UP) == 18
		and NelvarSoulDevourerBody.view_for(Vector2(1, 0.5).normalized()) == 3,
		"The Devourer's views do not follow the screen")
	var from := player.global_position
	Input.action_press(&"move_right")
	for frame in 10:
		await physics_frame
	Input.action_release(&"move_right")
	_check(player.global_position.x > from.x + 5.0, "%s: the Devourer does not walk" % name)
	game.queue_free()
	await process_frame
	await process_frame


func _extends(script: Script, path: String) -> bool:
	while script != null:
		if script.resource_path == path:
			return true
		script = script.get_base_script()
	return false
