extends "res://tests/support/nelvar_test.gd"
## Линька (GDD §3.6): one stage comes off (II → I, I → gone, both sides), the count of
## mutations stays, Отвергнутое stays; standing in the circle opens the paused choice, a tile
## taken costs exactly half the maximum health and gives no adaptation; at half health or
## less, or a second time, nothing opens; Esc pays nothing. The giant forest puts one far
## from the start and the lair, reached on foot, with nothing solid in its circle.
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
	_check_thicket(maxi(1, arg_int("seeds", 3)))
	_finish("%d checks; Линька sheds one stage, costs half the health, opens once, and the forest places it" % _checks)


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


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _press_key(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	root.push_input(event)
