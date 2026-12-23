extends "res://tests/support/nelvar_test.gd"
## Тайник of the volcano (GDD §3.9, "Лавовый пузырь"): the generator puts the real lava bubble
## no nearer the start than 1500 and two to four empty ones; the real one has all three signs,
## each empty one lacks one at least; the shore seam lies by lava a Fire Shark swims in, the
## far ones out of a bite's reach and in a spit's of deep lava; with a chance of 0, none. The
## volcano scene, forced to have one: a bubble is solid, a real shot does not burn a seam, a
## clot falling on a far seam burns it, a shark's lunge over the shore seam burns it and breaks
## off there; three seams burnt, the roof falls in and one walks onto its flat base from any side, where
## Тайник is found; an empty bubble bursts with lava; the old shark does not die and comes to
## the bubble the Wanderer is by.
## Run: godot --headless --path . --script tests/test_cache_volcano.gd -- --seeds=4

const SHOT_SCENE := preload("res://attacks/wind_projectile/wind_projectile.tscn")
const SPIT_SCENE := preload("res://enemies/shark/magma_spit.tscn")
const SHARK_SCENE := preload("res://enemies/shark/shark.tscn")
const Seam = NelvarCraterData.Bubble.Seam

## Тайник does not fit on about one map in fifteen even with a chance of 1: the
## default four seeds from this one are ones where it does.
const SEED := 20269046


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_generator(maxi(1, arg_int("seeds", 4)))
	await _check_scene()
	_finish("%d checks; the volcano's Тайник hides in one of its lava bubbles, opened by the Fire Shark's fire" % _checks)


func _check_generator(count: int) -> void:
	var config: NelvarCraterConfig = load("res://locations/fire/crater/crater_config.tres").duplicate()
	config.cache_chance = 1.0
	var generator := NelvarCraterGenerator.new()
	var placed := 0
	var on_floes := 0
	var wrong: Array[String] = []
	for index in count:
		var data := generator.generate(config, SEED + index * 7919)
		if data == null or data.cache == null:
			continue
		placed += 1
		on_floes += data.bubbles.filter(func(bubble: NelvarCraterData.Bubble) -> bool: return bubble.floe != null).size()
		var why := _misplaced(data)
		if why != "":
			wrong.append("%d (%s)" % [data.world_seed, why])
	_check(placed == count, "Тайник missing on %d of %d seeds with a chance of 1" % [count - placed, count])
	_check(wrong.is_empty(), "Тайник misplaced: %s" % ", ".join(wrong))
	_check(on_floes > 0, "No lava bubble at a floe's edge in %d maps" % count)
	config.cache_chance = 0.0
	var none := generator.generate(config, SEED)
	_check(none != null and none.cache == null and none.bubbles.is_empty(), "Тайник came with a chance of 0")
	var chance := NelvarCraterConfig.new().cache_chance
	_check(chance >= 0.08 and chance <= 0.12, "Тайник's chance is not about one map in ten: %s" % chance)


## Why `data`'s bubbles are out of place ("" when they are not).
func _misplaced(data: NelvarCraterData) -> String:
	var real := data.cache.bubble
	if data.bubbles[0] != real or not real.real or real.center.distance_to(data.spawn_position) < 1500.0:
		return "the real bubble is not first or is near the start"
	if data.bubbles.size() < 3 or data.bubbles.size() > 5:
		return "%d empty bubbles" % (data.bubbles.size() - 1)
	if real.signs() != 3:
		return "the real bubble has %d signs" % real.signs()
	var floes := {}
	for bubble in data.bubbles:
		if not bubble.real and bubble.signs() > 2:
			return "an empty bubble has every sign"
		if bubble.floe != null:
			if not bubble.floe.broad or bubble.floe.sinks() or floes.has(bubble.floe):
				return "a bubble on a floe that is not broad, sinks or holds another"
			floes[bubble.floe] = true
		var land := data.land_at(bubble.seams[Seam.SHORE], bubble.floe)
		if land > 66.0 or _deep_lava(data, bubble.stands[Seam.SHORE], 0.0, 110.0, 12.0) == 0:
			return "the shore seam is %.0f from the lava, no lava to lunge from" % land
		for far in [Seam.FAR_A, Seam.FAR_B]:
			var stand := bubble.stands[far]
			if data.land_at(stand, bubble.floe) < 140.0 or _deep_lava(data, stand, 220.0, 480.0, 24.0) == 0:
				return "a far seam's place is %.0f from the lava or no spit reaches it" % data.land_at(stand, bubble.floe)
		for other in data.bubbles:
			if other != bubble and other.center.distance_to(bubble.center) < 600.0:
				return "two bubbles %.0f apart" % other.center.distance_to(bubble.center)
	var inside := [data.cache.spring, data.cache.tree] + data.cache.sheds.map(func(shed: NelvarCraterData.Shed) -> Vector2: return shed.spot)
	for point: Vector2 in inside:
		if not real.inside(point):
			return "Тайник's things out of its wall"
	return ""


