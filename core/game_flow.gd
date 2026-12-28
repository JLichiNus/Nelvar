extends Node
## Autoload: the only place the game changes scenes. «Играть» starts a run (start_run),
## a map leads to another (enter), the reality throws the Wanderer on (reject), the
## console starts the run over (restart), a death and the end of the ending show the run's
## summary (finish_run), the pause menu and the summary go back to the main menu (to_menu).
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
## The Rejection (reject()) draws no curtain: cracks crawl out from the Wanderer and part
## (NelvarRejectionTear), and through them the next map shows — the real one, made ahead
## (foresee()) without enemies in a SubViewport of its own; the change is made while it
## covers the screen, and the map made then for the run is the same map, seen the same way.
## A map may throw the Wanderer out in its own way before the cracks, and take them in in its
## own way after (NelvarLocationDef.expulsion and landing): neither knows of the other.
##
## A map opened on its own (F6) adopts itself (adopt()): it gets its music and its death
## goes back to the menu, as in a run.
##
## The run's clock (NelvarRunState.add_time()) runs here, while a map is played: not under
## the pause, a curtain or the tear, and not after the player's death.

## The map is fully built and running.
signal location_activated(location: NelvarLocation)
## A change that was begun could not be made (the scene could not be made): the scene
## that was there stays.
signal change_failed

const MENU_SCENE := "res://ui/main_menu/main_menu.tscn"
const SUMMARY_SCENE := "res://ui/run_summary/run_summary.tscn"
## Seconds between a death and the run's summary.
const DEATH_DELAY := 1.5
## Over the curtain: the developer console (120) and the display overlay (126+).
const CURTAIN_LAYER := 110
## The tear of the Rejection: over the world (its layers go up to 2), under the HUD (4).
const TEAR_LAYER := 3
## A map's interface (the HUD, the mutations, the boss's bar) is on this layer and above:
## the last frame kept for the summary is taken without it.
const INTERFACE_LAYER := 4
## Shaders first needed in the middle of play on any map, compiled with the maps' own
## (_warm_shaders()): the hurt vignette, the outline behind what hides a body, the Rejection.
const PLAY_SHADERS: Array[Shader] = [
	preload("res://ui/location_ui/hud/damage_vignette.gdshader"),
	preload("res://fx/occlusion_outline.gdshader"),
	preload("res://fx/rejection/rift.gdshader"),
	preload("res://fx/rejection/rupture_vignette.gdshader"),
	preload("res://fx/rejection/rejection_tear.gdshader"),
]
const PLAY_MESH_SHADERS: Array[Shader] = [preload("res://fx/rejection/crack_web.gdshader")]
## The Wanderers' bodies and their outline: on a lit map (NelvarLocationDef.lit_shaders) they
## stand in the light.
const BODY_SHADERS: Array[Shader] = [
	preload("res://player/sheet_flash.gdshader"),
	preload("res://player/soul_devourer/devourer_flash.gdshader"),
	preload("res://fx/occlusion_outline.gdshader"),
]
## How a shader is drawn: the engine compiles a variant of it for each.
enum Draw { RECT, MESH, LIT }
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
## The seed and the map the next start_run() takes, once (the console's /seed and /start
## on the Wanderer choice, in a modified run); -1 and empty: none, the run picks its own.
var chosen_seed := -1
var chosen_start := StringName()
## The player whose death is watched and _on_player_died bound to its scene.
var _watched: NelvarPlayer
var _death_watch := Callable()
var _curtain: ColorRect
var _tear: NelvarRejectionTear
## The next map made ahead to be seen through the Rejection's cracks (foresee()), its view,
## and which visit it shows ([map id, visit number]); bumped _preview_turn drops a load.
var _preview: NelvarLocation
var _preview_view: SubViewport
var _preview_key: Array = []
## The next map still being built in its view (it is no _preview till it is whole), and
## whether foresee() is still at work on it, from the loading on.
var _preview_coming: NelvarLocation
var _foreseeing := false
## The map the preview was made from: asked again by it, nothing is done.
var _preview_from: NelvarLocation
var _preview_turn := 0
## What was compiled so far, [shader, Draw]: the shaders held, or they would be let go and
## compiled again.
var _warmed := {}
## The catalog, held from the run's first curtain on: let go, it would be read again, with the
## art of every map's expulsion and landing, whenever play asks for the next map.
var _catalog: NelvarLocationCatalog
## The additive materials _warm_plain() drew with: the engine drops the shader of a
## CanvasItemMaterial with the last material of its kind, so these stay for good.
var _warm_materials: Array[CanvasItemMaterial] = []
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
	_tear = NelvarRejectionTear.new()
	_tear.name = "Tear"
	_tear.layer = TEAR_LAYER
	add_child(_tear)


