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
	_finish("%d checks, including movement, coasts, wind currents and camera." % _checks)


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
		for link in data.links:
			if reached.has(link.island_a) or reached.has(link.island_b):
				reached[link.island_a] = true
				reached[link.island_b] = true
	_check(reached.size() == data.islands.size(), context + "disconnected islands")
	_check(data.has_clearance(data.spawn_position, NelvarPlayer.BODY_RADIUS + 1.0),
		context + "unsafe spawn")
	var assigned := 0
	for chunk in data.leaves:
		assigned += chunk.borders.size()
		for polygon in chunk.ground_polygons:
			for point in polygon:
				_check(chunk.rect.grow(0.02).has_point(point), context + "geometry outside its chunk")
	_check(assigned == data.borders.size(), context + "missing or duplicated chunk colliders")
	# Each current runs from where it sets one down on the one island to there on the other, both
	# on firm ground; its mouths lie on their islands, short of there.
	var off_ground := 0
	var close := 0
	for link in data.links:
		if link.flow[0] != link.landing_a or link.flow[link.flow.size() - 1] != link.landing_b:
			off_ground += 1
		for id in [link.island_a, link.island_b]:
			var mouth := link.mouth_on(id)
			var landing := link.landing_on(id)
			if data.island_at(mouth) != id or data.island_at(landing) != id \
					or not data.has_clearance(landing, NelvarWorldGenerator.LANDING_ROOM - 1.0):
				off_ground += 1
			if mouth.distance_to(landing) < NelvarWindCurrent.MOUTH + NelvarWindCurrent.END:
				close += 1
	_check(off_ground == 0, context + "%d currents off their mouths or landings" % off_ground)
	_check(close == 0, context + "%d mouths by a landing" % close)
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
		_check(data.is_walkable(point) == expected, context + "chunk seam or missing surface")


