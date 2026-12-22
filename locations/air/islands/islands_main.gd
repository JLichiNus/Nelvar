extends NelvarLocation
## The air map: islands over a sea of clouds, joined by pairs of geysers (NelvarGeyser,
## NelvarWorldData.Link): stepping into one throws the Wanderer to the island across.
##
## Shores do not stop the player (NelvarWorldData.EDGE_LAYER): off the ground they keep
## going for a moment (COYOTE_TIME), longer is a fall through the clouds. They come back
## where they last stood firmly, a little worse for it. Flight carries them over the sky,
## even from island to island; landing in it is a fall too. The brinks stop enemies, but a Runner's dash carries it past them: an enemy
## on the ground over the sky goes down (NelvarEnemy.fall()).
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
const JELLY_SCENE := preload("res://enemies/sky_jelly/sky_jelly.tscn")
const BOSS_HUD_STYLE := preload("res://locations/air/islands/boss_hud_style.tres")
## The meter stopped at the cap while the Sky Jelly lives.
const HINT_CAP := "Острова держатся, пока над ними гудит медуза"
const MOSQUITO_SCENE := preload("res://enemies/mosquito/mosquito.tscn")
const RUNNER_SCENE := preload("res://enemies/runner/runner.tscn")
const MOSQUITO_HURT := preload("res://assets/audio/sfx/mosquito_hurt.tres")
const RUNNER_HURT := preload("res://assets/audio/sfx/runner_hurt.tres")
## Тайник (GDD §3.9): its hint; the haze over the cluster's islands (they lie lower, in the
## clouds).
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
## The vent's column throws the Wanderer up to it (_lift()): straight up from the vent's middle
## (the arrival is right over it), sharply, fastest at once, the camera on the body, LIFT_OVER
## past the arrival's height in LIFT_RISE (by how high: its bounds), then down onto the
## arrival in LIFT_LAND.
const LIFT_SPEED := 1600.0
const LIFT_RISE := Vector2(1.0, 2.1)
const LIFT_OVER := 110.0
const LIFT_LAND := 0.55
## Off its shore the Wanderer falls down to the hub, the camera on
## the body, drifting over the vent and into its column (_drop(): DROP_SPEED of fall, DROP_TIME
## its bounds); the column catches them and sets them by the vent along a hop CATCH_HOP high,
## CATCH_TIME long.
const DROP_SPEED := 1100.0
const DROP_TIME := Vector2(0.9, 2.0)
const CATCH_HOP := 70.0
const CATCH_TIME := 0.6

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
## Следы версий (GDD §3.7): their circles, each with its light among the actors.
var marks: Array[NelvarVersionMark] = []
## Гнёзда (GDD §3.8): the Mosquitoes' rain basin and the Runners' nest in tall grass, among the actors.
var nests: Array[NelvarNest] = []
## The geysers of the links between the islands, two a link (start's, finish's).
var geysers: Array[NelvarGeyser] = []
## Тайник (GDD §3.9): its hint, the hub (vent and holes: the console's gate), the plug stones,
## the slits (geysers of the stone islands); on the upper island the Источник, the two
## Линьки. Null and empty on a map without one.
var cache: NelvarCache
var pipe: NelvarSkyPipe
var plug_stones: Array[NelvarPlugStone] = []
var slits: Array[NelvarGeyser] = []
var spring: NelvarSpring
var cache_sheds: Array[NelvarShed] = []
## True while the column carries the Wanderer up, or the vent catches them coming down.
var carried := false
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
	_paint_world()
	world_view.hidden_island = world_data.cache.sky if world_data.cache != null else -1
	world_view.build(world_data, _island_arts)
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
	_tree_arts = []
	_prop_arts = []
	guard = NelvarFallGuard.new(self, player, COYOTE_TIME, FALL_TIME, 0.35)
	guard.safe_position = enter_player()
	var ground := NelvarIslandsGround.new(world_data, forest_data, prop_data)
	_geysers()
	_jelly(ground)
	_shed()
	_marks()
	_nests()
	_cache()
	_watch_cap()
	enemy_spawner.start(ground)
	show_seed()
	var large := 0
	for island in world_data.islands:
		if island.large:
			large += 1
	var rocks := prop_data.count(NelvarPropData.Kind.ROCK)
	var bushes := prop_data.count(NelvarPropData.Kind.BUSH)
	status_label.text = "%d крупных · %d малых · %d гейзеров · %d деревьев · %d камней · %d кустов" % [
		large, world_data.islands.size() - large, geysers.size(), tree_nodes.size(),
		rocks, bushes]
	var lair := world_data.jelly_lair
	print("Nelvar seed: %d | islands: %d | links: %d | chunks: %d | trees: %d | groves: %d | rocks: %d | bushes: %d | jelly's lair: %s | shed: %s | marks: %d | nests: %d | cache: %s" % [
		world_data.world_seed, world_data.islands.size(), world_data.links.size(),
		world_data.leaves.size(), tree_nodes.size(), forest_data.clusters.size(), rocks, bushes,
		str(lair.clearing.round()) if lair != null else "none",
		str(world_data.shed.spot.round()) if world_data.shed != null else "none", world_data.marks.size(),
		world_data.nests.size(), str(world_data.cache.vent.round()) if world_data.cache != null else "none"])


