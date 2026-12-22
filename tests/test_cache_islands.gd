extends "res://tests/support/nelvar_test.gd"
## Тайник of the islands (GDD §3.9, "Остров-свирель"): the generator puts the hub and its three
## stone islands no nearer the start than 1500; the hub keeps one geyser link, the stone islands
## none, and the rest of the map is still one piece; every plug stone reaches the hub by the
## slits, one only in two throws, and one slit throws to a dead end; every landing is on firm
## ground; the upper island hangs over the hub (north of the vent), open sky round it, with the
## Источник and two Линьки; no tree nor rock on the puzzle's ways; Линька, the marks and the
## nests keep off the cluster; with a chance of 0,
## none. The islands scene, forced to have one: a real shot knocks a stone away from the
## Wanderer, walking into one rolls it; a stone rolled off the island comes back to its pit;
## a slit throws a stone to its landing, and the Wanderer stepping into a hole is thrown onto
## its stone island; a stone rolled into an earth spout by the vent stops it, three wake the
## vent, its column carries the Wanderer to the upper island (Тайник found, no enemy may come
## there), and off its shore the vent catches them and sets them by itself.
## Run: godot --headless --path . --script tests/test_cache_islands.gd -- --seeds=4

const SHOT_SCENE := preload("res://attacks/wind_projectile/wind_projectile.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_generator(maxi(1, arg_int("seeds", 4)))
	await _check_scene()
	_finish("%d checks; the islands' Тайник: three stones by the geysers into the earth spouts by the vent, the column up to the upper island" % _checks)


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
	places.append_array(Array(cache.holes))
	places.append_array(Array(cache.homes))
	places.append_array(Array(cache.sockets))
	if cache.sockets.size() != 3:
		return "%d earth spouts by the vent" % cache.sockets.size()
	for slit in cache.slits:
		places.append(slit.spot)
	for point in places:
		if point.distance_to(start) < 1500.0:
			return "a place %.0f from the start" % point.distance_to(start)
	var links := {}
	for link in world.links:
		for id in [link.island_a, link.island_b]:
			links[id] = links.get(id, 0) + 1
	if links.get(cache.hub, 0) != 1 or cache.stones.any(func(id: int) -> bool: return links.has(id)) \
			or links.has(cache.sky):
		return "the hub has %d geyser links, or a stone island or the upper one has any" % links.get(cache.hub, 0)
	var reached := {0: true}
	var queue: Array[int] = [0]
	while not queue.is_empty():
		var island: int = queue.pop_front()
		for link in world.links:
			var next := link.other(island) if link.joins(island) else -1
			if next >= 0 and not reached.has(next):
				reached[next] = true
				queue.append(next)
	if reached.size() != world.islands.size() - 4:
		return "%d of %d islands reached by the geysers" % [reached.size(), world.islands.size() - 4]
	var throws: Array[int] = []
	for i in 3:
		throws.append(cache.throws_to_hub(i))
	if throws.has(-1) or not throws.has(2):
		return "throws to the hub %s" % str(throws)
	if not cache.slits.any(func(slit: NelvarWorldData.Cache.Slit) -> bool: return not cache.owns(slit.target)):
		return "no slit throws to a dead end"
	var landings: Array[Vector2] = []
	landings.append_array(Array(cache.hole_landings))
	for slit in cache.slits:
		landings.append(slit.landing)
	for point in landings:
		if world.island_at(point) < 0 or world.nearest_border(point, 60.0) != Vector2.INF:
			return "a landing at %s is not firm ground" % point.round()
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
	_check(pipe != null and stones.size() == 3 and game.slits.size() == spec.slits.size()
		and pipe.spouts.size() == 3 and game.spring != null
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
	# A slit throws a stone to its landing.
	var slit: NelvarGeyser = game.slits[0]
	var thrown: NelvarPlugStone = stones[spec.stones.find(spec.slits[0].island)]
	var toward := slit.global_position.direction_to(world.islands[spec.slits[0].island].center)
	thrown.state = NelvarPlugStone.State.REST
	thrown.visible = true
	thrown.global_position = slit.global_position + toward * 50.0
	thrown.push(-toward * NelvarPlugStone.SPEED)
	await _wait_frames(roundi((NelvarGeyser.STONE_WAIT + slit.throw_time()) * 60.0) + 30)
	_check(slit.thrown_stones == 1 and thrown.global_position.distance_to(slit.landing) < 4.0
		and thrown.state == NelvarPlugStone.State.REST,
		"The slit threw %d stones; the stone is %.0f from its landing" % [slit.thrown_stones,
			thrown.global_position.distance_to(slit.landing)])
	# The Wanderer walking into a hole is thrown onto its stone island at once.
	var off_hole := spec.holes[1].direction_to(spec.vent)
	await _place(player, spec.holes[1] + off_hole * 70.0)
	await _push(player, -off_hole, 1.0, false, 40, func() -> bool: return player.is_launched())
	_check(pipe.thrown == 1 and player.is_launched(), "Walking into a hole did not throw the Wanderer at once")
	await _wait_frames(140)
	_check(pipe.thrown == 1 and world.island_at(player.global_position) == spec.stones[1] and game.falls == 0,
		"Standing in a hole the Wanderer was not thrown onto its stone island (on %d, falls %d)" % [
			world.island_at(player.global_position), game.falls])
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
	_check(pipe.is_dead(), "Three stones in the holes did not wake the vent")
	# The column throws the Wanderer up and over to the upper island; off its shore the vent
	# catches them and sets them by itself, unhurt.
	await _place(player, spec.vent + Vector2(0.0, 30.0))
	await _wait_frames(roundi((game.LIFT_RISE.y + game.LIFT_LAND) * 60.0) + 30)
	_check(world.island_at(player.global_position) == spec.sky and game.up and game.cache.found
		and not game.carried and not player.is_grabbed(),
		"The column did not carry the Wanderer to the upper island (on %d)" % world.island_at(player.global_position))
	_check(not game.enemy_spawner.get_ground().can_spawn_at(spec.arrival, 16.0), "An enemy may come on the upper island")
	var health := player.health
	var off := _shore(world, spec.arrival)
	await _place(player, off)
	var seaward := world.islands[spec.sky].center.direction_to(off)
	await _push(player, seaward, 1.0, false, 90, func() -> bool: return game.carried)
	_release()
	await _wait_frames(roundi((game.DROP_TIME.y + game.CATCH_TIME) * 60.0) + 30)
	_check(player.global_position.distance_to(spec.back) < 40.0 and game.falls == 0
		and player.health == health and not game.up and not game.carried,
		"Off the upper island the vent did not set the Wanderer by itself unhurt (%.0f off, falls %d)" % [
			player.global_position.distance_to(spec.back), game.falls])
	game.queue_free()
	await _silence()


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