## The sky past the edge (NelvarIslandsGround.sky_gap, where the Cloud Ray lives): 0 on
## the land, more off it, and 200 out from a shore it is the way to the nearest land.
func _check_sky(data: NelvarWorldData) -> void:
	var ground := NelvarIslandsGround.new(data, null, null)
	var wrong := 0
	var tried := 0
	for i in range(0, data.borders.size(), maxi(1, data.borders.size() / 12)):
		var border := data.borders[i]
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
	# Walk the real CharacterBody2D off a shoreline.
	var tested_shore := false
	var coast := Vector2.INF
	var off := Vector2.ZERO
	for border in data.borders:
		if border.start.distance_to(border.finish) < 20.0:
			continue
		var shore_middle := (border.start + border.finish) * 0.5
		var normal := border.start.direction_to(border.finish).orthogonal()
		if data.is_walkable(shore_middle + normal):
			normal = -normal
		var inside := shore_middle - normal * (NelvarPlayer.BODY_RADIUS + 24.0)
		# Firm footing (main.gd SAFE_CLEARANCE), so the fall comes back right here.
		if not data.is_firm(inside, NelvarPlayer.BODY_RADIUS + 11.0):
			continue
		# The walk to the coast must not run into a rock nor a current instead.
		if not game.prop_data.has_clearance(inside, NelvarPlayer.BODY_RADIUS + 40.0) \
				or data.near_link(inside, 0.0, 120.0) or _in_current(game, shore_middle, normal):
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
		coast = inside
		off = normal
		break
	_check(tested_shore, "No suitable coast for the physics test")
	# Enemies still stop at the edges.
	var hopper: PackedScene = load("res://enemies/hopper/hopper.tscn")
	var enemy := hopper.instantiate() as CollisionObject2D
	_check(enemy.collision_mask & NelvarWorldData.EDGE_LAYER != 0, "Enemies walk off the edges")
	enemy.free()
	_check(player.collision_mask & NelvarWorldData.EDGE_LAYER == 0, "The edges stop the player")
	if not tested_shore:
		game.queue_free()
		return
	# Walking into a current's mouth, the Wanderer is carried across to where it sets one down,
	# and back by the same one from the other side; steered out of the longest over the sky,
	# they fall.
	_check(game.currents.size() == data.links.size(), "Not one current a link")
	# Godot counts a notifier's own origin as part of its rect: outside it, the current would be
	# drawn far from where it is (headless has no culling to see that by).
	for one: NelvarWindCurrent in game.currents:
		var seen: VisibleOnScreenNotifier2D = one.get("_notifier")
		_check(seen.rect.has_point(Vector2.ZERO) and (seen.transform * seen.rect).is_equal_approx(one.get("_bounds")),
			"%s is not watched for where it is" % one.name)
	var link := data.links[0]
	var current: NelvarWindCurrent = game.currents[0]
	for way in 2:
		var from := link.island_a if way == 0 else link.island_b
		var to := link.other(from)
		# On the way kept clear from the island's middle to the mouth.
		var mouth := link.mouth_on(from)
		var walk_from := mouth + mouth.direction_to(data.islands[from].center) * 90.0
		await _place(player, walk_from)
		var falls_carried: int = game.falls
		_press(walk_from.direction_to(mouth))
		var frames := 0
		while not player.is_riding() and frames < 90:
			await physics_frame
			frames += 1
		_release()
		_check(player.is_riding() and game.riding == current, "Walking into a mouth did not take the Wanderer")
		frames = 0
		while player.is_riding() and frames < ceili(current.length / NelvarWindCurrent.SPEED * 60.0) + 60:
			await physics_frame
			frames += 1
		await _wait_frames(20)
		_check(data.island_at(player.position) == to and player.position.distance_to(link.landing_on(to)) < 60.0
			and game.falls == falls_carried and current.carried == way + 1,
			"A current did not carry the Wanderer to its landing (%.0f off, on %d, %d falls)" % [
				player.position.distance_to(link.landing_on(to)), data.island_at(player.position),
				game.falls - falls_carried])
	var longest: NelvarWindCurrent = game.currents[0]
	for other: NelvarWindCurrent in game.currents:
		if other.shore_b - other.shore_a > longest.shore_b - longest.shore_a:
			longest = other
	# Come down on it over the sky, they go the way they moved, or away from the nearer shore.
	var early := longest.point_at(lerpf(longest.shore_a, longest.shore_b, 0.3))
	var late := longest.point_at(lerpf(longest.shore_a, longest.shore_b, 0.7))
	var onward := (late - early).normalized() * 200.0
	_check(longest.sense_at(early, Vector2.ZERO) == 1.0 and longest.sense_at(late, Vector2.ZERO) == -1.0
		and longest.sense_at(early, -onward) == -1.0 and longest.sense_at(late, onward) == 1.0,
		"Over the sky a current does not carry the way one came")
	var falls_steered: int = game.falls
	player.global_position = longest.point_at(longest.shore_a + 20.0)
	player.velocity = Vector2.ZERO
	await physics_frame
	await physics_frame
	_press(longest.way_at(longest.shore_a + 20.0).orthogonal())
	for frame in 90:
		await physics_frame
	_release()
	_check(game.falls == falls_steered + 1, "Steered out of a current over the sky, the Wanderer did not fall")
	await _wait_recovered(player)
	await _check_enemies_cross(game)
	# A Butterfly's shove toward the nearest brink: a fall.
	var drop: Vector2 = game.enemy_spawner.get_ground().nearest_drop(coast, 220.0)
	player.position = coast
	player.velocity = Vector2.ZERO
	await physics_frame
	var falls_shoved: int = game.falls
	player.shove((drop - coast).normalized() * 650.0, 0.35)
	for frame in 30:
		await physics_frame
	_check(drop.is_finite() and game.falls == falls_shoved + 1, "A shove toward the shore did not fall")
	await _wait_recovered(player)
	# The flight carries the player over the sky without a fall.
	var sky := coast + off * (NelvarPlayer.BODY_RADIUS + 90.0)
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


