extends "res://tests/support/nelvar_test.gd"
## Run: godot --headless --path . --script tests/test_world.gd


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var count := maxi(1, arg_int("seeds", 100))
	var config := NelvarWorldConfig.new()
	var generator := NelvarWorldGenerator.new()
	var started := Time.get_ticks_msec()
	var lair_problems: Array[String] = []
	for index in count:
		# Include zero, negative and wide integer seeds, plus a reproducible spread.
		var world_seed := index * 7919 - 20261120
		if index == 0:
			world_seed = 0
		elif index == 1:
			world_seed = 9223372036854775807
		var data := generator.generate(config, world_seed)
		_check(data != null, "Seed %d: generation failed" % world_seed)
		if data == null:
			continue
		_check_world(data, config)
		if index < 6:
			_check_sky(data)
		if index < 8:
			lair_problems.append_array(_lair_problems(data))
		if index < 5:
			var repeat := generator.generate(config, world_seed)
			_check(repeat != null and _fingerprint(data) == _fingerprint(repeat),
				"Seed %d: generation is not deterministic" % world_seed)
	_check(lair_problems.is_empty(), "Sky Jelly's lair: %s" % ", ".join(lair_problems))
	print("Generation: %d seeds in %.2f s" % [
		count, float(Time.get_ticks_msec() - started) / 1000.0])
	await _check_gameplay()
	_finish("%d checks, including movement, coasts, bridge landings and camera." % _checks)


## The Sky Jelly's lair: there, on a large island other than the start's, its clearing firm,
## no trunk nor rock in it, at least four bushes round it.
func _lair_problems(data: NelvarWorldData) -> Array[String]:
	var lair := data.jelly_lair
	var context := "seed %d " % data.world_seed
	if lair == null:
		return [context + "no lair"]
	var problems: Array[String] = []
	var island := data.islands[lair.island_id]
	if not island.large or lair.island_id == data.island_at(data.spawn_position):
		problems.append(context + "not a large island away from the start")
	if data.island_at(lair.clearing) != lair.island_id or data.nearest_border(lair.clearing, lair.radius) != Vector2.INF:
		problems.append(context + "clearing not firm")
	var forest_config: NelvarForestConfig = load("res://locations/air/islands/forest_config.tres")
	var forest := NelvarForestGenerator.new().generate(data, forest_config)
	var props := NelvarPropGenerator.new().generate(data, forest, forest_config,
		load("res://locations/air/islands/prop_config.tres"))
	for tree in forest.trees:
		if tree.position.distance_to(lair.clearing) < lair.radius:
			problems.append(context + "a tree in the clearing")
			break
	for prop in props.props:
		if prop.is_solid() and prop.position.distance_to(lair.clearing) < lair.radius:
			problems.append(context + "a rock in the clearing")
			break
	if NelvarPropGenerator.lair_bushes(props, lair.clearing) < 4:
		problems.append(context + "too few bushes round it")
	return problems


func _check_world(data: NelvarWorldData, config: NelvarWorldConfig) -> void:
	var context := "Seed %d: " % data.world_seed
	var large := 0
	for island in data.islands:
		if island.large:
			large += 1
	var small := data.islands.size() - large
	_check(large >= config.large_count_min and large <= config.large_count_max
		and small >= config.small_count_min and small <= config.small_count_max,
		context + "incorrect island counts")
	var reached := {0: true}
	for iteration in data.islands.size():
		for bridge in data.bridges:
			if reached.has(bridge.island_a) or reached.has(bridge.island_b):
				reached[bridge.island_a] = true
				reached[bridge.island_b] = true
	_check(reached.size() == data.islands.size(), context + "disconnected islands")
	_check(data.has_clearance(data.spawn_position, NelvarPlayer.BODY_RADIUS + 1.0),
		context + "unsafe spawn")
	var assigned := 0
	for chunk in data.leaves:
		assigned += chunk.borders.size()
		for polygon in chunk.ground_polygons + chunk.bridge_polygons:
			for point in polygon:
				_check(chunk.rect.grow(0.02).has_point(point), context + "geometry outside its chunk")
	_check(assigned == data.borders.size(), context + "missing or duplicated chunk colliders")
	for bridge in data.bridges:
		_check(is_equal_approx(bridge.width, config.bridge_width()), context + "incorrect bridge width")
		var direction := bridge.start.direction_to(bridge.finish)
		var side := direction.orthogonal()
		for step in 13:
			var point := bridge.start.lerp(bridge.finish, float(step) / 12.0)
			_check(data.has_clearance(point, NelvarPlayer.BODY_RADIUS + 1.0),
				context + "blocked bridge or landing")
			for offset: float in [-1.0, 1.0]:
				_check(data.is_walkable(point + side * offset * bridge.width * 0.42),
					context + "gap along bridge edge")
	for border in data.borders:
		var middle := (border.start + border.finish) * 0.5
		var normal := border.start.direction_to(border.finish).orthogonal() * 0.15
		_check(data.is_walkable(middle + normal) != data.is_walkable(middle - normal),
			context + "internal or invalid collision edge")
	# Chunk queries must agree with the original, uncut global surface geometry.
	var rng := RandomNumberGenerator.new()
	rng.seed = data.world_seed
	for sample in 180:
		var point := Vector2(rng.randf_range(data.bounds.position.x, data.bounds.end.x),
			rng.randf_range(data.bounds.position.y, data.bounds.end.y))
		var expected := false
		for island in data.islands:
			expected = expected or Geometry2D.is_point_in_polygon(point, island.polygon)
		for bridge in data.bridges:
			expected = expected or Geometry2D.is_point_in_polygon(point, bridge.polygon)
		_check(data.is_walkable(point) == expected, context + "chunk seam or missing surface")


