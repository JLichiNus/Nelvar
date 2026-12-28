extends "res://tests/support/nelvar_test.gd"
## The locations: the catalog (locations/) knows every map and «Играть» starts where it
## should; the developer start is one setting (old saved flags carry over) shown as one
## option per map. Every map builds on the shared frame (NelvarLocation) and gets the
## shared interface (ui/location_ui/location_ui.tscn) bound to its own player — health,
## abilities, level, the damage vignette, the mutations, the pause menu and the cursor of
## its reality, the info panel's title with the seed; F3 and the wheel are handled. A run of
## another Wanderer (the Soul Devourer) swaps it in for the map's own player, and the main
## menu's «Играть» opens the Wanderer choice.
## Run: godot --headless --path . --script tests/test_locations.gd

## Maps without a debug view on F3.
const NO_DEBUG: Array[StringName] = [&"void"]
## The maps «Играть» picks among.
const RANDOM_STARTS: Array[StringName] = [&"air_islands", &"fire_crater", &"ice_cave", &"earth_thicket"]
const SEED := 20261128
const MENU_SCENE := "res://ui/main_menu/main_menu.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var catalog := NelvarLocations.catalog()
	_check_catalog(catalog)
	await _check_wanderer_choice()
	for location in catalog.locations:
		await _check_location(location)
		await _check_wanderer_swap(location)
	_finish("%d location checks; the catalog, the chosen start, the Wanderer choice and %d maps on the shared frame and interface." % [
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
	for sea: NelvarCloudSea in game.find_children("*", "NelvarCloudSea", true, false):
		_check(location.backdrops.has(sea.shader), "%s: the shader of %s is not among the catalog entry's backdrops" % [name, sea.name])
	if game.enemy_spawner != null:
		_check(game.enemy_spawner.threat == 1, "%s: the first visit is threat step %d, not 1" % [name, game.enemy_spawner.threat])
	var player: NelvarPlayer = game.player
	var ui = game.ui
	_check(player != null and ui != null, "%s has no player or no interface" % name)
	if player == null or ui == null:
		game.queue_free()
		await process_frame
		return
	for widget in [^"HUD/DamageVignette", ^"HUD/HealthBar", ^"HUD/AbilityBar", ^"HUD/SoulBar",
			^"HUD/LevelLine", ^"MutationHud"]:
		_check(ui.get_node(widget).get(&"player") == player, "%s: %s is not bound to the player" % [name, widget])
	_check((ui.get_node(^"HUD/AbilityBar") as Control).visible and player.abilities().size() == 4, "%s: Air ability bar" % name)
	_check(not (ui.get_node(^"HUD/SoulBar") as Control).visible, "%s: Air soul bar visible" % name)
	_check_air_body(name, player)
	# The Rejection and its meter on the elemental maps, neither in the Void.
	var bar: Node = ui.get_node_or_null(^"HUD/IntoleranceBar")
	if location.rejection:
		_check(game.rejection != null and bar != null and bar.get(&"rejection") == game.rejection,
			"%s: no Rejection or no meter bound to it" % name)
		# The bottom right column: the adaptation meter over the intolerance meter.
		var adaptation := ui.get_node(^"MutationHud/Adaptation") as Control
		if bar != null:
			_check(adaptation.get_global_rect().end.y <= (bar as Control).get_global_rect().position.y,
				"%s: the adaptation meter overlaps the intolerance meter" % name)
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
	_check(ui.controls_label.text.contains("ЛКМ — снаряд ветра") and ui.controls_label.text.contains("Shift — полёт"),
		"%s: the panel does not show Air's abilities: «%s»" % [name, ui.controls_label.text])
	if location.id == &"air_islands":
		# A hit leaves a chip of the health lost on the bar; it catches up a moment later.
		# Only the test's own hits: a Runner reaches the standing player within these seconds.
		player.god_mode = true
		var health: NelvarHealthBar = ui.get_node(^"HUD/HealthBar")
		var maximum: float = player.get_max_health()
		player.health_changed.emit(maximum * 0.5, maximum)
		_check(health._chip > 0.9, "%s: no chip of the health lost on the HP bar" % name)
		await create_timer(NelvarHealthBar.CHIP_DELAY + NelvarHealthBar.CHIP_TIME + 0.2).timeout
		_check(is_equal_approx(health._chip, 0.5), "%s: the HP bar's chip did not catch up (%s)" % [name, health._chip])
		player.health_changed.emit(maximum * 0.5, maximum * 2.0)
		_check(is_equal_approx(health._chip, 0.25), "%s: a new maximum left a chip on the HP bar" % name)
		# Hits in a row do not hold the chip longer than the first one did.
		player.health_changed.emit(maximum * 0.4, maximum * 2.0)
		await create_timer(0.25).timeout
		player.health_changed.emit(maximum * 0.2, maximum * 2.0)
		await create_timer(NelvarHealthBar.CHIP_DELAY - 0.25 + NelvarHealthBar.CHIP_TIME + 0.15).timeout
		_check(is_equal_approx(health._chip, 0.1), "%s: hits in a row held the HP bar's chip (%s)" % [name, health._chip])
		# A maximum with a fraction (a mutation's percents): full health is not above it.
		player.health_changed.emit(49.3, 49.3)
		_check(health._label.text == "49 / 49", "%s: full health reads «%s»" % [name, health._label.text])
		player.god_mode = false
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


# --- The catalog and the chosen start -------------------------------------------------

func _check_catalog(catalog: NelvarLocationCatalog) -> void:
	var ids := {}
	for location in catalog.locations:
		_check(not ids.has(location.id), "Two maps are called %s" % location.id)
		ids[location.id] = true
		_check(ResourceLoader.exists(location.scene), "%s: no scene at %s" % [location.id, location.scene])
		_check(location.reality != null and not location.title.is_empty(),
			"%s: reality or title missing" % location.id)
	for path in _scenes_under("res://locations"):
		_check(catalog.locations.any(func(location: NelvarLocationDef) -> bool: return location.scene == path),
			"%s is not in the catalog" % path)
	var random := catalog.random_starts().map(func(location: NelvarLocationDef) -> StringName: return location.id)
	_check(random == RANDOM_STARTS, "«Играть» picks among %s" % [random])
	_check(catalog.start_location(&"ice_cave").id == &"ice_cave", "The chosen start is not where «Играть» opens")
	for chosen: StringName in [&"", &"no_such_map"]:
		for i in 20:
			_check(RANDOM_STARTS.has(catalog.start_location(chosen).id),
				"Without a chosen start «Играть» opened a map off the random list")


## Every scene under `folder`, its subfolders too: each is a map.
func _scenes_under(folder: String) -> Array[String]:
	var found: Array[String] = []
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".tscn"):
			found.append(folder.path_join(file))
	for sub in DirAccess.get_directories_at(folder):
		found.append_array(_scenes_under(folder.path_join(sub)))
	return found


## The Wanderer choice: «Играть» grows into it on the Wanderer chosen last; choosing one
## turns the menu into its reality and shows its stats (from its scene) and abilities, an
## ability's description shows as the hint; Esc closes it back to the menu's reality. While
## it is open the console may open there; closing it makes the mode standard again and drops
## the start chosen there. An unknown Wanderer is not taken; the settings file stays as it
## was. «Начать» itself is GameFlow.start_run() (test_flow).
func _check_wanderer_choice() -> void:
	var settings: Node = root.get_node("GameSettings")
	var path: String = settings.PATH
	var saved := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
	var was: StringName = settings.wanderer
	_check(was == NelvarWanderers.AIR, "A test does not start as the Air Wanderer")
	settings.set_wanderer(&"no_such_wanderer")
	_check(settings.wanderer == was, "An unknown Wanderer was taken")
	settings.wanderer = NelvarWanderers.SOUL_DEVOURER
	var menu = (load(MENU_SCENE) as PackedScene).instantiate()
	root.add_child(menu)
	await process_frame
	var panel: NelvarWandererPanel = menu.wanderer_panel
	# Made while the menu is open, not in the press that first shows them; the chosen one first.
	_check(panel._coming.front() == NelvarWanderers.SOUL_DEVOURER, "The Wanderer chosen last is not made first")
	_check(await _until(func() -> bool: return panel._previews.size() == NelvarWanderers.ALL.size()),
		"The menu does not make the Wanderers ahead")
	menu.play_button.pressed.emit()
	_check(await _until(func() -> bool: return menu._play_morph.progress == 1.0), "«Играть» did not open the Wanderer choice")
	await process_frame
	_check(panel.visible and panel.chosen == NelvarWanderers.SOUL_DEVOURER,
		"The choice did not open on the Wanderer chosen last")
	_check(get_root().gui_get_focus_owner() == panel.start_button, "«Начать» is not in focus")
	_check(await _until(func() -> bool: return menu._shown.id == &"fire"), "The menu did not turn into fire for the Soul Devourer")
	# Pointed at, the buttons light up as the menu's do; a slot is not chosen by it.
	var pointed: Button = panel._slots[NelvarWanderers.AIR]
	var dark := pointed.get_theme_stylebox("hover")
	_point_at(pointed)
	_check(pointed.get_theme_stylebox("hover") != dark and panel.chosen == NelvarWanderers.SOUL_DEVOURER,
		"A slot under the cursor does not light up, or is chosen by it")
	_point_at(panel.back_button)
	_check(pointed.get_theme_stylebox("hover") == dark, "A slot stays lit after the cursor left it")
	_check(panel.back_button.has_focus() and panel.start_button.get_theme_stylebox("normal") == dark,
		"«Назад» under the cursor did not take the light from «Начать»")
	_point_at(panel.start_button)
	_check(panel.start_button.has_focus() and panel.start_button.get_theme_stylebox("normal") != dark,
		"«Начать» does not light up under the cursor")
	_check(panel.stats_of(NelvarWanderers.SOUL_DEVOURER) == Vector3(120.0, 10.0, 280.0)
		and panel.stats_of(NelvarWanderers.AIR) == Vector3(100.0, 0.0, 300.0),
		"The stats are not the Wanderers' scenes'")
	var numbers: Array[String] = []
	for value in panel._stat_values:
		numbers.append(value.text)
	_check(numbers == ["120", "10%", "280"], "The Soul Devourer's stats are not shown in numbers: %s" % [numbers])
	var passive: NelvarAbilitySlot = panel._ability_slots[0]
	_check(passive.visible and passive.ability.id == &"souls" and passive.ability.icon != null,
		"The Soul Devourer's souls are not shown as its passive")

	await _check_hints_fit(menu, panel)

	var slot: Button = panel._slots[NelvarWanderers.AIR]
	slot.grab_focus()
	_check(panel.chosen == NelvarWanderers.AIR and slot.button_pressed, "Focusing a slot did not choose its Wanderer")
	_check(await _until(func() -> bool: return menu._shown.id == &"air"), "The menu did not turn into air for the Air Wanderer")
	var ids: Array[StringName] = []
	for ability_slot in panel._ability_slots:
		if ability_slot.visible:
			ids.append(ability_slot.ability.id)
	_check(ids == [&"weightless", &"primary", &"wave", &"flight", &"compression"],
		"The card does not show Air's Невесомость and its four abilities: %s" % [ids])
	await _check_hints_fit(menu, panel)
	var earth: Button = panel._slots[NelvarWanderers.SCULPTOR]
	earth.grab_focus()
	_check(panel.chosen == NelvarWanderers.SCULPTOR, "Focusing the earth slot did not choose the Sculptor")
	_check(await _until(func() -> bool: return menu._shown.id == &"earth"), "The menu did not turn into earth for the Sculptor")
	_check(panel.stats_of(NelvarWanderers.SCULPTOR) == Vector3(160.0, 30.0, 240.0), "The Sculptor's stats are not its scene's")
	ids.clear()
	for ability_slot in panel._ability_slots:
		if ability_slot.visible:
			ids.append(ability_slot.ability.id)
	_check(ids == [&"fault", &"hammer", &"spikes", &"roots", &"palisade"],
		"The card does not show the Sculptor's Разлом and its four abilities: %s" % [ids])
	await _check_hints_fit(menu, panel)
	var ice: Button = panel._slots[NelvarWanderers.FROSTBOUND]
	ice.grab_focus()
	_check(panel.chosen == NelvarWanderers.FROSTBOUND, "Focusing the ice slot did not choose the Frostbound")
	_check(await _until(func() -> bool: return menu._shown.id == &"ice"), "The menu did not turn into ice for the Frostbound")
	_check(panel.stats_of(NelvarWanderers.FROSTBOUND) == Vector3(120.0, 10.0, 270.0), "The Frostbound's stats are not its scene's")
	ids.clear()
	for ability_slot in panel._ability_slots:
		if ability_slot.visible:
			ids.append(ability_slot.ability.id)
	_check(ids == [&"chill", &"slash", &"spin", &"slide", &"tomb"],
		"The card does not show the Frostbound's Стужа and its four abilities: %s" % [ids])
	await _check_hints_fit(menu, panel)
	await _check_card_steady(panel)
	slot.grab_focus()
	await _until(func() -> bool: return menu._shown.id == &"air")
	var empty := 0
	for child in panel.slots.get_children():
		if child is Button and (child as Button).disabled:
			empty += 1
	_check(panel.slots.get_child_count() == 4 and empty == 0, "Not one slot per reality, each with its Wanderer")
	var hints: Array[String] = []
	panel.hint_changed.connect(func(text: String) -> void: hints.append(text))
	panel._ability_slots[2].grab_focus()
	_check(hints.size() > 0 and hints.back().begins_with("Волна ветра."), "A focused ability shows no hint")
	_check(settings.wanderer == NelvarWanderers.AIR, "The Wanderer looked at is not remembered")

	# The console opens here; what is chosen in it lasts until the menu.
	var console: Node = root.get_node("DevConsole")
	var mode: Node = root.get_node("GameMode")
	var flow: Node = root.get_node("GameFlow")
	_check(console.can_open(), "The console cannot open on the Wanderer choice")
	mode.set_modified()
	flow.chosen_seed = 77
	flow.chosen_start = &"void"

	var escape := InputEventAction.new()
	escape.action = &"ui_cancel"
	escape.pressed = true
	Input.parse_input_event(escape)
	_check(await _until(func() -> bool: return menu._morph == null), "Esc did not close the Wanderer choice")
	_check(not panel.visible and get_root().gui_get_focus_owner() == menu.play_button, "Closing did not go back to «Играть»")
	_check(not mode.modified and flow.chosen_seed == -1 and flow.chosen_start.is_empty(),
		"Back in the menu the run's mode, seed or start stayed")
	_check(not console.can_open(), "The console opens on the main menu itself")
	menu.play_button.pressed.emit()
	_check(await _until(func() -> bool: return menu._play_morph.progress == 1.0), "«Играть» did not open the Wanderer choice again")
	_check(panel.chosen == NelvarWanderers.AIR, "Reopened, the choice forgot the Wanderer looked at before «Назад»")
	Input.parse_input_event(escape)
	_check(await _until(func() -> bool: return menu._morph == null), "Esc did not close the reopened Wanderer choice")
	menu.queue_free()
	await process_frame
	settings.wanderer = was
	var now := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
	_check(now == saved, "A test wrote the player's settings file %s" % path)


func _until(condition: Callable, limit := 5.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(limit * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await process_frame
	return true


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
	for widget in [^"HUD/DamageVignette", ^"HUD/HealthBar", ^"HUD/AbilityBar", ^"HUD/SoulBar",
			^"HUD/LevelLine", ^"MutationHud"]:
		_check(game.ui.get_node(widget).get(&"player") == player, "%s: %s is not bound to the Devourer" % [name, widget])
	_check((game.ui.get_node(^"HUD/AbilityBar") as CanvasItem).visible and player.abilities() == [&"swipe", &"brand", &"dash", &"exodus"], "%s: Devourer ability bar" % name)
	_check((game.ui.get_node(^"HUD/SoulBar") as CanvasItem).visible, "%s: Devourer soul bar hidden" % name)
	# The bottom left column, bottom up: HP, souls, level.
	var hp_rect := (game.ui.get_node(^"HUD/HealthBar") as Control).get_global_rect()
	var souls_rect := (game.ui.get_node(^"HUD/SoulBar") as Control).get_global_rect()
	var level_rect := (game.ui.get_node(^"HUD/LevelLine") as Control).get_global_rect()
	_check(souls_rect.end.y < hp_rect.position.y and level_rect.end.y <= souls_rect.position.y
		and is_equal_approx(souls_rect.size.x, hp_rect.size.x),
		"%s: the souls are not between the HP bar and the level line, as wide as HP" % name)
	# The info panel's keys are the Devourer's, and no note meant for Air's flight.
	var controls: String = game.ui.controls_label.text
	_check(controls.contains("ЛКМ — взмах пламени") and controls.contains("Shift — рывок сквозь пепел")
		and not controls.contains("снаряд") and not controls.contains("Полёт"),
		"%s: the panel's keys are not the Devourer's: «%s»" % [name, controls])
	_check(NelvarInputLabels.ability_key(0) == "ЛКМ" and NelvarInputLabels.ability_key(2) == "Shift"
		and NelvarInputLabels.ability_key(3) == "R", "The ability bar's keys are not the InputMap's")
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


## The mouse moves onto the middle of `control`.
func _point_at(control: Control) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = control.get_global_rect().get_center()
	motion.global_position = motion.position
	root.push_input(motion, true)


## Every Wanderer's style of play fits the lines kept for it and is as tall: the card
## does not jump from one Wanderer to another.
func _check_card_steady(panel: NelvarWandererPanel) -> void:
	var heights := {}
	for id in NelvarWanderers.ALL:
		panel.choose(id)
		await process_frame
		await process_frame
		_check(panel.style_label.get_line_count() <= NelvarWandererPanel.STYLE_LINES,
			"%s's style takes %d lines, more than the card keeps" % [id, panel.style_label.get_line_count()])
		heights[id] = panel.style_label.size.y
	_check(heights.values().all(func(h: float) -> bool: return is_equal_approx(h, heights.values()[0])),
		"The style of play is not as tall for every Wanderer: %s" % [heights])


## Every passive's and ability's hint on the card stays in its frame at the full font,
## and the frame on screen above the panel (it grew down over it before).
func _check_hints_fit(menu: Node, panel: NelvarWandererPanel) -> void:
	var box: NelvarHintBox = menu._play_morph.hint_box
	var screen: Rect2 = menu.get_viewport().get_visible_rect()
	for slot: NelvarAbilitySlot in panel._ability_slots:
		if not slot.visible:
			continue
		panel._set_hovered_ability(slot)
		await process_frame
		await process_frame
		var frame := box.get_global_rect()
		_check(is_equal_approx(frame.size.y, box.frame_height()),
			"The hint of %s grew its frame to %s" % [slot.ability.id, frame.size.y])
		_check(screen.encloses(frame) and frame.end.y <= menu._panel_rect().position.y,
			"The hint of %s is not on screen above the panel: %s" % [slot.ability.id, frame])
		_check(box._label.get_theme_font_size(&"font_size") == NelvarHintBox.FONT_SIZE,
			"The hint of %s is too long for its frame" % slot.ability.id)
	panel._set_hovered_ability(null)


## Air's body turns to the cursor through its views on both layers; its vortex trails
## against the way it moves relative to the facing; an attack plays on the torso alone
## and in the view it faces.
func _check_air_body(name: String, player: NelvarPlayer) -> void:
	var body := player.body_visual as NelvarPlayerBody
	_check(body != null, "%s: Air has no vortex body" % name)
	if body == null:
		return
	var layers := {
		body.vortex_sprite: ["idle", "move_f", "move_b", "move_l", "move_r", "fly_f", "fly_b", "fly_l", "fly_r"],
		body.torso_sprite: ["idle", "move", "fly", "attack_primary_r", "attack_primary_l", "attack_wave",
			"attack_compression"],
	}
	for sprite: AnimatedSprite2D in layers:
		var bases: Array = layers[sprite]
		var missing := bases.filter(func(base: String) -> bool:
			return range(NelvarWandererBody.VIEWS).any(func(v: int) -> bool:
				return not sprite.sprite_frames.has_animation(StringName("%s_%d" % [base, v]))))
		_check(missing.is_empty() and sprite.sprite_frames.get_animation_names().size() == bases.size() * NelvarWandererBody.VIEWS,
			"%s: Air's %s lacks views of %s" % [name, sprite.name, missing])
	for aim: Vector2 in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		body.animate(Vector2.ZERO, aim, false, false)
		var view := NelvarWandererBody.view_for(aim)
		_check(body.vortex_sprite.animation == StringName("idle_%d" % view)
			and body.torso_sprite.animation == StringName("idle_%d" % view) and body.scale.x > 0.0,
			"%s: looking %s Air plays %s / %s" % [name, aim, body.vortex_sprite.animation, body.torso_sprite.animation])
	# Looking right: walking right is forward, left is back, down the screen is to its right.
	var ways := {Vector2.RIGHT: "move_f", Vector2.LEFT: "move_b", Vector2.DOWN: "move_r", Vector2.UP: "move_l"}
	for direction: Vector2 in ways:
		body.animate(direction, Vector2.RIGHT, false, false)
		_check(body.vortex_sprite.animation == StringName("%s_0" % ways[direction]),
			"%s: moving %s while looking right Air's vortex plays %s" % [name, direction, body.vortex_sprite.animation])
	_check(body.torso_sprite.animation == &"idle_0", "%s: stepping aside Air's torso leans forward" % name)
	body.animate(Vector2.RIGHT, Vector2.RIGHT, true, false)
	_check(body.vortex_sprite.animation == &"fly_f_0" and body.torso_sprite.animation == &"fly_0",
		"%s: flying Air plays %s / %s" % [name, body.vortex_sprite.animation, body.torso_sprite.animation])
	body.animate(Vector2.LEFT, Vector2.DOWN, false, false)
	body.play_attack(&"attack_wave")
	body.animate(Vector2.LEFT, Vector2.DOWN, false, false)
	_check(body.torso_sprite.animation == &"attack_wave_6" and body.vortex_sprite.animation == &"move_r_6",
		"%s: Air's wave while stepping plays %s / %s" % [name, body.torso_sprite.animation, body.vortex_sprite.animation])
	# The wave is stronger than a jab: the jab waits. Then held LMB jabs right, left, right.
	body.play_attack(&"attack_primary")
	_check(body.torso_sprite.animation == &"attack_wave_6", "%s: a jab cut Air's wave short" % name)
	var jabs: Array[StringName] = []
	for i in 3:
		body._on_torso_animation_finished()
		body.torso_sprite.play(&"idle_6")
		body.play_attack(&"attack_primary")
		jabs.append(body.torso_sprite.animation)
	_check(jabs == [&"attack_primary_r_6", &"attack_primary_l_6", &"attack_primary_r_6"],
		"%s: Air's jabs go %s" % [name, jabs])

