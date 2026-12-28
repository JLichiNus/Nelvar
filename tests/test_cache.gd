extends "res://tests/support/nelvar_test.gd"
## Тайник (GDD §3.9), in the ice cave: the generator puts its grotto far from the start, two
## Линьки at the foot of its north face and the Источник, all on open floor walked to; no
## Mark, nest, the map's own Линька nor anything solid in it; with a chance of 0, none. On
## the sealed walls the mouth is ice and the way on foot does not reach the Источник (on the
## open walls it does); the prisms stand on floor walked to, the first in a shaft of sun,
## and turned right their light falls on the chain and stops on the mouth, as they start it
## does not, and turned any way it reaches the mouth through no fewer than three. The Источник heals only the one standing in it, no more than it holds and with
## no adaptation; the hint sounds once a while, with its line the first time, and no more
## once Тайник is found; a held one is silent. A real shot turns a prism a step toward
## pointing away from the Wanderer. The cave scene, forced to have one, plays on the sealed
## walls with the grotto hidden; its prisms turned right, the light melts the mouth and the
## ice thaws open. The things at the map's other walls stay as on the same seeds without it,
## and none sticks out of the ice that seals it.
## Run: godot --headless --path . --script tests/test_cache.gd -- --seeds=4

const PLAYER_SCENE := preload("res://player/player.tscn")
const SHOT_SCENE := preload("res://attacks/wind_projectile/wind_projectile.tscn")
const CELL := 24.0
## What stands at the foot of the walls all over the map.
const AT_WALLS: Array[int] = [NelvarIceData.Kind.DRIFT, NelvarIceData.Kind.ICE_BLOCK, NelvarIceData.Kind.EMBEDDED]


## A map's say(), counted.
class SayStub:
	extends Node
	var said: Array[String] = []

	func say(text: String, _hold := -1.0, _delay := 0.0) -> void:
		said.append(text)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_generator(maxi(1, arg_int("seeds", 4)))
	var player: NelvarPlayer = PLAYER_SCENE.instantiate()
	root.add_child(player)
	await process_frame
	await _check_spring(player)
	await _check_hint(player)
	await _check_prism(player)
	player.queue_free()
	await process_frame
	await _check_scene()
	_finish("%d checks; Тайник lies frozen shut far from the start with its Источник and two Линьки, the prisms' light melts it open, it heals and hints as it should" % _checks)


func _check_generator(count: int) -> void:
	var config := NelvarCaveConfig.new()
	config.cache_chance = 1.0
	var generator := NelvarCaveGenerator.new()
	var placed := 0
	var wrong: Array[String] = []
	var with_cache := {}
	var without := {}
	var sticking := 0
	for index in count:
		var data := generator.generate(config, 20261127 + index * 7919)
		if data == null or data.cache == null:
			continue
		placed += 1
		var why := _misplaced(data, config)
		if why != "":
			wrong.append("%d (%s)" % [data.world_seed, why])
		_count_at_walls(data, with_cache)
		sticking += _sticking(data)
		config.cache_chance = 0.0
		_count_at_walls(generator.generate(config, data.world_seed), without)
		config.cache_chance = 1.0
	_check(placed == count, "Тайник missing on %d of %d seeds with a chance of 1" % [count - placed, count])
	_check(wrong.is_empty(), "Тайник misplaced: %s" % ", ".join(wrong))
	_check(sticking == 0 and AT_WALLS.all(func(kind: int) -> bool:
			return with_cache.get(kind, 0) > 0 and with_cache[kind] >= without.get(kind, 0) * 0.5),
		"With Тайник the things at the walls (by kind) are %s, without %s; %d stick out of the sealed ice" % [
			with_cache, without, sticking])
	config.cache_chance = 0.0
	var none := generator.generate(config, 20261127)
	_check(none != null and none.cache == null and none.cache_hall == -1, "Тайник came with a chance of 0")
	var chance := NelvarCaveConfig.new().cache_chance
	_check(chance >= 0.08 and chance <= 0.12, "Тайник's chance is not about one map in ten: %s" % chance)


## Adds the things of AT_WALLS on the map to `counts`, by kind.
func _count_at_walls(data: NelvarCaveData, counts: Dictionary) -> void:
	for thing in data.things:
		if thing.kind in AT_WALLS:
			counts[thing.kind] = counts.get(thing.kind, 0) + 1


