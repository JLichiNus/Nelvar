extends "res://tests/support/nelvar_test.gd"
## Mutations: every one gains and costs, the meter ripens them, the player's
## own wait and get seized, the other versions pick by their element, and the
## stats really change the player and the HUD.
## Run: godot --headless --path . --script tests/test_mutations.gd

const PLAYER_SCENE := preload("res://player/player.tscn")
const DEVOURER_SCENE := preload("res://player/soul_devourer/soul_devourer.tscn")
const SCULPTOR_SCENE := preload("res://player/sculptor/sculptor.tscn")
const FROSTBOUND_SCENE := preload("res://player/frostbound/frostbound.tscn")
const HUD_SCENE := preload("res://ui/mutations/mutation_hud.tscn")
const HOPPER_SCENE := preload("res://enemies/hopper/hopper.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_catalog()
	_check_stats()
	await _check_wanderers()
	await _check_director()
	await _check_player_stats()
	await _check_hud()
	await _check_run()
	await _check_colorless()
	await _check_blood_price()
	await _check_forsaken()
	_finish("%d mutation checks; catalog, cards per Wanderer, meter, choice, interception, versions, stats, HUD, run, colorless, blood price, forsaken." % _checks)


# VISION §3: no mutation is a pure gain or a pure loss, at any stage.
func _check_catalog() -> void:
	var ids := {}
	var mutations := NelvarMutationCatalog.all()
	_check(mutations.size() >= 15, "Too few mutations")
	var layers := {}
	for mutation in mutations:
		_check(not ids.has(mutation.id), "Duplicate mutation id %s" % mutation.id)
		ids[mutation.id] = true
		layers[mutation.layer] = true
		_check(not mutation.summary.is_empty() and mutation.summary.length() <= 60,
			"%s: summary missing or too long" % mutation.id)
		for stage in range(1, mutation.max_stage + 1):
			var text := mutation.describe(stage)
			_check(not text["gains"].is_empty(), "%s %d has no gain" % [mutation.id, stage])
			_check(not text["costs"].is_empty(), "%s %d has no cost" % [mutation.id, stage])
			for line: String in text["gains"] + text["costs"]:
				_check(line.length() <= 48, "%s: description line too long: %s" % [mutation.id, line])
		for modifier in mutation.modifiers:
			_check(NelvarStats.INFO.has(modifier["stat"]), "%s: unknown stat %s" % [mutation.id, modifier["stat"]])
		# Its tile shows a picture: the ability's icon with a badge, or its own.
		var tile := NelvarMutationIcon.new()
		tile.setup(mutation, 1, [0])
		_check(tile.has_picture(), "%s: its tile has no picture" % mutation.id)
		tile.free()
	_check(layers.size() == NelvarMutation.Layer.size(), "Not every layer has mutations")
	# The same card must not be the best for every version: each version has
	# at least one mutation it likes most.
	var favored := {}
	for mutation in mutations:
		favored[mutation.favored_version()] = true
	_check(favored.size() == NelvarMutation.Version.size(), "Some version favours nothing")


# Every card does something to the Wanderer it comes to: Air never gets the Soul
# Devourer's souls, the Devourer never gets Air's flight, only the Sculptor and the
# Frostbound get their own abilities (GDD §3.5).
func _check_wanderers() -> void:
	var air := await _spawn_player()
	var devourer: NelvarPlayer = DEVOURER_SCENE.instantiate()
	root.add_child(devourer)
	var sculptor: NelvarPlayer = SCULPTOR_SCENE.instantiate()
	root.add_child(sculptor)
	var frostbound: NelvarPlayer = FROSTBOUND_SCENE.instantiate()
	root.add_child(frostbound)
	await process_frame
	var kits := {}
	for stat: StringName in NelvarPlayer.COMMON_STATS + air.kit_stats() + devourer.kit_stats() + sculptor.kit_stats() \
			+ frostbound.kit_stats():
		_check(NelvarStats.INFO.has(stat), "A Wanderer reads unknown stat %s" % stat)
		kits[stat] = true
	for stat: StringName in NelvarStats.INFO:
		_check(kits.has(stat), "No Wanderer reads stat %s" % stat)
	_check(not air.kit_stats().any(func(stat: StringName) -> bool: return stat in devourer.kit_stats()),
		"Air and the Devourer share a kit stat")
	_check(not sculptor.kit_stats().any(func(stat: StringName) -> bool:
		return stat in devourer.kit_stats() or stat in air.kit_stats()), "The Sculptor shares a kit stat")
	_check(not frostbound.kit_stats().any(func(stat: StringName) -> bool:
		return stat in devourer.kit_stats() or stat in air.kit_stats() or stat in sculptor.kit_stats()),
		"The Frostbound shares a kit stat")
	for player: NelvarPlayer in [air, devourer, sculptor, frostbound]:
		var director: NelvarMutationDirector = player.get_node("Mutations")
		var cards := director.catalog()
		var layers := {}
		for mutation in cards:
			layers[mutation.layer] = layers.get(mutation.layer, 0) + 1
			_check(player.can_mutate(mutation), "%s gets %s that does nothing to it" % [player.name, mutation.id])
		for layer in NelvarMutation.Layer.size():
			_check(layers.get(layer, 0) >= 2, "%s has fewer than 2 cards of layer %d" % [player.name, layer])
		for mutation in NelvarMutationCatalog.all():
			if not player.can_mutate(mutation):
				_check(director.find(mutation.id) == null, "%s can be offered %s" % [player.name, mutation.id])
		# Many ripenings of every owner: nothing outside its cards comes.
		director.set_seed(31)
		director.pending_duration = 0.0
		for i in 20:
			if director.has_pending():
				director.choose(0)
			director.add_adaptation(director.threshold)
		for entry in director.owned():
			_check(player.can_mutate(entry["mutation"]), "%s received %s" % [player.name, entry["mutation"].id])
	for mutation in NelvarMutationCatalog.all():
		_check(air.can_mutate(mutation) or devourer.can_mutate(mutation) or sculptor.can_mutate(mutation)
			or frostbound.can_mutate(mutation), "%s fits no Wanderer" % mutation.id)
	_check(not air.can_mutate(_mutation(&"greed")) and not devourer.can_mutate(_mutation(&"hollow_vortex"))
		and not sculptor.can_mutate(_mutation(&"greed")) and not devourer.can_mutate(_mutation(&"wide_swing"))
		and not frostbound.can_mutate(_mutation(&"wide_swing")) and not sculptor.can_mutate(_mutation(&"brittle_ice")),
		"Kit cards cross between Wanderers")
	air.queue_free()
	devourer.queue_free()
	sculptor.queue_free()
	frostbound.queue_free()
	await process_frame


func _mutation(id: StringName) -> NelvarMutation:
	for mutation in NelvarMutationCatalog.all():
		if mutation.id == id:
			return mutation
	return null


func _check_stats() -> void:
	var stats := NelvarStats.new()
	stats.set_base(&"move_speed", 300.0)
	stats.set_source(&"a", [{"stat": &"move_speed", "percent": 20.0}])
	stats.set_source(&"b", [{"stat": &"move_speed", "percent": -10.0}, {"stat": &"move_speed", "flat": 10.0}])
	_check(is_equal_approx(stats.value(&"move_speed"), 310.0 * 1.1), "Percents and flats combine wrongly")
	stats.set_source(&"a", [{"stat": &"move_speed", "percent": 40.0}])
	_check(is_equal_approx(stats.value(&"move_speed"), 310.0 * 1.3), "Replacing a source stacks it")
	stats.set_source(&"a", [{"stat": &"move_speed", "percent": -500.0}])
	_check(stats.value(&"move_speed") >= 310.0 * NelvarStats.MIN_FACTOR - 0.01, "A stat fell below its floor")
	_check(is_equal_approx(stats.value(&"damage"), 1.0), "Multiplier stats do not start at 1")


func _check_director() -> void:
	var player := await _spawn_player()
	var director: NelvarMutationDirector = player.get_node("Mutations")
	director.set_seed(4242)
	director.spontaneous_chance = 0.0
	director.start_share = 1.0
	director.final_share = 1.0
	director.set_seed(4242)
	_check(director.upcoming_owners().size() == director.queue_length, "Queue is not filled")
	_check(director.upcoming_owners().all(func(o: int) -> bool: return o == director.player_version),
		"A full share still queues other versions")

	# Kills and lost health fill the meter.
	var before := director.adaptation
	player.register_kill()
	_check(director.adaptation > before, "A kill does not feed adaptation")
	before = director.adaptation
	player.take_damage(10.0)
	_check(director.adaptation > before + 10.0, "Lost health does not feed adaptation")

	# A full meter ripens the player's own mutation; it waits and freezes the meter.
	var applied: Array = []
	director.mutation_applied.connect(func(m, s, o, i) -> void: applied.append([m, s, o, i]))
	director.add_adaptation(director.threshold)
	_check(director.has_pending(), "A full meter did not ripen the player's mutation")
	_check(director.pending_offers().size() == director.offer_count, "Wrong number of cards")
	var frozen := director.adaptation
	director.add_adaptation(50.0)
	_check(is_equal_approx(director.adaptation, frozen), "The meter grows while a mutation waits")
	var card := director.pending_offers()[1]
	director.choose(1)
	_check(not director.has_pending(), "Choosing did not resolve the mutation")
	_check(applied.size() == 1 and applied[0][0] == card and applied[0][2] == director.player_version
		and not applied[0][3], "The chosen card was not applied as the player's")
	_check(director.stage_of(card.id) == 1, "Stage not recorded")
	var owned := director.owned()
	_check(owned.size() == 1 and owned[0]["owners"] == [director.player_version],
		"Owner of a stage not recorded")
	_check(player.stats.sources().has(StringName("mutation:%s" % card.id)), "Stats did not get the mutation")

	# Waiting too long: another version seizes it from the same cards. A short
	# wait instead of the real 40 s: the countdown starts from it on ripening.
	director.pending_duration = 0.3
	director.add_adaptation(director.threshold)
	var offers := director.pending_offers()
	await _wait_seconds(director, director.pending_duration + 0.5)
	_check(not director.has_pending(), "The waiting mutation was never seized")
	var seized: Array = applied[-1]
	_check(seized[3] and seized[2] != director.player_version, "Interception not reported as another version's")
	_check(offers.has(seized[0]), "The seizing version did not pick from the player's cards")

	# Another version picks what suits its element.
	director.start_share = 0.0
	director.final_share = 0.0
	director.set_seed(77)
	var fits := 0
	for i in 12:
		var owner: int = director.upcoming_owners()[0]
		director.add_adaptation(director.threshold)
		var last: Array = applied[-1]
		_check(last[2] == owner, "The queued owner is not who applied the mutation")
		var mutation: NelvarMutation = last[0]
		var own_score := mutation.score_for(owner, last[1])
		if own_score > 0.0:
			fits += 1
	_check(fits >= 10, "Other versions take mutations bad for themselves (%d/12 fit)" % fits)
	_check(director.mutation_count == 14, "Mutation count is off")
	player.queue_free()


func _check_player_stats() -> void:
	var player := await _spawn_player()
	var full := player.health
	player.stats.set_source(&"test", [{"stat": &"max_health", "percent": 50.0}])
	_check(is_equal_approx(player.get_max_health(), full * 1.5), "Max health stat not used")
	_check(is_equal_approx(player.health, full * 1.5), "A larger maximum did not add health")
	player.stats.set_source(&"test", [{"stat": &"max_health", "percent": -50.0}])
	_check(is_equal_approx(player.health, full * 0.5), "A smaller maximum did not cut health")

	player.stats.set_source(&"test", [{"stat": &"damage_taken", "percent": -50.0}])
	var health := player.health
	player.take_damage(10.0)
	_check(is_equal_approx(health - player.health, 5.0), "Damage taken stat not used")

	player.stats.set_source(&"test", [{"stat": &"regen", "flat": 5.0}])
	health = player.health
	await _wait_seconds(player, 1.0)
	_check(player.health > health + 3.0, "Regeneration does not heal")

	player.stats.set_source(&"test", [{"stat": &"kill_heal", "flat": 3.0}])
	player.health = 10.0
	player.register_kill()
	_check(is_equal_approx(player.health, 13.0), "Kill heal does not heal")

	player.stats.set_source(&"test", [{"stat": &"damage", "percent": 100.0},
		{"stat": &"wave_damage", "percent": 50.0}])
	var expected := player.base_damage() * player.attacks.wave_damage_percent / 100.0 * 3.0
	_check(is_equal_approx(player.attacks.damage(player.attacks.wave_damage_percent, &"wave_damage"), expected),
		"Damage multipliers do not combine")

	player.stats.set_source(&"test", [{"stat": &"flight_unprotected", "flat": 1.0}])
	player.set("_speed_boost_state", NelvarPlayer.SpeedBoostState.ACTIVE)
	_check(player.is_airborne() and not player.is_flight_protected(), "Hollow vortex keeps flight protection")
	health = player.health
	player.set("_invulnerability_left", 0.0)
	player.take_damage(4.0)
	_check(player.health < health, "An unprotected flight takes no damage")
	player.queue_free()


# The HUD opens the choice on E, pauses, picks with 1/2/3 and unpauses.
func _check_hud() -> void:
	var player := await _spawn_player()
	var hud: NelvarMutationHud = HUD_SCENE.instantiate()
	hud.player = player
	root.add_child(hud)
	await process_frame
	var director: NelvarMutationDirector = player.get_node("Mutations")
	director.start_share = 1.0
	director.final_share = 1.0
	director.spontaneous_chance = 0.0
	director.set_seed(5)
	director.add_adaptation(director.threshold)
	_check(director.has_pending(), "HUD test: nothing ripened")
	var toasts: Node = hud.get_node("Toasts")
	_check(toasts.get_child_count() == 1, "No notice when the mutation ripened")
	_check(player.get_children().any(func(c: Node) -> bool: return c is NelvarMutationBurst),
		"No burst around the player when the mutation ripened")
	var warning: Control = hud.get_node("Warning")
	await process_frame
	_check(warning.call("strength") > 0.0, "The screen edges do not warn of the ripened mutation")
	_press_action(&"mutate")
	await process_frame
	var choice: Control = hud.get_node("Choice")
	_check(choice.visible and paused, "E did not open the paused choice")
	await process_frame
	_check(not warning.visible, "The mutation warning stays over the paused choice")
	_check(choice.call("shown_card") == 0, "The choice opens without the first card's description")
	var cards: Node = choice.get_node("%Cards")
	_check(cards.get_child_count() > 1, "HUD test: the choice offers a single card")
	# A click right after it opens (the fight's attack, landing mid-screen) chooses nothing.
	_click(cards.get_child(0).get_child(0))
	await process_frame
	_check(choice.visible and director.has_pending(), "A click right after the choice opened chose a card")
	if cards.get_child_count() > 1:
		var second: Button = cards.get_child(1).get_child(0)
		second.mouse_entered.emit()
		_check(choice.call("shown_card") == 1, "Pointing at a card does not describe it")
	_press_key(KEY_2)
	await process_frame
	_check(not choice.visible and not paused, "Choosing did not close the panel and unpause")
	_check(director.mutation_count == 1 and not director.has_pending(), "Key 2 did not choose")
	_check(not warning.visible, "The mutation warning stays after the choice")
	# The "ripened" notice gives way to the one about the chosen mutation.
	_check(toasts.get_child_count() == 1, "No notice after the mutation, or the ripened one stays")
	_check(hud.get_node("Flash").visible, "The screen edges do not flare on a mutation")
	# A boss's bar at the top centre: the toasts keep under it while it is up.
	var toast_box := toasts as Control
	var home := toast_box.offset_top
	var boss_bar := Control.new()
	boss_bar.position = Vector2(400.0, 28.0)
	boss_bar.size = Vector2(520.0, 92.0)
	boss_bar.hide()
	hud.add_child(boss_bar)
	hud.follow_boss_bar(boss_bar)
	_check(toast_box.offset_top == home, "The toasts moved for a hidden boss's bar")
	boss_bar.show()
	_check(toast_box.offset_top >= boss_bar.get_global_rect().end.y,
		"The toasts overlap the boss's bar (%s, the bar ends at %s)" % [toast_box.offset_top, boss_bar.get_global_rect().end.y])
	boss_bar.hide()
	_check(toast_box.offset_top == home, "The toasts did not go back once the boss's bar was gone")
	await process_frame
	var strip: Node = hud.get_node("Strip")
	var icons := strip.get_children().filter(func(c: Node) -> bool: return c is NelvarMutationIcon)
	_check(icons.size() == 1, "The received mutation is not shown on top")
	if icons.size() == 1:
		# The hint shows at once on hover and hides when the mouse leaves.
		icons[0].mouse_entered.emit()
		_check(strip.call("hint_visible"), "Hovering a top tile shows no hint at once")
		icons[0].mouse_exited.emit()
		_check(not strip.call("hint_visible"), "The hint stays after the mouse left")
	var inventory := NelvarMutationInventory.new()
	root.add_child(inventory)
	inventory.refresh(director)
	await process_frame
	var grid: Node = inventory.get("_grid")
	_check(grid.get_child_count() == 1, "The inventory does not list the mutation")
	if grid.get_child_count() == 1:
		# Pointing at a tile shows its full description beside it.
		var slot: Button = grid.get_child(0)
		slot.mouse_entered.emit()
		_check(inventory.shown_slot() == slot, "Hovering an inventory tile shows no description")
		slot.mouse_exited.emit()
		_check(inventory.shown_slot() == null, "The description stays after the mouse left")
		slot.grab_focus()
		_check(inventory.shown_slot() == slot, "Focusing an inventory tile shows no description")
	inventory.queue_free()
	# More mutations than the column holds: the last cell says how many more. The column
	# starts low enough for three rows only.
	var screen_height := root.get_visible_rect().size.y
	hud.set_strip_top(screen_height - 162.0 - 3.0 * (NelvarMutationIcon.SIDE + 9.0))
	var room: int = strip.call("capacity")
	_check(room == 6, "Three rows of the column hold %d tiles, not 6" % room)
	var given := 1
	for mutation: NelvarMutation in director.catalog():
		if given > room:
			break
		if director.grant(mutation.id, 1):
			given += 1
	await process_frame
	var tiles := strip.get_children().filter(func(c: Node) -> bool: return c is NelvarMutationIcon)
	var more := strip.get_node_or_null(^"More")
	_check(given > room and more != null and tiles.size() == room - 1,
		"The column does not end in «+N» when full (%d tiles, room for %d, %d owned)" % [tiles.size(), room, given])
	_check((strip as Control).get_global_rect().end.y <= root.get_visible_rect().size.y - 150.0,
		"The column of mutations runs into the bottom row")
	hud.queue_free()
	player.queue_free()
	await process_frame


# The run (NelvarRunState, attached by the map): the next location's player goes on with
# the same health, level and mutations, a waiting choice included; a player nobody
# attached has its own.
func _check_run() -> void:
	var run := NelvarRunState.create(1)
	var first := await _spawn_player(run)
	var director: NelvarMutationDirector = first.get_node("Mutations")
	director.start_share = 1.0
	director.final_share = 1.0
	director.spontaneous_chance = 0.0
	director.set_seed(11)
	director.grant(&"light_body", 1)
	first.take_damage(10.0)
	first.level = 3
	director.add_adaptation(director.threshold)
	var health := first.health
	var max_health := first.get_max_health()
	var offers := director.pending_offers().map(func(m: NelvarMutation) -> StringName: return m.id)
	_check(director.has_pending() and health < max_health, "Run test: nothing ripened or nothing hurt")
	first.queue_free()
	await process_frame

	var second := await _spawn_player(run)
	var next: NelvarMutationDirector = second.get_node("Mutations")
	_check(second.run == run, "The next player did not take the run")
	_check(is_equal_approx(second.health, health) and is_equal_approx(second.get_max_health(), max_health),
		"Health or its maximum did not carry to the next player")
	_check(second.level == 3, "The level did not carry to the next player")
	_check(next.stage_of(&"light_body") == 1 and next.mutation_count == 1,
		"The mutations did not carry to the next player")
	_check(next.has_pending() and next.pending_offers().map(func(m: NelvarMutation) -> StringName: return m.id) == offers,
		"The waiting choice did not carry to the next player")
	next.choose(0)
	_check(next.mutation_count == 2 and not next.has_pending(), "The carried choice could not be taken")
	second.queue_free()
	await process_frame

	var alone := await _spawn_player()
	var other := await _spawn_player()
	_check(alone.run != other.run and alone.level == 1 and alone.health == alone.get_max_health(),
		"Without a run the players share a state or do not start fresh")
	alone.queue_free()
	other.queue_free()
	await process_frame


# Colorless mutations (GDD §3.5): no version ever picks them, only the player's cards and
# spontaneous ripenings bring them.
func _check_colorless() -> void:
	var colorless := NelvarMutationCatalog.all().filter(func(m: NelvarMutation) -> bool: return m.colorless)
	_check(colorless.size() >= 2, "No colorless mutations in the catalog")
	var player := await _spawn_player()
	var director: NelvarMutationDirector = player.get_node("Mutations")
	director.spontaneous_chance = 0.0
	director.start_share = 0.0
	director.final_share = 0.0
	director.set_seed(9)
	for i in 30:
		director.add_adaptation(director.threshold)
	_check(director.mutation_count >= 30, "Other versions stopped taking mutations")
	for entry in director.owned():
		_check(not entry["mutation"].colorless, "Another version took colorless %s" % entry["mutation"].id)
	player.queue_free()
	await process_frame


# Кровавая цена: a cooldown that starts is paid with health at once; without the health
# for it the cooldown runs as usual; held attacks cost nothing.
func _check_blood_price() -> void:
	var player := await _spawn_player()
	var director: NelvarMutationDirector = player.get_node("Mutations")
	_check(director.grant(&"blood_price", 1), "Кровавая цена cannot be granted")
	var price := player.stats.value(&"blood_price")
	_check(price > 0.0, "Кровавая цена sets no price")
	var health := player.health
	player.attacks.set("_wave_cooldown_left", 3.0)
	await process_frame
	await process_frame
	_check(player.ability_cooldown_left(&"wave") == 0.0, "Кровавая цена left the wave on cooldown")
	_check(absf(health - player.health - 3.0 * price) < 0.5, "The wave cost %.2f, not %.2f" % [health - player.health, 3.0 * price])
	health = player.health
	player.attacks.set("_primary_cooldown_left", 0.2)
	await process_frame
	_check(is_equal_approx(player.health, health), "The held shot costs health")
	player.health = 2.0
	player.attacks.set("_compression_cooldown_left", 8.0)
	await process_frame
	await process_frame
	_check(player.ability_cooldown_left(&"compression") > 7.0, "Without health the cooldown did not run as usual")
	_check(is_equal_approx(player.health, 2.0), "An unaffordable price was paid anyway")
	player.queue_free()
	# Another kit: the Sculptor's ridge.
	var sculptor: NelvarPlayer = SCULPTOR_SCENE.instantiate()
	root.add_child(sculptor)
	await process_frame
	(sculptor.get_node("Mutations") as NelvarMutationDirector).grant(&"blood_price", 1)
	health = sculptor.health
	var cooldowns: Dictionary = sculptor.get("kit").get("_cooldowns")
	cooldowns[&"spikes"] = 4.0
	await process_frame
	await process_frame
	_check(sculptor.ability_cooldown_left(&"spikes") == 0.0, "Кровавая цена left the Sculptor's ridge on cooldown")
	_check(absf(health - sculptor.health - 4.0 * price) < 0.5, "The ridge cost the wrong health")
	sculptor.queue_free()
	await process_frame


# Отвергнутое: every ripening is the player's, the two cards passed over go to the
# enemies — living ones and those that appear later; nobody seizes a waiting choice.
func _check_forsaken() -> void:
	var player := await _spawn_player()
	var director: NelvarMutationDirector = player.get_node("Mutations")
	director.start_share = 0.0
	director.final_share = 0.0
	director.set_seed(21)
	_check(not director.upcoming_owners().has(director.player_version), "Test setup: the player is queued")
	var hopper: NelvarEnemy = HOPPER_SCENE.instantiate()
	root.add_child(hopper)
	await process_frame
	var base_health := hopper.max_health
	director.grant(&"forsaken", 1)
	_check(director.forsaking() and is_equal_approx(director.player_share(), 1.0), "Отвергнутое does not take the share")
	_check(director.upcoming_owners().all(func(o: int) -> bool: return o == director.player_version),
		"Отвергнутое left other versions queued")
	_check(director.enemy_factors().values().all(func(f: float) -> bool: return is_equal_approx(f, 1.0)),
		"The enemies changed before any card was passed over")
	director.add_adaptation(director.threshold)
	_check(director.has_pending(), "Отвергнутое: the ripening is not the player's")
	var offers := director.pending_offers()
	_check(not offers.any(func(m: NelvarMutation) -> bool: return m.id == &"forsaken"), "Отвергнутое offered again")
	director.choose(0)
	var given: Dictionary = director.state.enemy_cards
	_check(given.size() == 2 and given.has(offers[1].id) and given.has(offers[2].id) and not given.has(offers[0].id),
		"The cards passed over did not go to the enemies")
	var cards := {offers[1]: 1, offers[2]: 1}
	var factors := director.enemy_factors()
	_check(factors == NelvarEnemyMutations.factors(cards), "Enemy factors do not follow the cards")
	_check(is_equal_approx(hopper.max_health, base_health * factors[&"health"])
		and is_equal_approx(hopper.pace, factors[&"speed"]) and is_equal_approx(hopper.damage_scale, factors[&"damage"]),
		"A living enemy did not take the cards")
	var later: NelvarEnemy = HOPPER_SCENE.instantiate()
	root.add_child(later)
	await process_frame
	_check(is_equal_approx(later.max_health, hopper.max_health) and is_equal_approx(later.health, later.max_health),
		"A new enemy did not take the cards")
	# Both sides land on the enemies: Ярость makes them hit harder and endure less.
	var fury := NelvarEnemyMutations.factors({_mutation(&"fury"): 1})
	_check(fury[&"damage"] > 1.0 and fury[&"health"] < 1.0, "Ярость does not land on both sides")
	_check(NelvarEnemyMutations.factors({_mutation(&"fury"): 50})[&"damage"] <= NelvarEnemyMutations.MAX_FACTOR,
		"Enemy factors are not limited")
	# Waiting: nobody seizes it — a random card is the player's, the rest go away.
	director.pending_duration = 0.2
	var applied: Array = []
	director.mutation_applied.connect(func(m, s, o, i) -> void: applied.append([m, s, o, i]))
	director.add_adaptation(director.threshold)
	await _wait_seconds(director, 0.5)
	_check(not director.has_pending() and applied.size() == 1 and applied[0][2] == director.player_version
		and not applied[0][3], "Под Отвергнутым the waiting card was seized by another version")
	var total := 0
	for id: StringName in given:
		total += int(given[id])
	_check(total == 4, "The cards left after waiting did not go to the enemies (%d)" % total)
	hopper.queue_free()
	later.queue_free()
	player.queue_free()
	await process_frame


func _spawn_player(run: NelvarRunState = null) -> NelvarPlayer:
	var player: NelvarPlayer = PLAYER_SCENE.instantiate()
	if run != null:
		player.attach(run)
	root.add_child(player)
	await process_frame
	return player


func _wait_seconds(node: Node, seconds: float) -> void:
	var timer := node.get_tree().create_timer(seconds)
	await timer.timeout


func _press_action(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)


## A left click, pressed and let go, in the middle of `target`.
func _click(target: Control) -> void:
	# Events come in window pixels: the stretched UI is scaled to the (headless) window.
	var at := root.get_final_transform() * target.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	Input.parse_input_event(motion)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		event.position = at
		event.global_position = at
		Input.parse_input_event(event)
	Input.flush_buffered_events()


func _press_key(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	root.push_input(event)
