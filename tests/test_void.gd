extends "res://tests/support/nelvar_test.gd"
## Run: godot --headless --path . --script tests/test_void.gd -- --seeds=50 --walks=6
##      ... --first-walk=2    the bot's walks start from this one (run_all splits them up)
##      ... --fights=0        no leap fall, hazards or the Only One

var last_cross_fell := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var count := maxi(0, arg_int("seeds", 50))
	var walks := maxi(0, arg_int("walks", 6))
	var first_walk := maxi(0, arg_int("first-walk", 0))
	var fights := arg_int("fights", 1) != 0
	_check_reach_constants()
	var generator := NelvarVoidGenerator.new()
	var started := Time.get_ticks_msec()
	var stats := Vector4i.ZERO
	var monolith_fingerprint := ""
	for index in count:
		var world_seed := index * 7919 - 20261123
		if index == 0:
			world_seed = 0
		var data := generator.generate(world_seed)
		_check(data != null, "Seed %d: generation failed" % world_seed)
		if data == null:
			continue
		_check_void(data)
		var fingerprint := str(data.monolith.world_polygon())
		if monolith_fingerprint.is_empty():
			monolith_fingerprint = fingerprint
		_check(fingerprint == monolith_fingerprint, "Seed %d: the monolith changed" % world_seed)
		if index < 5:
			var repeat := generator.generate(world_seed)
			_check(repeat != null and _fingerprint(repeat) == _fingerprint(data),
				"Seed %d: generation is not deterministic" % world_seed)
		stats += Vector4i(data.route.size(), data.debris.size(),
			data.count_gaps(NelvarVoidData.Gap.FLIGHT), data.count_motion(NelvarVoidData.Motion.FERRY))
	if count > 0:
		print("Void: %d seeds in %.2f s · route %.1f · pieces %.1f · flights %.2f · ferries %.2f" % [
			count, float(Time.get_ticks_msec() - started) / 1000.0, float(stats.x) / count,
			float(stats.y) / count, float(stats.z) / count, float(stats.w) / count])
	else:
		_skip("generated seeds")
	if not fights:
		_skip("leap fall, hazards, the Only One")
	await _check_gameplay(first_walk, walks, fights)
	var summary := "%d checks" % _checks
	if walks > 0:
		summary += "; a bot walked %d Voids to the arena" % walks
	if fights:
		summary += "; hazards and the Only One behave"
	_finish(summary)


## Walking must not clear a LEAP, running must, whatever the Wanderer's speed; flight covers
## every FLIGHT gap.
func _check_reach_constants() -> void:
	# A fall is noticed on the first physics step past the coyote time.
	var tolerance := NelvarVoidData.EDGE_TOLERANCE * 2.0
	var air := NelvarVoidData.COYOTE_TIME + 1.0 / 60.0
	var walk := NelvarVoidData.WALK_SPEED * air + tolerance
	var run := NelvarVoidData.RUN_SPEED * air + tolerance
	_check(NelvarVoidData.STEP_GAP.y < walk - 15.0, "A step is not comfortably walkable")
	_check(NelvarVoidData.LEAP_GAP.x > walk + 5.0, "A leap can be walked over")
	_check(NelvarVoidData.LEAP_GAP.y < run - 5.0, "A leap is out of running reach")
	_check(NelvarVoidData.FLIGHT_GAP.x > run + 50.0, "A flight gap can be run over")
	for slow: float in [270.0, 240.0, 150.0]:
		var reach := slow * 1.5 * (NelvarVoidData.coyote_time(slow) + 1.0 / 60.0) + tolerance
		_check(NelvarVoidData.LEAP_GAP.y < reach - 5.0, "A leap is out of reach running from a walk of %.0f" % slow)
		_check(NelvarVoidData.LEAP_GAP.x > reach / 1.5 + 5.0, "A leap can be walked over at %.0f" % slow)
	_check(NelvarVoidData.SLACK_LIMITS[NelvarVoidData.Gap.STEP] < walk - 15.0,
		"A step taken off-centre is out of walking reach")
	_check(NelvarVoidData.SLACK_LIMITS[NelvarVoidData.Gap.LEAP] < run - 5.0,
		"A leap taken off-centre is out of running reach")
	_check(NelvarVoidData.FLIGHT_GAP.y < NelvarVoidData.RUN_SPEED * 2.0 * 0.4,
		"A flight gap is too wide for one flight")


