extends "res://tests/support/nelvar_test.gd"
## Speed measurements (not a test, not in run_all): load time of every map, then the cost
## of a frame — the map at rest, the map with the full crowd of its own enemies, the air
## islands with far more enemies than the game allows, the fight with the Only One phase by
## phase. For before/after comparisons of an optimization.
##
## Run (fixed 60 physics steps a frame, nothing throttles the loop, so a frame's wall time
## is its whole CPU cost; headless has no GPU, its cost is not here):
##   godot --headless --path . --fixed-fps 60 --script tests/bench.gd -- --out=bench.json
##   ... -- --only=load,idle,crowd,enemies,boss   parts to run (these five by default)
##   godot --path . --script tests/bench.gd -- --only=gpu   (windowed: GPU time of each map)
##   ... -- --seeds=3                       seeds per map for the load
##   ... -- --maps=crater,cave              maps for load, idle and crowd
## Progress goes to stderr; the summary table to stdout, all numbers to --out (JSON).

const MAPS := {
	"islands": "res://locations/air/islands/islands.tscn",
	"thicket": "res://locations/earth/thicket/thicket.tscn",
	"crater": "res://locations/fire/crater/crater.tscn",
	"cave": "res://locations/ice/cave/cave.tscn",
	"void": "res://locations/void/void.tscn",
}
const ENEMIES := {
	"hopper": "res://enemies/hopper/hopper.tscn",
	"whistler": "res://enemies/whistler/whistler.tscn",
	"runner": "res://enemies/runner/runner.tscn",
}
const FIRST_SEED := 20261130
const SEED_STEP := 7919
## Frames measured for each frame case, after WARMUP frames.
const FRAMES := 300
## The crowd: the threat step it is measured at (the last, the most enemies), its frames
## (the enemies' attacks come in turn) and the tries to fill it.
const CROWD_THREAT := 4
const CROWD_FRAMES := 900
const CROWD_TRIES := 600
const WARMUP := 60

var _results := {}
var _lines: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Engine.max_fps = 0
	var only := _list_arg("only", ["load", "idle", "crowd", "enemies", "boss"])
	var maps := _list_arg("maps", MAPS.keys())
	var seeds := arg_int("seeds", 3)
	_results["meta"] = {
		"date": Time.get_datetime_string_from_system(),
		"commit": _commit(),
		"cores": OS.get_processor_count(),
		"painters": NelvarPaintQueue.threads,
		"debug_build": OS.is_debug_build(),
		"engine": Engine.get_version_info()["string"],
	}
	if only.has("load"):
		await _bench_load(maps, seeds)
	if only.has("idle"):
		await _bench_idle(maps)
	if only.has("crowd"):
		await _bench_crowd(maps)
	if only.has("enemies"):
		await _bench_enemies()
	if only.has("boss"):
		await _bench_boss()
	if only.has("gpu"):
		await _bench_gpu(maps)
	print("\n".join(_lines))
	var out := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	if not out.is_empty():
		var file := FileAccess.open(out, FileAccess.WRITE)
		file.store_string(JSON.stringify(_results, "  "))
		file.close()
	await _silence()
	quit(0)


# --- Load ----------------------------------------------------------------------------------

## Per map and seed: the generator alone, the scene up to its first frame (instance + _ready:
## generation, the urgent art, nodes), then the art painted on after it while the game runs
## (how long, and the worst frame meanwhile).
func _bench_load(maps: Array, seeds: int) -> void:
	_lines.append("LOAD (ms)                gen   ready    late  late_max_frame  late_frames>33ms")
	var all := {}
	for id: String in maps:
		var rows: Array = []
		for index in seeds:
			var world_seed := FIRST_SEED + index * SEED_STEP
			printerr("load %s seed %d" % [id, world_seed])
			var gen := _time_generator(id, world_seed)
			var started := Time.get_ticks_usec()
			var game = (load(MAPS[id]) as PackedScene).instantiate()
			game.visit = NelvarVisit.standalone(game.definition, world_seed)
			root.add_child(game)
			current_scene = game
			var ready := _ms(started)
			var late_started := Time.get_ticks_usec()
			var frames := PackedFloat64Array()
			var last := Time.get_ticks_usec()
			while _painting(game):
				await process_frame
				var now := Time.get_ticks_usec()
				frames.append((now - last) / 1000.0)
				last = now
			var late := _ms(late_started) if not frames.is_empty() else 0.0
			var slow := 0
			for frame in frames:
				if frame > 33.3:
					slow += 1
			var row := {"seed": world_seed, "gen": gen, "ready": ready, "late": late,
				"late_max_frame": _max(frames), "late_slow_frames": slow}
			rows.append(row)
			_lines.append("  %-8s %d   %6.0f  %6.0f  %6.0f  %14.1f  %d" % [id, world_seed, gen, ready, late,
				row["late_max_frame"], slow])
			await _leave(game)
		all[id] = rows
	_results["load"] = all


