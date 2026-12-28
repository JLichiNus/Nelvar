class_name NelvarLocation
extends Node2D
## One map of a reality: what every map does the same way, so the maps themselves only
## build and run their own world (_build()).
##
## A map is given its visit (NelvarVisit: the run, the seed, the entry) by GameFlow before
## it enters the tree and takes nothing else from outside. Opened on its own (F6, a test)
## it makes a standalone visit; as the scene being played (F6) it then adopts itself into
## GameFlow, which plays its music and watches its player's death.
##
## A location scene has the player at Actors/Player (an EnemySpawner beside it, if the
## map has enemies) and the shared interface at Interface (ui/location_ui/location_ui.tscn:
## HUD, mutations, pause, cursor). This class hands the player its run and wires the
## interface to the player and the reality before anything is ready, puts the player at
## the visit's entry (enter_player()), runs the Rejection where the catalog asks for it
## (NelvarRejection) and handles the keys all maps share: the mouse wheel zooms, F3
## toggles the map's debug view (its outlines, add_outlines(), and _set_debug()).
##
## A map may make its world ahead: a `static func prepare(scene: PackedScene,
## world_seed: int) -> Variant` on its script runs its generator from the scene's stored
## values (scene_value()), touching no node. GameFlow runs it on a thread while the
## curtain comes down (prepare_scene()) and hands the result to the map as `prepared`;
## _build() takes it instead of generating. Opened any other way, a map generates in
## _build() as before.
##
## A map may have a mini-boss (NelvarMiniBoss, GDD §4.17): it puts it in itself and hands it
## to set_mini_boss(). While it lives the Rejection stops at BOSS_CAP (rejection_cap()); its
## death gives the last share and the map's objectives() say what is left to leave the map.
##
## A preview is built while another map is played, so its _build() goes on over many frames:
## between its steps it calls `await breathe()`, it waits for its art with `await painted()`
## and does its long sums with `await aside()`. A map built the usual way, behind the
## curtain or opened on its own, never stops at any of them: all of it is there when its
## _ready() is over. A new step of _build() that takes more than a couple of milliseconds
## needs one of the three.
##
## A map that moves keeps two clocks here: `time` for its look (its _process advances it:
## shaders, the wind its plants lean in, `sway`) and `clock` for what it does (its
## _physics_process advances it: floes, rafts, geysers).

const ZOOM_STEP := 1.15
## How much of a frame of the game a preview takes to build itself (breathe()).
const BUILD_SHARE_USEC := 2000
## Below FULL the reality holds while the mini-boss lives (NelvarRejection.BOSS_CAP).
const BOSS_CAP := NelvarRejection.BOSS_CAP
## The meter's first line and the mini-boss's (objectives()).
const OBJECTIVE_REJECTION := "Достигнуть Отторжения"
const OBJECTIVE_BOSS := "Убить мини-босса"
const OBJECTIVE_BOSS_NAMED := "Убить %s"
## The lines of what may be done besides (extras()).
const EXTRA_NESTS := "Гнёзда"
const EXTRA_MARKS := "Следы версий"

## What objectives() or extras() says changed (the mini-boss was met, killed or lost; a nest
## was broken, a Version Mark spent).
signal objectives_changed
## _build() is over and the map is ready to be seen, a preview too (`built`).
signal build_finished
const INTERFACE := "res://ui/location_ui/location_ui.tscn"

## This map in the catalog (locations/): its reality and title come from there.
@export var definition: NelvarLocationDef
## The info panel's notes on this map for any Wanderer: what running does here and the
## like. The keys themselves are the panel's (NelvarLocationUI: the Wanderer's abilities
## come from its NelvarWandererInfo).
@export_multiline var controls := ""
## Notes on this map for one Wanderer only, by its id (NelvarWanderers): Air's flight over
## the lava. Shown under `controls`.
@export var wanderer_controls := {}
## Seconds a message (say()) stays up.
@export var message_hold := 3.0

## The reality this map belongs to: colours, cursor, pause menu, music (its id).
var reality: NelvarMenuElement:
	get:
		return definition.reality if definition != null else null
## The info panel's title, before the seed: "ЛЁД 2 · ПЕЩЕРА".
var title: String:
	get:
		return definition.title if definition != null else ""