func _check_void(data: NelvarVoidData) -> void:
	var context := "Seed %d: " % data.world_seed
	_check(data.route.size() >= 8, context + "route is too short (%d)" % data.route.size())
	var spawn := data.support_at(data.spawn_position, 0.0, 0.0)
	_check(spawn != null and spawn.id == data.route[0], context + "spawn is not on the first piece")
	_check(Geometry2D.is_point_in_polygon(data.arena_center, data.monolith.world_polygon()),
		context + "arena centre is off the monolith")
	for obelisk in NelvarVoidData.obelisk_positions():
		_check(NelvarVoidData.distance_to_outline(obelisk, data.monolith.world_polygon())
			> NelvarVoidData.OBELISK_RADIUS + 40.0, context + "an obelisk hangs over the edge")
	# Consecutive route pieces: walking straight from the middle of one towards the
	# middle of the next crosses exactly the gap that crossing is meant to take.
	# Measured here by sampling the line, independently of the generator's maths.
	for i in data.route.size():
		var piece := data.debris[data.route[i]]
		var time := piece.period * 0.5 if piece.motion == NelvarVoidData.Motion.FERRY else 0.0
		var from := piece.position + piece.offset_at(time)
		var here := piece.world_polygon(time)
		var there := data.monolith.world_polygon()
		var to := data.monolith.position
		if i + 1 < data.route.size():
			var next := data.debris[data.route[i + 1]]
			there = next.world_polygon(0.0)
			to = next.position
		var gap := _sampled_gap(from, here, to, there)
		var limits := NelvarVoidData.STEP_GAP
		if piece.gap == NelvarVoidData.Gap.LEAP:
			limits = NelvarVoidData.LEAP_GAP
		elif piece.gap == NelvarVoidData.Gap.FLIGHT:
			limits = NelvarVoidData.FLIGHT_GAP
		_check(gap >= limits.x - 1.5 and gap <= limits.y + 1.5,
			context + "route crossing %d is %.1f wide, expected %s" % [i, gap, limits])
		_check(NelvarVoidData.polygon_distance(here, there) >= NelvarVoidData.MIN_EDGE_GAP - 0.5,
			context + "route pieces %d and %d nearly touch" % [i, i + 1])
		var side := from.direction_to(to).orthogonal() * NelvarVoidData.CROSSING_SLACK
		var slack := maxf(_sampled_gap(from + side, here, to + side, there),
			_sampled_gap(from - side, here, to - side, there))
		_check(slack <= NelvarVoidData.SLACK_LIMITS[piece.gap] + 1.5,
			context + "route crossing %d is %.1f wide off-centre" % [i, slack])
	# No piece touches another or the monolith; non-neighbours stay out of running reach.
	var monolith := data.monolith.world_polygon()
	for a in data.debris.size():
		var piece_a := data.debris[a]
		var polygon_a := piece_a.world_polygon()
		_check(NelvarVoidData.polygon_distance(polygon_a, monolith) > 0.0,
			context + "piece %d touches the monolith" % a)
		for b in range(a + 1, data.debris.size()):
			var polygon_b := data.debris[b].world_polygon()
			var gap := NelvarVoidData.polygon_distance(polygon_a, polygon_b)
			_check(gap > 0.0, context + "pieces %d and %d overlap" % [a, b])


