extends "res://tests/support/nelvar_test.gd"
## Тайник of the islands (GDD §3.9, "Остров-свирель"): the generator puts the vent and its earth
## spouts no nearer the start than 1500; the hub keeps one wind link and the rest of the map
## is still one piece; the three plug stones lie on three islands of the map, each at least
## three crossings by the links' currents from the hub, its way there the fewest crossings; the
## upper island hangs over the hub (north of the vent), open sky round it, with the Источник, two
## Линьки and room for the plate; no tree nor rock on the stones' ways; Линька, the marks and the
## nests keep off the hub and the upper island; with a chance of 0, none. The islands scene,
## forced to have one: a real shot knocks a stone away from the Wanderer, walking into one rolls
## it; a stone rolled off the island comes back to its pit; a current carries a stone rolled into
## its mouth to its landing; a stone rolled into an earth spout by the vent stops it, three wake
## the plate; stood on, it carries the Wanderer up to the upper island (Тайник found, no enemy may
## come there); stood on up there, it carries them back down to the vent, unhurt.
## Run: godot --headless --path . --script tests/test_cache_islands.gd -- --seeds=4

const SHOT_SCENE := preload("res://attacks/wind_projectile/wind_projectile.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_generator(maxi(1, arg_int("seeds", 4)))
	await _check_scene()
	_finish("%d checks; the islands' Тайник: three stones from across the map into the earth spouts by the vent, the plate up to the upper island and back" % _checks)


func _check_generator(count: int) -> void:
	var config: NelvarWorldConfig = load("res://locations/air/islands/world_config.tres")
	var forest_config: NelvarForestConfig = load("res://locations/air/islands/forest_config.tres")
	var prop_config: NelvarPropConfig = load("res://locations/air/islands/prop_config.tres")
	var placed := 0
	var wrong: Array[String] = []
	for index in count:
		var world := NelvarWorldGenerator.new().generate(config, 20261127 + index * 7919)
		if world == null:
			continue
		NelvarIslandsCacheStage.place(world, config, 1.0)
		if world.cache == null:
			continue
		placed += 1
		var forest := NelvarForestGenerator.new().generate(world, forest_config)
		var props := NelvarPropGenerator.new().generate(world, forest, forest_config, prop_config)
		NelvarPropGenerator.place_shed(world, forest, props, 1.0)
		NelvarPropGenerator.place_marks(world, forest, props)
		NelvarPropGenerator.place_nests(world, forest, props, forest_config)
		var why := _misplaced(world, forest, props)
		if why != "":
			wrong.append("%d (%s)" % [world.world_seed, why])
	_check(placed == count, "Тайник missing on %d of %d seeds with a chance of 1" % [count - placed, count])
	_check(wrong.is_empty(), "Тайник misplaced: %s" % ", ".join(wrong))
	var none := NelvarWorldGenerator.new().generate(config, 20261127)
	NelvarIslandsCacheStage.place(none, config, 0.0)
	_check(none.cache == null, "Тайник came with a chance of 0")
	var chance := NelvarIslandsCacheStage.CHANCE
	_check(chance >= 0.08 and chance <= 0.12, "Тайник's chance is not about one map in ten: %s" % chance)


## Why `world`'s Тайник is out of place ("" when it is not).
func _misplaced(world: NelvarWorldData, forest: NelvarForestData, props: NelvarPropData) -> String:
	var cache := world.cache
	var start := world.spawn_position
	var places: Array[Vector2] = [cache.vent]
	places.append_array(Array(cache.sockets))
	if cache.sockets.size() != 3:
		return "%d earth spouts by the vent" % cache.sockets.size()
	for point in places:
		if point.distance_to(start) < 1500.0:
			return "a place %.0f from the start" % point.distance_to(start)
	var links := {}
	for link in world.links:
		for id in [link.island_a, link.island_b]:
			links[id] = links.get(id, 0) + 1
	if links.get(cache.hub, 0) != 1 or links.has(cache.sky):
		return "the hub has %d links, or the upper island has any" % links.get(cache.hub, 0)
	var reached := world.crossings_from(world.island_at(start))
	if reached.size() != world.islands.size() - 1:
		return "%d of %d islands reached by the currents" % [reached.size(), world.islands.size() - 1]
	var throws := world.crossings_from(cache.hub)
	var lair := world.jelly_lair.island_id if world.jelly_lair != null else -1
	var seen := {}
	for i in cache.stones.size():
		var id := cache.stones[i]
		var route := cache.routes[i]
		if seen.has(id) or id == lair or id == world.island_at(start) or world.island_at(cache.homes[i]) != id:
			return "stone %d is not in a pit of its own island %d" % [i, id]
		seen[id] = true
		if throws.get(id, 0) < 3 or route.size() - 1 != throws[id] or route[0] != id or route[route.size() - 1] != cache.hub:
			return "stone %d is %d crossings from the hub (its way %s)" % [i, throws.get(id, 0), str(route)]
	if cache.stones.size() != 3:
		return "%d plug stones" % cache.stones.size()
	var sky := world.islands[cache.sky]
	var over := cache.vent - sky.center
	if over.y < NelvarIslandsCacheStage.SKY_HEIGHT.x - 1.0 or absf(over.x) > 481.0:
		return "the upper island is not over the hub (%s from the vent)" % (-over).round()
	var grown := Geometry2D.offset_polygon(sky.polygon, NelvarIslandsCacheStage.SKY_MARGIN - 1.0)[0]
	for island in world.islands:
		if island != sky and not Geometry2D.intersect_polygons(grown, island.polygon).is_empty():
			return "the upper island comes near island %d" % island.id
	if absf(cache.arrival.x - cache.vent.x) > 0.5:
		return "the arrival is %.0f aside of the vent" % (cache.arrival.x - cache.vent.x)
	var inside: Array[Vector2] = [cache.spring, cache.arrival]
	for shed in cache.sheds:
		inside.append(shed.spot)
	if cache.sheds.size() != 2 or inside.any(func(point: Vector2) -> bool: return world.island_at(point) != sky.id):
		return "the Источник, the Линьки or the ways are not on the upper island"
	if not NelvarForestGenerator.inside_shore(cache.arrival, sky, NelvarIslandsCacheStage.DOCK_ROOM - 1.0):
		return "no room for the plate where it docks"
	for tree in forest.trees:
		if cache.blocks(tree.position, tree.trunk_radius) or tree.island_id == sky.id:
			return "a tree at %s on the puzzle's ways or the upper island" % tree.position.round()
	for prop in props.props:
		if prop.is_solid() and (cache.blocks(prop.position, prop.radius * 0.5) or prop.island_id == sky.id):
			return "a rock at %s on the puzzle's ways or the upper island" % prop.position.round()
	var others: Array[int] = []
	for mark in world.marks:
		others.append(mark.island_id)
	for nest in world.nests:
		others.append(nest.island_id)
	if world.shed != null:
		others.append(world.shed.island_id)
	if others.any(func(id: int) -> bool: return cache.owns(id)):
		return "Линька, a mark or a nest on the cluster"
	return ""


## The islands forced to have Тайник, played through.
func _check_scene() -> void:
	NelvarCache.forced = true
	var game = load("res://locations/air/islands/islands.tscn").instantiate()
	game.visit = NelvarVisit.standalone(game.definition, 20261127)
	root.add_child(game)
	current_scene = game
	await _wait_frames(2)
	var world: NelvarWorldData = game.world_data
	_check(world != null and world.cache != null, "The forced islands have no Тайник")
	if world == null or world.cache == null:
		NelvarCache.forced = false
		game.queue_free()
		return
	game.enemy_spawner.set_process(false)
	var spec := world.cache
	var pipe: NelvarSkyPipe = game.pipe
	var stones: Array = game.plug_stones
	_check(pipe != null and stones.size() == 3 and pipe.spouts.size() == 3 and game.spring != null
		and game.cache_sheds.size() == 2 and game.cache != null
		and pipe.state == NelvarSkyPipe.State.SILENT and not NelvarCache.forced,
		"The islands did not build their Тайник whole and silent, or left the next one forced")
	var player: NelvarPlayer = game.player
	var stone: NelvarPlugStone = stones[0]
	var home := stone.home
	# A real shot knocks it away from the Wanderer.
	var way := _open_way(world, home)
	await _place(player, home - way * 70.0)
	var shot := SHOT_SCENE.instantiate() as Node2D
	game.actors.add_child(shot)
	shot.call("setup", 10.0, 1.0, 0)
	shot.call("launch", home - way * 40.0 + Vector2.UP * 10.0, way)
	await _wait_frames(60)
	var moved := stone.global_position - home
	_check(moved.length() > 60.0 and moved.normalized().dot(way) > 0.7,
		"A real shot moved the stone %s (away from the Wanderer is %s)" % [moved.round(), way.round()])
	# Walking into it rolls it on.
	var before := stone.global_position
	await _place(player, before - way * 50.0)
	await _push(player, way, 1.0, false, 30, func() -> bool: return false)
	await _wait_frames(30)
	_check(stone.global_position.distance_to(before) > 40.0, "Walking into the stone did not roll it")
	# Rolled off the island it falls through the clouds and comes back to its pit (the roll
	# above may have taken it off already).
	var falls := stone.falls
	stone.state = NelvarPlugStone.State.REST
	stone.global_position = _shore(world, stone.home)
	stone.push(stone.global_position.direction_to(world.islands[spec.stones[0]].center) * -NelvarPlugStone.SPEED)
	await _wait_frames(40)
	_check(stone.falls == falls + 1, "A stone rolled off the island did not fall")
	await _fast_wait(NelvarPlugStone.FALL_TIME + NelvarPlugStone.BACK_TIME)
	_check(stone.state == NelvarPlugStone.State.REST and stone.global_position == stone.home,
		"A fallen stone did not come back to its pit")
	# A current carries a stone rolled into its mouth to its landing: the first of the stone's way.
	var link := _link(world, spec.routes[0][0], spec.routes[0][1])
	var mouth := link.mouth_on(spec.routes[0][0])
	var toward := mouth.direction_to(world.islands[spec.stones[0]].center)
	stone.state = NelvarPlugStone.State.REST
	stone.visible = true
	stone.global_position = mouth + toward * 60.0
	stone.push(-toward * NelvarPlugStone.SPEED)
	var current: NelvarWindCurrent = null
	for made: NelvarWindCurrent in game.currents:
		if made.points == link.flow:
			current = made
	await _wait_frames(roundi(current.length / NelvarWindCurrent.SPEED * 60.0) + 90)
	var landing := link.landing_on(spec.routes[0][1])
	_check(world.island_at(stone.global_position) == spec.routes[0][1] and stone.global_position.distance_to(landing) < 80.0
		and stone.state == NelvarPlugStone.State.REST,
		"The current did not carry the stone to its landing (%.0f off, on %d)" % [
			stone.global_position.distance_to(landing), world.island_at(stone.global_position)])
	# A stone rolled into an earth spout by the vent stops it; three wake the vent.
	var first: NelvarPlugStone = stones[2]
	var socket := pipe.socket_at(2)
	var outward := spec.vent.direction_to(socket)
	first.state = NelvarPlugStone.State.REST
	first.visible = true
	first.global_position = socket + outward * 60.0
	first.push(-outward * NelvarPlugStone.SPEED)
	await _wait_frames(30)
	_check(first.state == NelvarPlugStone.State.SEATED and pipe.plugged[2] and not pipe.spouts[2].flowing,
		"A stone rolled into an earth spout did not stop it")
	pipe.solve()
	await _wait_frames(roundi(NelvarSkyPipe.HUM_TIME * 60.0) + 10)
	_check(pipe.is_dead() and pipe.plate.loose, "Three stones in the holes did not wake the plate")
	# Stood on, the plate carries the Wanderer up to the upper island; stood on up there, back
	# down to the vent, unhurt.
	var trip := roundi((game.STAND_TIME + game.PLATE_TIME.y) * 60.0) + 40
	await _place(player, spec.vent + Vector2(0.0, 12.0))
	await _wait_frames(trip)
	_check(world.island_at(player.global_position) == spec.sky and game.up and game.cache.found
		and not game.carried and not player.is_grabbed() and pipe.plate.docked_up,
		"The plate did not carry the Wanderer to the upper island (on %d)" % world.island_at(player.global_position))
	_check(not game.enemy_spawner.get_ground().can_spawn_at(spec.arrival, 16.0), "An enemy may come on the upper island")
	# Still on it after it set them down: it waits for them to step off and on again.
	await _wait_frames(roundi(game.STAND_TIME * 60.0) + 20)
	_check(game.up and not game.carried, "The plate went back down under the Wanderer it had just set down")
	var health := player.health
	await _place(player, spec.arrival + Vector2(0.0, 120.0))
	await _place(player, spec.arrival + Vector2(0.0, 12.0))
	await _wait_frames(trip)
	_check(player.global_position.distance_to(spec.vent + Vector2(0.0, 12.0)) < 20.0 and game.falls == 0
		and player.health == health and not game.up and not game.carried and not pipe.plate.docked_up,
		"The plate did not carry the Wanderer back down to the vent unhurt (%.0f off, falls %d)" % [
			player.global_position.distance_to(spec.vent), game.falls])
	game.queue_free()
	await _silence()


## The link between islands `a` and `b`.
func _link(world: NelvarWorldData, a: int, b: int) -> NelvarWorldData.Link:
	for link in world.links:
		if link.joins(a) and link.other(a) == b:
			return link
	return null


## A way from `from` along which the ground is open for a while (no trunk nor rock, no shore).
func _open_way(world: NelvarWorldData, from: Vector2) -> Vector2:
	for k in 16:
		var way := Vector2.from_angle(TAU * k / 16.0)
		var clear := true
		for step in range(-3, 6):
			if world.island_at(from + way * step * 30.0) < 0 or world.cache.blocks(from + way * step * 30.0, 0.0) == false:
				clear = false
				break
		if clear:
			return way
	return Vector2.RIGHT


## A point by the shore of `from`'s island, inside it.
func _shore(world: NelvarWorldData, from: Vector2) -> Vector2:
	var island := world.islands[world.island_at(from)]
	var way := island.center.direction_to(from) if from != island.center else Vector2.RIGHT
	var at := from
	while world.island_at(at + way * 8.0) == island.id:
		at += way * 8.0
	return at - way * 20.0