func _process(delta: float) -> void:
	_tend_preview()
	if _busy or run == null or not is_instance_valid(location) or get_tree().paused:
		return
	if location.visit == null or location.visit.run != run:
		return
	var player := location.player
	if is_instance_valid(player) and not player.is_dead():
		run.add_time(delta)


## «Играть»: a new run (seeded with `chosen_seed`, from `--seed` or at random) on `start`
## or, if null, on `chosen_start` or the map the run's seed picks among the random
## starts. The run plays `wanderer` (the summary's «Ещё раз»: the one of the run just over)
## or, if empty, the one chosen on the main menu (GameSettings.wanderer).
func start_run(start: NelvarLocationDef = null, wanderer: StringName = &"") -> bool:
	# Only a modified run starts where and with what seed it chose (GameMode).
	var run_seed := chosen_seed if chosen_seed >= 0 and GameMode.modified \
		else NelvarRunState.pick_seed()
	var next_run := NelvarRunState.create(run_seed)
	next_run.wanderer = wanderer if NelvarWanderers.has(wanderer) else GameSettings.wanderer
	if start == null:
		var chosen := chosen_start if GameMode.modified else StringName()
		start = NelvarLocations.catalog().start_location(chosen, next_run.start_rng())
	if not _go_to(next_run, start, NelvarVisit.START):
		return false
	# Taken: the choice is for one run; a start refused keeps it.
	chosen_seed = -1
	chosen_start = StringName()
	return true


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


## The run's next map, made ahead (NelvarRejection asks at 90%): a preview
## (NelvarVisit.foresee()) with no enemies, built in a SubViewport that draws only while
## the Rejection's cracks show it. Its scene and world load on a thread; the map itself is
## then built on the main thread a little a frame (NelvarLocation.breathe()), beside the map
## being played, and is there to be seen once it is whole. Nothing if it is made or being
## made already.
func foresee(map: NelvarLocation) -> void:
	if map == null or map != location or run == null or _preview_from == map:
		return
	var target := run.next_location(NelvarLocations.catalog())
	if target == null or not ResourceLoader.exists(target.scene):
		return
	var visit := NelvarVisit.foresee(run, target)
	var key := [target.id, visit.number]
	if _preview_key == key:
		return
	_drop_preview()
	_preview_key = key
	_preview_from = map
	_foreseeing = true
	NelvarPaintQueue.beside_game = true
	var turn := _preview_turn
	var ahead := Thread.new()
	ahead.start(_load_ahead.bind(target.scene, visit.seed, true))
	while ahead.is_alive():
		await get_tree().process_frame
	var loaded: Array = ahead.wait_to_finish()
	if turn != _preview_turn:
		return
	var since := Time.get_ticks_usec()
	var made := (loaded[0] as PackedScene).instantiate() if loaded[0] != null else null
	NelvarFrameSpans.spent(&"next map: its scene made", since)
	var preview := made as NelvarLocation
	if preview == null:
		if made != null:
			made.free()
		_foreseeing = false
		NelvarPaintQueue.beside_game = false
		return
	preview.visit = visit
	preview.prepared = loaded[1]
	# Making its scene took a part of this frame. Then its backdrops' shaders, compiled when
	# first drawn: ahead of the map, one a frame, not all of them as it comes into the tree.
	await get_tree().process_frame
	# In a run they are compiled already (_warm_shaders()): this is for a map opened alone.
	for sea: NelvarCloudSea in preview.find_children("*", "NelvarCloudSea", true, false):
		if turn != _preview_turn:
			break
		await _warm_shader(sea.shader)
	if turn != _preview_turn:
		preview.free()
		return
	_preview_view = _make_preview_view()
	add_child(_preview_view)
	_preview_coming = preview
	since = Time.get_ticks_usec()
	_preview_view.add_child(preview)
	NelvarFrameSpans.spent(&"next map: into the tree", since)
	if not preview.built:
		await preview.build_finished
	# Dropped meanwhile, the map is freed and nothing goes on from here.
	_preview_coming = null
	_foreseeing = false
	NelvarPaintQueue.beside_game = false
	_preview = preview
	if _tear.phase == NelvarRejectionTear.Phase.COVER:
		_wake_preview()
	_tear.show_preview(_preview_view)