## The enemies that go on foot cross by the currents to the island the Wanderer is on, over two
## of them if need be; not off it; a push out of one over the sky is a fall.
func _check_enemies_cross(game: Node) -> void:
	var data: NelvarWorldData = game.world_data
	var player: NelvarPlayer = game.player
	game.enemy_spawner.set_process(false)
	for enemy in get_nodes_in_group(&"enemies"):
		if not enemy is NelvarMiniBoss:
			enemy.free()
	# Two links in a row: from `far` over `middle` to `near`.
	var near := -1
	var far := -1
	var first: NelvarWorldData.Link
	var last: NelvarWorldData.Link
	for link in data.links:
		for other in data.links:
			if near < 0 and other != link and other.joins(link.island_b) and not other.joins(link.island_a) \
					and data.crossings_from(link.island_a).get(other.other(link.island_b), 0) == 2:
				near = link.island_a
				far = other.other(link.island_b)
				first = other
				last = link
	_check(near >= 0, "No two currents in a row")
	if near < 0:
		return
	await _place(player, last.landing_on(near))
	var kinds := {
		"runner": "res://enemies/runner/runner.tscn",
		"hopper": "res://enemies/hopper/air/hopper_air.tscn",
		"snowball": "res://enemies/snowball/snowball.tscn",
	}
	var walkers := {}
	for kind: String in kinds:
		var walker := load(kinds[kind]).instantiate() as NelvarEnemy
		walker.ground = game.footing
		walker.position = first.landing_on(far) + Vector2(walkers.size() * 30.0 - 30.0, 0.0)
		game.actors.add_child(walker)
		walkers[kind] = walker
	await physics_frame
	# A Snowball rolls after a player its band has noticed.
	(walkers["snowball"] as NelvarSnowball).forget_range = 100000.0
	(walkers["snowball"] as NelvarSnowball).band.alert()
	var crossed := {}
	for frame in 60 * 60:
		await physics_frame
		player.global_position = last.landing_on(near)
		player.health = player.get_max_health()
		for kind: String in walkers:
			if is_instance_valid(walkers[kind]) and data.island_at(walkers[kind].global_position) == near \
					and not walkers[kind].is_riding():
				crossed[kind] = true
		if crossed.size() == walkers.size():
			break
	for kind: String in kinds:
		_check(crossed.has(kind), "The %s did not cross to the Wanderer's island (%s)" % [kind,
			"on %d, from %d to %d" % [data.island_at(walkers[kind].global_position), far, near]
			if is_instance_valid(walkers[kind]) else "gone"])
	# On the Wanderer's island a mouth takes nobody.
	for kind: String in walkers:
		if is_instance_valid(walkers[kind]):
			walkers[kind].free()
	var runner := load(kinds["runner"]).instantiate() as NelvarRunner
	runner.ground = game.footing
	runner.position = last.mouth_on(near)
	game.actors.add_child(runner)
	await _wait_frames(2)
	_check(not runner.is_riding(), "A current took a Runner off the Wanderer's island")
	# Pushed out over the sky it falls.
	runner.call("_enter", NelvarRunner.State.CHASE)
	runner.global_position = last.mouth_on(last.other(near))
	await _wait_frames(4)
	_check(runner.is_riding() and runner.is_airborne(), "A mouth did not take a Runner crossing to the Wanderer")
	var current: NelvarWindCurrent = game.currents[data.links.find(last)]
	runner.global_position = current.point_at((current.shore_a + current.shore_b) * 0.5)
	await physics_frame
	_check(runner.is_riding(), "The current lost the Runner over the sky")
	runner.apply_knockback(current.way_at(current.length * 0.5).orthogonal() * 700.0)
	await _wait_frames(20)
	_check(not is_instance_valid(runner) or runner.is_dead(), "Pushed out of the current, the Runner did not fall")
	if is_instance_valid(runner):
		runner.free()


## True when a current takes a point on the way off the coast at `shore` toward `out`.
func _in_current(game: Node, shore: Vector2, out: Vector2) -> bool:
	for current: NelvarWindCurrent in game.currents:
		for k in 5:
			if current.takes(shore + out * (k * 30.0), true):
				return true
	return false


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
	for link in data.links:
		parts.append([link.start, link.finish, link.landing_a, link.landing_b, link.flow])
	for chunk in data.leaves:
		parts.append(chunk.rect)
	return hash(parts)
