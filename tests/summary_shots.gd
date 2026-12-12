extends SceneTree
## Pictures of the run's summary (not a test, not in run_all): a lost run halfway through
## coming up and fully up, a tile's card, and a won run, over a real frame of the volcano.
## Needs a display; a headless compositor keeps the window off the screen:
##
##   weston --backend=headless --renderer=gl --socket=nelvar-shots &
##   WAYLAND_DISPLAY=nelvar-shots godot --path . --display-driver wayland --fixed-fps 60 \
##       --script tests/summary_shots.gd -- --out=/some/dir

const MAP := "res://locations/fire/crater/crater.tscn"
const SUMMARY := "res://ui/run_summary/run_summary.tscn"

var _out := "user://summary_shots"


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)
	call_deferred("_run")


func _run() -> void:
	var game = (load(MAP) as PackedScene).instantiate()
	game.visit = NelvarVisit.standalone(game.definition, 20261212)
	root.add_child(game)
	await _frames(90)
	# As GameFlow takes it: without the map's interface.
	for layer: CanvasLayer in game.find_children("*", "CanvasLayer", true, false):
		if layer.layer >= 4:
			layer.visible = false
	await _frames(2)
	var frame := ImageTexture.create_from_image(root.get_texture().get_image())
	game.queue_free()
	await _frames(2)

	var lost := _show(_run_state([&"air_islands", &"ice_cave", &"fire_crater"]), false, frame)
	await _frames(70)
	_save("lost_coming_up")
	lost.skip_reveal()
	await _frames(3)
	_save("lost")
	lost._show_card(lost.tiles[2])
	await _frames(3)
	_save("lost_card")
	lost.queue_free()
	await _frames(2)

	var won := _show(_run_state([&"ice_cave", &"earth_thicket", &"air_islands", &"fire_crater", &"void"]),
		true, frame)
	await _frames(2)
	won.skip_reveal()
	await _frames(3)
	_save("won")
	quit()


func _show(run: NelvarRunState, won: bool, frame: Texture2D) -> NelvarRunSummary:
	var summary := (load(SUMMARY) as PackedScene).instantiate() as NelvarRunSummary
	summary.setup(run, won, frame)
	root.add_child(summary)
	return summary


## A run through `maps` with times, kills and mutations gained along the way.
func _run_state(maps: Array) -> NelvarRunState:
	var run := NelvarRunState.create(20365853)
	run.player.level = 6
	run.player.kills = 214
	var all := NelvarMutationCatalog.all()
	var stages := {}
	var owners := [NelvarMutation.Version.AIR, NelvarMutation.Version.ICE, NelvarMutation.Version.FIRE,
		NelvarMutation.SPONTANEOUS, NelvarMutation.Version.EARTH]
	var next := 0
	for i in maps.size():
		var visit := {id = maps[i], seed = run.seed_for_visit(maps[i], i), entry = &"start",
			time = 480.0 + i * 47.0, stages = {}}
		run.time += visit.time
		# Two new mutations on each map and one stage more of an old one.
		for k in 2:
			var mutation: NelvarMutation = all[next % all.size()]
			next += 1
			stages[mutation.id] = 1
			run.mutations.order.append(mutation.id)
			run.mutations.owners[mutation.id] = [owners[(next + k) % owners.size()]]
		if i > 0:
			var old: StringName = run.mutations.order[0]
			var mutation: NelvarMutation = all[0]
			if stages[old] < mutation.max_stage:
				stages[old] += 1
				run.mutations.owners[old].append(owners[i % owners.size()])
		visit.stages = stages.duplicate()
		run.visits.append(visit)
	run.mutations.stages = stages.duplicate()
	return run


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _save(name: String) -> void:
	var path := _out.path_join(name + ".png")
	root.get_texture().get_image().save_png(path)
	print("saved ", path)