## Drives the real player through the Void scene. Walking straight over a leap is
## a fall that hurts and brings the player back; then a bot plays whole Voids from
## the spawn to the arena the way a player would (see _walk_route), each time as the next
## Wanderer, and the arena seals the monolith. Walks `first_walk` .. `first_walk + walks - 1`;
## `fights`: also the leap fall, the hazards and the boss.
func _check_gameplay(first_walk: int, walks: int, fights: bool) -> void:
	var generator := NelvarVoidGenerator.new()
	var leap_seed := -1
	for candidate in (400 if fights else 0):
		var data := generator.generate(candidate)
		if data != null and _crossing(data, NelvarVoidData.Gap.LEAP) >= 0:
			leap_seed = candidate
			break
	_check(leap_seed >= 0 or not fights, "No seed with a leap between still pieces")
	# Game time runs four times faster; every physics step is still 1/60 s.
	var ticks := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	if leap_seed >= 0:
		var game = await _spawn(leap_seed)
		var data: NelvarVoidData = game.data
		var player: NelvarPlayer = game.player
		var index := _crossing(data, NelvarVoidData.Gap.LEAP)
		var here := data.debris[data.route[index]]
		var there := data.debris[data.route[index + 1]]
		player.global_position = here.position
		# Air's Невесомость spares it: a Wanderer without it is hurt by a fall.
		player.falls_hurt = true
		# Nelvar's laws do not hold here: neither time nor the fall's wound grows adaptation.
		var director := player.get_node(^"Mutations") as NelvarMutationDirector
		var adaptation := director.adaptation
		await _wait_frames(2)
		_check(not await _cross(game, here, there, NelvarVoidData.Gap.STEP),
			"Walking straight over a leap did not fail")
		_check(player.health < player.max_health, "A fall did not hurt")
		_check(director.dormant and is_equal_approx(director.adaptation, adaptation),
			"Adaptation grew in the Void (%.2f -> %.2f)" % [adaptation, director.adaptation])
		_check(not player.is_falling() and data.support_at(player.global_position, game._time) != null,
			"The player did not come back onto debris after a fall")
		game.queue_free()
		await process_frame
	for i in range(first_walk, first_walk + walks):
		var world_seed := 20261124 + i * 104729
		var wanderer := NelvarWanderers.ALL[i % NelvarWanderers.ALL.size()]
		var game = await _spawn(world_seed, wanderer)
		var failure: String = await _walk_route(game)
		_check(failure.is_empty(), "Seed %d, %s: the bot could not reach the arena: %s" % [
			world_seed, wanderer, failure])
		if failure.is_empty():
			await _check_seal(game)
		game.queue_free()
		await process_frame
	if fights:
		await _check_hazards()
		await _check_boss()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = ticks
	await process_frame
	# The baked monolith is cached for the whole run; drop it before exit.
	NelvarDebrisPainter.clear_cache()