## The shaders of every map (NelvarLocationDef.backdrops and mesh_shaders) and of what may come
## on any of them (PLAY_SHADERS, the Wanderer's own) compiled under the curtain, while the
## run's first map loads on its thread: each takes tens to hundreds of milliseconds on a weak
## PC, which would stop the game when the next map is made ahead or the thing first appears.
func _warm_shaders(wanderer: StringName) -> void:
	_catalog = NelvarLocations.catalog()
	var own := NelvarWanderers.info(wanderer).shaders
	for shader in own + PLAY_SHADERS:
		await _warm_shader(shader)
	await _warm_frame()
	for shader in PLAY_MESH_SHADERS:
		await _warm_shader(shader, Draw.MESH)
	for definition in _catalog.locations:
		for shader in definition.backdrops:
			await _warm_shader(shader)
		for shader in definition.mesh_shaders:
			await _warm_shader(shader, Draw.MESH)
		if not definition.lit_shaders.is_empty():
			for shader in own + BODY_SHADERS + definition.lit_shaders:
				await _warm_shader(shader, Draw.LIT)
			await _warm_plain()


## The Wanderers' bodies compiled as the main menu opens: else the first showing of one on the
## Wanderer choice drops frames.
func warm_bodies() -> void:
	await get_tree().process_frame
	for shader in BODY_SHADERS:
		await _warm_shader(shader)


## `shader` drawn once where nobody sees it, a few texels of it, as `how` says: it is
## compiled from then on. A frame each.
func _warm_shader(shader: Shader, how := Draw.RECT) -> void:
	var key := [shader, how]
	if shader == null or _warmed.has(key):
		return
	_warmed[key] = true
	var drawn: CanvasItem
	if how == Draw.MESH:
		var quad := MeshInstance2D.new()
		quad.mesh = QuadMesh.new()
		(quad.mesh as QuadMesh).size = Vector2(4.0, 4.0)
		drawn = quad
	else:
		var rect := ColorRect.new()
		rect.size = Vector2(2.0, 2.0)
		drawn = rect
	drawn.material = ShaderMaterial.new()
	(drawn.material as ShaderMaterial).shader = shader
	await _draw_unseen(drawn, how == Draw.LIT)


## The engine's shader of a stretched frame (nine patches): every panel of the theme is one, and
## the first in a run is a mutation's notice in the middle of play.
func _warm_frame() -> void:
	if _warmed.has(&"frame"):
		return
	_warmed[&"frame"] = true
	var frame := NinePatchRect.new()
	frame.texture = ImageTexture.create_from_image(Image.create_empty(3, 3, false, Image.FORMAT_RGBA8))
	frame.patch_margin_left = 1
	frame.patch_margin_top = 1
	frame.size = Vector2(2.0, 2.0)
	await _draw_unseen(frame, false)


## The engine's own shader in and out of the light, for the lit maps: with no material and
## with the additive ones of the Void's effects, and for each a rectangle, a line, a polygon,
## a mesh and particles, every one a variant compiled apart; and a canvas group, which has a
## shader of its own. Else the first light stops the game.
func _warm_plain() -> void:
	if _warmed.has(&"plain"):
		return
	_warmed[&"plain"] = true
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var glow := add.duplicate() as CanvasItemMaterial
	glow.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_warm_materials = [add, glow]
	var specks := MultiMesh.new()
	specks.mesh = QuadMesh.new()
	specks.use_colors = true
	specks.instance_count = 1
	specks.set_instance_transform_2d(0, Transform2D.IDENTITY)
	for material: Material in [null, add, glow]:
		for lit: bool in [false, true]:
			var drawn := Node2D.new()
			drawn.material = material
			drawn.draw.connect(func() -> void:
				drawn.draw_rect(Rect2(0.0, 0.0, 2.0, 2.0), Color.WHITE)
				drawn.draw_line(Vector2.ZERO, Vector2(2.0, 2.0), Color.WHITE)
				drawn.draw_circle(Vector2.ONE, 1.0, Color.WHITE)
				drawn.draw_mesh(specks.mesh, null)
				drawn.draw_multimesh(specks, null))
			await _draw_unseen(drawn, lit)
	for lit: bool in [false, true]:
		var group := CanvasGroup.new()
		var part := ColorRect.new()
		part.size = Vector2(2.0, 2.0)
		group.add_child(part)
		await _draw_unseen(group, lit)


