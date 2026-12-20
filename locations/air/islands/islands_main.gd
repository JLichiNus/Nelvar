extends NelvarLocation
## The air map: islands and bridges over a sea of clouds.
##
## Shores and bridge sides do not stop the player (NelvarWorldData.EDGE_LAYER): off
## the ground they keep going for a moment (COYOTE_TIME), longer is a fall through
## the clouds. They come back where they last stood firmly, a little worse for it.
## Flight carries them over the sky, even from island to island; landing in it is a
## fall too. The brinks stop enemies, but a Runner's dash carries it past them: an enemy
## on the ground over the sky goes down (NelvarEnemy.fall()).
##
## The Sky Jelly, the map's mini-boss, grazes over its clearing on the farthest large island
## (_jelly()): its furrows on the grass, its shadow and its hum lead the player to it.

## Seconds off the ground before the fall.
const COYOTE_TIME := 0.15
const FALL_TIME := 0.75
const FALL_DAMAGE := 10.0
## A spot counts as firm footing this far from any edge (the body radius plus a
## little, still less than half a bridge: the middle of a bridge is firm).
const SAFE_CLEARANCE := NelvarPlayer.BODY_RADIUS + 10.0
## The body fades into the pale clouds below.
const FALL_TINT := Color(0.86, 0.92, 1.0, 0.0)
const JELLY_SCENE := preload("res://enemies/sky_jelly/sky_jelly.tscn")
const BOSS_HUD_STYLE := preload("res://locations/air/islands/boss_hud_style.tres")
## The meter stopped at the cap while the Sky Jelly lives.
const HINT_CAP := "Острова держатся, пока над ними гудит медуза"
const MOSQUITO_SCENE := preload("res://enemies/mosquito/mosquito.tscn")
const RUNNER_SCENE := preload("res://enemies/runner/runner.tscn")
const MOSQUITO_HURT := preload("res://assets/audio/sfx/mosquito_hurt.tres")
const RUNNER_HURT := preload("res://assets/audio/sfx/runner_hurt.tres")

@export var world_config: NelvarWorldConfig
@export var forest_config: NelvarForestConfig = preload("res://locations/air/islands/forest_config.tres")
@export var prop_config: NelvarPropConfig = preload("res://locations/air/islands/prop_config.tres")

var world_data: NelvarWorldData
var forest_data: NelvarForestData
var prop_data: NelvarPropData
var tree_nodes: Array[NelvarTree] = []
var prop_nodes: Array[NelvarProp] = []
## Falls through the clouds (shores, bridge sides, landings in the sky).
var guard: NelvarFallGuard
## The map's mini-boss over its lair (null where no lair fitted) and the lair's furrows; a
## preview's jelly is out of the tree until _let_loose().
var jelly: NelvarSkyJelly
var lair_node: NelvarJellyLair
var _held_jelly := false
## Линька (GDD §3.6): its circle and the cloud ray's cast skin; null where none fitted.
var shed: NelvarShed
var shed_look: NelvarRaySkin
## Следы версий (GDD §3.7): their circles, each with its light among the actors.
var marks: Array[NelvarVersionMark] = []
## Гнёзда (GDD §3.8): the Mosquitoes' rain basin and the Runners' nest in tall grass, among the actors.
var nests: Array[NelvarNest] = []
## Hints said once on this map.
var _hinted := {}
## Falls through the clouds this run.
var falls: int:
	get:
		return guard.falls if guard != null else 0
## The art while it is painted (_paint_world()), in the order of the data.
var _island_arts: Array[NelvarIslandArt] = []
var _bridge_arts: Array[NelvarBridgeArt] = []
var _tree_arts: Array[NelvarTreeArt] = []
var _prop_arts: Array[NelvarPropArt] = []
var _terrain_painter := NelvarTerrainPainter.new()
var _bridge_painter := NelvarBridgePainter.new()
var _tree_painter := NelvarTreePainter.new()
var _prop_painter := NelvarPropPainter.new()
var _style: NelvarTerrainStyle
@onready var cloud_sea: NelvarCloudSea = $CloudSea
@onready var wind: NelvarWindParticles = $Wind
@onready var world_view: NelvarWorldView = $World
@onready var actors: Node2D = $Actors