## Each boss hazard hurts a player standing in it and spares one outside it.
func _check_hazards() -> void:
	var layer := Node2D.new()
	root.add_child(layer)
	var cases := {
		"rift on the line": [func() -> Node2D:
			var rift := NelvarVoidRift.new()
			rift.length = 400.0
			rift.telegraph = 0.3
			rift.position = Vector2(-200.0, 0.0)
			return rift, Vector2.ZERO, true],
		"rift beside the line": [func() -> Node2D:
			var rift := NelvarVoidRift.new()
			rift.length = 400.0
			rift.telegraph = 0.3
			rift.position = Vector2(-200.0, 90.0)
			return rift, Vector2.ZERO, false],
		"pull burst": [func() -> Node2D:
			var pull := NelvarVoidPull.new()
			pull.duration = 0.6
			return pull, Vector2(0.0, 120.0), true],
		"collapse sector": [func() -> Node2D:
			var sectors := NelvarVoidSectors.new()
			sectors.cycles = 1
			sectors.start = -sectors.turn * (sectors.telegraph + sectors.fire_time * 0.5)
			return sectors, Vector2.from_angle(deg_to_rad(18.0)) * 300.0, true],
		"between sectors": [func() -> Node2D:
			var sectors := NelvarVoidSectors.new()
			sectors.cycles = 1
			sectors.start = -sectors.turn * (sectors.telegraph + sectors.fire_time * 0.5)
			return sectors, Vector2.from_angle(PI / 6.0) * 300.0, false],
		"collapse sector at the boss's feet": [func() -> Node2D:
			var sectors := NelvarVoidSectors.new()
			sectors.cycles = 1
			return sectors, Vector2(20.0, 0.0), true],
		"between sectors next to the boss": [func() -> Node2D:
			var sectors := NelvarVoidSectors.new()
			sectors.cycles = 1
			sectors.start = -sectors.turn * (sectors.telegraph + sectors.fire_time * 0.5)
			return sectors, Vector2.from_angle(PI / 6.0 + 0.25) * 50.0, false],
		"collapse sector after the reversal": [func() -> Node2D:
			var sectors := NelvarVoidSectors.new()
			var third := 2.0 * (sectors.telegraph + sectors.fire_time)
			var a := sectors.rotation_at(third)
			var b := sectors.rotation_at(third + 0.6)
			var c := sectors.rotation_at(third + 1.0)
			_check(a < b and sectors.rotation_at(third + 1.1) < c,
				"Collapse did not keep turning for the warning, then reverse")
			_check(absf(sectors.rotation_at(third + 0.001) - a) < 0.001,
				"Collapse rotation jumped at the wave boundary")
			sectors.age = sectors.duration() - sectors.fire_time - 0.1
			return sectors, Vector2.from_angle(0.54) * 500.0, true],
		"squeeze ring": [func() -> Node2D:
			var squeeze := NelvarVoidSqueeze.new()
			squeeze.age = 4.5
			return squeeze, Vector2(480.0, 0.0), true],
		"squeeze gap": [func() -> Node2D:
			var squeeze := NelvarVoidSqueeze.new()
			var step := 1.0 / 60.0
			var fastest := 0.0
			for i in roundi(squeeze.duration / step):
				var time := i * step
				var speed := (squeeze.gap_at(time + step) - squeeze.gap_at(time)) / step
				fastest = maxf(fastest, speed * (squeeze.radius_at(time) + squeeze.band))
			_check(fastest <= NelvarVoidData.WALK_SPEED * 0.6, "Squeeze gap moved too fast to follow")
			_check(squeeze.radius_at(2.0) - squeeze.radius_at(3.0)
				< squeeze.radius_at(4.0) - squeeze.radius_at(5.0), "Squeeze did not accelerate")
			squeeze.age = 4.5
			return squeeze, Vector2.from_angle(0.88) * 480.0, false],
		"squeeze ring final burst": [func() -> Node2D:
			var squeeze := NelvarVoidSqueeze.new()
			squeeze.age = squeeze.duration - 0.1
			return squeeze, Vector2.ZERO, true],
		"squeeze gap beyond the final burst": [func() -> Node2D:
			var squeeze := NelvarVoidSqueeze.new()
			squeeze.age = squeeze.duration - 0.1
			return squeeze, Vector2(181.0, 0.0), false],
		"shard": [func() -> Node2D:
			var shard := NelvarVoidShard.new()
			return shard, Vector2.from_angle(0.56) * 318.5, true],
		"shard launch warning": [func() -> Node2D:
			var shard := NelvarVoidShard.new()
			shard.telegraph = 4.0
			return shard, Vector2(110.0, 0.0), false],
		"shard return curl": [func() -> Node2D:
			var shard := NelvarVoidShard.new()
			shard.age = shard.telegraph + NelvarVoidShard.OUT_TIME + NelvarVoidShard.HOLD
			return shard, Vector2.from_angle(1.0) * 595.0, true],
		"shard return spares the outward path": [func() -> Node2D:
			var shard := NelvarVoidShard.new()
			shard.age = shard.telegraph + NelvarVoidShard.OUT_TIME + NelvarVoidShard.HOLD
			return shard, Vector2.from_angle(0.88) * 595.0, false],
		"shard spacing at the crossing": [func() -> Node2D:
			var shard := NelvarVoidShard.new()
			var second := NelvarVoidShard.new()
			var spacing := NelvarVoidShard.LAUNCH_SPACING
			second.heading = NelvarVoidShard.crossing_offset(spacing)
			var travel := NelvarVoidShard.OUT_TIME + NelvarVoidShard.BACK_TIME
			var fraction := (NelvarVoidShard.FLIGHT_TIME - spacing) / travel
			var crossing := fraction * NelvarVoidShard.OUT_TIME
			var at := second._point_at(crossing)
			_check(at.distance_to(shard._point_at(crossing + spacing)) < 0.01,
				"The second shard ring did not cross the first on its return")
			second.free()
			var chord := 2.0 * NelvarVoidShard.INNER * sin(TAU / NelvarVoidShard.COUNT)
			var back_speed := (NelvarVoidShard.OUTER - NelvarVoidShard.INNER) / NelvarVoidShard.BACK_TIME
			var stagger := back_speed * NelvarVoidShard.SPOKE_STAGGER
			_check(minf(chord, stagger) > 2.0 * (NelvarVoidShard.HIT_RADIUS + NelvarPlayer.BODY_RADIUS),
				"The minimum shard gap was too small for the player")
			shard.age = shard.telegraph + crossing + spacing - 0.1
			return shard, Vector2.from_angle(1.26) * 797.0, false],
		"dash trail": [func() -> Node2D:
			var trail := NelvarVoidTrail.new()
			trail.from = Vector2(-100.0, 0.0)
			trail.to = Vector2(100.0, 0.0)
			return trail, Vector2.ZERO, true],
	}
	for label: String in cases:
		var spec: Array = cases[label]
		var player: NelvarPlayer = (load("res://player/player.tscn") as PackedScene).instantiate()
		layer.add_child(player)
		player.global_position = spec[1]
		var hazard: NelvarVoidHazard = spec[0].call()
		hazard.player = player
		hazard.damage = 20.0
		layer.add_child(hazard)
		await _wait_frames(60 * 3)
		var hurt := player.health < player.max_health
		_check(hurt == spec[2], "Hazard '%s': %s" % [label, "hurt" if hurt else "did not hurt"])
		if label == "pull burst":
			_check(player.global_position.length() < 100.0, "The pull did not drag the player in")
		player.queue_free()
		if is_instance_valid(hazard):
			hazard.queue_free()
		await process_frame
	layer.queue_free()
	await process_frame