## The generator alone, on the scene's own config (the scene is made, not added).
func _time_generator(id: String, world_seed: int) -> float:
	var game = (load(MAPS[id]) as PackedScene).instantiate()
	var started := Time.get_ticks_usec()
	match id:
		"islands":
			var world := NelvarWorldGenerator.new().generate(game.world_config, world_seed)
			var forest := NelvarForestGenerator.new().generate(world, game.forest_config)
			NelvarPropGenerator.new().generate(world, forest, game.forest_config, game.prop_config)
		"thicket":
			NelvarThicketGenerator.new().generate(game.config, world_seed)
		"crater":
			NelvarCraterGenerator.new().generate(game.config, world_seed)
		"cave":
			NelvarCaveGenerator.new().generate(game.config, world_seed)
		"void":
			NelvarVoidGenerator.new().generate(world_seed)
	var spent := _ms(started)
	game.free()
	return spent


func _painting(game) -> bool:
	if game.has_method("is_painting"):
		return game.is_painting()
	var queue = game.get("_queue")
	return queue != null and queue.busy()


# --- Frames --------------------------------------------------------------------------------

## Each map at rest: all its art in, no enemies, the player standing at the start.
func _bench_idle(maps: Array) -> void:
	_lines.append("")
	_lines.append("FRAME, map at rest (ms)     avg    p95    max")
	var all := {}
	for id: String in maps:
		printerr("idle %s" % id)
		var game = await _open(id, FIRST_SEED)
		var row := await _frames()
		all[id] = row
		_lines.append("  %-24s" % id + _frame_line(row))
		await _leave(game)
	_results["idle"] = all


## Each map with as many of its own enemies as its spawner allows at CROWD_THREAT, under the
## kinds' own caps, and it goes on bringing them: what a fight costs. The same enemies in the
## same places every run (the spawner's rng is the seed's), but not the same moves.
func _bench_crowd(maps: Array) -> void:
	_lines.append("")
	_lines.append("FRAME, full crowd (ms)      avg    p95    max  near")
	var all := {}
	for id: String in maps:
		printerr("crowd %s" % id)
		var game = await _open(id, FIRST_SEED)
		var spawner = game.enemy_spawner
		if spawner == null:
			await _leave(game)
			continue
		spawner.threat = CROWD_THREAT
		for _i in CROWD_TRIES:
			if spawner.free_room() <= 0:
				break
			spawner.call("_try_spawn")
		spawner.set_process(true)
		var row := await _frames(CROWD_FRAMES)
		row["near"] = spawner.near_count()
		all[id] = row
		_lines.append("  %-24s" % id + _frame_line(row) + "  %d" % row["near"])
		_expect_enemies("crowd %s" % id, row["near"])
		await _leave(game)
	_results["crowd"] = all


## The air islands with N enemies round the player (a mix of the three kinds, then each
## kind alone), and the same 100 with the occlusion outlines switched off: their share.
func _bench_enemies() -> void:
	_lines.append("")
	_lines.append("FRAME, islands + enemies (ms) avg    p95    max  alive")
	var all := {}
	var cases := [
		["mixed", 25], ["mixed", 50], ["mixed", 100],
		["hopper", 100], ["whistler", 100], ["runner", 100],
	]
	for entry: Array in cases:
		var kind: String = entry[0]
		var count: int = entry[1]
		var name := "%s %d" % [kind, count]
		printerr("enemies %s" % name)
		var game = await _open("islands", FIRST_SEED)
		_spawn(game, kind, count)
		var row := await _frames()
		row["alive"] = get_node_count_in_group(&"enemies")
		_expect_enemies(name, row["alive"])
		all[name] = row
		_lines.append("  %-28s" % name + _frame_line(row) + "  %d" % row["alive"])
		if kind == "mixed" and count == 100:
			var outlines := _outlines()
			for node: Node in outlines:
				node.set_process(false)
			var without := await _frames()
			without["alive"] = get_node_count_in_group(&"enemies")
			all["mixed 100, outlines off"] = without
			_lines.append("  %-28s" % "mixed 100, outlines off" + _frame_line(without) + "  %d" % without["alive"])
		await _leave(game)
	_results["enemies"] = all


## The fight with the Only One, a stretch of every phase (the player cannot be hurt).
func _bench_boss() -> void:
	_lines.append("")
	_lines.append("FRAME, the Only One (ms)    avg    p95    max  hazards")
	printerr("boss")
	var game = await _open("void", 777)
	var data = game.data
	var player: NelvarPlayer = game.player
	player.god_mode = true
	player.global_position = data.arena_center + Vector2(0.0, NelvarVoidData.ARENA_TRIGGER_RADIUS - 30.0)
	for _i in 3:
		await physics_frame
	var boss: NelvarTheOne = game.arena.boss
	if boss == null:
		_lines.append("  the boss did not come")
		await _leave(game)
		return
	var all := {}
	for _i in roundi(NelvarTheOne.INTRO_TIME * 60.0) + 30:
		await physics_frame
	for phase in 4:
		var row := await _frames(600)
		row["hazards"] = get_node_count_in_group(&"void_hazards")
		all["phase %d" % (phase + 1)] = row
		_lines.append("  %-24s" % ("phase %d" % (phase + 1)) + _frame_line(row) + "  %d" % row["hazards"])
		if phase < 3:
			boss.take_damage(boss.health + 1.0)
			var waited := 0
			while not boss.active and waited < 600:
				await physics_frame
				waited += 1
	_results["boss"] = all
	await _leave(game)


