extends "res://tests/support/nelvar_test.gd"
## Линька (GDD §3.6): one stage comes off (II → I, I → gone, both sides), the count of
## mutations stays, Отвергнутое stays; standing in the circle opens the paused choice, a tile
## taken costs exactly half the maximum health and gives no adaptation; at half health or
## less, or a second time, nothing opens; Esc pays nothing. Each of the four maps (forest,
## islands, volcano, cave) puts one far from the start and the lair, reached on foot, with
## nothing solid in its circle; on about one map in six (shed_chance).
## Run: godot --headless --path . --script tests/test_shed.gd -- --seeds=3

const PLAYER_SCENE := preload("res://player/player.tscn")
const HUD_SCENE := preload("res://ui/mutations/mutation_hud.tscn")
## Physics frames that outlast the hold (NelvarShed.HOLD_TIME) at 60 a second.
const HOLD_FRAMES := 75


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _check_director()
	await _check_circle()
	var seeds := maxi(1, arg_int("seeds", 3))
	_check_thicket(seeds)
	_check_islands(seeds)
	_check_crater(seeds)
	_check_cave(seeds)
	_check_chance()
	_finish("%d checks; Линька sheds one stage, costs half the health, opens once, and every map places it" % _checks)


func _check_director() -> void:
	var player: NelvarPlayer = PLAYER_SCENE.instantiate()
	root.add_child(player)
	await process_frame
	var director: NelvarMutationDirector = player.get_node("Mutations")
	var id := &"stone_skin"
	director.grant(id, 2)
	var count := director.mutation_count
	var mutation := director.find(id)
	var stage := director.shed(id)
	_check(stage == 1 and director.stage_of(id) == 1 and director.owned()[0]["owners"].size() == 1
		and is_equal_approx(player.stats.value(&"damage_taken"), _value_at(mutation, 1, &"damage_taken")),
		"Stage II did not become stage I: %d, owners %s" % [stage, director.owned()[0]["owners"]])
	stage = director.shed(id)
	_check(stage == 0 and director.stage_of(id) == 0 and director.owned().is_empty()
		and not director.can_shed(id) and director.shed(id) == -1,
		"Stage I did not take the mutation away whole")
	_check(director.mutation_count == count, "Линька changed the count of mutations: %d, was %d" % [director.mutation_count, count])
	_check(director.grant(&"forsaken", 1), "Отвергнутое cannot be granted")
	_check(not director.can_shed(&"forsaken") and director.shed(&"forsaken") == -1, "Отвергнутое can be shed")
	player.queue_free()
	await process_frame


## The value `stat` would have with only `mutation` at `stage` on a bare body.
func _value_at(mutation: NelvarMutation, stage: int, stat: StringName) -> float:
	var stats := NelvarStats.new()
	stats.set_source(&"probe", mutation.modifiers_at(stage))
	return stats.value(stat)


func _check_circle() -> void:
	var player: NelvarPlayer = PLAYER_SCENE.instantiate()
	root.add_child(player)
	var hud: NelvarMutationHud = HUD_SCENE.instantiate()
	hud.player = player
	root.add_child(hud)
	await process_frame
	var director: NelvarMutationDirector = player.get_node("Mutations")
	director.per_second = 0.0
	director.grant(&"fury", 2)

	# Esc: nothing paid, and standing on does not open it again.
	var shed := _put_shed(player)
	await _frames(HOLD_FRAMES)
	_check(hud.shedding() and paused, "Standing in the circle did not open the paused choice")
	var tile := hud.find_child("Change", true, false) as Label
	_check(tile != null and tile.text == "II → I" and tile.get_theme_font("font").has_char("→".unicode_at(0)),
		"The tile does not say II → I in the pixel font")
	var health := player.health
	_press_key(KEY_ESCAPE)
	await process_frame
	await _frames(HOLD_FRAMES)
	_check(not hud.shedding() and not paused and player.health == health and not shed.spent
		and director.stage_of(&"fury") == 2, "Esc closed the choice with something paid or opened it again")

	# Out and in: it opens; the first tile taken.
	player.global_position = shed.global_position + Vector2(200.0, 0.0)
	await _frames(3)
	player.global_position = shed.global_position
	await _frames(HOLD_FRAMES)
	var adaptation := director.adaptation
	var maximum := player.get_max_health()
	health = player.health
	_press_key(KEY_1)
	await process_frame
	_check(not hud.shedding() and not paused and shed.spent and director.stage_of(&"fury") == 1,
		"Taking a tile did not shed a stage and close the choice")
	_check(is_equal_approx(health - player.health, maximum * 0.5) and director.adaptation == adaptation,
		"Линька cost %.1f of %.1f and gave %.2f adaptation" % [health - player.health, maximum, director.adaptation - adaptation])

	# Once: spent, it never opens again.
	player.health = player.get_max_health()
	player.global_position = shed.global_position + Vector2(200.0, 0.0)
	await _frames(3)
	player.global_position = shed.global_position
	await _frames(HOLD_FRAMES)
	_check(not hud.shedding(), "A spent Линька opened again")
	shed.queue_free()

	# At half health or less it stays shut.
	shed = _put_shed(player)
	player.health = player.get_max_health() * 0.5
	await _frames(HOLD_FRAMES)
	_check(not hud.shedding() and shed.state(player) == NelvarShed.State.WEAK,
		"Линька opened at half health")
	shed.queue_free()
	hud.queue_free()
	player.queue_free()
	await process_frame