func _entry_point(_entry: StringName) -> Vector2:
	return world_data.spawn_position


## The generators, ahead of the map (NelvarLocation.prepare_scene()): [world, forest,
## props], or null when the world does not come together.
static func prepare(scene: PackedScene, run_seed: int) -> Variant:
	return _generate(scene_value(scene, &"world_config"), scene_value(scene, &"forest_config"),
		scene_value(scene, &"prop_config"), run_seed)


static func _generate(world_settings: NelvarWorldConfig, forest_settings: NelvarForestConfig,
		prop_settings: NelvarPropConfig, run_seed: int) -> Variant:
	var world := NelvarWorldGenerator.new().generate(world_settings, run_seed)
	if world == null:
		return null
	var forest := NelvarForestGenerator.new().generate(world, forest_settings)
	var props := NelvarPropGenerator.new().generate(world, forest, forest_settings, prop_settings)
	# The console may force it (NelvarShed.forced, /shed next).
	NelvarPropGenerator.place_shed(world, forest, props,
		1.0 if NelvarShed.forced else NelvarPropGenerator.SHED_CHANCE)
	NelvarPropGenerator.place_marks(world, forest, props)
	NelvarPropGenerator.place_nests(world, forest, props, forest_settings)
	return [world, forest, props]


func _build() -> void:
	var made: Variant = prepared if prepared != null else _generate(world_config, forest_config, prop_config, world_seed)
	prepared = null
	if made == null:
		fail("Не удалось построить карту")
		return
	world_data = made[0]
	forest_data = made[1]
	prop_data = made[2]
	_paint_world()
	world_view.build(world_data, _island_arts, _bridge_arts)
	cloud_sea.texel_size = world_view.terrain_style.pixel_size
	cloud_sea.set_world_seed(world_data.world_seed)
	wind.texel_size = world_view.terrain_style.pixel_size
	for i in forest_data.trees.size():
		var node := NelvarTree.new()
		node.setup(forest_data.trees[i], _tree_arts[i])
		actors.add_child(node)
		tree_nodes.append(node)
	for i in prop_data.props.size():
		var node := NelvarProp.new()
		node.setup(prop_data.props[i], _prop_arts[i])
		actors.add_child(node)
		prop_nodes.append(node)
	_island_arts = []
	_bridge_arts = []
	_tree_arts = []
	_prop_arts = []
	guard = NelvarFallGuard.new(self, player, COYOTE_TIME, FALL_TIME, 0.35)
	guard.safe_position = enter_player()
	var ground := NelvarIslandsGround.new(world_data, forest_data, prop_data)
	_jelly(ground)
	_shed()
	_marks()
	_nests()
	_watch_cap()
	enemy_spawner.start(ground)
	show_seed()
	var large := 0
	for island in world_data.islands:
		if island.large:
			large += 1
	var rocks := prop_data.count(NelvarPropData.Kind.ROCK)
	var bushes := prop_data.count(NelvarPropData.Kind.BUSH)
	status_label.text = "%d крупных · %d малых · %d мостов · %d деревьев · %d камней · %d кустов" % [
		large, world_data.islands.size() - large, world_data.bridges.size(), tree_nodes.size(),
		rocks, bushes]
	var lair := world_data.jelly_lair
	print("Nelvar seed: %d | islands: %d | bridges: %d | chunks: %d | trees: %d | groves: %d | rocks: %d | bushes: %d | jelly's lair: %s | shed: %s | marks: %d | nests: %d" % [
		world_data.world_seed, world_data.islands.size(), world_data.bridges.size(),
		world_data.leaves.size(), tree_nodes.size(), forest_data.clusters.size(), rocks, bushes,
		str(lair.clearing.round()) if lair != null else "none",
		str(world_data.shed.spot.round()) if world_data.shed != null else "none", world_data.marks.size(),
		world_data.nests.size()])