## The geysers of the links, each throwing to the landing on the island across.
func _geysers() -> void:
	for i in world_data.links.size():
		var link := world_data.links[i]
		for end in 2:
			var from := link.island_a if end == 0 else link.island_b
			var to := link.other(from)
			var geyser := put_geyser(link.geyser_on(from), link.landing_on(to), to,
				hash([world_data.world_seed, i, end]))
			geyser.name = "Geyser%d_%d" % [i, end]
			geysers.append(geyser)


## A geyser among the actors at `at` (global, on the pixel grid) throwing to `landing` (on
## island `target`); also Тайник's slits. Held while the map is a preview.
func put_geyser(at: Vector2, landing: Vector2, target: int, appearance_seed: int) -> NelvarGeyser:
	var geyser := NelvarGeyser.new()
	geyser.position = actors.to_local(at)
	geyser.setup(landing, target, appearance_seed)
	geyser.held = visit.preview
	actors.add_child(geyser)
	return geyser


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


## Тайник: the hub's vent, holes and earth spouts (the console's gate), a plug stone in each
## stone island's pit, the slits (geysers); on the upper island the rain bowl (the Источник), the
## cloud rays' skins of its two Линьки with their circles; the shadow of the
## upper island on the clouds by the hub; the hint that the map has it. The column of the vent
## throws the Wanderer up to the upper island (_lift()); off its shore the vent catches them
## (_drop()).
func _cache() -> void:
	var spec := world_data.cache
	if spec == null:
		return
	pipe = NelvarSkyPipe.new()
	pipe.name = "Pipe"
	pipe.position = spec.vent
	pipe.setup(spec.holes, spec.hole_landings, spec.sockets, spec.appearance_seed)
	pipe.held = visit.preview
	pipe.stage = actors
	pipe.lifted.connect(_on_lifted)
	add_child(pipe)
	for slit_spec in spec.slits:
		var at := (slit_spec.spot / NelvarGeyser.STEP).round() * NelvarGeyser.STEP
		var slit := put_geyser(at, slit_spec.landing, slit_spec.target, spec.appearance_seed + slits.size())
		slit.name = "Slit%d" % slits.size()
		slit.add_to_group(&"cache_slits")
		slits.append(slit)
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
		stone.geysers.append_array(slits)
		stone.geysers.append_array(pipe.geysers)
		stone.held = visit.preview
		stone.position = actors.to_local(spec.homes[i])
		actors.add_child(stone)
		plug_stones.append(stone)
	pipe.stones = plug_stones
	if spec.shadow.is_finite():
		var shadow := NelvarSkyShadow.new()
		shadow.name = "SkyShadow"
		shadow.setup(spec.appearance_seed)
		shadow.position = spec.shadow
		add_child(shadow)
	_sky_level(spec.sky)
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


func _on_lifted() -> void:
	_lift()


