extends NelvarLocation
## The air map: islands over a sea of clouds, joined by wind currents
## (NelvarWindCurrent, NelvarWorldData.Link): stepping into one's mouth by either shore, or
## coming down on it over the sky, the Wanderer is carried to the island across (_ride()),
## steering a little; out of its width over the sky they fall.
##
## Shores do not stop the player (NelvarWorldData.EDGE_LAYER): off the ground they keep
## going for a moment (COYOTE_TIME), longer is a fall through the clouds. They come back
## where they last stood firmly, a little worse for it. Flight carries them over the sky,
## even from island to island; landing in it is a fall too, but on a current. The brinks stop
## enemies, but a Runner's dash carries it past them: an enemy on the ground over the sky goes
## down (NelvarEnemy.fall()), but on a current. The ones that go on foot (NelvarEnemy.can_ride())
## cross by the currents after the Wanderer (_carry_enemies()); a push out of one is a fall.
##
## The Sky Jelly, the map's mini-boss, grazes over its clearing on the farthest large island
## (_jelly()): its furrows on the grass, its shadow and its hum lead the player to it.

## Seconds off the ground before the fall.
const COYOTE_TIME := 0.15
const FALL_TIME := 0.75
const FALL_DAMAGE := 10.0
## A spot counts as firm footing this far from any edge (the body radius plus a little).
const SAFE_CLEARANCE := NelvarPlayer.BODY_RADIUS + 10.0
## The body fades into the pale clouds below.
const FALL_TINT := Color(0.86, 0.92, 1.0, 0.0)
## A current takes the Wanderer, sets them down.
const RIDE_TAKE := preload("res://assets/audio/sfx/flight_lift.tres")
const RIDE_LAND := preload("res://assets/audio/sfx/flight_land.tres")
const JELLY_SCENE := preload("res://enemies/sky_jelly/sky_jelly.tscn")
const BOSS_HUD_STYLE := preload("res://locations/air/islands/boss_hud_style.tres")
## The meter stopped at the cap while the Sky Jelly lives.
const HINT_CAP := "Острова держатся, пока над ними гудит медуза"
const MOSQUITO_SCENE := preload("res://enemies/mosquito/mosquito.tscn")
const RUNNER_SCENE := preload("res://enemies/runner/runner.tscn")
const MOSQUITO_HURT := preload("res://assets/audio/sfx/mosquito_hurt.tres")
const RUNNER_HURT := preload("res://assets/audio/sfx/runner_hurt.tres")
## Тайник (GDD §3.9): its hint; the haze over the hub (it lies lower, in the clouds).
const HINT_CACHE := "Где-то над облаками свистит ветер"
const CACHE_CHIME := preload("res://assets/audio/sfx/cache_chime_air.wav")
const HAZE := Color(0.86, 0.9, 1.0, 0.26)
## The upper island hangs high over the hub (drawn up the screen, north of the vent), its own
## level over everything (SKY_Z): its art, then what stands on it, then the Wanderer while they
## are up there (`up`). It is seen only from up there: from the ground it is not drawn at all
## (only its shadow on the hub). Going up it fades in and the level below goes under a haze
## (SKY_HAZE), going down the other way round, over SKY_FADE.
const SKY_Z := 50
const SKY_HAZE := Color(0.84, 0.89, 1.0, 0.62)
const SKY_FADE := 0.8
## The hub's plate (NelvarLiftPlate) carries the Wanderer up to it and back (_carry()): they
## stand on it loose for STAND_TIME (once off it since it last set them down), it goes straight
## up the screen (the arrival is right over the vent) or down, slowly at first and last, the
## camera on the body, at PLATE_SPEED within PLATE_TIME.
const STAND_TIME := 1.0
const PLATE_SPEED := 1000.0
const PLATE_TIME := Vector2(1.8, 3.4)
const PLATE_SOUND := preload("res://assets/audio/sfx/boulder_roll.tres")


## An enemy in a current and which way it carries it.
class Rider:
	var enemy: NelvarEnemy
	var current: NelvarWindCurrent
	var sense := 1.0


@export var world_config: NelvarWorldConfig
@export var forest_config: NelvarForestConfig = preload("res://locations/air/islands/forest_config.tres")
@export var prop_config: NelvarPropConfig = preload("res://locations/air/islands/prop_config.tres")