## How many points round `at` between `near` and `far` lie in lava `depth` deep (at rest).
func _deep_lava(data: NelvarCraterData, at: Vector2, near: float, far: float, depth: float) -> int:
	var found := 0
	for ring in 4:
		var radius := lerpf(maxf(near, 30.0), far, ring / 3.0)
		for k in 24:
			if data.swim_depth(at + Vector2.from_angle(TAU * k / 24.0) * radius) >= depth:
				found += 1
	return found


## The volcano forced to have Тайник, played through. A bubble on a floe floats with it: its
## points are taken where they are now (NelvarLavaBubble.shift()).
func _check_scene() -> void:
	NelvarCache.forced = true
	var game = load("res://locations/fire/crater/crater.tscn").instantiate()
	game.visit = NelvarVisit.standalone(game.definition, SEED)
	root.add_child(game)
	game.finish_painting()
	current_scene = game
	await _wait_frames(2)
	var data: NelvarCraterData = game.data
	_check(data != null and data.cache != null, "The forced volcano has no Тайник")
	if data == null or data.cache == null:
		NelvarCache.forced = false
		game.queue_free()
		return
	game.enemy_spawner.set_process(false)
	var bubbles: Array = game.bubbles
	var real: NelvarLavaBubble = bubbles[0]
	var spec := real.spec
	var keeper: NelvarShark = game.keeper
	# Its own clots and lunges would open the seams the checks below open one by one.
	if is_instance_valid(keeper):
		keeper.process_mode = Node.PROCESS_MODE_DISABLED
	_check(bubbles.size() == data.bubbles.size() and game.spring != null and game.cache != null
		and game.cache_sheds.size() == 2 and game.spring.held and not game.spring.visible
		and game.cache_sheds.all(func(shed: NelvarShed) -> bool: return shed.held and not shed.visible)
		and real.state == NelvarLavaBubble.State.SEALED and is_instance_valid(keeper) and keeper.keeper
		and not NelvarCache.forced,
		"The volcano did not build its Тайник whole and sealed, or left the next one forced")
	var player: NelvarPlayer = game.player
	# Solid: walked into, it holds the Wanderer outside.
	var far := spec.stands[Seam.FAR_A] + real.shift()
	await _place(player, far)
	await _push(player, far.direction_to(spec.center + real.shift()), 1.0, false, 50, func() -> bool: return false)
	var into := spec.signed_distance(player.global_position - real.shift())
	_check(into < -NelvarPlayer.BODY_RADIUS + 4.0, "Walking into the bubble the Wanderer got %.0f into it" % into)
	far = spec.stands[Seam.FAR_A] + real.shift()
	_check(not data.can_spawn_at(spec.center + real.shift(), 16.0) and not data.is_safe_landing(far),
		"An enemy may appear on a bubble or lava may land by it")
	# A real shot of the Wanderer rings off: no seam burns.
	var shot := SHOT_SCENE.instantiate() as Node2D
	game.actors.add_child(shot)
	shot.call("setup", 10.0, 1.0, 0)
	shot.call("launch", far + Vector2.UP * 10.0, far.direction_to(spec.seams[Seam.FAR_A] + real.shift()))
	await _wait_frames(30)
	_check(real.seams_left() == 3, "A real shot burnt a seam")
	# A clot falling on a far seam burns it.
	far = spec.stands[Seam.FAR_A] + real.shift()
	await _place(player, far + far.direction_to(spec.center + real.shift()).orthogonal() * 120.0)
	var spit := SPIT_SCENE.instantiate() as NelvarMagmaSpit
	game.actors.add_child(spit)
	spit.launch(spec.shore_lava + real.shift(), far, 0.4, 60.0, 30.0, data)
	await _wait_frames(40)
	_check(real.burnt[Seam.FAR_A] and not real.burnt[Seam.FAR_B], "A clot on the far seam did not burn it")
	# A shark's lunge over the shore seam burns it and stops there, no bite.
	var stand := spec.stands[Seam.SHORE] + real.shift()
	await _place(player, stand)
	var shark := SHARK_SCENE.instantiate() as NelvarShark
	shark.ground = data
	game.actors.add_child(shark)
	shark.global_position = _lunge_spot(data, stand)
	await _wait_frames(2)
	var health := player.health
	shark.set("_victim", player)
	shark.set("_aim_dir", shark.global_position.direction_to(stand))
	shark.call("_plan_lunge")
	shark.call("_lunge")
	await _wait_frames(30)
	_check(real.burnt[Seam.SHORE] and player.health >= health and shark.state() != NelvarShark.State.LUNGE,
		"A lunge over the shore seam: burnt %s, the Wanderer lost %.0f, the shark is in state %d" % [
			real.burnt[Seam.SHORE], health - player.health, shark.state()])
	shark.queue_free()
	# The last seam: the roof falls in after the hum; its base is flat, one walks in from any
	# side (here by another seam than the last).
	real.burn(Seam.FAR_B)
	await _wait_frames(roundi(NelvarLavaBubble.HUM_TIME * 60.0) + 10)
	_check(real.is_dead() and game.spring.visible and not game.spring.held
		and game.cache_sheds.all(func(shed: NelvarShed) -> bool: return not shed.held),
		"Three seams burnt, the roof did not fall or Тайник stayed held")
	var out := (spec.stands[Seam.FAR_A] - spec.center).normalized()
	await _place(player, spec.stands[Seam.FAR_A] + real.shift())
	await _push(player, -out, 1.0, false, 120, func() -> bool: return game.cache.found)
	_check(game.cache.found, "Walking onto the flat base the Wanderer did not find Тайник (at %s)" % player.global_position.round())
	# An empty bubble opened bursts with lava.
	var empty: NelvarLavaBubble = bubbles[1]
	empty.thaw()
	await _wait_frames(3)
	_check(empty.is_dead() and get_nodes_in_group(NelvarLavaBubble.FOUNTAIN_GROUP).size() > 0,
		"An empty bubble opened without its fountain of lava")
	# The old shark does not die, and comes to the bubble the Wanderer is by.
	keeper.process_mode = Node.PROCESS_MODE_INHERIT
	var other: NelvarLavaBubble = bubbles[2] if bubbles.size() > 2 else empty
	await _place(player, other.spec.stands[Seam.FAR_A] + other.shift())
	keeper.take_damage(keeper.max_health * 5.0)
	await _wait_frames(2)
	_check(not keeper.is_dead() and keeper.state() == NelvarShark.State.AWAY, "The old shark died or did not dive")
	keeper.set("_state_time", 0.05)
	await _fast_wait(3.0)
	_check(keeper.health >= keeper.max_health and keeper.global_position.distance_to(other.spec.shore_lava) < keeper.tether_radius + 80.0,
		"The old shark came back with %.0f of %.0f, %.0f from the bubble the Wanderer is by" % [
			keeper.health, keeper.max_health, keeper.global_position.distance_to(other.spec.shore_lava)])
	game.queue_free()
	await _silence()


## Lava a shark lunges from at one standing at `stand` (as NelvarShark._shore_near looks).
func _lunge_spot(data: NelvarCraterData, stand: Vector2) -> Vector2:
	for ring in 3:
		var radius := 110.0 * (ring + 1) / 3.0
		for k in 16:
			var spot := stand + Vector2.from_angle(TAU * k / 16.0) * radius
			if data.swim_depth(spot) >= 12.0:
				return spot
	return stand