## `drawn` drawn for one frame in a view of its own, `lit` by a light, and freed.
func _draw_unseen(drawn: CanvasItem, lit: bool) -> void:
	var view := SubViewport.new()
	view.disable_3d = true
	view.size = Vector2i(2, 2)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.add_child(drawn)
	if lit:
		var light := PointLight2D.new()
		light.texture = ImageTexture.create_from_image(Image.create_empty(8, 8, false, Image.FORMAT_RGBA8))
		view.add_child(light)
	add_child(view)
	await get_tree().process_frame
	# Drawn at the end of this frame: free it after the next.
	get_tree().process_frame.connect(view.queue_free, CONNECT_ONE_SHOT)


## The next map made ahead is there to be seen.
func has_preview() -> bool:
	return is_instance_valid(_preview)


## The next map is being made ahead right now.
func is_foreseeing() -> bool:
	return _foreseeing


## The next map is whole and nobody sees it yet: it stands still till the tear (a whole
## map running unseen cost the one being played over a millisecond a frame), only the rest of
## its art comes in.
func _tend_preview() -> void:
	if _tear.phase != NelvarRejectionTear.Phase.COVER and is_instance_valid(_preview) and _preview.is_painting():
		_preview.paint_on()


func _wake_preview() -> void:
	if is_instance_valid(_preview):
		_preview.stand_still(false)


## The view a preview is drawn in: the screen's size and scale and the root's pixel rules,
## so it frames its world just as the screen will. It draws only when the tear asks.
func _make_preview_view() -> SubViewport:
	var root := get_tree().root
	var view := SubViewport.new()
	view.name = "Preview"
	view.disable_3d = true
	view.size = root.size
	view.size_2d_override = Vector2i(root.get_visible_rect().size)
	view.size_2d_override_stretch = true
	view.canvas_item_default_texture_filter = root.canvas_item_default_texture_filter
	view.snap_2d_transforms_to_pixel = root.snap_2d_transforms_to_pixel
	view.snap_2d_vertices_to_pixel = root.snap_2d_vertices_to_pixel
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	# No listener: a previewed map is not heard.
	view.audio_listener_enable_2d = false
	return view


func _drop_preview() -> void:
	_preview_turn += 1
	_preview_key = []
	_preview_from = null
	_tear.show_preview(null)
	if is_instance_valid(_preview_view):
		_preview_view.queue_free()
	_preview_view = null
	_preview = null
	_preview_coming = null
	_foreseeing = false
	NelvarPaintQueue.beside_game = false


## The screen is covered and the next map is still being made: no game to spare any more,
## so what is left of it is built in one go, and waited for.
func _finish_preview() -> void:
	NelvarPaintQueue.beside_game = false
	while _foreseeing:
		if is_instance_valid(_preview_coming):
			_preview_coming.hurry = true
		await get_tree().process_frame


## The Rejection (NelvarRejection): the reality of `map`, the map being played, throws the
## Wanderer on to the run's next map (NelvarRunState.next_location()). Its meter goes into
## the run's sum and the next map starts with full health (GDD §1.3); the player can no
## longer be hurt. False, nothing done, if another change is going, `map` is not the one
## played or there is nowhere to go.
func reject(map: NelvarLocation) -> bool:
	if _busy or run == null or map == null or map != location:
		return false
	var target := run.next_location(NelvarLocations.catalog())
	if target == null or not ResourceLoader.exists(target.scene):
		push_error("GameFlow.reject(): no map to go on to")
		return false
	_busy = true
	map.player.rejected = true
	# Not made ahead (the console's /rejection): it is made now and shows when it can; the
	# cracks are black till then.
	foresee(map)
	var from := map.reality.id if map.reality != null else &""
	_change_to_map(run, target, NelvarVisit.START, func() -> void:
		run.rejection.pass_reality(from)
		# Full health on the next map: its player starts as the first one did.
		run.player.health = -1.0)
	return true


## /restart: a new run of the same Wanderer on the map being played; a scene that is no
## map (the combat arena, watch()) is made again. Not from the main menu or a summary.
func restart() -> bool:
	if location != null and location.visit != null and location.visit.location != null:
		var next_run := NelvarRunState.create(NelvarRunState.pick_seed())
		next_run.wanderer = location.visit.run.wanderer
		return _go_to(next_run, location.visit.location, NelvarVisit.START)
	var scene := get_tree().current_scene
	if _busy or scene == null or scene.scene_file_path in ["", MENU_SCENE, SUMMARY_SCENE]:
		return false
	_busy = true
	_drop_preview()
	_change_to_scene(scene.scene_file_path)
	return true