var world_data: NelvarWorldData
var forest_data: NelvarForestData
var prop_data: NelvarPropData
var tree_nodes: Array[NelvarTree] = []
var prop_nodes: Array[NelvarProp] = []
## Falls through the clouds (shores, landings in the sky).
var guard: NelvarFallGuard
## The map's mini-boss over its lair (null where no lair fitted) and the lair's furrows; a
## preview's jelly is out of the tree until _let_loose().
var jelly: NelvarSkyJelly
var lair_node: NelvarJellyLair
var _held_jelly := false
## Линька (GDD §3.6): its circle and the cloud ray's cast skin; null where none fitted.
var shed: NelvarShed
var shed_look: NelvarRaySkin
## The wind currents of the links between the islands, one a link, under the actors; the one
## carrying the Wanderer now (null: none) and which way (NelvarWindCurrent.sense_at()).
var currents: Array[NelvarWindCurrent] = []
var riding: NelvarWindCurrent
var riding_sense := 1.0
## The enemies the currents carry now.
var riders: Array[Rider] = []
## What the enemies know of the map.
var footing: NelvarIslandsGround
## Тайник (GDD §3.9): its hint, the hub (vent and earth spouts: the console's gate), the plug
## stones (carried over by the links' currents); on the upper island the Источник, the two Линьки.
## Null and empty on a map without one.
var cache: NelvarCache
var pipe: NelvarSkyPipe
var plug_stones: Array[NelvarPlugStone] = []
var spring: NelvarSpring
var cache_sheds: Array[NelvarShed] = []
## True while the plate carries the Wanderer up or down; how long they have stood on it, and
## whether they have been off it since it last set them down.
var carried := false
var _stood := 0.0
var _off_plate := true
## True while the Wanderer is on the upper island's level (from the throw up to the step off).
var up := false
## The upper island's level (SKY_Z): its art and what stands on it; the haze over the level
## below.
var sky_level: Node2D
var sky_stage: Node2D
var _sky_haze: Node2D
var _camera_rest := Vector2.ZERO
## Hints said once on this map.
var _hinted := {}
## Falls through the clouds this run.
var falls: int:
	get:
		return guard.falls if guard != null else 0
## The art while it is painted (_paint_world()), in the order of the data.
var _island_arts: Array[NelvarIslandArt] = []
var _tree_arts: Array[NelvarTreeArt] = []
var _prop_arts: Array[NelvarPropArt] = []
var _bands: Array[Array] = []
var _queue: NelvarPaintQueue
var _terrain_painter := NelvarTerrainPainter.new()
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
	# Тайник takes links away and adds its upper island: before the trees. The console may
	# force it (NelvarCache.forced, /cache next).
	NelvarIslandsCacheStage.place(world, world_settings,
		1.0 if NelvarCache.forced else NelvarIslandsCacheStage.CHANCE)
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
	await _paint_world()
	world_view.hidden_island = world_data.cache.sky if world_data.cache != null else -1
	await world_view.build(world_data, _island_arts, breathe)
	cloud_sea.texel_size = world_view.terrain_style.pixel_size
	cloud_sea.set_world_seed(world_data.world_seed)
	wind.texel_size = world_view.terrain_style.pixel_size
	for i in forest_data.trees.size():
		var node := NelvarTree.new()
		node.setup(forest_data.trees[i], _tree_arts[i])
		actors.add_child(node)
		tree_nodes.append(node)
		await breathe()
	for i in prop_data.props.size():
		var node := NelvarProp.new()
		node.setup(prop_data.props[i], _prop_arts[i])
		actors.add_child(node)
		prop_nodes.append(node)
		await breathe()
	_island_arts = []
	_tree_arts = []
	_prop_arts = []
	guard = NelvarFallGuard.new(self, player, COYOTE_TIME, FALL_TIME, 0.35)
	guard.safe_position = enter_player()
	footing = NelvarIslandsGround.new(world_data, forest_data, prop_data)
	await breathe()
	await _currents()
	_jelly()
	await breathe()
	_shed()
	await breathe()
	await _marks()
	await _nests()
	await _cache()
	await breathe()
	_watch_cap()
	enemy_spawner.start(footing)
	show_seed()
	var large := 0
	for island in world_data.islands:
		if island.large:
			large += 1
	var rocks := prop_data.count(NelvarPropData.Kind.ROCK)
	var bushes := prop_data.count(NelvarPropData.Kind.BUSH)
	status_label.text = "%d крупных · %d малых · %d потоков · %d деревьев · %d камней · %d кустов" % [
		large, world_data.islands.size() - large, currents.size(), tree_nodes.size(),
		rocks, bushes]
	var lair := world_data.jelly_lair
	print("Nelvar seed: %d | islands: %d | links: %d | chunks: %d | trees: %d | groves: %d | rocks: %d | bushes: %d | jelly's lair: %s | shed: %s | marks: %d | nests: %d | cache: %s" % [
		world_data.world_seed, world_data.islands.size(), world_data.links.size(),
		world_data.leaves.size(), tree_nodes.size(), forest_data.clusters.size(), rocks, bushes,
		str(lair.clearing.round()) if lair != null else "none",
		str(world_data.shed.spot.round()) if world_data.shed != null else "none", world_data.marks.size(),
		world_data.nests.size(), str(world_data.cache.vent.round()) if world_data.cache != null else "none"])


