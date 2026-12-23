extends "res://tests/support/nelvar_test.gd"
## Тайник of the giant forest (GDD §3.9, «Цепочка дождевиков»): the generator puts the bud at
## a giant's south foot no nearer the start than 1500, under the hollow; from where the old
## puffballs lie at first no rooted one's chain reaches the bud, from their places the fuse's
## does; the first of the chain and more are loose (3 to 5 in all), one or two rooted ones stand
## off it; no puffball of the forest's within 330 of them, no Mushroom within 380, nothing
## solid on their places; the room far below the floor holds the Источник and two Линьки;
## with a chance of 0, none. The forest scene, forced to have one: a real shot rolls a loose
## one away from the Wanderer; with the loose ones on their places a popped fuse runs the
## chain to the bud, which grows; a real shot pops a rooted one and its cloud pops its
## neighbour, the forest's own cloud pops none; on the cap the Wanderer is thrown into the
## room (Тайник found, no enemy comes), and the hole in its far wall sets them on the ground
## before the trunk, unhurt.
## Run: godot --headless --path . --script tests/test_cache_thicket.gd -- --seeds=4

const SHOT_SCENE := preload("res://attacks/wind_projectile/wind_projectile.tscn")
const SEED := 20261127


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_generator(maxi(1, arg_int("seeds", 4)))
	await _check_scene()
	_finish("%d checks; the forest's Тайник: the chain of old puffballs to the bud, the agaric's cap into the hollow and out" % _checks)


func _check_generator(count: int) -> void:
	var config: NelvarThicketConfig = load("res://locations/earth/thicket/thicket_config.tres").duplicate()
	config.cache_chance = 1.0
	var placed := 0
	var wrong: Array[String] = []
	for index in count:
		var data := NelvarThicketGenerator.new().generate(config, SEED + index * 7919)
		if data == null or data.cache == null:
			continue
		placed += 1
		var why := _misplaced(data, config)
		if why != "":
			wrong.append("%d (%s)" % [data.world_seed, why])
	_check(placed == count, "Тайник missing on %d of %d seeds with a chance of 1" % [count - placed, count])
	_check(wrong.is_empty(), "Тайник misplaced: %s" % ", ".join(wrong))
	config.cache_chance = 0.0
	var none := NelvarThicketGenerator.new().generate(config, SEED)
	_check(none.cache == null, "Тайник came with a chance of 0")
	var chance: float = load("res://locations/earth/thicket/thicket_config.tres").cache_chance
	_check(chance >= 0.08 and chance <= 0.12, "Тайник's chance is not about one map in ten: %s" % chance)


## Why `data`'s Тайник is out of place ("" when it is not).
func _misplaced(data: NelvarThicketData, config: NelvarThicketConfig) -> String:
	var cache := data.cache
	var giant := data.giants[cache.giant]
	if cache.bud.distance_to(data.spawn_position) < config.cache_start_distance:
		return "the bud %.0f from the start" % cache.bud.distance_to(data.spawn_position)
	if absf(cache.hollow.x - cache.bark.x) > 0.5 or cache.bud.y <= cache.bark.y or giant.edge_distance(cache.bark) > giant.radius * 0.17:
		return "the bud is not at the giant's foot under its hollow"
	var reach := config.chain_reach + 5.0
	if NelvarThicketData.chain_reaches(cache.points(false), cache.rooted(), cache.bud, reach):
		return "a rooted one's chain reaches the bud as they lie"
	if not NelvarThicketData.chain_reaches(cache.points(true), PackedInt32Array([cache.fuse()]), cache.bud, reach):
		return "the fuse's chain does not reach the bud from their places"
	var loose := 0
	var spurs := 0
	for puff in cache.puffs:
		loose += 1 if puff.loose else 0
		spurs += 1 if puff.spur else 0
		for point: Vector2 in [puff.start, puff.place]:
			if data.is_blocked(point, puff.radius * 0.6) or data.water_at(point, 0.0):
				return "an old puffball on something solid or in the water at %s" % point.round()
	if not cache.puffs[0].loose or loose < config.chain_loose.x or loose > config.chain_loose.y or spurs < 1 or spurs > 2:
		return "%d loose (the first: %s), %d off the chain" % [loose, cache.puffs[0].loose, spurs]
	for puffball in data.puffballs:
		if data.cache_at(puffball.center, config.cache_puffball_gap - 70.0 - 1.0):
			return "a puffball at %s by the chain" % puffball.center.round()
	for mushroom in data.mushrooms:
		if data.cache_at(mushroom.center, config.cache_mushroom_gap - 70.0 - 1.0):
			return "a Mushroom at %s by the chain" % mushroom.center.round()
	if not cache.in_room(cache.spring) or cache.sheds.size() != 2 \
			or cache.sheds.any(func(shed: NelvarThicketData.Shed) -> bool: return not cache.in_room(shed.spot)):
		return "the Источник or the Линьки are not in the room"
	if cache.room.y - NelvarThicketData.Cache.ROOM_AXES.y < data.bounds.end.y + 1000.0:
		return "the room is not far below the floor"
	return ""


