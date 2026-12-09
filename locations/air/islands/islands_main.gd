extends NelvarLocation
## The air map: islands and bridges over a sea of clouds.
##
## Shores and bridge sides do not stop the player (NelvarWorldData.EDGE_LAYER): off
## the ground they keep going for a moment (COYOTE_TIME), longer is a fall through
## the clouds. They come back where they last stood firmly, a little worse for it.
## Flight carries them over the sky, even from island to island; landing in it is a
## fall too. The brinks stop enemies, but a Runner's dash carries it past them: an enemy
## on the ground over the sky goes down (NelvarEnemy.fall()).

## Seconds off the ground before the fall.
const COYOTE_TIME := 0.15
const FALL_TIME := 0.75
const FALL_DAMAGE := 10.0
## A spot counts as firm footing this far from any edge (the body radius plus a
## little, still less than half a bridge: the middle of a bridge is firm).
const SAFE_CLEARANCE := NelvarPlayer.BODY_RADIUS + 10.0
## The body fades into the pale clouds below.
const FALL_TINT := Color(0.86, 0.92, 1.0, 0.0)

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
static func prepare(scene: PackedScene, world_seed: int) -> Variant:
	return _generate(scene_value(scene, &"world_config"), scene_value(scene, &"forest_config"),
		scene_value(scene, &"prop_config"), world_seed)


static func _generate(world_settings: NelvarWorldConfig, forest_settings: NelvarForestConfig,
		prop_settings: NelvarPropConfig, world_seed: int) -> Variant:
	var world := NelvarWorldGenerator.new().generate(world_settings, world_seed)
	if world == null:
		return null
	var forest := NelvarForestGenerator.new().generate(world, forest_settings)
	return [world, forest, NelvarPropGenerator.new().generate(world, forest, forest_settings, prop_settings)]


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
	enemy_spawner.start(NelvarIslandsGround.new(world_data, forest_data, prop_data))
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
	print("Nelvar seed: %d | islands: %d | bridges: %d | chunks: %d | trees: %d | groves: %d | rocks: %d | bushes: %d" % [
		world_data.world_seed, world_data.islands.size(), world_data.bridges.size(),
		world_data.leaves.size(), tree_nodes.size(), forest_data.clusters.size(), rocks, bushes])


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