func _current_seed(link: int) -> int:
	return world_data.world_seed + 977 * link


## The wind currents of the links, under the actors (over the islands' ground).
func _currents() -> void:
	var layer := Node2D.new()
	layer.name = "Currents"
	layer.z_index = -1
	add_child(layer)
	move_child(layer, actors.get_index())
	for i in world_data.links.size():
		var link := world_data.links[i]
		var current := NelvarWindCurrent.new()
		current.name = "Current%d" % i
		current.setup(link.flow, link.island_a, link.island_b, world_data, _current_seed(i), _bands[i])
		current.held = visit.preview
		layer.add_child(current)
		currents.append(current)
		await breathe()
	_bands = []


## The Sky Jelly grazing over its clearing, its furrows on the grass round it; the map's
## mini-boss.
func _jelly() -> void:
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
	jelly.ground = footing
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
		keep_mark(mark)
		await breathe()


## Гнёзда: each nest among the actors at its spot, its look the rain basin or the tall grass, its
## kind the spawner's own.
func _nests() -> void:
	for spec in world_data.nests:
		var of_mosquito := spec.kind == NelvarWorldData.Nest.Kind.MOSQUITO
		put_nest(_spawner_kind(MOSQUITO_SCENE if of_mosquito else RUNNER_SCENE), spec.spot, spec.appearance_seed)
		await breathe()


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
	keep_nest(nest)
	return nest


## Тайник: the hub's vent and earth spouts (the console's gate), a plug stone in each pit (on
## islands of the map: the links' currents carry them over); on the upper island the rain bowl (the Источник), the
## cloud rays' skins of its two Линьки with their circles; the shadow of the
## upper island on the clouds by the hub; the hint that the map has it. The hub's plate, loose,
## carries the Wanderer up to the upper island and back (_carry()).
func _cache() -> void:
	var spec := world_data.cache
	if spec == null:
		return
	pipe = NelvarSkyPipe.new()
	pipe.name = "Pipe"
	pipe.position = spec.vent
	pipe.setup(spec.sockets, spec.appearance_seed)
	pipe.held = visit.preview
	pipe.stage = actors
	add_child(pipe)
	for i in spec.stones.size():
		var pit := NelvarPlugStone.Pit.new()
		pit.name = "Pit%d" % i
		pit.position = spec.homes[i]
		add_child(pit)
		var stone := NelvarPlugStone.new()
		stone.name = "PlugStone%d" % i
		stone.index = i
		stone.setup(spec.homes[i], spec.appearance_seed + 17 * i)
		stone.world = world_data
		stone.forest = forest_data
		stone.props = prop_data
		stone.pipe = pipe
		stone.currents.append_array(currents)
		stone.held = visit.preview
		stone.position = actors.to_local(spec.homes[i])
		actors.add_child(stone)
		plug_stones.append(stone)
		await breathe()
	pipe.stones = plug_stones
	if spec.shadow.is_finite():
		var shadow := NelvarSkyShadow.new()
		shadow.name = "SkyShadow"
		shadow.setup(spec.appearance_seed)
		shadow.position = spec.shadow
		add_child(shadow)
	_sky_level(spec.sky)
	await breathe()
	var bowl := NelvarSkyBowl.new()
	bowl.name = "Bowl"
	bowl.setup(spec.appearance_seed)
	spring = NelvarSpring.new()
	spring.name = "Spring"
	spring.radius = spec.spring_radius
	spring.squash = NelvarIslandsCacheStage.SPRING_SQUASH
	spring.position = spec.spring
	spring.look = bowl
	spring.held = visit.preview
	spring.add_child(bowl)
	sky_stage.add_child(spring)
	for i in spec.sheds.size():
		var shed_spec := spec.sheds[i]
		var look := NelvarRaySkin.new()
		look.name = "CacheSkin%d" % i
		look.setup(shed_spec.appearance_seed)
		look.position = shed_spec.skin
		look.z_index = -1
		sky_stage.add_child(look)
		var made := NelvarShed.new()
		made.name = "CacheShed%d" % i
		made.radius = shed_spec.radius
		made.position = shed_spec.spot
		made.look = look
		made.map = self
		made.held = visit.preview
		sky_stage.add_child(made)
		cache_sheds.append(made)
		await breathe()
	cache = NelvarCache.new()
	cache.name = "Cache"
	cache.map = self
	cache.text = HINT_CACHE
	cache.chime = CACHE_CHIME
	var sky := spec.sky
	cache.contains = func(point: Vector2) -> bool: return up and world_data.island_at(point) == sky
	cache.where = world_data.islands[sky].center
	cache.entrance = spec.vent
	cache.gate = pipe
	cache.spring = spring
	cache.held = visit.preview
	add_child(cache)
	cache.taken()