## The main menu: the run is over.
func to_menu() -> bool:
	if _busy:
		return false
	_busy = true
	_drop_preview()
	_change_to_menu()
	return true


## The run is over: lost (a death) or won (the ending played out). The last frame of the
## game is kept and the run's summary (NelvarRunSummary) comes up over it, under the
## curtain; the run is no longer going. With no run (a map or the arena opened on its own)
## it is the main menu.
func finish_run(won: bool) -> bool:
	if _busy:
		return false
	if run == null:
		return to_menu()
	_busy = true
	_drop_preview()
	var finished := run
	finished.close_visit()
	_change_to_summary(finished, won)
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
	_drop_preview()
	_change_to_map(next_run, target, entry)
	return true


## While the curtain comes down, a thread loads the map's scene and makes its world ahead
## (NelvarLocation.prepare_scene(): the visit, and so its seed, is known first); the map
## itself is made under the curtain. Neither stalls the screen before it is covered.
##
## `rejected` (reject()): the tear covers the screen instead of the curtain, after the old
## map's own expulsion, and the new map's own landing ends it; it is called once the old scene
## is gone, before the new one enters the tree.
func _change_to_map(next_run: NelvarRunState, target: NelvarLocationDef, entry: StringName,
		rejected := Callable()) -> void:
	var visit := NelvarVisit.next(next_run, target, entry)
	var tear := rejected.is_valid()
	# The Rejection with the next map made ahead already: it becomes the map, nothing loads.
	# Being made still, it will be by the time the screen is covered.
	var ahead: Thread = null
	if not (tear and (_foreseeing or _foreseen(visit))):
		ahead = Thread.new()
		ahead.start(_load_ahead.bind(target.scene, visit.seed))
	if tear:
		var thrown := await _throw_out(location)
		_wake_preview()
		await _tear.cover(location.player, thrown)
		_hold()
		await _finish_preview()
		if ahead == null and not _foreseen(visit):
			# It came to nothing after all.
			ahead = Thread.new()
			ahead.start(_load_ahead.bind(target.scene, visit.seed))
	else:
		await _cover()
		await _warm_shaders(next_run.wanderer)
	var loaded: Array = [null, null]
	if ahead != null:
		# Frame by frame, not blocked: a load on a thread may need the main thread's help.
		while ahead.is_alive():
			await get_tree().process_frame
		loaded = ahead.wait_to_finish()
	var map: NelvarLocation
	if tear and _foreseen(visit):
		map = _take_preview()
	else:
		var packed: PackedScene = loaded[0]
		var made := packed.instantiate() if packed != null else null
		map = made as NelvarLocation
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
	# The new scene enters the tree at the end of the frame: the run changes before it.
	if tear:
		rejected.call()
	run = next_run
	if map.visit != visit:
		# The map made ahead: on screen now — all of it, its children too, the frame after it
		# entered — it takes the run's visit and wakes.
		if not map.is_inside_tree():
			await map.tree_entered
		await get_tree().process_frame
		map.relocating = false
		await map.awaken(visit)
	elif not map.is_node_ready():
		await map.ready
	_activate(map)
	if tear:
		await _land(map)
		_drop_preview()
	else:
		await _reveal()
	_busy = false


## `map`'s own expulsion throws the Wanderer out; false, nothing done, if it has none or they
## cannot be thrown from where they are.
func _throw_out(map: NelvarLocation) -> bool:
	var expulsion := map.rejection.expulsion if map.rejection != null else null
	if not is_instance_valid(expulsion) or not expulsion.can_throw():
		return false
	map.player.held = true
	expulsion.process_mode = Node.PROCESS_MODE_ALWAYS
	_tear.slow_down()
	await expulsion.throw_out()
	return true


## The Wanderer comes out of the tear on `map`: down through its own landing, if it has one.
func _land(map: NelvarLocation) -> void:
	var player := map.player
	var landing: NelvarLanding = null
	if map.definition != null and map.definition.landing != null:
		landing = map.definition.landing.new()
		landing.setup(player)
		landing.position = map.to_local(player.global_position)
		player.held = true
		map.add_child(landing)
		landing.prepare()
	await _tear.steady()
	if landing != null:
		_tear.open_up()
		await landing.fall()
		player.held = false
		landing.hit()
	await _tear.reveal(player)