## The vent's column throws the Wanderer (held by it: NelvarPlayer.grab()) straight up past
## the upper island's edge, the camera on the body, and sets them down on its arrival (right
## over the vent): from
## the throw they are on its level (`up`). False when they cannot be taken up now (they are
## tried again next frame).
func _lift() -> bool:
	if carried or up or not player.grab(pipe):
		return false
	carried = true
	_go_up(true)
	var from := player.global_position
	var to := world_data.cache.arrival
	var vent := pipe.global_position
	# How far up the screen the body goes: to the arrival, and past it.
	var rise := from.y - to.y + LIFT_OVER
	var time := clampf(rise / LIFT_SPEED, LIFT_RISE.x, LIFT_RISE.y)
	pipe.vent.gush()
	var flight := _flight()
	flight.tween_method(func(t: float) -> void:
		var risen := 1.0 - pow(1.0 - t, 3.0)
		# Into the column's middle at once, then only up.
		_carry_body(Vector2(lerpf(from.x, vent.x, minf(t * 6.0, 1.0)), from.y), rise * risen), 0.0, 1.0, time)
	# The same place on screen: its ground on the upper island now, under it.
	flight.tween_method(func(t: float) -> void:
		_carry_body(Vector2(lerpf(vent.x, to.x, t), to.y), LIFT_OVER * (1.0 - t * t)), 0.0, 1.0, LIFT_LAND)
	flight.tween_callback(_set_down.bind(to))
	return true


## The Wanderer off the upper island (over its shore): back on the level
## below at once, they fall, the camera on the body, drifting over the vent
## and into its column, which catches them and sets them by the vent (`back`), unhurt. False
## when they cannot be taken now (they are tried again).
func _drop() -> bool:
	if carried or not up:
		return false
	player.aloft = false
	if not player.grab(pipe):
		player.aloft = true
		return false
	carried = true
	_go_up(false)
	var from := player.global_position
	# Off the near side (down the screen) the body falls in front of the island; off the far
	# side, behind it.
	if from.y > world_data.islands[world_data.cache.sky].center.y:
		player.z_index = SKY_Z + 3
	var vent := pipe.global_position
	var to := world_data.cache.back
	var fall := vent.y - from.y
	var time := clampf(sqrt(absf(fall) / DROP_SPEED) * 1.2, DROP_TIME.x, DROP_TIME.y)
	var flight := _flight()
	flight.tween_method(func(t: float) -> void:
		# Falling faster and faster down the screen, drifting over the vent.
		_carry_body(Vector2(lerpf(from.x, vent.x, smoothstep(0.0, 1.0, t)), vent.y), fall * (1.0 - t * t)),
		0.0, 1.0, time)
	flight.tween_callback(pipe.vent.gush)
	flight.tween_method(func(t: float) -> void: _carry_body(vent.lerp(to, t), CATCH_HOP * sin(PI * t)),
		0.0, 1.0, CATCH_TIME)
	flight.tween_callback(_set_down.bind(to))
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


## The cluster's islands lie lower, in the haze of the clouds: their art paled.
static func _haze(art: NelvarIslandArt) -> void:
	for image: Image in [art.surface_image, art.underside_image]:
		if image == null:
			continue
		var fog := Image.create(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8)
		fog.fill(HAZE)
		image.blend_rect_mask(fog, image.duplicate() as Image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i.ZERO)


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
	for geyser in geysers:
		geyser.release()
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
		for slit in slits:
			slit.release()
	_watch_cap()


## A preview dropped before it was played: its jelly was never in the tree.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _held_jelly and is_instance_valid(jelly):
		jelly.free()


## The islands, the trees, the rocks and the bushes, all painted on several
## cores before the first frame (NelvarPaintQueue: all of it is urgent, the map is small).
func _paint_world() -> void:
	_island_arts.resize(world_data.islands.size())
	_tree_arts.resize(forest_data.trees.size())
	_prop_arts.resize(prop_data.props.size())
	_style = world_view.terrain_style
	var queue := NelvarPaintQueue.new(_paint_job, _lay, "Air art")
	for i in world_data.islands.size():
		queue.add(["island", i], 0.0, true)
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
			var art := _terrain_painter.paint_island(world_data.islands[i], world_data, style)
			var spec := world_data.cache
			if spec != null and spec.owns(i) and i != spec.sky:
				_haze(art)
			return art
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
	if world_data.cache != null:
		# The upper island holds only who is up there; up there, nothing else does.
		walkable = walkable and (world_data.island_at(feet) == world_data.cache.sky) == up
	if guard.update(delta, flying or walkable,
			walkable and not flying and world_data.is_firm(feet, SAFE_CLEARANCE)):
		if up:
			# Off the upper island: the vent below catches them (or will next time, if they
			# cannot be taken now).
			_drop()
			return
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