## The upper island's level over everything: its art (taken out of the world's view), its
## bushes, the haze for the level below; all of it unseen until the Wanderer goes up. What
## stands on it goes in `sky_stage`.
func _sky_level(sky: int) -> void:
	var art: NelvarIslandArt = world_view.terrain_art[sky]
	_sky_haze = Node2D.new()
	_sky_haze.name = "SkyHaze"
	_sky_haze.z_index = SKY_Z - 1
	_sky_haze.modulate.a = 0.0
	_sky_haze.visible = false
	var extent := Vector2.ONE * world_config.world_size
	_sky_haze.draw.connect(func() -> void: _sky_haze.draw_rect(Rect2(-extent, extent * 2.0), SKY_HAZE))
	add_child(_sky_haze)
	sky_level = Node2D.new()
	sky_level.name = "SkyLevel"
	sky_level.z_index = SKY_Z
	sky_level.modulate.a = 0.0
	sky_level.visible = false
	add_child(sky_level)
	var ground := Node2D.new()
	ground.name = "Ground"
	ground.draw.connect(func() -> void:
		ground.draw_texture_rect(art.underside_texture, art.world_rect, false)
		ground.draw_texture_rect(art.surface_texture, art.world_rect, false))
	sky_level.add_child(ground)
	sky_stage = Node2D.new()
	sky_stage.name = "Stage"
	sky_stage.z_index = 2
	sky_stage.y_sort_enabled = true
	sky_level.add_child(sky_stage)
	for prop in prop_nodes:
		if prop.prop_data.island_id == sky:
			prop.reparent(sky_stage)
			# Unseen from below: it hides nobody there.
			NelvarOcclusionOutline.remove_occluder(prop)
	_camera_rest = player.camera.position
	child_entered_tree.connect(_on_child_entered)


## The loose plate under the Wanderer: stood on for STAND_TIME (on foot, once off it since it
## last set them down), it carries them up or down.
func _watch_plate(feet: Vector2, delta: float) -> void:
	if pipe == null or not pipe.is_dead() or carried or pipe.plate == null:
		return
	# Only stepping off it lets it go again: not the hop of being set down on it.
	if not pipe.plate.carries(feet):
		_stood = 0.0
		_off_plate = true
		return
	if not _off_plate or player.is_airborne() or player.is_dead() or player.is_falling() or player.held:
		_stood = 0.0
		return
	_stood += delta
	if _stood >= STAND_TIME:
		_carry(not up)