## This visit: set by GameFlow before the map enters the tree, a standalone one otherwise.
var visit: NelvarVisit
## This visit's seed, set before _build().
var world_seed := 0
## This visit's world made ahead by the map's prepare() (GameFlow sets it before the map
## enters the tree); null: _build() generates it.
var prepared: Variant = null
## F3 view on.
var show_debug := false
## The map's F3 outlines (add_outlines()), null if it draws none.
var outlines: NelvarDebugOutlines
## Seconds of the map's animation, advanced by its _process: its shaders' time, its wind.
var time := 0.0
## The shared clock, advanced by the map's _physics_process: what moves and what erupts
## follows it; the tests may set it.
var clock := 0.0
## The wind the map's plants lean in (NelvarSway), null if nothing sways.
var sway: NelvarSway
## The reality's intolerance of the Wanderer (GDD §1.2), null on a map with no Rejection
## (the Void) or no catalog entry.
var rejection: NelvarRejection
## Moving from a preview's view to the screen (GameFlow, awaken()): leaving that tree is no
## leaving of the map — a map's _exit_tree stops nothing then.
var relocating := false
## _build() is over (a preview's goes on after its _ready()): build_finished.
var built := false
## A preview no longer built beside a game: the rest of it in one go (GameFlow, the screen
## covered).
var hurry := false
## A preview's: the layers it hid and each node's groups it left, given back by awaken().
var _hidden_layers: Array[CanvasLayer] = []
var _groups := {}
## A preview being built: its nodes come into the tree since its last pause, still in their
## groups; when its share of this frame began; its sums on a thread (aside()).
var _fresh: Array[Node] = []
var _breath := 0
var _aside: Thread
## The map's mini-boss (set_mini_boss()), null on a map without one or once it is gone.
var mini_boss: NelvarMiniBoss
## The map has (or had) a mini-boss: the objective stays on the list after its death.
var has_mini_boss := false
## Its death was counted, or it went missing (the cap is lifted either way).
var mini_boss_down := false
var _mini_boss_name := ""
## A preview's mini-boss has begun to paint its art (_may_warm_enemies()).
var _boss_warmed := false
## Следы версий (GDD §3.7): their circles, each with its light among the actors (keep_mark()).
var marks: Array[NelvarVersionMark] = []
## Гнёзда (GDD §3.8) among the actors, whole or broken (keep_nest()).
var nests: Array[NelvarNest] = []
## The interface's message line (the tests read it) and the info panel's status line.
var message: Label:
	get:
		return ui.message
var status_label: Label:
	get:
		return ui.status_label

@onready var player: NelvarPlayer = $Actors/Player
@onready var enemy_spawner: NelvarEnemySpawner = get_node_or_null(^"Actors/EnemySpawner")
@onready var ui: NelvarLocationUI = $Interface


func _enter_tree() -> void:
	# Back in a tree after a move (a preview made the map played): set up already.
	if is_node_ready():
		return
	if visit == null:
		visit = NelvarVisit.standalone(definition)
	# Before the spawner is ready: with auto_start it spawns in its _ready.
	var spawner := get_node_or_null(^"Actors/EnemySpawner") as NelvarEnemySpawner
	if spawner != null:
		spawner.rng = visit.rng("spawner")
		spawner.held = visit.preview
		spawner.threat = NelvarThreat.of_visit(visit)
	var own_player := _cast_player(get_node(^"Actors/Player") as NelvarPlayer, spawner)
	if visit.preview:
		_quiet(own_player)
		stand_still(true)
		for sea in _seas():
			sea.waits = true
		get_tree().node_added.connect(_on_node_added)
	# Before the player is ready: its mutations and health come from the run.
	own_player.attach(visit.run)
	var interface := get_node(^"Interface") as NelvarLocationUI
	interface.player = own_player
	interface.reality = reality
	interface.wanderer = visit.run.wanderer
	interface.controls = controls_for(visit.run.wanderer)