## Windowed only (--only=gpu, no --headless): what the GPU and the render thread spend on a
## frame of each map at rest, at the window's real size (the vsync off).
func _bench_gpu(maps: Array) -> void:
	if DisplayServer.get_name() == "headless":
		_lines.append("GPU: needs a window (run without --headless)")
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	var size := root.get_visible_rect().size
	_lines.append("")
	_lines.append("RENDER, map at rest (ms), window %dx%d   gpu avg  gpu p95  render cpu  frame avg" % [
		DisplayServer.window_get_size().x, DisplayServer.window_get_size().y])
	var all := {}
	for id: String in maps:
		printerr("gpu %s" % id)
		var game = await _open(id, FIRST_SEED)
		for _i in WARMUP:
			await process_frame
		var gpu := PackedFloat64Array()
		var cpu := 0.0
		var started := Time.get_ticks_usec()
		for _i in FRAMES:
			await process_frame
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(viewport)
		var frame := _ms(started) / FRAMES
		var sorted := gpu.duplicate()
		sorted.sort()
		var total := 0.0
		for time in gpu:
			total += time
		var row := {"gpu_avg": total / FRAMES, "gpu_p95": sorted[int(FRAMES * 0.95)],
			"render_cpu": cpu / FRAMES, "frame_avg": frame, "view": [size.x, size.y]}
		all[id] = row
		_lines.append("  %-44s %6.2f   %6.2f   %8.2f   %8.2f" % [id, row["gpu_avg"], row["gpu_p95"],
			row["render_cpu"], frame])
		await _leave(game)
	_results["gpu"] = all


## A map loaded, painted out, calm: its spawner stopped and its enemies gone.
func _open(id: String, world_seed: int):
	var game = (load(MAPS[id]) as PackedScene).instantiate()
	game.visit = NelvarVisit.standalone(game.definition, world_seed)
	root.add_child(game)
	current_scene = game
	while _painting(game):
		await process_frame
	if game.enemy_spawner != null:
		game.enemy_spawner.set_process(false)
	for enemy in get_nodes_in_group(&"enemies"):
		enemy.queue_free()
	game.player.god_mode = true
	for _i in 10:
		await process_frame
	return game


func _spawn(game, kind: String, count: int) -> void:
	var spawner = game.enemy_spawner
	var ground = spawner.get("_ground")
	var kinds: Array[NelvarEnemyKind] = []
	for name: String in (ENEMIES.keys() if kind == "mixed" else [kind]):
		var made := NelvarEnemyKind.new()
		made.scene = load(ENEMIES[name])
		kinds.append(made)
	for i in count:
		var one := kinds[i % kinds.size()]
		var point = spawner.call("_pick_world_spawn_point", one)
		if point == null:
			continue
		var enemy := one.scene.instantiate() as NelvarEnemy
		enemy.position = spawner.to_local(point)
		enemy.ground = ground
		spawner.add_child(enemy)


## A case that brought no enemies measured an empty map: said aloud, not left to pass for a
## good number.
func _expect_enemies(name: String, count: int) -> void:
	if count == 0:
		_lines.append("  !! %s: no enemies came, the row above is an empty map" % name)


func _outlines() -> Array[Node]:
	var found: Array[Node] = []
	for node in root.find_children("*", "", true, false):
		if node is NelvarOcclusionOutline:
			found.append(node)
	return found


## Wall time of `count` frames after WARMUP (each one physics step). The engine's
## TIME_PROCESS monitors are the worst frame of the last second, not an average: not used.
func _frames(count := FRAMES) -> Dictionary:
	for _i in WARMUP:
		await process_frame
	var times := PackedFloat64Array()
	var last := Time.get_ticks_usec()
	for _i in count:
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	var sorted := times.duplicate()
	sorted.sort()
	var total := 0.0
	for time in times:
		total += time
	return {"avg": total / count, "p95": sorted[int(count * 0.95)], "max": sorted[count - 1]}


func _frame_line(row: Dictionary) -> String:
	return "%6.2f %6.2f %6.1f" % [row["avg"], row["p95"], row["max"]]


func _leave(game) -> void:
	game.queue_free()
	for _i in 5:
		await process_frame


# --- Helpers -------------------------------------------------------------------------------

func _ms(since_usec: int) -> float:
	return (Time.get_ticks_usec() - since_usec) / 1000.0


func _max(values: PackedFloat64Array) -> float:
	var top := 0.0
	for value in values:
		top = maxf(top, value)
	return top


func _list_arg(name: String, fallback: Array) -> Array:
	var prefix := "--%s=" % name
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(prefix):
			return Array(argument.trim_prefix(prefix).split(",", false))
	return fallback


func _commit() -> String:
	var output := []
	OS.execute("git", ["-C", ProjectSettings.globalize_path("res://"), "rev-parse", "--short", "HEAD"], output)
	return String(output[0]).strip_edges() if not output.is_empty() else ""