## The plate (holding the Wanderer: NelvarPlayer.grab()) goes straight up the screen from the
## vent to the arrival on the upper island, or down from there; the Wanderer keeps their place
## on it, the camera on the body. Going up they are on the upper level (`up`) from the start;
## going down, from the end on the level below. False when they cannot be taken now.
func _carry(rise: bool) -> bool:
	if carried:
		return false
	# Up there nothing takes them (aloft): the plate does.
	var was_aloft := player.aloft
	player.aloft = false
	if not player.grab(pipe):
		player.aloft = was_aloft
		return false
	carried = true
	_stood = 0.0
	_off_plate = false
	var plate := pipe.plate
	var vent := world_data.cache.vent
	var arrival := world_data.cache.arrival
	var offset := player.global_position - plate.global_position
	var span := vent.y - arrival.y
	var time := clampf(span / PLATE_SPEED, PLATE_TIME.x, PLATE_TIME.y)
	if rise:
		_go_up(true)
	else:
		_go_up(false)
		player.z_index = SKY_Z + 3
	# From the vent, `height` up the screen: up there the same place on screen is the arrival.
	plate.position = vent
	plate.docked_up = false
	plate.aloft = true
	plate.height = span if not rise else 0.0
	NelvarOneShotSound.play(self, PLATE_SOUND, plate.global_position, -2.0, 0.6, 0.05)
	player.shake_camera(4.0, 0.4)
	var flight := _flight()
	flight.tween_method(func(t: float) -> void:
		var h := span * smoothstep(0.0, 1.0, t if rise else 1.0 - t)
		plate.height = h
		_carry_body(vent + offset, h), 0.0, 1.0, time)
	flight.tween_callback(func() -> void:
		plate.height = 0.0
		plate.docked_up = rise
		plate.aloft = rise
		plate.position = arrival if rise else vent
		_set_down((arrival if rise else vent) + offset))
	return true


## Onto the upper island's level (`on`) or back on the level below: the Wanderer over or under
## the island, the island and the haze over the level below fading in or out, nothing below
## reaching them. What the Wanderer looses up there (their shots, their bursts) goes over it
## too (_on_child_entered()).
func _go_up(on: bool) -> void:
	up = on
	player.aloft = on
	player.z_index = SKY_Z + 3 if on else 0
	var outline := player.get_node_or_null(^"OcclusionOutline") as CanvasItem
	if outline != null:
		outline.visible = false
		outline.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	for layer: CanvasItem in [_sky_haze, sky_level]:
		layer.visible = true
		var fade := create_tween()
		fade.tween_property(layer, "modulate:a", 1.0 if on else 0.0, SKY_FADE)
		if not on:
			fade.tween_callback(layer.hide)


func _on_child_entered(node: Node) -> void:
	if up and node is CanvasItem and node != _sky_haze and node != sky_level:
		(node as CanvasItem).z_index = SKY_Z + 4


## The body `height` up the screen over `ground` (the player's ground point), the camera on it.
func _carry_body(ground: Vector2, height: float) -> void:
	player.carry_to(ground, height)
	player.camera.position = _camera_rest + Vector2(0.0, -height)


## The map's own tween, on the physics frames (the player is moved there): if the map is left
## meanwhile, it goes with it.
func _flight() -> Tween:
	return create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)


## Set down at `to` softly, no harm; it is where a fall brings them back now.
func _set_down(to: Vector2) -> void:
	_carry_body(to, 0.0)
	if not up:
		player.z_index = 0
	player.release(0.01, 0.0)
	guard.safe_position = to
	carried = false


## A Источник from the console (/cache here): the rain bowl just below `near`.
func put_spring(near: Vector2) -> NelvarSpring:
	var bowl := NelvarSkyBowl.new()
	bowl.name = "ConsoleBowl"
	bowl.setup(randi())
	var made := NelvarSpring.put(self, bowl, near + Vector2.DOWN * 96.0, NelvarIslandsCacheStage.SPRING_RADIUS)
	made.squash = NelvarIslandsCacheStage.SPRING_SQUASH
	return made


## Тайник's hub lies lower, in the haze of the clouds: its art paled.
static func _haze(art: NelvarIslandArt) -> void:
	for image: Image in [art.surface_image, art.underside_image]:
		if image == null:
			continue
		var fog := Image.create(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8)
		fog.fill(HAZE)
		image.blend_rect_mask(fog, image.duplicate() as Image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i.ZERO)