func _ready() -> void:
	world_seed = visit.seed
	if visit.preview:
		# Till awaken(): seen through the cracks it moves, but its hazards must not reach the
		# enemies of the map still played (they are found through the tree: over what is sky or
		# lava here they would all fall, and count as kills).
		set_physics_process(false)
	if definition != null and definition.rejection and not visit.preview:
		rejection = NelvarRejection.new()
		rejection.setup(self, visit.run.rejection)
		add_child(rejection)
	ui.show_rejection(rejection, visit.run.rejection)
	_breath = Time.get_ticks_usec()
	# Coming into the tree is work enough for one frame.
	if _unhurried():
		await _next_frame()
	for sea in _seas():
		if sea.waits:
			sea.open()
			await breathe()
	await _build()
	ui.show_objectives(self)
	if visit.preview:
		get_tree().node_added.disconnect(_on_node_added)
		_forget_groups()
	_warm_enemies()
	built = true
	build_finished.emit()
	# F6: the map is the scene being played, with no GameFlow change that made it.
	if get_tree().current_scene == self and not GameFlow.busy:
		GameFlow.adopt(self)


## A map made ahead stands still from the start till the Rejection (GameFlow): not a node of
## it is processed, its backdrops neither; what is painted meanwhile comes in by paint_on().
func stand_still(still: bool) -> void:
	process_mode = Node.PROCESS_MODE_DISABLED if still else Node.PROCESS_MODE_INHERIT
	for sea in _seas():
		sea.process_mode = Node.PROCESS_MODE_INHERIT if still else Node.PROCESS_MODE_ALWAYS


func _seas() -> Array[NelvarCloudSea]:
	var seas: Array[NelvarCloudSea] = []
	for sea: NelvarCloudSea in find_children("*", "NelvarCloudSea", true, false):
		seas.append(sea)
	return seas


## The enemies the map brings, its Version Marks' guests after them, get their looks painted
## on a thread (NelvarArtWarmer), in a map made ahead once _may_warm_enemies().
func _warm_enemies() -> void:
	if enemy_spawner == null:
		return
	var kinds := enemy_spawner.enemy_kinds.duplicate()
	for mark in marks:
		kinds.append_array(mark.guests)
	NelvarArtWarmer.warm(self, kinds, _may_warm_enemies)


## Beside a game one thread at a time: a map made ahead paints its own art, then its
## mini-boss's, then its enemies'. Once it is played nothing waits.
func _may_warm_enemies() -> bool:
	if not visit.preview:
		return true
	if is_painting():
		return false
	if not is_instance_valid(mini_boss):
		return true
	if not _boss_warmed:
		_boss_warmed = true
		mini_boss.warm_art()
	return not mini_boss.is_warming()


## The run's Wanderer (NelvarRunState.wanderer) takes the place of the one the scene was
## made with (Air): the same name, place and order under Actors, and the spawner hunts it.
## Before anything under Actors is in the tree, so nothing has seen the old one yet.
func _cast_player(scene_player: NelvarPlayer, spawner: NelvarEnemySpawner) -> NelvarPlayer:
	var path := NelvarWanderers.scene_path(visit.run.wanderer)
	if path.is_empty() or path == scene_player.scene_file_path:
		return scene_player
	var cast := (load(path) as PackedScene).instantiate() as NelvarPlayer
	cast.name = scene_player.name
	cast.position = scene_player.position
	var actors := scene_player.get_parent()
	var index := scene_player.get_index()
	actors.remove_child(scene_player)
	scene_player.free()
	actors.add_child(cast)
	actors.move_child(cast, index)
	cast.owner = self
	if spawner != null:
		spawner.player = cast
	return cast


## The info panel's notes on this map for the Wanderer `id`: `controls`, then its own
## line from `wanderer_controls`.
func controls_for(id: StringName) -> String:
	var lines := PackedStringArray()
	if not controls.is_empty():
		lines.append(controls)
	var own: String = wanderer_controls.get(id, "")
	if not own.is_empty():
		lines.append(own)
	return "\n".join(lines)


## A preview (NelvarVisit.preview) only shows its world: the player stands still and
## unseen at the entry (its camera frames the view), the interface is stripped, off and hidden —
## the layers over the world (3 and up: the HUD, the boss bar) with it.
func _quiet(own_player: NelvarPlayer) -> void:
	own_player.process_mode = Node.PROCESS_MODE_DISABLED
	own_player.visible = false
	var interface := get_node(^"Interface") as NelvarLocationUI
	interface.strip()
	interface.process_mode = Node.PROCESS_MODE_DISABLED
	for layer: CanvasLayer in find_children("*", "CanvasLayer", true, false):
		if layer.layer >= 3 and layer.visible:
			layer.visible = false
			_hidden_layers.append(layer)