## The things on the floor of the sealed walls whose footprint reaches into the ice that
## seals Тайник (floor on the open walls).
func _sticking(data: NelvarCaveData) -> int:
	var count := 0
	for thing in data.things:
		data.set_walls(data.cache.sealed)
		if data.wall_depth(thing.position) > 0.0:
			continue
		var frozen: Array[Vector2] = []
		for k in 32:
			var point := thing.position + Vector2.from_angle(TAU * (k % 16) / 16.0) * thing.spread() * (1.0 if k < 16 else 0.5)
			if data.wall_depth(point) > 0.0:
				frozen.append(point)
		data.set_walls(data.cache.open)
		if frozen.any(func(point: Vector2) -> bool: return data.wall_depth(point) <= 0.0):
			count += 1
	data.set_walls(data.cache.open)
	return count


## Why `data`'s Тайник is out of place ("" when it is not).
func _misplaced(data: NelvarCaveData, config: NelvarCaveConfig) -> String:
	var cache := data.cache
	var hall := data.halls[cache.hall]
	var shape := hall.shape
	if hall.zone != NelvarCaveData.Zone.GROTTO or cache.sheds.size() != 2:
		return "not a grotto with two Линьки"
	var walked := _walked(data)
	var spots: Array[Vector2] = [cache.spring]
	for shed in cache.sheds:
		spots.append(shed.spot)
		if data.wall_depth(shed.base + Vector2(0.0, -16.0)) <= 0.0 or data.wall_depth(shed.base + Vector2(0.0, 16.0)) >= 0.0:
			return "an ice cast off the north face"
	for spot in spots:
		if spot.distance_to(data.spawn_position) < config.cache_start_distance:
			return "too near the start"
		if shape.signed_distance(spot) <= 0.0 or not data.has_clearance(spot, 36.0) \
				or not walked.has(Vector2i((spot / CELL).floor())):
			return "not on open floor in the grotto walked to"
	var source := cache.prisms[0].spot if not cache.prisms.is_empty() else Vector2.INF
	if cache.prisms.size() < config.cache_prisms or cache.shaft < 0 or data.sun_at(source) < 0.5:
		return "%d prisms, the first in the sun: %s" % [cache.prisms.size(), data.sun_at(source) if source.is_finite() else 0.0]
	for prism in cache.prisms:
		if not walked.has(Vector2i((prism.spot / CELL).floor())):
			return "a prism off the floor walked to"
	for mark in data.marks:
		if mark.hall == cache.hall:
			return "a Mark in it"
	for nest in data.nests:
		if nest.hall == cache.hall:
			return "a nest in it"
	if data.shed != null and data.shed.hall == cache.hall:
		return "the map's Линька in it"
	for thing in data.things:
		if thing.solid and shape.signed_distance(thing.position) > 0.0:
			return "something solid stands in it"
	# Sealed: the mouth is ice, the way on foot stops there, the light turned right melts it.
	data.path_origin = cache.mouth - cache.inward * 40.0
	data.set_walls(cache.sealed)
	var inside := data.wall_depth(cache.mouth + cache.inward * 8.0)
	var closed := data.path_distance(cache.spring)
	var right := data.trace_light(cache.solution())
	var start := data.trace_light(cache.start_turns())
	var fewest := data.fewest_to_mouth(2)
	data.set_walls(cache.open)
	var open := data.path_distance(cache.spring)
	if inside <= 0.0 or data.wall_depth(cache.mouth + cache.inward * 8.0) >= 0.0:
		return "the mouth is not sealed ice over the open way"
	if closed < INF or open == INF:
		return "the way on foot to the spring: %s sealed, %s open" % [closed, open]
	if not right.on_mouth or right.lit.size() < config.cache_prisms or start.on_mouth:
		return "the light turned right: on the mouth %s, %d lit; as it starts on the mouth %s" % [
			right.on_mouth, right.lit.size(), start.on_mouth]
	if fewest < 3:
		return "the light reaches the mouth through only %d prisms" % fewest
	return ""