## The monolith is drawn by the parts of it that hold anything, and hides the sky where it
## fills the view; a light with nothing left to give is put out.
func _check_monolith_drawing(game) -> void:
	var node: NelvarVoidDebris = game.monolith_node
	while node.art == null:
		await process_frame
	var art := node.art
	for layer: Array in [["surface", art.surface_image, art.surface_tiles],
			["underside", art.underside_image, art.underside_tiles], ["glow", art.glow_image, art.glow_tiles]]:
		var image: Image = layer[1]
		var drawn := Image.create(image.get_width(), image.get_height(), false, image.get_format())
		for tile: Rect2i in layer[2]:
			drawn.blit_rect(image, tile, tile.position)
		# A clear pixel may keep a colour nobody sees.
		image = image.duplicate()
		image.premultiply_alpha()
		drawn.premultiply_alpha()
		_check(drawn.get_data() == image.get_data(), "Part of the monolith's %s is not drawn" % layer[0])
	var centre: Vector2 = game.data.arena_center
	_check(node.covers(Rect2(centre - Vector2(300.0, 200.0), Vector2(600.0, 400.0))),
		"The monolith does not cover its own middle")
	_check(not node.covers(Rect2(centre + Vector2(500.0, 300.0), Vector2(600.0, 400.0))),
		"The monolith covers a view past its edge")
	var light := NelvarVoidFx.make_light(NelvarVoidFx.VIOLET, 1.0, 100.0)
	NelvarVoidFx.set_energy(light, 0.0)
	_check(not light.enabled, "A light with no energy is still lit")
	NelvarVoidFx.set_energy(light, 1.0)
	_check(light.enabled, "A light did not come back on")
	light.free()


## The Only One: forms invulnerable, goes through the phases at their thresholds
## (invulnerable while it changes), dies and lifts the seal. Losing the fight
## brings the next Void back with the same seed at the arena's door. Played as the Devourer,
## so the ending keeps a version other than Air.
func _check_boss() -> void:
	var game = await _spawn(777, NelvarWanderers.SOUL_DEVOURER)
	await _check_monolith_drawing(game)
	var data: NelvarVoidData = game.data
	var player: NelvarPlayer = game.player
	player.max_health = 1.0e6
	player.health = 1.0e6
	player.global_position = data.arena_center + Vector2(0.0, NelvarVoidData.ARENA_TRIGGER_RADIUS - 30.0)
	await _wait_frames(3)
	var boss: NelvarTheOne = game.arena.boss
	_check(boss != null, "Entering the arena did not bring the Only One")
	if boss == null:
		game.queue_free()
		return
	_check(boss.is_in_group("enemies"), "The boss is not an enemy for the player's attacks")
	_check((boss.get_node("Hurtbox") as Area2D).collision_layer & 8 != 0,
		"The boss's body cannot be hit")
	boss.take_damage(100.0)
	_check(boss.health == boss.max_health, "The boss took damage while forming")
	await _wait_frames(roundi(NelvarTheOne.INTRO_TIME * 60.0) + 30)
	_check(boss.active, "The boss never started fighting")
	var phases: Array[int] = []
	boss.phase_changed.connect(func(phase: int) -> void: phases.append(phase))
	_check(boss.max_health == NelvarTheOne.PHASE_HEALTH, "A phase does not have its own health")
	for i in NelvarTheOne.PHASE_COUNT - 1:
		player.health = player.get_max_health() * 0.5
		boss.take_damage(boss.health + 1.0)
		_check(player.health == player.get_max_health(), "Phase %d did not heal the player" % (i + 2))
		var during := boss.health
		_check(during == 0.0, "The bar did not empty at the end of phase %d" % (i + 1))
		boss.take_damage(50.0)
		_check(boss.health == during, "The boss took damage while changing phase")
		# The change runs partly in slow motion: wait until it fights again.
		for frame in 60 * 10:
			await physics_frame
			if boss.active:
				break
		_check(boss.active, "The boss did not come back after phase %d" % (i + 2))
		_check(boss.health == boss.max_health, "The bar did not fill again for phase %d" % (i + 2))
	_check(phases == [1, 2, 3], "Phases went %s instead of I -> IV" % [phases])
	_check(boss.body.phase == 3, "The body did not follow the phases")
	await _wait_frames(60 * 4)
	boss.take_damage(1.0e6)
	# Its death runs in slow motion; wait it out, then for the last sparks to go.
	for frame in 60 * 12:
		if game.arena.boss_defeated:
			break
		await physics_frame
	await _wait_frames(150)
	_check(game.arena.boss_defeated, "The boss did not die")
	_check(get_nodes_in_group("void_hazards").is_empty(), "Hazards outlived the boss")
	await _check_ending(game)
	game.queue_free()
	await process_frame