func _on_node_added(node: Node) -> void:
	if node == self or is_ancestor_of(node):
		_fresh.append(node)


## A preview's nodes leave their groups before any frame of the game sees them: whoever
## looks for the player or the enemies ("player", "enemies") must find the ones played, never
## these. awaken() gives them back.
func _forget_groups() -> void:
	for node in _fresh:
		if not is_instance_valid(node):
			continue
		var left: Array[StringName] = []
		for group in node.get_groups():
			if not String(group).begins_with("_"):
				node.remove_from_group(group)
				left.append(group)
		if not left.is_empty():
			_groups[node] = left
	_fresh.clear()


## True while this map is built beside the one being played, over many frames.
func _unhurried() -> bool:
	return visit != null and visit.preview and not built and not hurry


## Between two steps of _build(): a preview that has used up its share of the frame
## (BUILD_SHARE_USEC) goes on in the next one. Any other map does not stop.
func breathe() -> void:
	if _unhurried() and Time.get_ticks_usec() - _breath >= BUILD_SHARE_USEC:
		await _next_frame()


func _next_frame() -> void:
	NelvarFrameSpans.spent(&"next map: built", _breath)
	if NelvarFrameSpans.on and Time.get_ticks_usec() - _breath >= BUILD_SHARE_USEC * 2:
		# Which step of _build() took more than its share.
		var from := get_stack().filter(func(call: Dictionary) -> bool:
			return call["source"] != "res://core/location.gd")
		if not from.is_empty():
			NelvarFrameSpans.note("a long step of the next map ends at %s:%d" % [from[0]["source"], from[0]["line"]])
	_forget_groups()
	await get_tree().process_frame
	_breath = Time.get_ticks_usec()


## The urgent jobs of `queue` (started) are in: waited for on the spot, or frame by frame
## in a preview.
func painted(queue: NelvarPaintQueue) -> void:
	while _unhurried() and queue.waiting():
		await _next_frame()
		queue.lay_in()
	queue.wait()


## What `work` returns: done on the spot, or on a thread in a preview, which waits for it
## frame by frame. `work` touches no node and makes no texture, and nothing else touches
## what it works on meanwhile.
func aside(work: Callable) -> Variant:
	if not _unhurried():
		return work.call()
	_aside = Thread.new()
	_aside.start(work)
	while _aside.is_alive():
		await _next_frame()
	var result: Variant = _aside.wait_to_finish()
	_aside = null
	return result


## Some of the map's art is still being painted (the maps with painters say so).
func is_painting() -> bool:
	return false


## A map made ahead and standing still (GameFlow calls it every frame till is_painting() is
## over): lays in what its painters have done, as its _process would, but not to be seen.
func paint_on() -> void:
	pass


## The map's queue of painters, a patient one in a preview.
func paint_queue(paint: Callable, lay: Callable, title: String) -> NelvarPaintQueue:
	var queue := NelvarPaintQueue.new(paint, lay, title)
	queue.patient = visit.preview
	return queue


## Beside the maps' own (every class of a node gets it): a preview dropped while its sums run
## waits for the thread.
func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE and not relocating and _aside != null:
		_aside.wait_to_finish()
		_aside = null


## The preview becomes the map played (GameFlow, at the Rejection, once it is on screen):
## the run's own visit `real` (the same map and seed), its groups back, its player on the
## run and seen, a fresh interface bound to it, the Rejection, the enemies let loose; over a
## few frames, the first wave last.
func awaken(real: NelvarVisit) -> void:
	visit = real
	set_physics_process(true)
	for node: Node in _groups:
		if is_instance_valid(node):
			for group: StringName in _groups[node]:
				node.add_to_group(group)
	_groups.clear()
	for layer in _hidden_layers:
		if is_instance_valid(layer):
			layer.visible = true
	_hidden_layers.clear()
	player.process_mode = Node.PROCESS_MODE_INHERIT
	player.visible = true
	player.take_run(real.run)
	player.camera.reset_smoothing()
	_renew_interface()
	show_seed()
	if definition != null and definition.rejection:
		rejection = NelvarRejection.new()
		rejection.setup(self, real.run.rejection)
		add_child(rejection)
	ui.show_rejection(rejection, real.run.rejection)
	ui.show_objectives(self)
	await get_tree().process_frame
	_let_loose()
	if enemy_spawner != null:
		enemy_spawner.threat = NelvarThreat.of_visit(real)
		await get_tree().process_frame
		await enemy_spawner.release()