func _put_shed(player: NelvarPlayer) -> NelvarShed:
	var shed := NelvarShed.new()
	root.add_child(shed)
	shed.global_position = player.global_position
	return shed


func _check_thicket(count: int) -> void:
	var config := NelvarThicketConfig.new()
	config.shed_chance = 1.0
	var generator := NelvarThicketGenerator.new()
	var placed := 0
	var wrong: Array[String] = []
	for index in count:
		var data := generator.generate(config, 20261127 + index * 7919)
		if data == null or data.shed == null:
			continue
		placed += 1
		var shed := data.shed
		var lair := data.beetle_lair
		var near := shed.spot.distance_to(data.spawn_position) < config.shed_start_distance * 0.5 \
			or lair != null and shed.spot.distance_to(lair.spots[0]) < config.shed_lair_distance * 0.5
		if near or data.is_blocked(shed.spot, shed.radius) or data.water_at(shed.spot, 0.0) \
				or data.giants[shed.giant].edge_distance(shed.bark) > data.giants[shed.giant].radius * 0.17:
			wrong.append("%d" % data.world_seed)
	_check(placed == count, "The forest has no Линька on %d of %d seeds" % [count - placed, count])
	_check(wrong.is_empty(), "Линька misplaced on seeds %s" % ", ".join(wrong))


## The islands put one far from the start and the Sky Jelly's clearing, on firm ground, with
## no rock nor trunk in its circle and no crown over it.
func _check_islands(count: int) -> void:
	var config: NelvarWorldConfig = load("res://locations/air/islands/world_config.tres")
	var forest_config: NelvarForestConfig = load("res://locations/air/islands/forest_config.tres")
	var prop_config: NelvarPropConfig = load("res://locations/air/islands/prop_config.tres")
	var placed := 0
	var wrong: Array[String] = []
	for index in count:
		var world := NelvarWorldGenerator.new().generate(config, 20261127 + index * 7919)
		if world == null:
			continue
		var forest := NelvarForestGenerator.new().generate(world, forest_config)
		var props := NelvarPropGenerator.new().generate(world, forest, forest_config, prop_config)
		NelvarPropGenerator.place_shed(world, forest, props, 1.0)
		var shed := world.shed
		if shed == null:
			continue
		placed += 1
		var lair := world.jelly_lair
		var near := shed.spot.distance_to(world.spawn_position) < NelvarPropGenerator.SHED_START * 0.5 \
			or lair != null and shed.spot.distance_to(lair.clearing) < maxf(NelvarPropGenerator.SHED_LAIR * 0.5, lair.radius + shed.radius)
		var blocked := not world.is_firm(shed.spot, shed.radius) or world.island_at(shed.skin) != shed.island_id \
			or not forest.has_clearance(shed.spot, shed.radius) or not props.has_clearance(shed.spot, shed.radius)
		if near or blocked:
			wrong.append("%d" % world.world_seed)
	_check(placed == count, "The islands have no Линька on %d of %d seeds" % [count - placed, count])
	_check(wrong.is_empty(), "Линька misplaced on the islands, seeds %s" % ", ".join(wrong))


