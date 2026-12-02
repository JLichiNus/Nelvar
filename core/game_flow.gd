extends Node
## Autoload: the only place the game changes scenes. «Играть» starts a run (start_run),
## a map leads to another (enter), the console starts the run over (restart), the pause
## menu and a death go back to the main menu (to_menu).
##
## A change draws a curtain over the screen (it works during the pause too), makes the
## next scene, hands a map its visit (NelvarVisit) before it enters the tree, swaps the
## scenes and, once the map is ready, activates it — its music, the watch over its
## player's death — and lifts the curtain. One change at a time: a request made while
## one is going is refused (false), and so is a map with no scene. A scene that cannot be
## made under the curtain leaves everything as it was (change_failed).
##
## The game stands still under the curtain: the tree is paused while it covers and every
## change starts the new scene unpaused at normal speed (the console's /timescale, the
## pause menu and a slow-motion moment do not outlive their scene).
##
## A map opened on its own (F6) adopts itself (adopt()): it gets its music and its death
## goes back to the menu, as in a run.

## The map is fully built and running.
signal location_activated(location: NelvarLocation)
## A change that was begun could not be made (the scene could not be made): the scene
## that was there stays.
signal change_failed

const MENU_SCENE := "res://ui/main_menu/main_menu.tscn"
## Seconds between a death and the main menu (a death screen will take this place).
const DEATH_DELAY := 1.5
## Over the curtain: the developer console (120) and the display overlay (126+).
const CURTAIN_LAYER := 110
const COVER_TIME := 0.25
const REVEAL_TIME := 0.35

## The run going now; null in the main menu.
var run: NelvarRunState
## The map being played; null in the main menu or during a change.
var location: NelvarLocation
## A change is going (see the class comment).
var busy: bool:
	get:
		return _busy

var _busy := false
## The player whose death is watched and _on_player_died bound to its scene.
var _watched: NelvarPlayer
var _death_watch := Callable()
var _curtain: ColorRect
var _tween: Tween
## Whether the game was paused before the curtain came down (a failed change goes back).
var _paused_before := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.name = "Curtain"
	layer.layer = CURTAIN_LAYER
	add_child(layer)
	_curtain = ColorRect.new()
	_curtain.color = Color.BLACK
	_curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	_curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	_curtain.modulate.a = 0.0
	_curtain.visible = false
	layer.add_child(_curtain)


## «Играть»: a new run (seeded from `--seed` or at random) on `start` or, if null, on the
## developer start or the map the run's seed picks among the random starts.
func start_run(start: NelvarLocationDef = null) -> bool:
	var next_run := NelvarRunState.create(NelvarRunState.pick_seed())
	if start == null:
		# Public builds ignore a saved developer start.
		var dev_start := GameSettings.dev_start if OS.is_debug_build() else StringName()
		start = NelvarLocations.catalog().start_location(dev_start, next_run.start_rng())
	return _go_to(next_run, start, NelvarVisit.START)


## The run goes on to map `id`, coming in at `entry`.
func enter(id: StringName, entry: StringName = NelvarVisit.START) -> bool:
	if run == null:
		push_error("GameFlow.enter(%s): no run is going" % id)
		return false
	var target := NelvarLocations.catalog().find(id)
	if target == null:
		push_error("GameFlow.enter(%s): no such map" % id)
		return false
	return _go_to(run, target, entry)


## /restart: a new run on the map being played; a scene that is no map (the combat arena,
## watch()) is made again.
func restart() -> bool:
	if location != null and location.visit != null and location.visit.location != null:
		return _go_to(NelvarRunState.create(NelvarRunState.pick_seed()), location.visit.location, NelvarVisit.START)
	var scene := get_tree().current_scene
	if _busy or scene == null or scene.scene_file_path.is_empty() or scene.scene_file_path == MENU_SCENE:
		return false
	_busy = true
	_change_to_scene(scene.scene_file_path)
	return true


## The main menu: the run is over.
func to_menu() -> bool:
	if _busy:
		return false
	_busy = true
	_change_to_menu()
	return true


## A scene that is no map but has a player (tests/test_arena.tscn opened with F6): its
## death goes back to the menu, as on a map.
func watch(player: NelvarPlayer) -> void:
	_watch(player, player.owner if player.owner != null else get_tree().current_scene)


## A map opened on its own (F6): it is the one being played, as if entered.
func adopt(map: NelvarLocation) -> void:
	if _busy or location == map:
		return
	run = map.visit.run
	_activate(map)


func _go_to(next_run: NelvarRunState, target: NelvarLocationDef, entry: StringName) -> bool:
	if _busy:
		return false
	if target == null or not ResourceLoader.exists(target.scene):
		push_error("GameFlow: no scene for the map %s" % (target.id if target != null else &"?"))
		return false
	_busy = true
	_change_to_map(next_run, target, entry)
	return true