## The Sky Jelly grazing over its clearing, its furrows on the grass round it; the map's
## mini-boss.
func _jelly(ground: NelvarIslandsGround) -> void:
	var lair := world_data.jelly_lair
	if lair == null:
		return
	var near: Array[Node2D] = []
	var spots := PackedVector2Array()
	for prop in prop_nodes:
		if not prop.prop_data.is_solid() and prop.position.distance_to(lair.clearing) <= lair.radius + 260.0:
			near.append(prop)
			spots.append(prop.position)
	lair_node = NelvarJellyLair.new()
	lair_node.name = "JellyLair"
	lair_node.setup(lair, spots)
	world_view.add_child(lair_node)
	jelly = JELLY_SCENE.instantiate() as NelvarSkyJelly
	jelly.ground = ground
	jelly.lair_clearing = lair.clearing
	jelly.lair_radius = lair.radius
	jelly.furrows = lair_node
	jelly.bushes = near
	jelly.hud_style = BOSS_HUD_STYLE
	jelly.position = actors.to_local(lair.clearing)
	set_mini_boss(jelly)
	if visit.preview:
		_held_jelly = true
	else:
		actors.add_child(jelly)


## Линька: the cloud ray's cast skin flat on the grass (under everything standing, like the
## jelly's furrows), its circle before it.
func _shed() -> void:
	var spec := world_data.shed
	if spec == null:
		return
	shed_look = NelvarRaySkin.new()
	shed_look.name = "ShedSkin"
	shed_look.setup(spec.appearance_seed)
	shed_look.position = spec.skin
	add_child(shed_look)
	shed = NelvarShed.new()
	shed.name = "Shed"
	shed.radius = spec.radius
	shed.position = spec.spot
	shed.look = shed_look
	shed.map = self
	shed.held = visit.preview
	add_child(shed)
	shed.taken()


## A Линька from the console (/shed here): the skin and its circle just south of `near`
## (global), over whatever is there.
func put_shed(near: Vector2) -> NelvarShed:
	var skin := near + Vector2.DOWN * (NelvarPropGenerator.SHED_SKIN.y + 16.0)
	var look := NelvarRaySkin.new()
	look.name = "ConsoleShedSkin"
	look.setup(randi())
	add_child(look)
	look.global_position = skin
	return NelvarShed.put(self, look, skin + Vector2.DOWN * (NelvarPropGenerator.SHED_RADIUS
		+ NelvarPropGenerator.SHED_GAP), NelvarPropGenerator.SHED_RADIUS)

## Следы версий: each circle on the grass, its light among the actors over it.
func _marks() -> void:
	for spec in world_data.marks:
		var look := NelvarVersionMarkLook.new()
		look.name = "MarkLight%d" % spec.version
		look.setup(spec.version, spec.appearance_seed)
		look.position = actors.to_local(spec.spot)
		actors.add_child(look)
		var mark := NelvarVersionMark.new()
		mark.name = "Mark%d" % spec.version
		mark.version = spec.version
		mark.radius = spec.radius
		mark.position = spec.spot
		mark.look = look
		mark.map = self
		mark.spawner = enemy_spawner
		mark.held = visit.preview
		add_child(mark)
		marks.append(mark)


## Гнёзда: each nest among the actors at its spot, its look the rain basin or the tall grass, its
## kind the spawner's own.
func _nests() -> void:
	for spec in world_data.nests:
		var of_mosquito := spec.kind == NelvarWorldData.Nest.Kind.MOSQUITO
		put_nest(_spawner_kind(MOSQUITO_SCENE if of_mosquito else RUNNER_SCENE), spec.spot, spec.appearance_seed)


## A nest of `kind` (the Mosquitoes' or the Runners'; null for any other) at `at` among the
## actors, hit over its whole look; also the console's (/nest). Held while the map is a preview.
func put_nest(kind: NelvarEnemyKind, at: Vector2, appearance_seed: int) -> NelvarNest:
	if kind == null or kind.scene != MOSQUITO_SCENE and kind.scene != RUNNER_SCENE:
		return null
	var of_mosquito := kind.scene == MOSQUITO_SCENE
	var nest := NelvarNest.new()
	nest.name = "Nest%d" % nests.size()
	nest.kind = kind
	nest.radius = NelvarPropGenerator.NEST_RADIUS[NelvarWorldData.Nest.Kind.MOSQUITO if of_mosquito
		else NelvarWorldData.Nest.Kind.RUNNER]
	nest.release = Vector2i(2, 3)
	nest.hum_pitch = 1.45 if of_mosquito else 1.1
	nest.hurt_stream = MOSQUITO_HURT if of_mosquito else RUNNER_HURT
	nest.spawner = enemy_spawner
	nest.held = visit.preview
	nest.position = actors.to_local(at)
	var look: NelvarNestLook
	if of_mosquito:
		look = NelvarRainBasin.new()
		nest.hit_rect = NelvarRainBasin.drawn()
	else:
		look = NelvarGrassNest.new()
		nest.hit_rect = NelvarGrassNest.drawn()
	look.setup(appearance_seed)
	nest.look = look
	nest.add_child(look)
	actors.add_child(nest)
	nests.append(nest)
	return nest