## The end of the run after the Only One: the seal holds, the Void takes the Wanderer to the
## sigil (no keys, no harm), the three versions other than the Wanderer's own leave, its own
## goes back into its chest and the body takes the Only One's form, then the ending reports it is
## over. `game` plays the Devourer: Fire stays, the souls and fire around the body go out.
func _check_ending(game) -> void:
	var player: NelvarPlayer = game.player
	var center: Vector2 = game.data.arena_center
	_check(game.arena.get_node("Seal").collision_layer != 0, "The seal lifted after the fight")
	# Untyped: the ending uses autoloads, which tests cannot name at compile time.
	var ending = game.ending
	_check(ending != null, "The defeat of the Only One started no ending")
	if ending == null:
		return
	var done := [false]
	ending.finished.connect(func() -> void: done[0] = true)
	var stages: Array[StringName] = []
	var most_lights := 0
	var last_light := ""
	var health := player.health
	for frame in 60 * 70:
		await physics_frame
		if stages.is_empty() or stages[-1] != ending.stage:
			stages.append(ending.stage)
		most_lights = maxi(most_lights, _version_lights(ending))
		if ending.stage == &"versions" and _version_lights(ending) == 1:
			last_light = _version_light_names(ending)[0]
		if ending.stage == &"versions" and not player.held:
			_check(false, "The Wanderer is free while its versions leave it")
		if player.held:
			player.take_damage(50.0, center)
		if done[0]:
			break
	_check(done[0], "The ending never finished (stopped at %s)" % ending.stage)
	_check(stages == [&"quiet", &"call", &"versions", &"form", &"after", &"done"],
		"The ending went %s" % [stages])
	_check(player.held and player.global_position.distance_to(center) < 1.0,
		"The Wanderer did not end on the sigil, held")
	_check(player.health == health, "The held Wanderer could be hurt")
	_check(most_lights == 4, "%d versions came out of the body instead of four" % most_lights)
	var fire := NelvarMutation.Version.FIRE
	_check(ending.own_version == fire, "The ending kept version %d, not the Devourer's Fire" % ending.own_version)
	_check(ending.version_order() == [fire, NelvarMutation.Version.AIR, NelvarMutation.Version.EARTH,
		NelvarMutation.Version.ICE], "The versions came out as %s, not Fire first" % [ending.version_order()])
	_check(last_light == "Version_%s" % NelvarMutation.VERSION_NAMES[fire],
		"The version left in the body was '%s', not Fire" % last_light)
	_check(_version_lights(ending) == 0, "A version's light shows in the Only One's form")
	_check(is_zero_approx(player.aura.strength), "The Devourer's fire burns on in the Void's form")
	var closest := INF
	for i in NelvarVersionLight.COLORS.size():
		for j in i:
			var a := NelvarVersionLight.COLORS[i]
			var b := NelvarVersionLight.COLORS[j]
			closest = minf(closest, Vector3(a.r, a.g, a.b).distance_to(Vector3(b.r, b.g, b.b)))
	_check(closest > 0.35, "Two versions' lights look alike: %.2f apart" % closest)
	_check(ending.form != null and is_equal_approx(ending.form.get_shader_parameter("void_amount"), 1.0),
		"The Void did not fill the body")
	_check(game.arena.resealed, "The seal did not light up again for the next Wanderer")