## The forest forced to have Тайник, played through.
func _check_scene() -> void:
	NelvarCache.forced = true
	var game = load("res://locations/earth/thicket/thicket.tscn").instantiate()
	game.visit = NelvarVisit.standalone(game.definition, SEED)
	root.add_child(game)
	current_scene = game
	await _wait_frames(2)
	var data: NelvarThicketData = game.data
	_check(data != null and data.cache != null, "The forced forest has no Тайник")
	if data == null or data.cache == null:
		NelvarCache.forced = false
		game.queue_free()
		return
	game.enemy_spawner.set_process(false)
	var spec := data.cache
	var old: NelvarOldPuffballs = game.old_puffballs
	var bud: NelvarSleepingBud = game.bud
	_check(old != null and old.balls.size() == spec.puffs.size() and bud != null and not bud.is_dead()
		and game.spring != null and game.cache_sheds.size() == 2 and game.cache != null and not NelvarCache.forced,
		"The forest did not build its Тайник whole, the bud asleep, or left the next one forced")
	var player: NelvarPlayer = game.player
	# A real shot rolls a loose one away from the Wanderer.
	var ball: NelvarOldPuffballs.Ball = old.balls[0]
	var lies := ball.global_position
	var way := lies.direction_to(spec.puffs[0].place)
	await _place(player, lies - way * (ball.spec.radius + 40.0))
	_shoot(game, lies - way * (ball.spec.radius + 10.0) + Vector2.UP * 10.0, way)
	await _wait_frames(60)
	var moved := ball.global_position - lies
	_check(moved.length() > NelvarOldPuffballs.ROLL_REACH * 0.6 and moved.normalized().dot(way) > 0.7 and ball.is_whole(),
		"A real shot moved a loose one %s (away from the Wanderer is %s)" % [moved.round(), way.round()])
	# The loose ones on their places: the fuse's chain runs to the bud and it grows.
	await _place(player, data.spawn_position)
	bud.solve()
	old.burst(old.balls[spec.fuse()])
	await _wait_frames(roundi((NelvarOldPuffballs.CHAIN_DELAY * (spec.puffs.size() + 1) + NelvarSleepingBud.WAKE_TIME) * 60.0) + 30)
	_check(bud.is_dead(), "The chain from the fuse did not grow the bud (%d popped)" % old.bursts)
	# The forest's own cloud pops no old one; an old one's pops its neighbour.
	var pair := _rooted_pair(old)
	await _fast_wait(NelvarOldPuffballs.REGROW + NelvarOldPuffballs.SWELL_BACK + NelvarOldPuffballs.SPORE_PROOF + 0.5)
	if pair.is_empty():
		_skip("no two rooted old puffballs within reach of each other")
	else:
		var near: NelvarOldPuffballs.Ball = old.balls[pair[0]]
		var next: NelvarOldPuffballs.Ball = old.balls[pair[1]]
		game.spore_clouds.add(near.global_position, 150.0, 2.0, 0.0, 0.0)
		await _wait_frames(60)
		_check(near.is_whole() and next.is_whole(), "A cloud of the forest's own puffball popped an old one")
		var from := near.global_position + near.global_position.direction_to(next.global_position) * -(near.spec.radius + 50.0)
		await _place(player, from)
		_shoot(game, from + from.direction_to(near.global_position) * 20.0 + Vector2.UP * 10.0, from.direction_to(near.global_position))
		await _wait_frames(roundi(NelvarOldPuffballs.CHAIN_DELAY * 60.0) + 40)
		_check(not near.is_whole() and not next.is_whole(), "A real shot did not pop a rooted one, or its cloud not its neighbour")
	# On the cap: up into the hollow, into the room.
	await _fast_wait(6.0)
	await _place(player, spec.bud + NelvarSleepingBud.CAP_CENTER)
	await _wait_frames(roundi((game.CAP_HOLD + 0.12 + game.HOLLOW_RISE + game.HOLLOW_FADE + 0.4) * 60.0) + 30)
	_check(game.inside and game.cache.found and spec.in_room(player.global_position) and not game.carried
		and not game.enemy_spawner.is_processing(),
		"The cap did not throw the Wanderer into the room (at %s)" % player.global_position.round())
	_check(spec.in_room(game.spring.global_position) and game.cache_sheds.all(func(shed: NelvarShed) -> bool:
		return spec.in_room(shed.global_position)), "The Источник or the Линьки are not in the room")
	# Out by the hole in the far wall: onto the ground before the trunk, unhurt.
	await _fast_wait(1.0)
	var health := player.health
	await _place(player, spec.exit() + Vector2.DOWN * 26.0)
	await _wait_frames(roundi((game.HOLLOW_FADE + 0.25 + game.HOLLOW_FALL + game.HOLLOW_HOP) * 60.0) + 30)
	_check(not game.inside and not game.carried and player.global_position.distance_to(spec.landing) < 10.0
		and player.health >= health and game.enemy_spawner.is_processing(),
		"The hole did not set the Wanderer unhurt by the trunk (%.0f off, health %.0f of %.0f)" % [
			player.global_position.distance_to(spec.landing), player.health, health])
	game.queue_free()
	await _silence()


## Two rooted old puffballs within reach of each other (a spur and the one it grows from).
func _rooted_pair(old: NelvarOldPuffballs) -> Array[int]:
	for a in old.balls:
		for b in old.balls:
			if a != b and not a.spec.loose and not b.spec.loose and not a.spec.fuse \
					and a.global_position.distance_to(b.global_position) < old.reach - 10.0:
				if a.spec.spur:
					return [a.index, b.index]
	return []


## A real shot of the Wanderer's from `at` toward `way`.
func _shoot(game: Node, at: Vector2, way: Vector2) -> void:
	var shot := SHOT_SCENE.instantiate() as Node2D
	game.actors.add_child(shot)
	shot.call("setup", 10.0, 1.0, 0)
	shot.call("launch", at, way)