## A preview has no enemies (NelvarVisit.preview): the ones a map puts in itself, outside its
## spawner, it keeps out of the tree and adds here, when the preview becomes the map played.
func _let_loose() -> void:
	pass


## The map's mini-boss (put in the map by the map itself, before the Rejection reads the
## cap): the cap holds while it lives, its fight names it in the objectives, its death
## lifts the cap and gives the Rejection its share, its bar thins the spawner's crowd.
func set_mini_boss(boss: NelvarMiniBoss) -> void:
	mini_boss = boss
	has_mini_boss = true
	mini_boss_down = false
	_mini_boss_name = ""
	boss.location_number = visit.number + 1 if visit != null else 0
	boss.fight_started.connect(func() -> void:
		_mini_boss_name = boss.objective_name
		objectives_changed.emit())
	boss.defeated.connect(_on_mini_boss_defeated)
	boss.bar_shown.connect(func(shown: bool) -> void:
		if enemy_spawner != null:
			enemy_spawner.limit_scale = boss.spawner_scale if shown else 1.0)


## The Rejection's cap (NelvarRejection.cap()): BOSS_CAP while the mini-boss lives, else
## FULL. A mini-boss gone without its death (freed, out of the world) lifts it, with an
## error: the map must never be left with no way out.
func rejection_cap() -> float:
	if not has_mini_boss or mini_boss_down:
		return NelvarRejectionState.FULL
	if not is_instance_valid(mini_boss):
		push_error("Мини-босс карты пропал без смерти: потолок Отторжения снят.")
		mini_boss_down = true
		mini_boss = null
		objectives_changed.emit()
		return NelvarRejectionState.FULL
	return BOSS_CAP


## What is left to do to leave the map: [{id, text, done}]. The meter to the full; with a
## mini-boss, its death (named once its fight has begun).
func objectives() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var full := rejection != null and rejection.is_full()
	list.append({id = &"rejection", text = OBJECTIVE_REJECTION, done = full})
	if has_mini_boss:
		var text := OBJECTIVE_BOSS_NAMED % _mini_boss_name if not _mini_boss_name.is_empty() else OBJECTIVE_BOSS
		list.append({id = &"mini_boss", text = text, done = mini_boss_down})
	return list


## What the map holds besides, none of it needed to leave: [{id, text, count, total}], the
## nests broken and the Version Marks spent of those that stand on this map; no line for a
## kind it has none of. Линька and Тайник are never told of here: they are finds.
func extras() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	if not nests.is_empty():
		var broken := nests.filter(func(nest: NelvarNest) -> bool: return nest.broken).size()
		list.append({id = &"nests", text = EXTRA_NESTS, count = broken, total = nests.size()})
	if not marks.is_empty():
		var spent := marks.filter(func(mark: NelvarVersionMark) -> bool: return mark.spent).size()
		list.append({id = &"marks", text = EXTRA_MARKS, count = spent, total = marks.size()})
	return list


## A nest the map put (the console's among them) is one of its nests: extras() counts it.
func keep_nest(nest: NelvarNest) -> void:
	nests.append(nest)
	nest.broke.connect(objectives_changed.emit)
	objectives_changed.emit()


## A Version Mark the map put: extras() counts it.
func keep_mark(mark: NelvarVersionMark) -> void:
	marks.append(mark)
	mark.finished.connect(objectives_changed.emit.unbind(1))
	objectives_changed.emit()


func _on_mini_boss_defeated() -> void:
	mini_boss_down = true
	if enemy_spawner != null:
		enemy_spawner.limit_scale = 1.0
	if rejection != null:
		rejection.boss_defeated()
	objectives_changed.emit()