## The sky past the edge (NelvarIslandsGround.sky_gap, where the Cloud Ray lives): 0 on
## the land, more off it, and 200 out from a shore it is the way to the nearest land.
func _check_sky(data: NelvarWorldData) -> void:
	var ground := NelvarIslandsGround.new(data, null, null)
	var wrong := 0
	var tried := 0
	for i in range(0, data.borders.size(), maxi(1, data.borders.size() / 12)):
		var border := data.borders[i]
		if not border.shore:
			continue
		var middle := (border.start + border.finish) * 0.5
		var out := border.start.direction_to(border.finish).orthogonal()
		if data.is_walkable(middle + out * 4.0):
			out = -out
		var far := middle + out * 200.0
		var nearest := INF
		for other in data.borders:
			nearest = minf(nearest, far.distance_to(Geometry2D.get_closest_point_to_segment(far, other.start, other.finish)))
		var expected := 0.0 if data.is_walkable(far) else minf(nearest, 400.0)
		tried += 1
		if ground.sky_gap(middle - out * 6.0, 400.0) != 0.0 or absf(ground.sky_gap(far, 400.0) - expected) > 10.0:
			wrong += 1
	_check(tried > 0 and wrong == 0, "Seed %d: sky_gap wrong at %d of %d shores" % [data.world_seed, wrong, tried])


