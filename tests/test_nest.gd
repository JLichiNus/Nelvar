extends "res://tests/support/nelvar_test.gd"
## Гнёзда (GDD §3.8): near a whole nest its kind weighs more and has room for more; a
## broken one's kind weighs less, near or far. Hit, the nest swells and lets out a few of its
## kind beside it; broken, it counts as five kills for the level and the adaptation, none
## for the Rejection. Every map puts three or four, the kinds shared evenly,
## far from the start and the lair, on open ground reached on foot (the ants' hill off the trails, the sharks'
## clutch in the lava by a shore or a broad floe's edge, the Snowballs' drift under a hole in
## the roof, the Skaters' clutch off the lakes); every look
## draws, wounds and breaks. The player coming near finds a few of its kind round it,
## waiting blind, out of the crowd, until the player is close: then all wake.
## Run: godot --headless --path . --script tests/test_nest.gd -- --seeds=3

const PLAYER_SCENE := preload("res://player/player.tscn")
const HOPPER_SCENE := preload("res://enemies/hopper/earth/hopper_earth.tscn")
## Physics frames that outlast the swell (NelvarNest.SWELL_TIME) at 60 a second.
const SWELL_FRAMES := 75
const SHOT_SCENE := preload("res://attacks/wind_projectile/wind_projectile.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _check_spawner()
	await _check_nest()
	await _check_guards()
	await _check_shots()
	await _check_looks()
	var seeds := maxi(1, arg_int("seeds", 3))
	_check_thicket(seeds)
	_check_islands(seeds)
	_check_crater(seeds)
	_check_cave(seeds)
	_finish("%d checks; a nest weighs its kind, defends itself and pays five kills, and every map places them" % _checks)


func _kind() -> NelvarEnemyKind:
	var kind := NelvarEnemyKind.new()
	kind.scene = HOPPER_SCENE
	kind.max_alive = 3
	return kind


func _setup() -> Array:
	var player: NelvarPlayer = PLAYER_SCENE.instantiate()
	root.add_child(player)
	var spawner := NelvarEnemySpawner.new()
	spawner.auto_start = false
	spawner.player = player
	spawner.max_alive = 0
	root.add_child(spawner)
	var nest := NelvarNest.new()
	nest.kind = _kind()
	nest.spawner = spawner
	root.add_child(nest)
	nest.global_position = player.global_position + Vector2(200.0, 0.0)
	await process_frame
	return [player, spawner, nest]


func _check_spawner() -> void:
	var made := await _setup()
	var player: NelvarPlayer = made[0]
	var spawner: NelvarEnemySpawner = made[1]
	var nest: NelvarNest = made[2]
	var kind := nest.kind
	var other := NelvarEnemyKind.new()
	other.scene = preload("res://enemies/whistler/whistler.tscn")
	other.max_alive = 3
	var near := [spawner.nest_scale(kind), spawner.cap_of(kind), spawner.nest_scale(other)]
	nest.global_position = player.global_position + Vector2(spawner.nest_reach + 200.0, 0.0)
	var far := [spawner.nest_scale(kind), spawner.cap_of(kind)]
	nest.broken = true
	var broken := [spawner.nest_scale(kind), spawner.cap_of(kind)]
	nest.global_position = player.global_position + Vector2(200.0, 0.0)
	broken.append(spawner.nest_scale(kind))
	# Two whole nests of a kind near the player call it no more than one does.
	nest.broken = false
	var twin := NelvarNest.new()
	twin.kind = kind
	twin.spawner = spawner
	root.add_child(twin)
	twin.global_position = player.global_position + Vector2(-200.0, 0.0)
	await process_frame
	var both := [spawner.nests().size(), spawner.nest_scale(kind), spawner.cap_of(kind)]
	_check(both == [2, spawner.nest_weight, 3 + spawner.nest_cap], "Two nests of a kind near: %s" % [both])
	_check(near == [spawner.nest_weight, 3 + spawner.nest_cap, 1.0] and far == [1.0, 3]
		and broken == [spawner.broken_nest_weight, 3, spawner.broken_nest_weight],
		"Nest weights: near %s, far %s, broken %s" % [near, far, broken])
	for node: Node in [twin, nest, spawner, player]:
		node.queue_free()
	await process_frame


func _check_nest() -> void:
	var made := await _setup()
	var player: NelvarPlayer = made[0]
	var spawner: NelvarEnemySpawner = made[1]
	var nest: NelvarNest = made[2]
	var kills: Array[bool] = []
	player.enemy_killed.connect(func() -> void: kills.append(player.kills_count_rejection))

	# The first hit: it swells, then its kind comes out beside it (none before the swell ends).
	nest.take_damage(1.0)
	var swelled := nest.swelling() and _hoppers() == 0
	await _frames(SWELL_FRAMES)
	var out := _hoppers()
	_check(swelled and out >= nest.release.x and not nest.swelling(),
		"The first hit let out %d (swelled first: %s)" % [out, swelled])

	# Broken: five kills, none of them toward the Rejection, and the body is gone.
	nest.take_damage(nest.max_health)
	await physics_frame
	_check(nest.broken and kills.size() == int(NelvarNest.REWARD_KILLS) and not kills.has(true)
		and nest.collision_layer == 0,
		"Breaking gave %d kills (toward the Rejection: %s), broken %s" % [kills.size(), kills, nest.broken])
	for enemy in get_nodes_in_group(&"enemies"):
		enemy.queue_free()
	for node: Node in [nest, spawner, player]:
		node.queue_free()
	# The break's sound would still play at the exit and leak.
	await _silence()


## Guards: 3 Runners round the nest past a full crowd, once; they stand blind (a Runner
## otherwise runs at the player from anywhere) and out of the count, and wake together
## when the player comes near.
func _check_guards() -> void:
	var made := await _setup()
	var player: NelvarPlayer = made[0]
	var spawner: NelvarEnemySpawner = made[1]
	var nest: NelvarNest = made[2]
	nest.kind.scene = preload("res://enemies/runner/runner.tscn")
	nest.global_position = player.global_position + Vector2(600.0, 0.0)
	spawner.call_guards()
	spawner.call_guards()
	var guards := nest.guards.duplicate()
	var ring := spawner.guard_ring + Vector2.ONE * nest.radius
	var placed := guards.size() == nest.guard \
		and get_nodes_in_group(&"enemies").size() == guards.size() and spawner.near_count() == 0 \
		and guards.all(func(enemy: NelvarEnemy) -> bool:
			var gap := enemy.global_position.distance_to(nest.global_position)
			return enemy.guarding and gap >= ring.x - 1.0 and gap <= ring.y + 1.0)
	var before: Array[float] = []
	for enemy: NelvarEnemy in guards:
		before.append(enemy.global_position.distance_to(player.global_position))
	await _frames(40)
	var stood := true
	for i in guards.size():
		stood = stood and guards[i].global_position.distance_to(player.global_position) > before[i] - 4.0
	_check(placed and stood, "Guards: %d placed round the nest (%s), stood still: %s" % [guards.size(), placed, stood])
	player.global_position = nest.global_position - Vector2(NelvarNest.GUARD_NOTICE - 40.0, 0.0)
	await physics_frame
	await physics_frame
	_check(nest.guards.is_empty() and guards.all(func(enemy: NelvarEnemy) -> bool: return not enemy.guarding)
		and spawner.near_count() == guards.size(),
		"Guards woke when the player came near: %s" % [guards.map(func(enemy: NelvarEnemy) -> bool: return enemy.guarding)])
	for enemy in get_nodes_in_group(&"enemies"):
		enemy.queue_free()
	for node: Node in [nest, spawner, player]:
		node.queue_free()
	await _silence()


## The nests' looks of the other maps: each is hit over what it draws and takes its wound
## and its break.
var looks: Array[GDScript] = [NelvarRainBasin, NelvarGrassNest, NelvarSnagNest, NelvarMagmaClutch, NelvarSnowBurrow,
	NelvarSkaterClutch]


func _check_looks() -> void:
	var wrong: Array[String] = []
	for look_class: GDScript in looks:
		var look: NelvarNestLook = look_class.new()
		root.add_child(look)
		look.setup(12345)
		for i in 3:
			await process_frame
		look.set_wound(0.5)
		await process_frame
		look.set_broken()
		await process_frame
		var rect: Rect2 = look_class.drawn()
		if not look.broken or not rect.has_area() or rect.position.y >= 0.0:
			wrong.append(look_class.get_global_name())
		look.queue_free()
	await process_frame
	_check(wrong.is_empty(), "Nest looks that did not draw, wound and break: %s" % ", ".join(wrong))


## The player's real shot lands on the nest's foot and on what is drawn of it above
## (hit_rect), and passes once it is broken.
func _check_shots() -> void:
	var world := Node2D.new()
	root.add_child(world)
	var nest := NelvarNest.new()
	nest.kind = _kind()
	nest.hit_rect = Rect2(-60.0, -150.0, 120.0, 150.0)
	world.add_child(nest)
	nest.global_position = Vector2(600.0, 400.0)
	await physics_frame
	var landed: Array[bool] = []
	for aim: Vector2 in [Vector2.ZERO, Vector2(0.0, -120.0)]:
		var before := nest.health
		await _shoot(world, nest.global_position + aim + Vector2(-300.0, 0.0), Vector2.RIGHT)
		landed.append(nest.health < before)
	nest.take_damage(nest.max_health * 10.0)
	await physics_frame
	await physics_frame
	var shot := await _shoot(world, nest.global_position + Vector2(-300.0, 0.0), Vector2.RIGHT)
	_check(landed == [true, true] and shot,
		"Shots on the nest: foot, look landed %s; one passed it broken: %s" % [landed, shot])
	world.queue_free()
	await _silence()


## A wind shot from `from` along `direction`; true if it is still flying after 40 frames.
func _shoot(world: Node2D, from: Vector2, direction: Vector2) -> bool:
	var shot := SHOT_SCENE.instantiate() as Node2D
	world.add_child(shot)
	shot.call("setup", 10.0, 1.0, 0)
	shot.call("launch", from, direction)
	for i in 30:
		await physics_frame
	return is_instance_valid(shot) and not shot.is_queued_for_deletion()


func _hoppers() -> int:
	return get_nodes_in_group(&"enemies").filter(func(enemy: Node) -> bool:
		return enemy.scene_file_path == HOPPER_SCENE.resource_path).size()


func _check_thicket(count: int) -> void:
	var config := NelvarThicketConfig.new()
	var generator := NelvarThicketGenerator.new()
	var wrong: Array[String] = []
	for index in count:
		var data := generator.generate(config, 20261127 + index * 7919)
		if data == null:
			wrong.append("no map")
			continue
		var why := ""
		if data.nests.size() < config.nests.x or data.nests.size() > config.nests.y:
			why = "%d nests" % data.nests.size()
		var lair := data.beetle_lair
		for nest in data.nests:
			if nest.spot.distance_to(data.spawn_position) < config.nest_start_distance * 0.5 \
					or lair != null and nest.spot.distance_to(lair.spots[0]) < config.nest_lair_distance * 0.5:
				why = "near the start or the lair"
			var stand := nest.spot if not nest.bark.is_finite() else nest.spot + Vector2.DOWN * (nest.radius + 50.0)
			if data.water_at(stand, 0.0) or data.is_blocked(stand, NelvarPlayer.BODY_RADIUS):
				why = "nowhere to stand by it"
			if nest.kind == NelvarThicketData.Nest.Kind.ANTS and data.trail_clearance(nest.spot) < nest.radius:
				why = "the ants' hill on a trail"
		var crowded := _crowded(data.nests, ceili(config.nests.y / 2.0), config.nest_apart, config.nest_same_apart)
		if crowded != "":
			why = crowded
		if why != "":
			wrong.append("%d (%s)" % [data.world_seed, why])
	_check(wrong.is_empty(), "Nests misplaced in the forest: %s" % ", ".join(wrong))


func _frames(frames: int) -> void:
	for i in frames:
		await physics_frame


## No more than `most` nests of a kind, all far enough from each other, further from those of
## their own kind (half the distances at worst); "" or why not.
func _crowded(nests: Array, most: int, apart: float, same_apart: float) -> String:
	var of_kind := {}
	for i in nests.size():
		of_kind[nests[i].kind] = of_kind.get(nests[i].kind, 0) + 1
		if of_kind[nests[i].kind] > most:
			return "more than %d of a kind" % most
		for k in i:
			var least := same_apart if nests[i].kind == nests[k].kind else apart
			if nests[i].spot.distance_to(nests[k].spot) < least * 0.5:
				return "too close together"
	return ""


## What the nests of the islands, the volcano and the cave share: `counts` of them, `most` of
## a kind, far enough from the start and the lair (half the distances at worst) and from each
## other; "" or why not.
func _spread(nests: Array, start: Vector2, lair: Vector2, counts := NelvarNestPlaces.COUNT, most := 2) -> String:
	if nests.size() < counts.x or nests.size() > counts.y:
		return "%d nests" % nests.size()
	for nest: Variant in nests:
		if nest.spot.distance_to(start) < NelvarNestPlaces.START * 0.5 \
				or lair.is_finite() and nest.spot.distance_to(lair) < NelvarNestPlaces.LAIR * 0.5:
			return "near the start or the lair"
	return _crowded(nests, most, NelvarNestPlaces.APART, NelvarNestPlaces.SAME_APART)


func _check_islands(count: int) -> void:
	var config: NelvarWorldConfig = load("res://locations/air/islands/world_config.tres")
	var forest_config: NelvarForestConfig = load("res://locations/air/islands/forest_config.tres")
	var prop_config: NelvarPropConfig = load("res://locations/air/islands/prop_config.tres")
	var wrong: Array[String] = []
	for index in count:
		var world := NelvarWorldGenerator.new().generate(config, 20261127 + index * 7919)
		if world == null:
			wrong.append("no map")
			continue
		var forest := NelvarForestGenerator.new().generate(world, forest_config)
		var props := NelvarPropGenerator.new().generate(world, forest, forest_config, prop_config)
		NelvarPropGenerator.place_shed(world, forest, props, 1.0)
		NelvarPropGenerator.place_marks(world, forest, props)
		NelvarPropGenerator.place_nests(world, forest, props, forest_config)
		var why := _spread(world.nests, world.spawn_position,
			world.jelly_lair.clearing if world.jelly_lair != null else Vector2.INF)
		for nest in world.nests:
			if nest.island_id == world.island_at(world.spawn_position) or world.island_at(nest.spot) != nest.island_id:
				why = "on the start's island"
			if not world.is_firm(nest.spot, nest.radius) or not forest.has_clearance(nest.spot, nest.radius) \
					or not props.has_clearance(nest.spot, nest.radius):
				why = "not on firm open ground"
		if why != "":
			wrong.append("%d (%s)" % [world.world_seed, why])
	_check(wrong.is_empty(), "Nests misplaced on the islands: %s" % ", ".join(wrong))


func _check_crater(count: int) -> void:
	var config := NelvarCraterConfig.new()
	var generator := NelvarCraterGenerator.new()
	var wrong: Array[String] = []
	for index in count:
		var data := generator.generate(config, 20261127 + index * 7919)
		if data == null:
			wrong.append("no map")
			continue
		var why := _spread(data.nests, data.spawn_position, data.giant_lair.rest if data.giant_lair != null else Vector2.INF)
		for nest in data.nests:
			var floe := nest.floe
			if floe != null and (not floe.broad or floe.sinks()):
				why = "on a floe that is not broad or sinks"
			if nest.kind == NelvarCraterData.Nest.Kind.PTERODACTYL:
				var ground := data.is_open_ground(nest.spot, nest.radius) if floe == null else data.land_at(nest.spot, floe) >= nest.radius
				if not ground or data.hits_solid(nest.spot, nest.radius):
					why = "the snag not on open rock or a floe"
				continue
			# The clutch: in the lava, firm ground before it, open lava behind it for the sharks.
			var out := nest.spot.direction_to(nest.shore) if nest.shore.is_finite() else Vector2.ZERO
			var shore := data.is_open_ground(nest.shore, 16.0) if floe == null else data.land_at(nest.shore, floe) >= 16.0
			if data.land_at(nest.spot, floe) >= 0.0 or data.lava_depth(nest.spot) <= 0.0 or out == Vector2.ZERO or not shore \
					or data.hits_solid(nest.shore, NelvarPlayer.BODY_RADIUS) \
					or not data.can_swim_at(nest.spot - out * (nest.radius + NelvarNest.RELEASE_OUT), 28.0):
				why = "the clutch not by the shore in open lava"
		if why != "":
			wrong.append("%d (%s)" % [data.world_seed, why])
	_check(wrong.is_empty(), "Nests misplaced on the volcano: %s" % ", ".join(wrong))


const CAVE_CELL := 24.0


func _check_cave(count: int) -> void:
	var config := NelvarCaveConfig.new()
	var generator := NelvarCaveGenerator.new()
	var wrong: Array[String] = []
	for index in count:
		var data := generator.generate(config, 20261127 + index * 7919)
		if data == null:
			wrong.append("no map")
			continue
		var lair := data.beast_lair
		var why := _spread(data.nests, data.spawn_position, lair.rest if lair != null else Vector2.INF,
			config.nests)
		var walked := _cave_walked(data)
		for nest in data.nests:
			if nest.hall == data.start_hall or lair != null and nest.hall == lair.hall:
				why = "in the start's or the beast's hall"
			if not data.has_clearance(nest.spot, nest.radius) or data.lake_depth(nest.spot) > -nest.radius \
					or not walked.has(Vector2i((nest.spot / CAVE_CELL).floor())):
				why = "not on open floor walked to"
		if why != "":
			wrong.append("%d (%s)" % [data.world_seed, why])
	_check(wrong.is_empty(), "Nests misplaced in the ice cave: %s" % ", ".join(wrong))


## The cells of the cave's floor walked to from the start (a flood over a grid of
## CAVE_CELL; melting ice, the drops and the water closed).
func _cave_walked(data: NelvarCaveData) -> Dictionary:
	var start := Vector2i((data.spawn_position / CAVE_CELL).floor())
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var i := 0
	while i < queue.size():
		var at := queue[i]
		i += 1
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := at + step
			if seen.has(next):
				continue
			var point := (Vector2(next) + Vector2(0.5, 0.5)) * CAVE_CELL
			if not data.bounds.has_point(point) or not data.has_clearance(point, NelvarPlayer.BODY_RADIUS) \
					or data.melt_depth(point) > 0.0:
				continue
			seen[next] = true
			queue.append(next)
	return seen