## While the curtain comes down, a thread loads the map's scene and makes its world ahead
## (NelvarLocation.prepare_scene(): the visit, and so its seed, is known first); the map
## itself is made under the curtain. Neither stalls the screen before it is covered.
func _change_to_map(next_run: NelvarRunState, target: NelvarLocationDef, entry: StringName) -> void:
	var visit := NelvarVisit.next(next_run, target, entry)
	var ahead := Thread.new()
	ahead.start(_load_ahead.bind(target.scene, visit.seed))
	await _cover()
	# Frame by frame, not blocked: a load on a thread may need the main thread's help.
	while ahead.is_alive():
		await get_tree().process_frame
	var loaded: Array = ahead.wait_to_finish()
	var packed: PackedScene = loaded[0]
	var made := packed.instantiate() if packed != null else null
	var map := made as NelvarLocation
	if map == null:
		if made != null:
			made.free()
		# The visit was not made: it must not shift the seeds of the run's next visits.
		next_run.visits.pop_back()
		push_error("GameFlow: the map %s cannot be made from %s" % [target.id, target.scene])
		await _fail()
		return
	map.visit = visit
	map.prepared = loaded[1]
	if not _swap(map):
		# The visit was not made: it must not shift the seeds of the run's next visits.
		next_run.visits.pop_back()
		await _fail()
		return
	run = next_run
	if not map.is_node_ready():
		await map.ready
	_activate(map)
	await _reveal()
	_busy = false


## On a thread: the map's scene and its world made ahead, [scene, prepared] (null where
## there is none).
static func _load_ahead(path: String, world_seed: int) -> Array:
	var packed := load(path) as PackedScene
	if packed == null:
		return [null, null]
	return [packed, NelvarLocation.prepare_scene(packed, world_seed)]


func _change_to_menu() -> void:
	await _cover()
	await _change_to_file(MENU_SCENE, func() -> void:
		run = null
		GameMusic.stop())


## A scene that is no map (the combat arena) made again.
func _change_to_scene(path: String) -> void:
	await _cover()
	await _change_to_file(path)


## Under the curtain: the scene at `path` replaces the current one (then `swapped` runs),
## the curtain lifts.
func _change_to_file(path: String, swapped := Callable()) -> bool:
	var packed := load(path) as PackedScene if ResourceLoader.exists(path) else null
	var next := packed.instantiate() if packed != null else null
	if next == null:
		push_error("GameFlow: no scene can be made from %s" % path)
		await _fail()
		return false
	if not _swap(next):
		await _fail()
		return false
	if swapped.is_valid():
		swapped.call()
	if not next.is_node_ready():
		await next.ready
	await _reveal()
	_busy = false
	return true


## The change could not be made: everything stays as it was.
func _fail() -> void:
	await _reveal()
	get_tree().paused = _paused_before
	_busy = false
	change_failed.emit()


## The scene changes to `next`; false (and `next` freed) if it could not: the old scene
## then stays, still the location played and its player's death still watched.
func _swap(next: Node) -> bool:
	var error := get_tree().change_scene_to_node(next)
	if error != OK:
		push_error("GameFlow: the scene could not change (error %d)" % error)
		next.free()
		return false
	# The old scene is out of the tree but not yet freed: its player can still be unwatched.
	_leave_location()
	# After the old scene has left: its _exit_tree (the Void's slow motion, the pause
	# menu) puts back what it had changed.
	Engine.time_scale = 1.0
	get_tree().paused = false
	return true


func _activate(map: NelvarLocation) -> void:
	location = map
	var reality := map.reality
	if reality != null and GameMusic.PLAYLISTS.has(reality.id):
		GameMusic.start(reality.id)
	else:
		GameMusic.stop()
	_watch(map.player, map)
	location_activated.emit(map)


## `player`'s death ends the visit of `scene`.
func _watch(player: NelvarPlayer, scene: Node) -> void:
	_unwatch()
	_watched = player
	_death_watch = _on_player_died.bind(scene)
	player.died.connect(_death_watch)


func _unwatch() -> void:
	if is_instance_valid(_watched) and _watched.died.is_connected(_death_watch):
		_watched.died.disconnect(_death_watch)
	_watched = null
	_death_watch = Callable()


func _leave_location() -> void:
	_unwatch()
	location = null


## A death: after DEATH_DELAY real seconds (paused with the game), back to the menu — unless that
## scene is not the one played any more.
func _on_player_died(scene: Node) -> void:
	get_tree().create_timer(DEATH_DELAY, false, false, true).timeout.connect(func() -> void:
		if is_instance_valid(scene) and get_tree().current_scene == scene:
			to_menu())


## The curtain comes down and the game stops under it.
func _cover() -> void:
	_paused_before = get_tree().paused
	get_tree().paused = true
	# Keys must not press a focused button under the curtain (the curtain stops the mouse).
	get_viewport().gui_release_focus()
	_curtain.visible = true
	await _fade(1.0, COVER_TIME)


func _reveal() -> void:
	# The frame that built the scene is a long one: the curtain lifts from the next.
	await get_tree().process_frame
	await _fade(0.0, REVEAL_TIME)
	_curtain.visible = false


func _fade(to: float, time: float) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	# A slow-motion moment (the boss's death) must not slow the curtain down.
	_tween.set_ignore_time_scale(true)
	_tween.tween_property(_curtain, "modulate:a", to, time * absf(to - _curtain.modulate.a))
	await _tween.finished