func _spawner_kind(scene: PackedScene) -> NelvarEnemyKind:
	if enemy_spawner != null:
		for kind in enemy_spawner.enemy_kinds:
			if kind.scene == scene:
				return kind
	return null


## The meter stops at the cap: the map says why (once).
func _watch_cap() -> void:
	if rejection != null and has_mini_boss and not rejection.capped.is_connected(_on_capped):
		rejection.capped.connect(_on_capped)


func _on_capped() -> void:
	if not _hinted.has(HINT_CAP):
		_hinted[HINT_CAP] = true
		say(HINT_CAP)


func _let_loose() -> void:
	if _held_jelly:
		_held_jelly = false
		actors.add_child(jelly)
	if shed != null:
		shed.release()
	for mark in marks:
		mark.release()
	for nest in nests:
		nest.release_preview()
	_watch_cap()


## A preview dropped before it was played: its jelly was never in the tree.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _held_jelly and is_instance_valid(jelly):
		jelly.free()


## The islands, the bridges, the trees, the rocks and the bushes, all painted on several
## cores before the first frame (NelvarPaintQueue: all of it is urgent, the map is small).
func _paint_world() -> void:
	_island_arts.resize(world_data.islands.size())
	_bridge_arts.resize(world_data.bridges.size())
	_tree_arts.resize(forest_data.trees.size())
	_prop_arts.resize(prop_data.props.size())
	_style = world_view.terrain_style
	var queue := NelvarPaintQueue.new(_paint_job, _lay, "Air art")
	for i in world_data.islands.size():
		queue.add(["island", i], 0.0, true)
	for i in world_data.bridges.size():
		queue.add(["bridge", i], 0.0, true)
	for i in forest_data.trees.size():
		queue.add(["tree", i], 0.0, true)
	for i in prop_data.props.size():
		queue.add(["prop", i], 0.0, true)
	queue.start(0.0)
	queue.wait()


## Runs on the painters.
func _paint_job(job: Array) -> Variant:
	var style := _style
	var i: int = job[1]
	match job[0]:
		"island":
			return _terrain_painter.paint_island(world_data.islands[i], world_data, style)
		"bridge":
			return _bridge_painter.paint_bridge(world_data.bridges[i], world_data, maxi(1, style.pixel_size))
		"tree":
			return _tree_painter.paint(forest_data.trees[i], style)
	return _prop_painter.paint(prop_data.props[i], style)


## On the main thread: the textures made, the art kept in its place.
func _lay(job: Array, result: Variant, _late: bool) -> void:
	var i: int = job[1]
	result.bake()
	match job[0]:
		"island":
			_island_arts[i] = result
		"bridge":
			_bridge_arts[i] = result
		"tree":
			_tree_arts[i] = result
		"prop":
			_prop_arts[i] = result


func _physics_process(delta: float) -> void:
	if world_data == null:
		return
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if not world_data.is_walkable(enemy.global_position):
			enemy.fall()
	if guard.is_down():
		return
	var feet := player.global_position
	var flying := player.is_airborne()
	var walkable := world_data.is_walkable(feet)
	if guard.update(delta, flying or walkable,
			walkable and not flying and world_data.is_firm(feet, SAFE_CLEARANCE)):
		# Nothing underfoot: through the clouds, back on the ground last stood on firmly.
		guard.fall(FALL_TINT, FALL_DAMAGE)


## F3: the chunks, the trunks' and the rocks' colliders.
func _set_debug(shown: bool) -> bool:
	world_view.show_chunks(shown)
	for tree in tree_nodes:
		tree.show_collision = shown
		tree.queue_redraw()
	for prop in prop_nodes:
		prop.show_collision = shown
		prop.queue_redraw()
	return true