func _check_gameplay() -> void:
	var packed: PackedScene = load("res://locations/air/islands/islands.tscn")
	var game := packed.instantiate()
	root.add_child(game)
	await physics_frame
	await physics_frame
	var player: NelvarPlayer = game.player
	var data: NelvarWorldData = game.world_data
	_check(data != null, "Main scene failed to generate its map")
	if data == null:
		game.queue_free()
		return
	_check(player.camera.enabled, "Player camera is disabled")
	_check(player.camera.get_parent() == player, "Camera does not follow the player")
	var initial := player.position
	_press(Vector2.RIGHT)
	for frame in 16:
		await physics_frame
	_release()
	_check(player.position.x > initial.x + 40.0, "Walking input does not move the player")
	_check(data.has_clearance(player.position, NelvarPlayer.BODY_RADIUS - 0.2),
		"Walking left the surface")
	# Walk the real CharacterBody2D off a shoreline away from bridge mouths.
	var tested_shore := false
	for border in data.borders:
		if not border.shore or border.start.distance_to(border.finish) < 20.0:
			continue
		var shore_middle := (border.start + border.finish) * 0.5
		var normal := border.start.direction_to(border.finish).orthogonal()
		if data.is_walkable(shore_middle + normal):
			normal = -normal
		var inside := shore_middle - normal * (NelvarPlayer.BODY_RADIUS + 24.0)
		# Firm footing (main.gd SAFE_CLEARANCE), so the fall comes back right here.
		if not data.is_firm(inside, NelvarPlayer.BODY_RADIUS + 11.0):
			continue
		# The walk to the coast must not run into a rock instead.
		if not game.prop_data.has_clearance(inside, NelvarPlayer.BODY_RADIUS + 40.0):
			continue
		player.position = inside
		player.velocity = Vector2.ZERO
		await physics_frame
		var falls: int = game.falls
		var health := player.health
		_press(normal)
		for frame in 30:
			await physics_frame
		_release()
		_check(game.falls == falls + 1, "Walking off a coast did not fall")
		_check(await _wait_recovered(player), "The fall from a coast never ended")
		_check(data.is_firm(player.position, NelvarPlayer.BODY_RADIUS),
			"The fall from a coast did not bring the player back on firm ground")
		_check(player.position.distance_to(inside) < 70.0,
			"The fall from a coast brought the player back far away")
		# Air's Невесомость: its falls cost no health (test_void checks a fall that hurts).
		_check(player.health == health, "The Air Wanderer's fall from a coast hurt it")
		tested_shore = true
		break
	_check(tested_shore, "No suitable coast for the physics test")
	# Enemies still stop at the edges.
	var hopper: PackedScene = load("res://enemies/hopper/hopper.tscn")
	var enemy := hopper.instantiate() as CollisionObject2D
	_check(enemy.collision_mask & NelvarWorldData.EDGE_LAYER != 0, "Enemies walk off the edges")
	enemy.free()
	_check(player.collision_mask & NelvarWorldData.EDGE_LAYER == 0, "The edges stop the player")
	# Walk across each complete bridge, through both landing seams.
	for bridge in data.bridges:
		var direction := bridge.start.direction_to(bridge.finish)
		player.position = bridge.start - direction * 20.0
		player.velocity = Vector2.ZERO
		_press(direction)
		var frames := ceili((bridge.start.distance_to(bridge.finish) + 55.0)
			/ player.speed * Engine.physics_ticks_per_second)
		for frame in frames:
			await physics_frame
		_release()
		_check((player.position - bridge.finish).dot(direction) >= 0.0,
			"Character was blocked at a bridge landing")
		_check(data.has_clearance(player.position, NelvarPlayer.BODY_RADIUS - 0.3),
			"Character left the bridge surface")
	# Step sideways off a bridge: a fall, and back on the bridge.
	var bridge := data.bridges[0]
	var middle := (bridge.start + bridge.finish) * 0.5
	var side := bridge.start.direction_to(bridge.finish).orthogonal()
	player.position = middle
	player.velocity = Vector2.ZERO
	await physics_frame
	var falls_before: int = game.falls
	_press(side)
	for frame in 30:
		await physics_frame
	_release()
	_check(game.falls == falls_before + 1, "Stepping off a bridge did not fall")
	_check(await _wait_recovered(player), "The fall from a bridge never ended")
	_check(player.position.distance_to(middle) < bridge.width * 0.5,
		"The fall from a bridge did not bring the player back onto it")
	# A Butterfly's shove off the middle of a bridge (the nearest brink is its side): a fall.
	var drop: Vector2 = game.enemy_spawner.get_ground().nearest_drop(middle, 220.0)
	player.position = middle
	player.velocity = Vector2.ZERO
	await physics_frame
	var falls_shoved: int = game.falls
	player.shove((drop - middle).normalized() * 650.0, 0.35)
	for frame in 30:
		await physics_frame
	_check(absf(middle.distance_to(drop) - bridge.width * 0.5) < 4.0 and game.falls == falls_shoved + 1,
		"A shove off a bridge did not fall (brink %.0f from the middle, width %.0f, falls %d -> %d)" % [middle.distance_to(drop), bridge.width, falls_shoved, game.falls])
	await _wait_recovered(player)
	# The flight carries the player over the sky without a fall.
	var sky := middle + side * (bridge.width * 0.5 + 60.0)
	if not data.is_walkable(sky):
		player.call("_try_speed_boost")
		player.position = sky
		player.velocity = Vector2.ZERO
		var falls_flying: int = game.falls
		for frame in 20:
			await physics_frame
		_check(player.is_airborne() and game.falls == falls_flying, "The flight fell into the sky")
	var key := InputEventKey.new()
	key.keycode = KEY_F3
	key.pressed = true
	game._unhandled_input(key)
	_check(game.world_view.details.show_chunks, "F3 does not show the chunks")
	game.queue_free()
	await process_frame


## Waits out a fall; false if the player is still falling after a few seconds.
func _wait_recovered(player: NelvarPlayer) -> bool:
	for frame in 240:
		if not player.is_falling():
			return true
		await physics_frame
	return not player.is_falling()


func _fingerprint(data: NelvarWorldData) -> int:
	var parts: Array = []
	for island in data.islands:
		parts.append(island.polygon)
	for bridge in data.bridges:
		parts.append(bridge.polygon)
	for chunk in data.leaves:
		parts.append(chunk.rect)
	return hash(parts)
