extends "res://tests/support/nelvar_test.gd"
## Тайник of the volcano (GDD §3.9): the generator puts its islet in the lake's middle and the
## rock of the sleeping geyser by it, a lava gap too wide to cross between them and a ford of
## a step to a broad floe that never comes nearer than the swell allows; the two webs of veins
## do not cross, the geyser's has the vents that matter, the other the rest, one plug for each
## vent that matters; with a chance of 0, none. The volcano scene, forced to have one: the
## dome holds the Wanderer out, a real shot rolls a plug away from them, a plug rolled over a
## vent stops it; the geyser's vents stopped, it wakes, the dome falls, the Линьки and the
## Источник come to life and the geyser throws the Wanderer onto the islet, where Тайник is
## found.
## Run: godot --headless --path . --script tests/test_cache_volcano.gd -- --seeds=4

const SHOT_SCENE := preload("res://attacks/wind_projectile/wind_projectile.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_generator(maxi(1, arg_int("seeds", 4)))
	await _check_scene()
	_finish("%d checks; the volcano's Тайник lies in its middle behind the dome, its sleeping geyser wakes when its vents are stopped and throws one onto the islet" % _checks)


func _check_generator(count: int) -> void:
	var config: NelvarCraterConfig = load("res://locations/fire/crater/crater_config.tres").duplicate()
	config.cache_chance = 1.0
	var generator := NelvarCraterGenerator.new()
	var placed := 0
	var wrong: Array[String] = []
	for index in count:
		var data := generator.generate(config, 20261127 + index * 7919)
		if data == null or data.cache == null:
			continue
		placed += 1
		var why := _misplaced(data, config)
		if why != "":
			wrong.append("%d (%s)" % [data.world_seed, why])
	_check(placed == count, "Тайник missing on %d of %d seeds with a chance of 1" % [count - placed, count])
	_check(wrong.is_empty(), "Тайник misplaced: %s" % ", ".join(wrong))
	config.cache_chance = 0.0
	var none := generator.generate(config, 20261127)
	_check(none != null and none.cache == null and none.rocks.is_empty(), "Тайник came with a chance of 0")
	var chance := NelvarCraterConfig.new().cache_chance
	_check(chance >= 0.08 and chance <= 0.12, "Тайник's chance is not about one map in ten: %s" % chance)


## Why `data`'s Тайник is out of place ("" when it is not).
func _misplaced(data: NelvarCraterData, config: NelvarCraterConfig) -> String:
	var cache := data.cache
	if cache.islet.distance_to(data.vent) > 1.0 or data.lava_depth(cache.islet) > -cache.islet_radius + 10.0:
		return "the islet is not rock in the middle"
	var gap := cache.rock.distance_to(cache.islet) - cache.rock_radius - cache.islet_radius
	if gap < maxf(config.cache_gap.x, NelvarCraterData.RUN_GAP * 2.0) - 1.0 or gap > config.cache_gap.y + 1.0:
		return "lava of %.0f between the islet and the rock" % gap
	if cache.islet.distance_to(data.spawn_position) < 1500.0:
		return "near the start"
	# The floes at rest: none nearer than the swell's reach to spare, a broad one a step away.
	var reach := data.floes[0].drift_reach()
	var nearest := INF
	var broad := INF
	for floe in data.floes:
		var local := cache.rock - floe.center
		if local.length() - floe.outer - cache.rock_radius > 200.0:
			continue
		var floe_gap := INF
		for p in floe.outline:
			floe_gap = minf(floe_gap, p.distance_to(local) - cache.rock_radius)
		nearest = minf(nearest, floe_gap)
		if floe.broad:
			broad = minf(broad, floe_gap)
		if floe.center.distance_to(cache.islet) < floe.outer + cache.dome_radius + reach:
			return "a floe under the dome"
	if nearest < reach + 9.0:
		return "a floe %.0f from the rock (sways %.0f)" % [nearest, reach]
	if broad > NelvarCraterData.RUN_GAP - reach + 1.0:
		return "no ford: the nearest broad floe %.0f away" % broad
	var live := cache.live.count(true)
	if live != config.cache_live_vents or cache.vents.size() - live != config.cache_dead_vents \
			or cache.plugs.size() != live:
		return "%d vents (%d live), %d plugs" % [cache.vents.size(), live, cache.plugs.size()]
	for k in cache.veins.size():
		for j in cache.veins.size():
			if cache.vein_live[k] and not cache.vein_live[j] \
					and NelvarCraterCacheStage._lines_cross(cache.veins[k], cache.veins[j]):
				return "the webs cross"
	for point: Vector2 in cache.vents + cache.plugs + [cache.geyser, cache.return_landing]:
		if point.distance_to(cache.rock) > cache.rock_radius - 20.0:
			return "a vent, plug or geyser off the rock"
	if cache.sheds.size() != 2 or not cache.on_islet(cache.landing) or not cache.on_islet(cache.back):
		return "the islet is not laid out"
	return ""


## The volcano forced to have Тайник, played through.
func _check_scene() -> void:
	NelvarCache.forced = true
	var game = load("res://locations/fire/crater/crater.tscn").instantiate()
	game.visit = NelvarVisit.standalone(game.definition, 20261127)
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
	var spec := data.cache
	var sleeper: NelvarSleepingGeyser = game.sleeper
	var plugs: Array = game.cache_plugs
	_check(sleeper != null and game.dome != null and game.spring != null and game.cache != null
		and plugs.size() == spec.plugs.size() and game.cache_sheds.size() == 2
		and game.spring.held and game.cache_sheds.all(func(shed: NelvarShed) -> bool: return shed.held)
		and not sleeper.awake and game.dome.up and not NelvarCache.forced,
		"The volcano did not build its Тайник whole and asleep, or left the next one forced")
	var player: NelvarPlayer = game.player
	# The dome is a wall.
	await _place(player, spec.islet + Vector2(0.0, 40.0))
	await _wait_frames(3)
	_check(not spec.in_dome(player.global_position, -1.0), "The dome let the Wanderer stand at %s inside it" % player.global_position.round())
	_check(not data.can_spawn_at(spec.landing, 16.0) and not data.is_firm_drop(spec.landing, 16.0),
		"An enemy may appear on the islet or be dropped there")
	# A real shot from the Wanderer's side rolls a plug away from them.
	var plug: NelvarSlagPlug = plugs[0]
	var toward := spec.rock.direction_to(plug.global_position)
	if toward == Vector2.ZERO:
		toward = Vector2.RIGHT
	var from := plug.global_position + toward * 60.0
	await _place(player, from)
	var before := plug.global_position
	var shot := SHOT_SCENE.instantiate() as Node2D
	game.actors.add_child(shot)
	shot.call("setup", 10.0, 1.0, 0)
	shot.call("launch", from + Vector2.UP * 10.0, -toward)
	await _wait_frames(60)
	var moved := plug.global_position - before
	# It may drop into a vent on its way: that pulls it a little aside.
	_check(moved.length() > 20.0 and moved.normalized().dot(-toward) > 0.5,
		"A shot rolled the plug %s, not away from the Wanderer (%s)" % [moved.round(), (-toward).round()])
	await _wait_frames(120)
	# Rolled over an open vent, a plug stops it.
	var other: NelvarSlagPlug = plugs[1]
	var vent := -1
	for i in spec.vents.size():
		if sleeper.stopped[i] < 0:
			vent = i
			break
	other.state = NelvarSlagPlug.State.REST
	other.global_position = spec.vents[vent] - Vector2.RIGHT * 70.0
	other.push(Vector2.RIGHT)
	await _wait_frames(40)
	_check(other.vent == vent and sleeper.stopped[vent] >= 0, "A plug rolled over vent %d did not stop it (in %d)" % [vent, other.vent])
	# All the geyser's vents stopped: it wakes, the dome falls, the islet comes to life.
	sleeper.solve()
	await _wait_frames(roundi(NelvarSleepingGeyser.WAKE_DELAY * 60.0) + 20)
	_check(sleeper.awake and not game.dome.up and plugs.all(func(p: NelvarSlagPlug) -> bool: return p.locked)
		and not game.spring.held and game.cache_sheds.all(func(shed: NelvarShed) -> bool: return not shed.held),
		"Its vents stopped, the geyser did not wake (awake %s, dome up %s) or the islet stayed held" % [sleeper.awake, game.dome.up])
	# Standing in it, its eruption throws the Wanderer onto the islet.
	await _place(player, spec.geyser)
	for _i in roundi(sleeper.period * 60.0) + 30:
		player.global_position = spec.geyser if not player.is_airborne() and sleeper.throws == 0 else player.global_position
		if sleeper.throws > 0:
			break
		await physics_frame
	for _i in 120:
		await physics_frame
		if not player.is_airborne():
			break
	_check(sleeper.throws > 0 and spec.on_islet(player.global_position) and game.cache.found,
		"The geyser threw %d times; the Wanderer came down at %s (islet %s), Тайник found: %s" % [
			sleeper.throws, player.global_position.round(), spec.islet.round(), game.cache.found])
	game.queue_free()
	await _silence()