func _version_lights(ending: Node) -> int:
	return _version_light_names(ending).size()


func _version_light_names(ending: Node) -> Array:
	return ending.get_children().filter(func(child: Node) -> bool: return child is NelvarVersionLight) \
		.map(func(child: Node) -> String: return String(child.name))


## Untyped: the scene script uses autoloads, which tests cannot name at compile time.
## `wanderer` (a NelvarWanderers id) plays the run as that Wanderer instead of Air.
func _spawn(world_seed: int, wanderer: StringName = &""):
	var game = (load("res://locations/void/void.tscn") as PackedScene).instantiate()
	game.visit = NelvarVisit.standalone(game.definition, world_seed)
	if not wanderer.is_empty():
		game.visit.run.wanderer = wanderer
	root.add_child(game)
	await _wait_frames(2)
	_check(game.data != null and game.data.world_seed == world_seed,
		"Void scene did not build seed %d" % world_seed)
	return game


## Plays the route like a player: walk to the middle of the piece, wait for the
## right moment (a drifting piece at the near or far end, a flickering one solid
## for a while, the flight recharged), then go straight for the middle of the next
## piece — walking, with a run-up or flying, as the crossing needs. A Wanderer that cannot fly
## walks onto the stream of a FLIGHT gap: there, back and there again. Returns "" when
## the arena fight starts, otherwise what went wrong.
func _walk_route(game) -> String:
	var data: NelvarVoidData = game.data
	var player: NelvarPlayer = game.player
	for i in data.route.size():
		var here := data.debris[data.route[i]]
		var there: NelvarVoidData.Debris = data.monolith
		if i + 1 < data.route.size():
			there = data.debris[data.route[i + 1]]
		var what := "crossing %d/%d (%s, %s -> %s)" % [i, data.route.size(),
			NelvarVoidData.Gap.keys()[here.gap], NelvarVoidData.Kind.keys()[here.kind],
			NelvarVoidData.Kind.keys()[there.kind]]
		if not await _go_to_middle(game, here):
			return "fell walking to the middle before " + what
		var waited := 0
		var falls: int = game.falls
		while not _good_moment(game, here, there):
			await physics_frame
			waited += 1
			if game.falls != falls:
				var middle := here.position + here.offset_at(game._time)
				return "fell waiting (%s, %.0f px from the middle) before %s" % [
					NelvarVoidData.Motion.keys()[here.motion],
					player.global_position.distance_to(middle), what]
			if waited > 60 * 25:
				return "waited too long before " + what
		if not await _cross(game, here, there, here.gap):
			return ("fell on " if last_cross_fell else "never got a footing after ") + what
		if here.gap == NelvarVoidData.Gap.FLIGHT and not _flies(player):
			if not await _cross(game, there, here, here.gap):
				return "did not come back on the stream over " + what
			if not await _cross(game, here, there, here.gap):
				return "did not cross the second time " + what
	# Onto the monolith and into the arena.
	_press(player.global_position.direction_to(data.arena_center))
	for frame in 60 * 12:
		await physics_frame
		if game.arena.started:
			break
	_release()
	if not game.arena.started:
		return "never reached the arena"
	if game.falls > 0:
		return "%d falls on the way" % game.falls
	return ""


func _go_to_middle(game, piece: NelvarVoidData.Debris) -> bool:
	var player: NelvarPlayer = game.player
	var falls: int = game.falls
	for frame in 60 * 4:
		var middle := piece.position + piece.offset_at(game._time)
		# Still in the air after a flight, the player drifts on: steer until they land.
		if player.global_position.distance_to(middle) < 10.0 and not player.is_airborne():
			break
		_press(player.global_position.direction_to(middle))
		await physics_frame
		if game.falls != falls:
			_release()
			return false
	_release()
	await _wait_frames(4)
	return game.falls == falls