## All that stands or lies on island `id` and goes where it goes (NelvarIslandsExpulsion): no
## enemies, nor what flies or passes over it.
func standing_on(id: int) -> Array[Node2D]:
	var found: Array[Node2D] = []
	var bounds := world_data.islands[id].bounds
	for parent: Node in [self, actors]:
		for child in parent.get_children():
			if not (child is NelvarTree or child is NelvarProp or child is NelvarNest or child is NelvarVersionMark
					or child is NelvarVersionMarkLook or child is NelvarShed or child is NelvarRaySkin
					or child is NelvarSkyPipe or child is NelvarLiftPlate or child is NelvarLiftPlate.Socket
					or child is NelvarEarthSpout or child is NelvarPlugStone or child is NelvarPlugStone.Pit
					or child is NelvarSkyShadow):
				continue
			var node := child as Node2D
			if bounds.has_point(node.global_position) and world_data.island_at(node.global_position) == id:
				found.append(node)
	if lair_node != null and world_data.jelly_lair.island_id == id:
		found.append(lair_node)
	return found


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
	for current in currents:
		current.release()
	if shed != null:
		shed.release()
	for mark in marks:
		mark.release()
	for nest in nests:
		nest.release_preview()
	if cache != null:
		# Back in the shown tree, the upper island's bushes registered again: unseen from below.
		for prop in sky_stage.get_children():
			NelvarOcclusionOutline.remove_occluder(prop)
		cache.release()
		pipe.release()
		spring.release()
		for made in cache_sheds:
			made.release()
		for stone in plug_stones:
			stone.release()
	_watch_cap()


## A preview dropped before it was played: its jelly was never in the tree.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _held_jelly and is_instance_valid(jelly):
		jelly.free()


func is_painting() -> bool:
	return _queue != null and _queue.busy()


func paint_on() -> void:
	if _queue != null:
		_queue.lay_in(player.global_position, false)


## Dropped while its art is still painted (a preview): the painters drop what is left.
func _exit_tree() -> void:
	if not relocating and _queue != null:
		_queue.stop()


## The islands, the trees, the rocks, the bushes and the currents' bands, all painted on several
## cores before the first frame (NelvarPaintQueue: all of it is urgent, the map is small).
func _paint_world() -> void:
	_island_arts.resize(world_data.islands.size())
	_tree_arts.resize(forest_data.trees.size())
	_prop_arts.resize(prop_data.props.size())
	_bands.resize(world_data.links.size())
	_style = world_view.terrain_style
	_queue = paint_queue(_paint_job, _lay, "Air art")
	for i in world_data.islands.size():
		_queue.add(["island", i])
	for i in forest_data.trees.size():
		_queue.add(["tree", i])
	for i in prop_data.props.size():
		_queue.add(["prop", i])
	for i in world_data.links.size():
		_queue.add(["band", i])
	_queue.start()
	await painted(_queue)


## Runs on the painters.
func _paint_job(job: Array) -> Variant:
	var style := _style
	var i: int = job[1]
	match job[0]:
		"island":
			var art := _terrain_painter.paint_island(world_data.islands[i], world_data, style)
			var spec := world_data.cache
			if spec != null and spec.owns(i) and i != spec.sky:
				_haze(art)
			return art
		"tree":
			return _tree_painter.paint(forest_data.trees[i], style)
		"band":
			return NelvarWindCurrent.paint(world_data.links[i].flow, _current_seed(i))
	return _prop_painter.paint(prop_data.props[i], style)


## On the main thread: the textures made, the art kept in its place.
func _lay(job: Array, result: Variant, _late: bool) -> void:
	var i: int = job[1]
	if job[0] == "band":
		_bands[i] = result
		return
	result.bake()
	match job[0]:
		"island":
			_island_arts[i] = result
		"tree":
			_tree_arts[i] = result
		"prop":
			_prop_arts[i] = result