## The volcano puts Линька on the rim or on a broad floe: far from the start and the giant, on
## rock (or the floe) well away from the lava and the edge, out of the lair, nothing solid in its
## circle nor on the husk.
func _check_crater(count: int) -> void:
	var config := NelvarCraterConfig.new()
	config.shed_chance = 1.0
	var generator := NelvarCraterGenerator.new()
	var placed := 0
	var wrong: Array[String] = []
	for index in count:
		var data := generator.generate(config, 20261127 + index * 7919)
		if data == null or data.shed == null:
			continue
		placed += 1
		var shed := data.shed
		var lair := data.giant_lair
		var near := shed.spot.distance_to(data.spawn_position) < config.shed_start_distance * 0.5 \
			or lair != null and (shed.spot.distance_to(lair.rest) < config.shed_lair_distance * 0.5 or lair.covers(shed.spot, shed.radius))
		var floe := shed.floe
		var ground := data.is_open_ground(shed.spot, shed.radius) and data.is_open_ground(shed.husk, 20.0) if floe == null \
			else floe.broad and not floe.sinks() and data.land_at(shed.husk, floe) >= 20.0
		if near or not ground or data.land_at(shed.spot, floe) < shed.radius + 100.0 or data.hits_solid(shed.spot, shed.radius) \
				or data.hits_solid(shed.husk, 20.0) or data.geyser_at(shed.spot, shed.radius) != null:
			wrong.append("%d" % data.world_seed)
	_check(placed == count, "The volcano has no Линька on %d of %d seeds" % [count - placed, count])
	_check(wrong.is_empty(), "Линька misplaced on the volcano on seeds %s" % ", ".join(wrong))


## The ice cave puts its Линька far from the start and from where the Frozen Beast lands,
## the ice cast at the foot of a south face, the circle on open floor walked to from the start,
## nothing solid in it.
func _check_cave(count: int) -> void:
	var config := NelvarCaveConfig.new()
	config.shed_chance = 1.0
	var generator := NelvarCaveGenerator.new()
	var placed := 0
	var wrong: Array[String] = []
	for index in count:
		var data := generator.generate(config, 20261127 + index * 7919)
		if data == null or data.shed == null:
			continue
		placed += 1
		var shed := data.shed
		var lair := data.beast_lair
		var near := shed.spot.distance_to(data.spawn_position) < config.shed_start_distance * 0.5 \
			or lair != null and (shed.spot.distance_to(lair.rest) < config.shed_lair_distance * 0.5 or lair.covers(shed.spot, shed.radius))
		var on_face := data.wall_depth(shed.base + Vector2(0.0, -16.0)) > 0.0 and data.wall_depth(shed.base + Vector2(0.0, 16.0)) < 0.0
		if near or not on_face or not data.has_clearance(shed.spot, shed.radius) or data.lake_depth(shed.spot) > -shed.radius \
				or not _cave_walked_to(data, shed.spot):
			wrong.append("%d" % data.world_seed)
	_check(placed == count, "The ice cave has no Линька on %d of %d seeds" % [count - placed, count])
	_check(wrong.is_empty(), "Линька misplaced in the ice cave on seeds %s" % ", ".join(wrong))


## Whether `target` can be walked to from the start over the cave's floor (a flood over a
## grid of 24; melting ice, the drops and the water closed).
func _cave_walked_to(data: NelvarCaveData, target: Vector2) -> bool:
	var cell := 24.0
	var goal := Vector2i((target / cell).floor())
	var start := Vector2i((data.spawn_position / cell).floor())
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var i := 0
	while i < queue.size():
		var at := queue[i]
		i += 1
		if at == goal:
			return true
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := at + step
			if seen.has(next):
				continue
			var point := (Vector2(next) + Vector2(0.5, 0.5)) * cell
			if not data.bounds.has_point(point) or not data.has_clearance(point, NelvarPlayer.BODY_RADIUS) \
					or data.melt_depth(point) > 0.0:
				continue
			seen[next] = true
			queue.append(next)
	return false


## Линька is on 15–20% of the maps, the same on all four: never where the chance is 0 (the
## placement checks above set it to 1).
func _check_chance() -> void:
	var config := NelvarCraterConfig.new()
	var chances: Array[float] = [config.shed_chance, NelvarThicketConfig.new().shed_chance,
		NelvarCaveConfig.new().shed_chance, NelvarPropGenerator.SHED_CHANCE]
	_check(chances.all(func(chance: float) -> bool: return is_equal_approx(chance, chances[0]))
		and chances[0] >= 0.15 and chances[0] <= 0.2, "Линька's chances are not 15–20%% on every map: %s" % [chances])
	config.shed_chance = 0.0
	var data := NelvarCraterGenerator.new().generate(config, 20261127)
	_check(data != null and data.shed == null, "Линька came with a chance of 0")


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _press_key(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	root.push_input(event)