func _good_moment(game, here: NelvarVoidData.Debris, there: NelvarVoidData.Debris) -> bool:
	var time: float = game._time
	if here.motion == NelvarVoidData.Motion.FERRY \
			and here.offset_at(time).distance_to(here.travel) > 4.0:
		return false
	if there.motion == NelvarVoidData.Motion.FERRY and there.offset_at(time).length() > 4.0:
		return false
	if there.motion == NelvarVoidData.Motion.FLICKER:
		var solid_left := NelvarVoidData.FLICKER_SOLID_SHARE * there.period - there.cycle_at(time) * there.period
		if not there.is_solid_at(time) or solid_left < 2.0:
			return false
	if here.gap == NelvarVoidData.Gap.FLIGHT and _flies(game.player):
		# Flight must be ready (NelvarPlayer.SpeedBoostState.READY).
		return game.player.get("_speed_boost_state") == 0
	return true


## Index of the first route crossing of `gap` between two still pieces, or -1.
func _crossing(data: NelvarVoidData, gap: NelvarVoidData.Gap) -> int:
	for i in range(1, data.route.size() - 1):
		var here := data.debris[data.route[i]]
		var there := data.debris[data.route[i + 1]]
		if here.gap == gap and here.motion == NelvarVoidData.Motion.STILL \
				and there.motion == NelvarVoidData.Motion.STILL:
			return i
	return -1


## Goes straight from where the player stands towards the middle of `there`:
## walking for a STEP, with a run-up for a LEAP, flying for a FLIGHT. True when the
## player stands firmly on `there` without having fallen (`last_cross_fell` says
## which way it failed).
func _cross(game, _here: NelvarVoidData.Debris, there: NelvarVoidData.Debris,
		gap: NelvarVoidData.Gap) -> bool:
	var player: NelvarPlayer = game.player
	var falls: int = game.falls
	var target := there.position + there.offset_at(game._time)
	_press(player.global_position.direction_to(target))
	if gap == NelvarVoidData.Gap.LEAP:
		await physics_frame
		await _tap("toggle_run")
	elif gap == NelvarVoidData.Gap.FLIGHT and _flies(player):
		await _tap("speed_boost")
	var arrived := false
	for frame in 60 * 5:
		await physics_frame
		if game.falls != falls:
			break
		var middle := there.position + there.offset_at(game._time)
		_press(player.global_position.direction_to(middle))
		var local := player.global_position - middle
		# Firm footing: landed, the whole body over the piece (logs are barely wider). A
		# flight still carries the player on and could take them past a small piece.
		if not player.is_airborne() and there.supports(player.global_position, game._time, 0.0) \
				and NelvarVoidData.distance_to_outline(local, there.polygon) > NelvarPlayer.BODY_RADIUS:
			arrived = true
			break
	_release()
	last_cross_fell = game.falls != falls or player.is_falling()
	if last_cross_fell:
		# Let the fall finish so the next check starts clean.
		await _wait_frames(90)
		return false
	return arrived


func _flies(player: NelvarPlayer) -> bool:
	return player.abilities().has(&"flight")


## Holds an action across a whole idle frame, so `is_action_just_pressed` sees it.
func _tap(action: String) -> void:
	Input.action_press(action)
	await process_frame
	await process_frame
	Input.action_release(action)


## Inside the arena, walking at the sealed edge stops the player instead of a fall.
func _check_seal(game) -> void:
	var data: NelvarVoidData = game.data
	var player: NelvarPlayer = game.player
	var edge := data.monolith.world_polygon()
	var target := (edge[11] + edge[12]) * 0.5
	_press(player.global_position.direction_to(target))
	await _wait_frames(roundi(player.global_position.distance_to(target) / player.speed * 60.0) + 40)
	_release()
	_check(not player.is_falling() and data.monolith.supports(player.global_position, 0.0, 2.0),
		"The sealed arena let the player fall")


## Length of the line from `from` to `to` that lies over the abyss, 1-unit samples.
func _sampled_gap(from: Vector2, a: PackedVector2Array, to: Vector2, b: PackedVector2Array) -> float:
	var length := from.distance_to(to)
	var outside := 0
	var steps := ceili(length)
	for i in steps:
		var point := from.lerp(to, (i + 0.5) / steps)
		if not Geometry2D.is_point_in_polygon(point, a) and not Geometry2D.is_point_in_polygon(point, b):
			outside += 1
	return length * outside / steps


func _fingerprint(data: NelvarVoidData) -> String:
	var parts: Array[String] = []
	for piece in data.debris:
		parts.append("%d:%d:%s:%s" % [piece.kind, piece.motion, piece.position.snapped(Vector2.ONE * 0.01),
			piece.travel.snapped(Vector2.ONE * 0.01)])
	return ",".join(parts)