## The preview's interface was bound to a player with no run: a new one, as the scene had it.
func _renew_interface() -> void:
	var old := ui
	var fresh := (load(INTERFACE) as PackedScene).instantiate() as NelvarLocationUI
	fresh.name = old.name
	fresh.message_low = old.message_low
	fresh.message_fade = old.message_fade
	fresh.player = player
	fresh.reality = reality
	fresh.wanderer = visit.run.wanderer
	fresh.controls = controls_for(visit.run.wanderer)
	var at := old.get_index()
	remove_child(old)
	old.queue_free()
	add_child(fresh)
	move_child(fresh, at)
	ui = fresh


## Builds and starts the map for world_seed. On a generation failure: fail(). A step that
## takes long is followed by `await breathe()` (see the top).
func _build() -> void:
	await breathe()


## What the map at `scene` makes ahead for `for_seed`: its script's static prepare()
## (null when it has none). Safe on a thread: it only reads the scene's stored values.
static func prepare_scene(scene: PackedScene, for_seed: int) -> Variant:
	var script := scene_value(scene, &"script") as Script
	if script == null:
		return null
	for method in script.get_script_method_list():
		if method["name"] == "prepare" and method["flags"] & METHOD_FLAG_STATIC:
			return script.call(&"prepare", scene, for_seed)
	return null


## A property of the scene's root as the map will have it once made: the value stored in
## the scene, or else its script's default.
static func scene_value(scene: PackedScene, property: StringName) -> Variant:
	var state := scene.get_state()
	var script: Script = null
	for i in state.get_node_property_count(0):
		var prop_name := state.get_node_property_name(0, i)
		if prop_name == property:
			return state.get_node_property_value(0, i)
		if prop_name == &"script":
			script = state.get_node_property_value(0, i)
	return script.get_property_default_value(property) if script != null else null


## Where `entry` is on this map: every map knows NelvarVisit.START (its spawn) and gives
## the start for an entry it does not know.
func _entry_point(_entry: StringName) -> Vector2:
	return Vector2.ZERO


## Puts the player at the visit's entry and the camera on them; returns the point (the
## map's safe point and the like start from it). An entry the map does not know is its
## start.
func enter_player() -> Vector2:
	var point := _entry_point(visit.entry)
	player.position = point
	player.camera.reset_smoothing()
	return point


## The map could not be built (`what`: "Пещера не сложилась"): the error is shown and the
## player stands still.
func fail(what: String) -> void:
	ui.show_error("%s · сид %d" % [what, world_seed])
	player.set_physics_process(false)
	player.set_process(false)


## The info panel's title with the seed.
func show_seed() -> void:
	ui.seed_label.text = "%s · СИД %d" % [title, world_seed]


## A line over the game (a hint after a fall, a warning) after `delay` seconds: `hold`
## seconds, message_hold if not given.
func say(text: String, hold := -1.0, delay := 0.0) -> void:
	say_lines([text], hold, delay)


## Lines over the game one after another (a map's story), the first after `delay`
## seconds: each stays `hold` seconds, message_hold if not given.
func say_lines(lines: Array[String], hold := -1.0, delay := 0.0) -> void:
	ui.say(lines, hold if hold >= 0.0 else message_hold, delay)


## The world on screen, with `margin` round it.
func view_rect(margin := 0.0) -> Rect2:
	return NelvarViewRect.of(get_viewport(), margin)


## Gives the map F3 outlines: `paint` ((NelvarDebugOutlines) -> void) draws them on the
## node, every frame while they are shown.
func add_outlines(paint: Callable) -> void:
	outlines = NelvarDebugOutlines.new(paint)
	add_child(outlines)


## F3: the map shows (or hides) the rest of its debug view, its colliders and the like (the
## outlines show on their own). False if the map has nothing more (with no outlines, the
## key is then left to others).
func _set_debug(_shown: bool) -> bool:
	return false


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_F3:
		show_debug = not show_debug
		var handled := _set_debug(show_debug)
		if outlines != null:
			outlines.set_shown(show_debug)
			handled = true
		if handled:
			get_viewport().set_input_as_handled()
		else:
			show_debug = false
		return
	var button := event as InputEventMouseButton
	if button != null and button.pressed:
		if button.button_index == MOUSE_BUTTON_WHEEL_UP:
			player.adjust_zoom(ZOOM_STEP)
			get_viewport().set_input_as_handled()
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			player.adjust_zoom(1.0 / ZOOM_STEP)
			get_viewport().set_input_as_handled()