## The next map made ahead is `visit`'s (and has its Линька and its Тайник, if
## the console forced them after it was made: NelvarShed.forced, NelvarCache.forced; a map
## that has no Тайник yet leaves it forced for the next).
func _foreseen(visit: NelvarVisit) -> bool:
	return is_instance_valid(_preview) \
		and _preview_key == [visit.location.id if visit.location != null else &"", visit.number] \
		and (not NelvarShed.forced or _preview.get(&"shed") != null) \
		and (not NelvarCache.forced or _preview.get(&"cache") != null or not ("cache" in _preview))


## The map made ahead leaves its view to become the scene (relocating: nothing in it stops).
func _take_preview() -> NelvarLocation:
	var map := _preview
	_preview = null
	# Its view keeps the last picture it drew: the tear shows that till the map is on screen.
	_preview_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	map.relocating = true
	_preview_view.remove_child(map)
	return map


## On a thread: the map's scene and its world made ahead, [scene, prepared] (null where
## there is none); with `guests`, the scenes its Version Marks may want too, kept loaded by
## the third (a preview must not stop the game to load them).
static func _load_ahead(path: String, world_seed: int, guests := false) -> Array:
	var packed := load(path) as PackedScene
	if packed == null:
		return [null, null]
	return [packed, NelvarLocation.prepare_scene(packed, world_seed),
		NelvarGuestKinds.load_scenes() if guests else []]


func _change_to_menu() -> void:
	await _cover()
	await _change_to_file(MENU_SCENE, func() -> void:
		run = null
		# Back in the main menu: the run's mode is over (GameMode), and the console's
		# forced Линька and Тайник with it.
		GameMode.reset()
		NelvarShed.forced = false
		NelvarCache.forced = false
		GameMusic.stop())


func _change_to_summary(finished: NelvarRunState, won: bool) -> void:
	var frame := await _last_frame()
	await _cover()
	var packed := load(SUMMARY_SCENE) as PackedScene
	var summary := packed.instantiate() as NelvarRunSummary if packed != null else null
	if summary == null:
		push_error("GameFlow: no summary can be made from %s" % SUMMARY_SCENE)
		# The run is over all the same: the main menu instead.
		await _change_to_file(MENU_SCENE, func() -> void:
			run = null
			GameMode.reset()
			NelvarShed.forced = false
			NelvarCache.forced = false
			GameMusic.stop())
		return
	summary.setup(finished, won, frame)
	await _change_to_node(summary, func() -> void:
		run = null
		GameMusic.stop())


## The next frame of the world, kept as a picture without the map's interface; null where
## nothing is drawn (headless).
func _last_frame() -> Texture2D:
	if DisplayServer.get_name() == "headless":
		return null
	var scene := get_tree().current_scene
	if scene != null:
		for layer: CanvasLayer in scene.find_children("*", "CanvasLayer", true, false):
			if layer.layer >= INTERFACE_LAYER:
				layer.visible = false
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		return null
	return ImageTexture.create_from_image(image)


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
	return await _change_to_node(next, swapped)


## Under the curtain: `next` replaces the current scene (then `swapped` runs), the curtain
## lifts.
func _change_to_node(next: Node, swapped := Callable()) -> bool:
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


## The change could not be made: everything stays as it was (a torn reality heals).
func _fail() -> void:
	if _tear.visible:
		_drop_preview()
		Engine.time_scale = 1.0
		if is_instance_valid(location) and is_instance_valid(location.player):
			location.player.rejected = false
			# Thrown out already: the expulsion takes back what it did as it goes. Asked again,
			# the tear alone takes them.
			if location.player.held:
				location.player.held = false
				location.rejection.expulsion.queue_free()
		await _tear.abort()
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


## A death: after DEATH_DELAY real seconds (paused with the game), the run's summary — unless
## that scene is not the one played any more.
func _on_player_died(scene: Node) -> void:
	get_tree().create_timer(DEATH_DELAY, false, false, true).timeout.connect(func() -> void:
		if is_instance_valid(scene) and get_tree().current_scene == scene:
			finish_run(false))


## The curtain comes down and the game stops under it.
func _cover() -> void:
	_hold()
	_curtain.visible = true
	await _fade(1.0, COVER_TIME)


## The game stops under whatever covers it.
func _hold() -> void:
	_paused_before = get_tree().paused
	get_tree().paused = true
	# Keys must not press a focused button under the curtain (the curtain stops the mouse).
	get_viewport().gui_release_focus()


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