## The cells of the floor walked to from the start (the walls only: Тайник's wall is not in
## them).
func _walked(data: NelvarCaveData) -> Dictionary:
	var start := Vector2i((data.spawn_position / CELL).floor())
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
			var point := (Vector2(next) + Vector2(0.5, 0.5)) * CELL
			if not data.bounds.has_point(point) or not data.has_clearance(point, NelvarPlayer.BODY_RADIUS) \
					or data.melt_depth(point) > 0.0:
				continue
			seen[next] = true
			queue.append(next)
	return seen


## Outside it heals nothing; standing in it, RATE of the maximum a second, no adaptation;
## in all no more than POOL, then it is spent.
func _check_spring(player: NelvarPlayer) -> void:
	var director: NelvarMutationDirector = player.get_node("Mutations")
	director.per_second = 0.0
	var spring := NelvarSpring.new()
	root.add_child(spring)
	spring.global_position = player.global_position + Vector2(300.0, 0.0)
	var whole := player.get_max_health()
	player.health = whole * 0.1
	await _wait_frames(30)
	_check(is_equal_approx(player.health, whole * 0.1), "The spring healed one standing outside it")
	var adaptation := director.adaptation
	player.global_position = spring.global_position
	await _wait_frames(60)
	var healed := (player.health - whole * 0.1) / whole
	_check(healed > NelvarSpring.RATE * 0.8 and healed < NelvarSpring.RATE * 1.2 and director.adaptation == adaptation,
		"A second in the spring healed %.3f of the maximum (not %.2f) and gave %.2f adaptation" % [
			healed, NelvarSpring.RATE, director.adaptation - adaptation])
	await _wait_frames(400)
	healed = (player.health - whole * 0.1) / whole
	_check(spring.spent and absf(healed - NelvarSpring.POOL) < 0.01,
		"The spring gave %.3f of the maximum in all (holds %.2f), spent: %s" % [healed, NelvarSpring.POOL, spring.spent])
	spring.queue_free()
	player.global_position = Vector2.ZERO
	await process_frame


## The hint: its sound and line once, then the sound alone; none once found, none while held.
func _check_hint(player: NelvarPlayer) -> void:
	var map := SayStub.new()
	root.add_child(map)
	var inside := Rect2(Vector2(4000.0, 4000.0), Vector2(200.0, 200.0))
	var cache := NelvarCache.new()
	cache.map = map
	cache.text = "Где-то здесь тепло"
	cache.chime = load("res://assets/audio/sfx/cache_chime_ice.wav")
	cache.contains = func(point: Vector2) -> bool: return inside.has_point(point)
	root.add_child(cache)
	cache._wait = 0.1
	await _wait_frames(12)
	var first := cache.hints
	cache._wait = 0.0
	await _wait_frames(3)
	_check(first == 1 and cache.hints == 2 and map.said.size() == 1 and map.said[0] == cache.text,
		"The hint sounded %d then %d times, said %s" % [first, cache.hints, map.said])
	player.global_position = inside.get_center()
	await _wait_frames(3)
	cache._wait = 0.0
	await _wait_frames(3)
	_check(cache.found and cache.hints == 2, "Found, Тайник still hints (%d) or is not found" % cache.hints)
	var held := NelvarCache.new()
	held.held = true
	held.contains = cache.contains
	root.add_child(held)
	held._wait = 0.0
	await _wait_frames(3)
	held.release()
	await _wait_frames(3)
	_check(held.hints == 0, "A held Тайник hinted, or hinted at once after release")
	player.global_position = Vector2.ZERO
	held.queue_free()
	cache.queue_free()
	map.queue_free()
	await _silence()


## A real shot from the Wanderer's side turns a prism a step toward pointing away from them.
func _check_prism(player: NelvarPlayer) -> void:
	var world := Node2D.new()
	root.add_child(world)
	var prism := NelvarSunPrism.new()
	prism.setup(2, 1)
	world.add_child(prism)
	prism.global_position = player.global_position + Vector2(200.0, 0.0)
	await _wait_frames(2)
	await _shoot(world, player.global_position + Vector2(40.0, -NelvarSunPrism.HEART), Vector2.RIGHT)
	_check(prism.turn == 1, "A shot from the west turned a prism pointing south to %d, not 1 (toward east)" % prism.turn)
	world.queue_free()
	await _silence()