func _physics_process(delta: float) -> void:
	if world_data == null:
		return
	_carry_enemies()
	if guard.is_down():
		if riding != null:
			riding.rider = Vector2.INF
			riding = null
		return
	var feet := player.global_position
	var island := world_data.island_at(feet)
	var walkable := island >= 0
	if world_data.cache != null:
		# The upper island holds only who is up there; up there, nothing else does.
		walkable = walkable and (island == world_data.cache.sky) == up
	_ride(feet, walkable)
	if riding != null:
		footing.follow(riding.island_b if riding_sense > 0.0 else riding.island_a)
	elif walkable and not up:
		footing.follow(island)
	_watch_plate(feet, delta)
	var flying := player.is_airborne() or riding != null
	if guard.update(delta, flying or walkable,
			walkable and not flying and world_data.is_firm(feet, SAFE_CLEARANCE)):
		# Nothing underfoot (up there too: the plate is the only way down): through the clouds, back on the ground last stood on firmly.
		guard.fall(FALL_TINT, FALL_DAMAGE)


## The current carrying the Wanderer: it holds them while they stay in it, short of the end they
## go to, and sets them down there; otherwise one takes them in a mouth or over the sky, the way
## it goes from where they came in. Not in
## a flight of their own, a throw, claws, a tongue, nor up on the upper island.
func _ride(feet: Vector2, walkable: bool) -> void:
	var free := not (player.is_dead() or player.is_falling() or player.held or up or carried \
		or player.is_launched() or player.is_grabbed() or player.is_ability_active(&"flight"))
	if riding != null:
		var there := riding.ends(riding.locate(feet).x, riding_sense)
		if not free or there or not riding.holds(feet):
			if free and there:
				riding.carried += 1
				NelvarOneShotSound.play(self, RIDE_LAND, feet, -6.0, 1.0, 0.1)
			riding.rider = Vector2.INF
			riding = null
	if riding == null and free:
		for current in currents:
			if current.takes(feet, not walkable):
				riding = current
				riding_sense = current.sense_at(feet, player.velocity)
				NelvarOneShotSound.play(self, RIDE_TAKE, feet, -4.0, 1.0, 0.1)
				break
	if riding != null:
		riding.rider = feet
		riding.blow(riding_sense)
		player.ride(riding.flow(feet, riding_sense))


## The currents and the enemies: each rider is carried on, set down at the far end or let go
## out of the width; then the ones on the ground: a mouth takes one that is crossing by it to
## the Wanderer's island (no other: nobody is carried off in the middle of a fight), over the
## sky a current takes any that can ride, the rest go down.
func _carry_enemies() -> void:
	for i in range(riders.size() - 1, -1, -1):
		if not _carry_enemy(riders[i]):
			riders.remove_at(i)
	for enemy in NelvarEnemy.on_ground(get_tree()):
		var at := enemy.global_position
		var island := world_data.island_at(at)
		if island < 0:
			if not (enemy.can_ride() and _take_enemy(enemy, currents, true)):
				enemy.fall()
		elif enemy.wants_ride() and footing.way_from(island) >= 0:
			_take_enemy(enemy, [currents[footing.way_from(island)]], false)


## One of `among` takes the enemy where it is; false when none does.
func _take_enemy(enemy: NelvarEnemy, among: Array[NelvarWindCurrent], over_sky: bool) -> bool:
	var at := enemy.global_position
	for current in among:
		if not current.takes(at, over_sky):
			continue
		var rider := Rider.new()
		rider.enemy = enemy
		rider.current = current
		rider.sense = current.sense_at(at, enemy.velocity)
		riders.append(rider)
		NelvarOneShotSound.play(self, RIDE_TAKE, at, -12.0, 1.2, 0.1)
		enemy.ride(current.flow(at, rider.sense))
		return true
	return false


## Carries the rider on for a step; false once it is no longer carried: dead or gone, at the
## end, out of the width, or stopped on the ground across by something in the way.
func _carry_enemy(rider: Rider) -> bool:
	if not is_instance_valid(rider.enemy) or rider.enemy.is_dead():
		return false
	var enemy := rider.enemy
	var current := rider.current
	var at := enemy.global_position
	var along := current.locate(at).x
	if current.ends(along, rider.sense) or not current.holds(at):
		return false
	var across := along > current.shore_b if rider.sense > 0.0 else along < current.shore_a
	if across and enemy.get_real_velocity().length() < NelvarWindCurrent.SPEED * 0.2:
		return false
	# With the Wanderer in it, its wind is seen to blow their way.
	if current != riding:
		current.blow(rider.sense)
	enemy.ride(current.flow(at, rider.sense))
	return true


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

