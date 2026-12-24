extends SceneTree
## Screenshots for the README (not a test, not in run_all): the main menu and each of the
## four elemental maps with its own Wanderer, enemies coming at it, the HUD on. Writes
## docs/images/<name>.png. Needs a display; a virtual one keeps the window off the screen:
##
##   Xvfb :97 -screen 0 1280x800x24 &
##   DISPLAY=:97 WAYLAND_DISPLAY= godot --path . --display-driver x11 --audio-driver Dummy \
##       --fixed-fps 60 --script tests/readme_shots.gd
##   ... -- --only=menu,crater   ... -- --out=/some/dir   ... -- --wait=8 (seconds on a map)

const MENU := "res://ui/main_menu/main_menu.tscn"
## Name, map, Wanderer, seed.
const MAPS := [
	["islands", "res://locations/air/islands/islands.tscn", NelvarWanderers.AIR, 20261130],
	["thicket", "res://locations/earth/thicket/thicket.tscn", NelvarWanderers.SCULPTOR, 20261130],
	["crater", "res://locations/fire/crater/crater.tscn", NelvarWanderers.SOUL_DEVOURER, 20261130],
	["cave", "res://locations/ice/cave/cave.tscn", NelvarWanderers.FROSTBOUND, 20261130],
]

var _out := "res://docs/images"
var _only: PackedStringArray = []
var _wait := 6.0


func _init() -> void:
	# A script that runs the game must not write the user's real settings.
	load("res://core/game_settings.gd").persist = false


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
		elif argument.begins_with("--only="):
			_only = argument.trim_prefix("--only=").split(",")
		elif argument.begins_with("--wait="):
			_wait = float(argument.trim_prefix("--wait="))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	call_deferred("_run")


func _run() -> void:
	if _wants("menu"):
		var menu = (load(MENU) as PackedScene).instantiate()
		root.add_child(menu)
		current_scene = menu
		await _frames(180)
		await _save("menu")
		menu.queue_free()
		await _frames(2)
	for entry in MAPS:
		if _wants(entry[0]):
			await _map(entry[0], entry[1], entry[2], entry[3])
	quit()


func _map(name: String, path: String, wanderer: StringName, seed: int) -> void:
	var game = (load(path) as PackedScene).instantiate()
	var visit := NelvarVisit.standalone(game.definition, seed)
	visit.run.wanderer = wanderer
	game.visit = visit
	root.add_child(game)
	current_scene = game
	while game.has_method("is_painting") and game.is_painting():
		await process_frame
	await _frames(10)
	var player: NelvarPlayer = game.player
	player.god_mode = true
	await _frames(roundi(_wait * 60.0))
	await _save(name)
	game.queue_free()
	await _frames(10)


func _wants(name: String) -> bool:
	return _only.is_empty() or name in _only


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := "%s/%s.png" % [_out, name]
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
	print("saved ", path)


func _frames(count: int) -> void:
	for _i in count:
		await process_frame