## A wind shot from `from` along `direction`; true if it is still flying after 30 frames.
func _shoot(world: Node2D, from: Vector2, direction: Vector2) -> bool:
	var shot := SHOT_SCENE.instantiate() as Node2D
	world.add_child(shot)
	shot.call("setup", 10.0, 1.0, 0)
	shot.call("launch", from, direction)
	await _wait_frames(30)
	return is_instance_valid(shot) and not shot.is_queued_for_deletion()


## The cave forced to have one: its prisms and light, the two Линьки with their ice casts, the
## spring, the hint; the map on the sealed walls with the grotto hidden and silent and the
## light off the mouth. The prisms turned right, the light lands on the mouth, the prisms
## lock and it melts; the ice thaws
## open, the grotto shows, and the player in it finds Тайник.
func _check_scene() -> void:
	NelvarCache.forced = true
	var game = load("res://locations/ice/cave/cave.tscn").instantiate()
	game.visit = NelvarVisit.standalone(game.definition, 20261127)
	root.add_child(game)
	game.finish_painting()
	current_scene = game
	await _wait_frames(2)
	var data: NelvarCaveData = game.data
	_check(data != null and data.cache != null, "The forced cave has no Тайник")
	if data == null or data.cache == null:
		NelvarCache.forced = false
		game.queue_free()
		return
	game.enemy_spawner.set_process(false)
	var sheds: Array = game.cache_sheds
	var beam: NelvarSunBeam = game.sun_beam
	_check(game.cache != null and game.spring != null and beam != null
		and game.cache_prisms.size() == data.cache.prisms.size()
		and sheds.size() == 2 and sheds.all(func(shed: NelvarShed) -> bool: return shed.look is NelvarIceCast)
		and data.sdf == data.cache.sealed and not game.spring.visible and game.spring.held
		and sheds.all(func(shed: NelvarShed) -> bool: return shed.held) and not beam.light.on_mouth
		and not NelvarCache.forced,
		"The cave did not build its Тайник whole and sealed, or left the next one forced")
	_check(sheds.all(func(shed: NelvarShed) -> bool: return not shed.look.is_lit()),
		"The ice casts' light shows through the sealed ice")
	beam.solve()
	await _wait_frames(20)
	var first: NelvarSunPrism = game.cache_prisms[0]
	var turn := first.turn
	first.take_damage(10.0)
	_check(beam.light.on_mouth and beam.melt > 0.0 and beam.solved and first.locked and first.turn == turn,
		"Turned right, the light does not melt the mouth (on it %s, melt %.2f) or the prisms still turn (locked %s)" % [
		beam.light.on_mouth, beam.melt, first.locked])
	beam.thaw()
	for _i in 600:
		if game._thaw < 0.0 and beam.opened:
			break
		await process_frame
	# The walls' bodies made again near the ice only: the same as all of them made anew.
	var lines := NelvarCaveWalls.segments(data)
	var bodies := {}
	for body: StaticBody2D in game.wall_bodies:
		bodies[String(body.name)] = (body.get_child(0) as CollisionShape2D).shape.segments
	var same := bodies.size() == lines.size()
	for key: Vector2i in lines:
		same = same and bodies.get("Walls_%d_%d" % [key.x, key.y]) == lines[key] and game._wall_lines[key] == lines[key]
	_check(same, "Thawed, the walls' bodies are not those of the open walls")
	for _i in 90:
		await physics_frame
	_check(data._paths == null or data._paths._walkable == NelvarCavePaths.new(data)._walkable and not data._paths._stale,
		"Thawed, the way on foot is not the open walls'")
	var player: NelvarPlayer = game.player
	await _place(player, data.cache.spring)
	_check(beam.opened and data.sdf == data.cache.open and game.spring.visible and not game.spring.held
		and game.cache.found,
		"Melted, the ice did not thaw open (opened %s, open walls %s, spring shown %s), or the player inside did not find Тайник" % [
			beam.opened, data.sdf == data.cache.open, game.spring.visible])
	sheds[0].look.set_spent()
	_check(not sheds[0].look.is_lit() and sheds[1].look.is_lit(),
		"Thawed, an ice cast has no light, or a spent one keeps it")
	game.queue_free()
	await _silence()
