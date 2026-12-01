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
## the visit's entry (enter_player()), and handles the keys all maps share: the mouse
## wheel zooms, F3 toggles the map's debug view (its outlines, add_outlines(), and
## _set_debug()).
##
## A map may make its world ahead: a `static func prepare(scene: PackedScene,
## world_seed: int) -> Variant` on its script runs its generator from the scene's stored
## values (scene_value()), touching no node. GameFlow runs it on a thread while the
## curtain comes down (prepare_scene()) and hands the result to the map as `prepared`;
## _build() takes it instead of generating. Opened any other way, a map generates in
## _build() as before.
##
## A map that moves keeps two clocks here: `time` for its look (its _process advances it:
## shaders, the wind its plants lean in, `sway`) and `clock` for what it does (its
## _physics_process advances it: floes, rafts, geysers).

const ZOOM_STEP := 1.15

## This map in the catalog (locations/): its reality and title come from there.
@export var definition: NelvarLocationDef
## The info panel's controls line: what the keys do on this map.
@export_multiline var controls := ""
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
	if visit == null:
		visit = NelvarVisit.standalone(definition)
	# Before the spawner is ready: with auto_start it spawns in its _ready.
	var spawner := get_node_or_null(^"Actors/EnemySpawner") as NelvarEnemySpawner
	if spawner != null:
		spawner.rng = visit.rng("spawner")
	var own_player := get_node(^"Actors/Player") as NelvarPlayer
	# Before the player is ready: its mutations and health come from the run.
	own_player.attach(visit.run)
	var interface := get_node(^"Interface") as NelvarLocationUI
	interface.player = own_player
	interface.reality = reality
	interface.controls = controls


func _ready() -> void:
	world_seed = visit.seed
	_build()
	# F6: the map is the scene being played, with no GameFlow change that made it.
	if get_tree().current_scene == self and not GameFlow.busy:
		GameFlow.adopt(self)


## Builds and starts the map for world_seed. On a generation failure: fail().
func _build() -> void:
	pass


## What the map at `scene` makes ahead for `world_seed`: its script's static prepare()
## (null when it has none). Safe on a thread: it only reads the scene's stored values.
static func prepare_scene(scene: PackedScene, world_seed: int) -> Variant:
	var script := scene_value(scene, &"script") as Script
	if script == null:
		return null
	for method in script.get_script_method_list():
		if method["name"] == "prepare" and method["flags"] & METHOD_FLAG_STATIC:
			return script.call(&"prepare", scene, world_seed)
	return null


## A property of the scene's root as the map will have it once made: the value stored in
## the scene, or else its script's default.
static func scene_value(scene: PackedScene, property: StringName) -> Variant:
	var state := scene.get_state()
	var script: Script = null
	for i in state.get_node_property_count(0):
		var name := state.get_node_property_name(0, i)
		if name == property:
			return state.get_node_property_value(0, i)
		if name == &"script":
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


func set_status(text: String) -> void:
	ui.status_label.text = text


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
	var viewport := get_viewport()
	var to_world := viewport.get_canvas_transform().affine_inverse()
	return Rect2(to_world * Vector2.ZERO, to_world.basis_xform(viewport.get_visible_rect().size)).grow(margin)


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
