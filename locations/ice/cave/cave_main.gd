class_name NelvarCaveMain
extends NelvarLocation
## The ice cave (developer setting "Запускать игру на Льду"): a maze of halls and
## winding passages cut into blue ice with dead creatures frozen into it. Mostly dusk (an
## overlay multiplies it in); under holes in the roof the sun shines in slanting shafts,
## snow falls and lies, pines grow. The big halls are cold — frost, mist, ice pillars,
## geysers.
##
## The walls are solid: the cave's distance field gives the collision, the logic and the
## floor one boundary; the flight does not pass over them (it passes over the chasms, the
## water and the low things). The ice's hazards hold here (NelvarIceHazards): a step
## over a crevasse, a chasm or open water holds for a moment, then the player falls and
## comes back where they last stood safely, hurt; thin ice of the frozen lakes cracks under
## a standing or creeping player. Melting ice too gives only under a slow player
## (NelvarIceHazards.SLOW_SPEED): the strain grows while they creep on it (faster
## standing), cracks run at half, the water seeps up at 0.8, and at 1 it breaks into a
## hole under them; a walk or a run gets across. Lake ice and the icy
## passages are slippery. Geysers erupt every 14–22 s: the warmth widens for a while and
## the blast throws hoppers back from the mouth; the player is never hurt or thrown, so a
## geyser is a good place to fight. Hoppers blown into a drop or the water die, never jump
## into them, and the spawner only puts them where the way on foot is short; the wind
## wave does not reach through the walls. The mini-boss, the Frozen Beast, sleeps in a face
## of the biggest cold hall (NelvarCaveData.beast_lair); its heartbeat and the old cracks on
## the floor (NelvarCaveLair) give it away, an eruption under it tosses it; while it is
## fought, walls of ice close the ways out of its hall (NelvarCaveSeal).
##
## Loading builds the floor's maps first, then paints what stands near the start on several
## cores (NelvarPaintQueue); the rest is painted while the game runs. The
## floor, the depths, the abyss and the light are drawn on the GPU.

const STEP := NelvarIceData.PIXEL
## The first frame waits for the art this near the start (world units); the rest fades in
## over APPEAR seconds as it is painted.
const READY_REACH := 700.0
const APPEAR := 0.35
const Surface = NelvarIceData.Surface
const Fall = NelvarIceData.Fall
## Falls, thin ice and holes are NelvarIceHazards'; the tests read these here.
const FALL_TIME := NelvarIceHazards.FALL_TIME
const FREEZE_TIME := NelvarIceHazards.FREEZE_TIME
const MAX_CRACKS := NelvarIceHazards.MAX_CRACKS
const MAX_HOLES := NelvarIceHazards.MAX_HOLES
## Snow-clock seconds a mark in the snow lasts (no blizzards here: the clock runs at 1).
const MARK_LIFE := 90.0
## Melting ice: the strain reaches 1 in this long creeping (slower than
## NelvarIceHazards.SLOW_SPEED), STAND_RATE times faster standing still (slower than
## STILL_SPEED); off the ice or faster it eases twice as fast as it grew.
const STRAIN_TIME := 1.0
const STAND_RATE := 2.5
const STILL_SPEED := 60.0
const BEAST_SCENE := preload("res://enemies/frozen_beast/frozen_beast.tscn")
const SNOWBALL_SCENE := preload("res://enemies/snowball/snowball.tscn")
const SNOWBALL_HURT := preload("res://assets/audio/sfx/snow_hurt.tres")
const SKATER_SCENE := preload("res://enemies/skater/skater.tscn")
const SKATER_HURT := preload("res://assets/audio/sfx/skater_hurt.tres")
## The boss bar's colours on the ice maps.
const BOSS_HUD_STYLE := preload("res://locations/ice/common/boss_hud_style.tres")
## The meter stopped at the cap while the Frozen Beast lives.
const HINT_CAP := "Пещера не отпустит, пока во льду бьётся сердце"
## Тайник (GDD §3.9): the hint that the map has one, and its sound.
const HINT_CACHE := "Где-то во льду спрятано тепло"
const CACHE_CHIME := preload("res://assets/audio/sfx/cache_chime_ice.wav")
const THAW_SOUND := preload("res://assets/audio/sfx/cache_thaw.wav")
## Тайник's ice thaws from the mouth in over THAW_TIME, each sample of the walls easing from
## sealed to open over THAW_BLEND of the front; steam rises along the front.
const THAW_TIME := 2.6
const THAW_BLEND := 96.0
const THAW_STEAM := Color8(214, 226, 236)
const SEAL_RISE_SOUND := preload("res://assets/audio/sfx/beast_crack.tres")
const SEAL_BREAK_SOUND := preload("res://assets/audio/sfx/beast_slab.tres")
## An eruption throws hoppers this far from the mouth, this hard.
const BLAST_REACH := 110.0
const BLAST_PUSH := 620.0
const DARK := Vector3(0.46, 0.52, 0.66)
const MAX_RIPPLES := 12
## All the things are looked over in this many frames (_attend_things()).
const ATTEND_FRAMES := 12
const MAX_FLARES := 8
const MAX_HEAT := 8
const STEAM: Array[Color] = [Color8(150, 168, 184), Color8(186, 202, 214), Color8(216, 226, 234),
	Color8(240, 245, 250)]
const STEAM_PLUME: Array[Color] = [Color8(164, 180, 194), Color8(196, 210, 220), Color8(222, 232, 240),
	Color8(246, 250, 252)]
## The console's Линька (put_shed()) finds a south face at most this far above.
const SHED_REACH := 240.0

@export var config: NelvarCaveConfig = preload("res://locations/ice/cave/cave_config.tres")

var data: NelvarCaveData
## The falls, the thin ice and the holes (the ice kit's).
var hazards: NelvarIceHazards
var thing_nodes: Array[NelvarIceThing] = []
var wall_bodies: Array[StaticBody2D] = []
## A Линька's look still being painted (_ice_cast()), in no tree yet.
var _coming_cast: NelvarIceCast
## The last of thing_nodes looked at by _attend_things().
var _attended := -1
## Falls (crevasses and chasms), plunges (water), cracks and holes so far (HUD and tests).
var falls: int:
	get:
		return hazards.falls if hazards != null else 0
var plunges: int:
	get:
		return hazards.plunges if hazards != null else 0
var cracks_made: int:
	get:
		return hazards.cracks_made if hazards != null else 0
var holes_broken: int:
	get:
		return hazards.holes_broken if hazards != null else 0
## Melting ice given way under the player, and how far it has given now (0..1).
var breaks := 0
var strain := 0.0
var eruptions := 0
## The snow's clock (NelvarSnowMarks): the age of the marks in it.
var snow_clock := 0.0

var _painter := NelvarCavePainter.new()
var _queue: NelvarPaintQueue
var _field: NelvarCaveField
var _frozen_arts: Array = []
var _floater_arts: Array = []
var _geyser_stage := PackedInt32Array()
## Per geyser: who its eruption has already thrown (one eruption, one hit each).
var _blasted: Array[Dictionary] = []
var _snowfalls: Array[CPUParticles2D] = []
var _hinted := {}
var _wall_lines := {}
## The map's mini-boss in its wall (null where no lair fitted) and the lair's cracks; a
## preview's beast is out of the tree until _let_loose().
var beast: NelvarFrozenBeast
var lair_node: NelvarCaveLair
var _held_beast := false
## Линька (GDD §3.6): its circle and the ice cast; null where none fitted.
var shed: NelvarShed
var shed_look: NelvarIceCast
## Тайник (GDD §3.9): its hint, the prisms and their light (the light melts the way in),
## the warm puddle and the two Линьки with their hides; all null or empty where the map has
## none. While the way in is frozen shut the map plays on the sealed walls and what lies in
## the ice is hidden (_cache_hidden); thawing (_thaw >= 0) the ice gives from the mouth in.
var cache: NelvarCache
var sun_beam: NelvarSunBeam
var cache_prisms: Array[NelvarSunPrism] = []
var spring: NelvarSpring
var cache_sheds: Array[NelvarShed] = []
var _cache_hidden: Array[CanvasItem] = []
var _thaw := -1.0
var _thaw_field := PackedFloat32Array()
var _thaw_grid := PackedFloat32Array()
## Makes the open walls' collision lines and way on foot while the ice thaws (_open_walls()),
## not in the frame it is over.
var _thaw_ahead: Thread
var _sdf_image: Image
var _sdf_texture: ImageTexture
## The walls of ice across the ways out of its hall while it is fought (_watch_seals()), and
## where they stand (NelvarCaveData.hall_seals()); none once it is dead. Once the hall is
## closed (_sealing) a seal still down rises as soon as nobody big stands where it would.
var seals: Array[NelvarCaveSeal] = []
var _seal_lines: Array[PackedVector2Array] = []
var _seal_up := PackedByteArray()
var _sealing := false
var _seals_done := false

@onready var abyss: NelvarCloudSea = $Abyss
@onready var depths: NelvarIceDepths = $Depths
@onready var ground: NelvarCloudSea = $Ground
@onready var world_layer: Node2D = $World
@onready var floaters: NelvarCaveFloaters = $World/Floaters
@onready var actors: Node2D = $Actors
@onready var snow_marks: NelvarSnowMarks = $SnowMarks
@onready var skylights: Node2D = $Skylights
@onready var geysers: NelvarCaveGeysers = $Geysers
@onready var steam: NelvarSmoke = $Steam
@onready var shade: NelvarCloudSea = $Shade
@onready var shine: NelvarCloudSea = $Shine


func _entry_point(_entry: StringName) -> Vector2:
	return data.spawn_position


## The generator, ahead of the map (NelvarLocation.prepare_scene()).
static func prepare(scene: PackedScene, run_seed: int) -> Variant:
	return NelvarCaveGenerator.new().generate(scene_value(scene, &"config"), run_seed)


func _build() -> void:
	# NelvarCloudSea puts every layer at -1; the abyss lies under the depths.
	abyss.layer = -3
	var started := Time.get_ticks_msec()
	data = prepared if prepared != null else NelvarCaveGenerator.new().generate(config, world_seed)
	prepared = null
	if data == null:
		fail("Пещера не сложилась")
		return
	# Тайник's way in frozen shut: everything plays on the sealed walls until they thaw.
	if data.cache != null:
		data.set_walls(data.cache.sealed)
	_wall_lines = await aside(NelvarCaveWalls.segments.bind(data))
	wall_bodies.clear()
	for chunk: Vector2i in _wall_lines:
		wall_bodies.append_array(NelvarCaveWalls.build({chunk: _wall_lines[chunk]}, world_layer))
		await breathe()
	add_outlines(_draw_outlines)
	# A faint draught along the passages; the plants under the sun lean with it.
	sway = NelvarSway.new(Vector4(0.5, 0.004, 0.0015, 1.1), Vector4(0.3, 0.01, -0.005, 1.9))
	await _paint_world()
	await breathe()
	await _setup_ground()
	await breathe()
	_setup_light()
	_setup_skylights()
	await breathe()
	_setup_steam()
	await breathe()
	var start := enter_player()
	data.path_origin = start
	# The spawner's path grid, built now rather than on the first spawn.
	await aside(data.path_distance.bind(start))
	player.sight_mask = NelvarCaveData.WALL_SIGHT_LAYER
	hazards = NelvarIceHazards.new(data, player, self, snow_marks)
	hazards.fell.connect(_update_status.unbind(1))
	_geyser_stage.resize(data.geysers.size())
	_blasted.clear()
	for _i in data.geysers.size():
		_blasted.append({})
	geysers.setup(data)
	_beast()
	await breathe()
	await _shed()
	await breathe()
	await _marks()
	await _nests()
	await _cache()
	await breathe()
	_watch_cap()
	enemy_spawner.start(data)
	show_seed()
	_update_status()
	var zones := NelvarCaveData.Zone
	var pools := NelvarCaveData.Pool
	print("Nelvar ice cave seed: %d | halls: %d (cold %d, sunny %d, dark %d, grottos %d) | passages: %d | geysers: %d | lakes: %d frozen, %d melting, %d open | chasms: %d (%d arches) | crevasses: %d | creatures: %d | floaters: %d | beast's lair: %s | things: %d | %d ms" % [
		data.world_seed, data.halls.size(), data.zone_count(zones.COLD), data.zone_count(zones.SUNNY),
		data.zone_count(zones.DARK), data.zone_count(zones.GROTTO), data.passages.size(), data.geysers.size(),
		data.pool_count(pools.FROZEN), data.pool_count(pools.MELT), data.pool_count(pools.OPEN), data.chasms.size(),
		data.arch_count(), data.crevasses.size(), data.frozen.size(), data.floaters.size(),
		(str(data.beast_lair.rest.round()) if data.beast_lair != null else "none")
			+ " | shed: " + (str(data.shed.spot.round()) if data.shed != null else "none")
			+ " | marks: %d | nests: %d" % [data.marks.size(), data.nests.size()]
			+ " | cache: " + (str(data.halls[data.cache.hall].shape.center.round()) if data.cache != null else "none"),
		data.things.size(),
		Time.get_ticks_msec() - started])


func _exit_tree() -> void:
	if relocating:
		return
	if _queue != null:
		_queue.stop()
	if _thaw_ahead != null:
		_thaw_ahead.wait_to_finish()
		_thaw_ahead = null
	# Dropped while it was painted: freed after the thread is done (NelvarLocation._notification()).
	if _coming_cast != null:
		_coming_cast.queue_free()
		_coming_cast = null


## The Frozen Beast asleep in the face of its hall, its heartbeat through the ice; the map's
## mini-boss.
func _beast() -> void:
	var lair := data.beast_lair
	if lair == null:
		return
	lair_node = NelvarCaveLair.new()
	lair_node.name = "Lair"
	lair_node.setup(lair, data)
	world_layer.add_child(lair_node)
	world_layer.move_child(lair_node, 0)
	beast = BEAST_SCENE.instantiate() as NelvarFrozenBeast
	beast.ground = data
	beast.hazards = hazards
	beast.marks = snow_marks
	beast.lair_wall = lair.wall
	beast.lair_rest = lair.rest
	beast.lair_face = lair.face
	beast.lair_hall = lair.hall
	beast.hud_style = BOSS_HUD_STYLE
	beast.position = actors.to_local(lair.wall)
	beast.stirred.connect(lair_node.stir)
	beast.broke_out.connect(lair_node.breach)
	beast.defeated.connect(_open_seals)
	_seal_lines = data.hall_seals(lair.hall)
	_seal_up.resize(_seal_lines.size())
	_seal_up.fill(0)
	if _seal_lines.size() < data.halls[lair.hall].exits.size():
		push_warning("Ice cave %d: %d of %d ways out of the beast's hall cannot be sealed" % [
			data.world_seed, data.halls[lair.hall].exits.size() - _seal_lines.size(), data.halls[lair.hall].exits.size()])
	set_mini_boss(beast)
	if visit.preview:
		_held_beast = true
	else:
		actors.add_child(beast)


## Линька: the ice cast at the foot of the face among the actors, the circle on
## the floor before it.
func _shed() -> void:
	var spec := data.shed
	if spec == null:
		return
	shed_look = await _ice_cast(spec.appearance_seed)
	shed_look.name = "ShedCast"
	shed_look.position = actors.to_local(spec.base + Vector2.DOWN * NelvarCaveGenerator.SHED_FRONT)
	actors.add_child(shed_look)
	shed = NelvarShed.new()
	shed.name = "Shed"
	shed.radius = spec.radius
	shed.position = spec.spot
	shed.look = shed_look
	shed.map = self
	shed.held = visit.preview
	add_child(shed)
	shed.taken()


## A Линька's look, painted aside: each is a long step.
func _ice_cast(appearance_seed: int) -> NelvarIceCast:
	_coming_cast = NelvarIceCast.new()
	await aside(_coming_cast.setup.bind(appearance_seed))
	var look := _coming_cast
	_coming_cast = null
	return look


## A Линька from the console (/shed here): the ice cast at the foot of a south face
## above `near` (global; straight up first, then further to its sides), within SHED_REACH
## each way, its circle below it; null when there is no such face (the block needs one).
func put_shed(near: Vector2) -> NelvarShed:
	for k in 11:
		var side := 48.0 * ceili(k / 2.0) * (1.0 if k % 2 == 0 else -1.0)
		var base := NelvarCaveThingStage.face_along(data, near + Vector2(side, 0.0), Vector2.UP, SHED_REACH)
		if not base.is_finite() or not NelvarCaveThingStage.shed_face(data, base):
			continue
		var look := NelvarIceCast.new()
		look.name = "ConsoleShedCast"
		look.setup(randi())
		actors.add_child(look)
		look.global_position = base + Vector2.DOWN * NelvarCaveGenerator.SHED_FRONT
		return NelvarShed.put(self, look, base + Vector2.DOWN * config.shed_out, config.shed_radius)
	return null

## Следы версий: each circle on the floor, its light among the actors over it.
func _marks() -> void:
	for spec in data.marks:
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


## Тайник: the prisms among the actors and the light they pass on (NelvarSunBeam), the
## ice casts of its two Линьки at the foot of the north face with their circles
## before them, the warm puddle, and the hint that the map has it. While the ice holds,
## everything in the grotto and every thing standing in the sealed ice is hidden, and the
## Линьки and the Источник are held (silent: their sounds would lead through the ice) until
## it thaws.
func _cache() -> void:
	var spec := data.cache
	if spec == null:
		return
	for i in spec.prisms.size():
		var prism := NelvarSunPrism.new()
		prism.name = "Prism%d" % i
		prism.setup(spec.prisms[i].turn, spec.prisms[i].appearance_seed)
		prism.held = visit.preview
		actors.add_child(prism)
		prism.global_position = spec.prisms[i].spot
		cache_prisms.append(prism)
		await breathe()
	sun_beam = NelvarSunBeam.new()
	sun_beam.name = "SunBeam"
	sun_beam.held = visit.preview
	sun_beam.setup(data, cache_prisms, config.cache_melt_time)
	sun_beam.melted.connect(_start_thaw)
	add_child(sun_beam)
	for i in spec.sheds.size():
		var shed_spec := spec.sheds[i]
		var look: NelvarIceCast = await _ice_cast(shed_spec.appearance_seed)
		look.name = "CacheCast%d" % i
		look.position = actors.to_local(shed_spec.base + Vector2.DOWN * NelvarCaveGenerator.SHED_FRONT)
		actors.add_child(look)
		var made := NelvarShed.new()
		made.name = "CacheShed%d" % i
		made.radius = shed_spec.radius
		made.position = shed_spec.spot
		made.look = look
		made.map = self
		made.held = true
		add_child(made)
		cache_sheds.append(made)
		_cache_hidden.append_array([look, made])
		await breathe()
	var puddle := NelvarWarmPuddle.new()
	puddle.name = "Puddle"
	puddle.setup(spec.spring_radius, spec.appearance_seed)
	spring = NelvarSpring.new()
	spring.name = "Spring"
	spring.radius = spec.spring_radius
	spring.squash = NelvarWarmPuddle.SQUASH
	spring.position = spec.spring
	spring.look = puddle
	spring.held = true
	spring.add_child(puddle)
	add_child(spring)
	_cache_hidden.append(spring)
	for node in thing_nodes:
		if data.wall_depth(node.global_position) > 0.0:
			_cache_hidden.append(node)
	for item in _cache_hidden:
		item.visible = false
	var shape := data.halls[spec.hall].shape
	cache = NelvarCache.new()
	cache.name = "Cache"
	cache.map = self
	cache.text = HINT_CACHE
	cache.chime = CACHE_CHIME
	cache.contains = func(point: Vector2) -> bool: return shape.signed_distance(point) > 0.0
	cache.where = shape.center
	cache.entrance = spec.mouth
	cache.gate = sun_beam
	cache.spring = spring
	cache.held = visit.preview
	add_child(cache)
	cache.taken()


## The light has melted the mouth: the ice thaws from it in (_thaw_step()), the groan of the
## ice and the rush of the water heard.
func _start_thaw() -> void:
	var spec := data.cache
	if spec == null or _thaw >= 0.0 or data.sdf != spec.sealed:
		return
	_thaw = 0.0
	_thaw_field = spec.sealed.duplicate()
	_thaw_grid.resize(spec.sealed.size())
	_thaw_grid.fill(-1.0)
	for k in spec.thaw_cells.size():
		_thaw_grid[spec.thaw_cells[k]] = spec.thaw_reach[k]
	_thaw_ahead = Thread.new()
	_thaw_ahead.start(_open_walls.bind(data, _thaw_area()), Thread.PRIORITY_LOW)
	NelvarOneShotSound.play(self, THAW_SOUND, spec.mouth, 0.0, 1.0, 0.0)
	for i in 6:
		var at := spec.mouth + spec.inward.orthogonal() * randf_range(-1.0, 1.0) * spec.mouth_reach + Vector2.UP * randf_range(8.0, 40.0)
		NelvarPixelBurst.spawn(self, at, THAW_STEAM, 4, Vector2(30.0, 90.0), 1.0, 50.0, -40.0)


## The walls near the ice that thaws (world): the collision is made again there.
func _thaw_area() -> Rect2:
	return data.cache.thaw_box.grow(NelvarCaveData.CELL * 2.0)


## On a thread: [the lines of the open walls in `area` by chunk, the cells walkable with them].
static func _open_walls(cave: NelvarCaveData, area: Rect2) -> Array:
	return [NelvarCaveWalls.segments_in(cave, cave.cache.open, area),
		NelvarCavePaths.walkable_cells(cave, cave.cache.open, false)]


## A frame of the thaw: the front runs THAW_TIME from the mouth to the far end of the
## grotto; the walls drawn ease from sealed to open behind it, what was hidden shows as it
## passes; at the end the walls are open for good (the collision, the way on foot, the
## light).
func _thaw_step(delta: float) -> void:
	var spec := data.cache
	_thaw = minf(_thaw + delta / THAW_TIME, 1.0)
	var front := _thaw * (spec.thaw_far + THAW_BLEND)
	var cells := spec.thaw_cells
	var reach := spec.thaw_reach
	var sealed := spec.sealed
	var open := spec.open
	var field := _thaw_field
	for k in cells.size():
		var c := cells[k]
		field[c] = lerpf(sealed[c], open[c], clampf((front - reach[k]) / THAW_BLEND, 0.0, 1.0))
	_set_sdf_texture(field)
	for item in _cache_hidden:
		if is_instance_valid(item) and not item.visible and _thaw_reach_at(item.global_position) < front - THAW_BLEND * 0.5:
			_show_thawed(item)
	for i in 2:
		var k := randi_range(0, cells.size() - 1)
		if reach[k] < front and reach[k] > front - THAW_BLEND and open[cells[k]] < 0.0:
			var at := data.sdf_origin + Vector2(cells[k] % data.sdf_size.x, cells[k] / data.sdf_size.x) * NelvarCaveData.CELL
			NelvarPixelBurst.spawn(self, at + Vector2.UP * 12.0, THAW_STEAM, 2, Vector2(20.0, 60.0), 0.9, 40.0, -40.0)
	# All thawed; the thread is long done by now, but on a very busy PC.
	if _thaw < 1.0 or _thaw_ahead.is_alive():
		return
	var ahead: Array = _thaw_ahead.wait_to_finish()
	_thaw_ahead = null
	_thaw = -1.0
	_thaw_field = PackedFloat32Array()
	_thaw_grid = PackedFloat32Array()
	data.set_walls(spec.open, ahead[1])
	_set_sdf_texture(spec.open)
	_rebuild_walls(ahead[0], _thaw_area())
	for item in _cache_hidden:
		if is_instance_valid(item) and not item.visible:
			_show_thawed(item)
	_cache_hidden.clear()
	sun_beam.retrace()
	# Only a map in play thaws (the light melts nothing while held).
	_release_cache()


## The way in is open and the map is played: the Линьки and the Источник come to life.
func _release_cache() -> void:
	spring.release()
	for made in cache_sheds:
		made.release()


## How far the thaw runs from the mouth to `point` (0 where the walls do not change).
func _thaw_reach_at(point: Vector2) -> float:
	var f := ((point - data.sdf_origin) / NelvarCaveData.CELL).round()
	var i := int(f.y) * data.sdf_size.x + int(f.x)
	return maxf(_thaw_grid[i], 0.0) if i >= 0 and i < _thaw_grid.size() else 0.0


func _show_thawed(item: CanvasItem) -> void:
	item.visible = true
	item.modulate.a = 0.0
	item.create_tween().tween_property(item, "modulate:a", 1.0, 0.5)


func _set_sdf_texture(field: PackedFloat32Array) -> void:
	_sdf_image.set_data(data.sdf_size.x, data.sdf_size.y, false, Image.FORMAT_RF, field.to_byte_array())
	_sdf_texture.update(_sdf_image)


## The walls' lines in the chunks that touch `area` are now `lines` (NelvarCaveWalls.segments_in()):
## the bodies whose lines have changed are made again.
func _rebuild_walls(lines: Dictionary, area: Rect2) -> void:
	var redo := {}
	var gone := {}
	var from := Vector2i((area.position / NelvarCaveWalls.CHUNK).floor())
	var to := Vector2i((area.end / NelvarCaveWalls.CHUNK).floor())
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			var key := Vector2i(x, y)
			var now: PackedVector2Array = lines.get(key, PackedVector2Array())
			if now == _wall_lines.get(key, PackedVector2Array()):
				continue
			gone["Walls_%d_%d" % [x, y]] = true
			if now.is_empty():
				_wall_lines.erase(key)
			else:
				_wall_lines[key] = now
				redo[key] = now
	var kept: Array[StaticBody2D] = []
	for body in wall_bodies:
		if gone.has(String(body.name)):
			# Out at once: the new body takes its name.
			world_layer.remove_child(body)
			body.queue_free()
		else:
			kept.append(body)
	kept.append_array(NelvarCaveWalls.build(redo, world_layer))
	wall_bodies = kept


## A Источник from the console (/cache here): the warm puddle just below `near` (global).
func put_spring(near: Vector2) -> NelvarSpring:
	var puddle := NelvarWarmPuddle.new()
	puddle.name = "ConsolePuddle"
	puddle.setup(config.spring_radius, randi())
	var made := NelvarSpring.put(self, puddle, near + Vector2.DOWN * config.spring_radius * 1.4, config.spring_radius)
	made.squash = NelvarWarmPuddle.SQUASH
	return made


## The fight has begun, the player and the beast are both in its hall: walls of ice rise
## across its ways out, so the fight stays where the beast has room (the passages are too
## narrow for it); they shatter when it dies (_open_seals()).
func _watch_seals() -> void:
	if _seals_done or beast == null or not beast.is_inside_tree() or player.health <= 0.0:
		return
	var hall := data.beast_lair.hall
	if not _sealing:
		if not beast.fighting() or data.hall_at(player.global_position) != hall:
			return
		var out := beast.state() in [NelvarFrozenBeast.State.WAKE, NelvarFrozenBeast.State.BURST]
		if not out and data.hall_at(beast.global_position) != hall:
			return
		_sealing = true
	var raised := false
	for i in _seal_lines.size():
		var line := _seal_lines[i]
		if _seal_up[i] == 1 or not _seal_clear(line):
			continue
		_seal_up[i] = 1
		raised = true
		_push_off_seal(line)
		var seal := NelvarCaveSeal.new()
		seal.name = "Seal%d" % i
		actors.add_child(seal)
		seal.global_position = Vector2.ZERO
		seal.setup(line[0], line[1], NelvarCaveData.SEAL_THICK, data, data.beast_lair.appearance_seed + i * 7919)
		seals.append(seal)
		NelvarOneShotSound.play(actors, SEAL_RISE_SOUND, (line[0] + line[1]) * 0.5, 0.0, 0.8, 0.0)
	if raised:
		var up: Array[PackedVector2Array] = []
		for i in _seal_lines.size():
			if _seal_up[i] == 1:
				up.append(_seal_lines[i])
		data.set_seals(up)


## Neither the beast's body nor the player stands where the seal along `line` would rise.
func _seal_clear(line: PackedVector2Array) -> bool:
	var half := NelvarCaveData.SEAL_THICK * 0.5
	return _to_segment(player.global_position, line) > half + 24.0 \
		and _to_segment(beast.global_position, line) > half + beast.body_radius + 8.0


## Small enemies standing where the seal along `line` rises are put on its side of the hall.
func _push_off_seal(line: PackedVector2Array) -> void:
	var half := NelvarCaveData.SEAL_THICK * 0.5
	var shape := data.halls[data.beast_lair.hall].shape
	var inward := (line[1] - line[0]).orthogonal().normalized()
	var middle := (line[0] + line[1]) * 0.5
	if shape.signed_distance(middle + inward * 40.0) < shape.signed_distance(middle - inward * 40.0):
		inward = -inward
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if enemy == beast:
			continue
		var point := enemy.global_position
		var closest := Geometry2D.get_closest_point_to_segment(point, line[0], line[1])
		if point.distance_to(closest) < half + 22.0:
			enemy.global_position = closest + inward * (half + 26.0)


func _to_segment(point: Vector2, line: PackedVector2Array) -> float:
	return point.distance_to(Geometry2D.get_closest_point_to_segment(point, line[0], line[1]))


## The beast is dead: the walls of ice across the ways out shatter.
func _open_seals() -> void:
	_seals_done = true
	for seal in seals:
		if is_instance_valid(seal):
			NelvarOneShotSound.play(actors, SEAL_BREAK_SOUND, (seal.a + seal.b) * 0.5, 0.0, 0.9, 0.0)
			seal.shatter()
	seals.clear()
	data.set_seals([] as Array[PackedVector2Array])


## Гнёзда: the nest among the actors at its spot, its look the drift or the clutch, its
## kind the spawner's own.
func _nests() -> void:
	for spec in data.nests:
		var scene := SNOWBALL_SCENE if spec.kind == NelvarCaveData.Nest.Kind.SNOWBALL else SKATER_SCENE
		put_nest(_spawner_kind(scene), spec.spot, spec.appearance_seed)
		await breathe()


## A nest of `kind` (the Snowballs' or the Skaters'; null for any other) at `at` among the
## actors, hit over its whole look; also the console's (/nest). Held while the map is a preview.
func put_nest(kind: NelvarEnemyKind, at: Vector2, appearance_seed: int) -> NelvarNest:
	if kind == null or kind.scene != SNOWBALL_SCENE and kind.scene != SKATER_SCENE:
		return null
	var snow := kind.scene == SNOWBALL_SCENE
	var nest := NelvarNest.new()
	nest.name = "Nest%d" % nests.size()
	nest.kind = kind
	nest.radius = config.snow_burrow_radius if snow else config.skater_clutch_radius
	nest.release = Vector2i(3, 5) if snow else Vector2i(2, 3)
	nest.hum_pitch = 1.2 if snow else 1.45
	nest.hurt_stream = SNOWBALL_HURT if snow else SKATER_HURT
	nest.spawner = enemy_spawner
	nest.held = visit.preview
	nest.position = actors.to_local(at)
	var look: NelvarNestLook
	if snow:
		look = NelvarSnowBurrow.new()
		nest.hit_rect = NelvarSnowBurrow.drawn()
	else:
		look = NelvarSkaterClutch.new()
		nest.hit_rect = NelvarSkaterClutch.drawn()
	look.setup(appearance_seed)
	nest.look = look
	nest.add_child(look)
	actors.add_child(nest)
	keep_nest(nest)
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
	if _held_beast:
		_held_beast = false
		actors.add_child(beast)
	if shed != null:
		shed.release()
	for mark in marks:
		mark.release()
	for nest in nests:
		nest.release_preview()
	if cache != null:
		cache.release()
		sun_beam.release()
		if sun_beam.opened:
			_release_cache()
	_watch_cap()


## A preview dropped before it was played: its beast was never in the tree.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _held_beast and is_instance_valid(beast):
		beast.free()


func _update_status() -> void:
	status_label.text = "%d залов · %d ходов · %d гейзеров · %d озёр · %d пропастей · падений: %d" % [
		data.halls.size(), data.passages.size(), data.geysers.size(), data.lakes.size(), data.chasms.size(),
		falls + plunges]


# --- Building -------------------------------------------------------------------

## F3: the walls' outline (the collision), the halls in the colour of their kind and the
## graph of the passages, the chasms with their arches and the crevasses with their
## bridges, the lakes by kind with their thin ice, the geysers' warmth, the edges of the
## cold, the sunny spots, the holes, Линька, the Version Marks, Тайник (its grotto, wall,
## puddle and circles) and the spawner's path grid round the player.
func _draw_outlines(on: NelvarDebugOutlines) -> void:
	var view := view_rect(100.0)
	for key: Vector2i in _wall_lines:
		if view.intersects(Rect2(Vector2(key) * NelvarCaveWalls.CHUNK, Vector2.ONE * NelvarCaveWalls.CHUNK)):
			on.draw_multiline(_wall_lines[key], NelvarObstacle.DEBUG_COLOR, 2.0)
	var colors: Array[Color] = [Color.SLATE_GRAY, Color.GOLD, Color.DEEP_SKY_BLUE, Color.MEDIUM_PURPLE]
	for hall in data.halls:
		on.draw_loop(hall.shape.polygon(64), colors[hall.zone], 2.0)
		if hall.zone == NelvarCaveData.Zone.COLD:
			var edge := PackedVector2Array()
			for i in 65:
				edge.append(hall.shape.point_at(TAU * i / 64.0, -NelvarCaveData.COLD_EDGE))
			on.draw_polyline(edge, Color(0.6, 0.8, 1.0, 0.5), 1.0)
	for passage in data.passages:
		on.draw_polyline(passage.points, Color.AQUAMARINE if passage.icy else Color(1, 1, 1, 0.5), 2.0)
	for chasm in data.chasms:
		for edge in NelvarIceData.crevasse_edges(chasm):
			on.draw_polyline(edge, Color.BLACK, 3.0)
		for arch in chasm.arches:
			on.draw_line(arch.a, arch.b, Color.LIGHT_CYAN, arch.half_width * 2.0)
	for crevasse in data.crevasses:
		for edge in NelvarIceData.crevasse_edges(crevasse):
			on.draw_polyline(edge, NelvarObstacle.DEBUG_COLOR, 2.0)
		for bridge in crevasse.bridges:
			var side := bridge.direction.orthogonal() * (crevasse.half_width_at(bridge.along) + 8.0)
			for end in [-1.0, 1.0]:
				var at: Vector2 = bridge.center + bridge.direction * bridge.half_length * end
				on.draw_line(at - side, at + side, Color.GREEN, 3.0)
	var pool_colors: Array[Color] = [Color.CYAN, Color.LIGHT_SLATE_GRAY, Color.NAVY_BLUE]
	for l in data.lakes.size():
		on.draw_loop(data.lake_polygons[l], pool_colors[data.pools[l]], 2.0)
		for patch in data.lakes[l].thin:
			on.draw_loop(patch.polygon(32), Color.DODGER_BLUE, 2.0)
		if data.pools[l] == NelvarCaveData.Pool.OPEN:
			var water := PackedVector2Array()
			for i in 49:
				water.append(data.lakes[l].shape.point_at(TAU * i / 48.0, data.rims[l]))
			on.draw_polyline(water, Color.BLUE, 2.0)
	for geyser in data.geysers:
		on.draw_arc(geyser.position, geyser.radius * geyser.heat_scale(clock), 0.0, TAU, 40, Color.ORANGE, 2.0)
		on.draw_arc(geyser.position, BLAST_REACH, 0.0, TAU, 24,
			Color.RED if geyser.stage_at(clock) == 2 else Color.KHAKI, 1.0)
	for skylight in data.skylights:
		on.draw_loop(skylight.spot.polygon(48), Color.YELLOW, 2.0)
	for hole in data.holes:
		on.draw_arc(hole.center, hole.radius, 0.0, TAU, 32, Color.AQUA, 2.0)
	if shed != null:
		on.draw_arc(shed.global_position, shed.radius, 0.0, TAU, 32, Color.WHEAT, 2.0)
		on.draw_line(data.shed.base, shed.global_position, Color.WHEAT, 1.0)
	for mark in marks:
		on.draw_arc(mark.global_position, mark.radius, 0.0, TAU, 32, mark.color(), 2.0)
		on.draw_arc(mark.global_position, mark.zone, 0.0, TAU, 96, Color(mark.color(), 0.5), 1.0)
	for nest in nests:
		var tint := Color.SADDLE_BROWN if not nest.broken else Color(0.5, 0.4, 0.3, 0.5)
		on.draw_arc(nest.global_position, nest.radius, 0.0, TAU, 32, tint, 2.0)
		if not nest.broken and enemy_spawner != null:
			on.draw_arc(nest.global_position, enemy_spawner.nest_reach, 0.0, TAU, 128, Color(tint, 0.35), 1.0)
	if data.cache != null:
		var hall := data.halls[data.cache.hall]
		on.draw_loop(hall.shape.polygon(64), Color.GOLD if cache.found else Color.ORANGE, 2.0)
		# The mouth (where the light must land) and the light's way turned right.
		var mouth := data.cache.mouth
		on.draw_arc(mouth, data.cache.mouth_reach, 0.0, TAU, 32,
			Color.ORANGE if not sun_beam.opened else Color(Color.ORANGE, 0.3), 3.0)
		on.draw_line(mouth, mouth + data.cache.inward * 40.0, Color.ORANGE, 2.0)
		for i in cache_prisms.size():
			var prism := cache_prisms[i]
			var aim := data.cache.prisms[i].aim
			on.draw_arc(prism.global_position, NelvarCaveData.PRISM_CATCH, 0.0, TAU, 16,
				Color.GOLD if aim >= 0 else Color.SLATE_GRAY, 2.0)
			if aim >= 0:
				on.draw_line(prism.global_position, prism.global_position
					+ Vector2.from_angle(aim * TAU / NelvarCaveData.PRISM_TURNS) * 60.0, Color.GOLD, 1.0)
		on.draw_arc(spring.global_position, spring.radius, 0.0, TAU, 32, Color.GOLD if not spring.spent else Color.DIM_GRAY, 2.0)
		for made in cache_sheds:
			on.draw_arc(made.global_position, made.radius, 0.0, TAU, 32, Color.WHEAT, 2.0)
	# The spawner's way on foot from the player: reachable cells, warmer further.
	var cell := NelvarCaveData.PATH_CELL
	var from := ((view.position - data.bounds.position) / cell).floor()
	var to := ((view.end - data.bounds.position) / cell).ceil()
	for y in range(int(from.y), int(to.y)):
		for x in range(int(from.x), int(to.x)):
			var center := data.bounds.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * cell
			var distance := data.path_distance(center)
			if distance < INF:
				on.draw_rect(Rect2(center - Vector2.ONE * 2.0, Vector2.ONE * 4.0),
					Color.from_hsv(clampf(distance / 2400.0, 0.0, 1.0) * 0.6, 0.8, 1.0, 0.8))


## The floor's maps first (their rows on all the painters, none of the queue's running yet:
## a group inside a painter's job would run beside the other painters), then the creatures
## in the lakes and the walls and the bodies on the water (their nodes take them all at
## once) and what stands within READY_REACH of the start, on several cores before the first
## frame (NelvarPaintQueue); the rest after. Each thing stands at once and gets its art when
## painted.
func _paint_world() -> void:
	_field = await aside(NelvarCaveField.build.bind(data))
	_queue = paint_queue(_paint_job, _lay, "Cave art")
	for i in data.frozen.size():
		_queue.add(["frozen", data.frozen[i], i])
	for i in data.floaters.size():
		_queue.add(["floater", data.floaters[i], i])
	_frozen_arts.resize(data.frozen.size())
	_floater_arts.resize(data.floaters.size())
	for thing in data.things:
		var node := NelvarIceThing.new()
		node.setup(thing)
		if thing.kind == NelvarIceData.Kind.STATUE or (thing.kind == NelvarIceData.Kind.EMBEDDED and thing.accent):
			node.watcher = player
		actors.add_child(node)
		thing_nodes.append(node)
		var size := maxf(thing.radius, maxf(thing.size.x, thing.size.y))
		_queue.add_at(["thing", thing, node], Rect2(thing.position, Vector2.ZERO), size)
		await breathe()
	_queue.start(READY_REACH, data.spawn_position)
	await painted(_queue)
	depths.setup(data, _frozen_arts, player)
	await breathe()
	floaters.setup(data, _floater_arts)
	_frozen_arts = []
	_floater_arts = []


## Runs on the painters.
func _paint_job(job: Array) -> Variant:
	match job[0]:
		"frozen":
			return _painter.paint_frozen(job[1])
		"floater":
			return _painter.paint_floater(job[1])
	return _painter.paint(job[1])


## On the main thread: the art onto its thing.
func _lay(job: Array, result: Variant, late: bool) -> void:
	match job[0]:
		"frozen":
			_frozen_arts[job[2]] = result
		"floater":
			_floater_arts[job[2]] = result
		"thing":
			var node: NelvarIceThing = job[2]
			var art: NelvarIceArt = result
			if art == null:
				thing_nodes.erase(node)
				node.queue_free()
				return
			art.bake()
			node.set_art(art)
			if art.sway > 0:
				sway.add(node)
			if late:
				node.modulate.a = 0.0
				node.create_tween().tween_property(node, "modulate:a", 1.0, APPEAR)


## Waits until all the art is painted and laid in (the tests).
func finish_painting() -> void:
	if _queue != null:
		_queue.finish()


func is_painting() -> bool:
	return _queue != null and _queue.busy()


func paint_on() -> void:
	if _queue != null:
		_queue.lay_in(player.global_position, false)


func _setup_ground() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:cave:floor" % data.world_seed).hash()
	var noise_offset := Vector2(rng.randi_range(-4096, 4096), rng.randi_range(-4096, 4096))
	snow_marks.setup(data, _field.origin, _field.size)
	# Kept: Тайник's thaw writes the walls into it as they change.
	_sdf_image = await aside(func() -> Image:
		return Image.create_from_data(data.sdf_size.x, data.sdf_size.y, false, Image.FORMAT_RF,
			data.sdf.to_byte_array()))
	_sdf_texture = ImageTexture.create_from_image(_sdf_image)
	await breathe()
	var sdf := _sdf_texture
	var zone := _field.zone_texture()
	var light := _field.light_texture()
	await breathe()
	var mat := ground.backdrop_material()
	mat.set_shader_parameter("texel_size", float(STEP))
	mat.set_shader_parameter("noise_offset", noise_offset)
	mat.set_shader_parameter("sdf_tex", sdf)
	mat.set_shader_parameter("sdf_origin", data.sdf_origin)
	mat.set_shader_parameter("sdf_size", Vector2(data.sdf_size))
	mat.set_shader_parameter("sdf_cell", NelvarCaveData.CELL)
	mat.set_shader_parameter("field_tex", _field.texture())
	mat.set_shader_parameter("zone_tex", zone)
	mat.set_shader_parameter("field_origin", Vector2(_field.origin))
	mat.set_shader_parameter("field_size", Vector2(_field.size))
	mat.set_shader_parameter("marks_tex", snow_marks.texture())
	mat.set_shader_parameter("marks_origin", Vector2(_field.origin))
	mat.set_shader_parameter("marks_size", Vector2(_field.size))
	mat.set_shader_parameter("mark_life", MARK_LIFE)
	for target in [mat, shade.backdrop_material(), shine.backdrop_material()]:
		target.set_shader_parameter("light_tex", light)
		target.set_shader_parameter("light_origin", Vector2(_field.light_origin))
		target.set_shader_parameter("light_size", Vector2(_field.light_size))
		target.set_shader_parameter("light_scale", float(NelvarCaveField.LIGHT_SCALE))
	depths.set_mask(sdf, data.sdf_origin, Vector2(data.sdf_size), NelvarCaveData.CELL, zone, Vector2(_field.origin),
		Vector2(_field.size))
	ground.texel_size = STEP
	abyss.texel_size = STEP
	abyss.set_world_seed(data.world_seed)
	_field = null


## The dusk multiplied over everything, then the light added on top.
func _setup_light() -> void:
	var dusk := shade.backdrop_material()
	dusk.set_shader_parameter("texel_size", float(STEP))
	dusk.set_shader_parameter("dark", DARK)
	shade.texel_size = STEP
	var multiply := CanvasItemMaterial.new()
	multiply.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	shade.use_as_overlay(1, multiply)
	var glow := shine.backdrop_material()
	glow.set_shader_parameter("texel_size", float(STEP))
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:cave:shine" % data.world_seed).hash()
	glow.set_shader_parameter("noise_offset", Vector2(rng.randi_range(-4096, 4096), rng.randi_range(-4096, 4096)))
	shine.texel_size = STEP
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	shine.use_as_overlay(1, add)


## Snow falling through each hole in the roof, slow and nearly straight down; it only
## falls while the spot is near the screen.
func _setup_skylights() -> void:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.15, 0.8, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0)])
	for skylight in data.skylights:
		var snow := CPUParticles2D.new()
		snow.name = "Snowfall_%d" % _snowfalls.size()
		var spot := skylight.spot
		snow.position = spot.center + Vector2(0.0, -70.0)
		snow.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		snow.emission_rect_extents = spot.axes * Vector2(0.9, 0.75)
		snow.amount = clampi(int(spot.axes.x * spot.axes.y / 900.0), 24, 140)
		snow.lifetime = 4.5
		snow.preprocess = 4.5
		snow.direction = Vector2(0.18, 1.0)
		snow.spread = 10.0
		snow.gravity = Vector2(2.0, 8.0)
		snow.initial_velocity_min = 22.0
		snow.initial_velocity_max = 42.0
		snow.scale_amount_min = STEP
		snow.scale_amount_max = STEP
		snow.color_ramp = fade
		skylights.add_child(snow)
		_snowfalls.append(snow)


## Steam over the geysers: wisps from the mouths and the warm water, a cloud over each
## mouth seen from far off; the player's wind blows it away.
func _setup_steam() -> void:
	steam.palette = STEAM
	steam.plume_palette = STEAM_PLUME
	var wisps := PackedVector2Array()
	var plumes := PackedVector2Array()
	for geyser in data.geysers:
		plumes.append(geyser.position + Vector2(0.0, -16.0))
		for k in 3:
			wisps.append(geyser.position + Vector2.from_angle(TAU * k / 3.0) * geyser.mouth * 0.5)
	for l in data.lakes.size():
		if data.pools[l] != NelvarCaveData.Pool.OPEN:
			continue
		var shape := data.lakes[l].shape
		var warm := data.warmth_at(shape.center) > 0.0
		for geyser in data.geysers:
			warm = warm or shape.center.distance_to(geyser.position) < geyser.radius + shape.reach()
		if warm:
			for k in 4:
				wisps.append(shape.point_at(TAU * (k + 0.5) / 4.0, data.rims[l] + 12.0))
	steam.setup(data, wisps, plumes)


# --- Every frame --------------------------------------------------------------------

func _process(delta: float) -> void:
	if data == null:
		return
	if _queue.busy():
		_queue.lay_in(player.global_position)
	if _thaw >= 0.0:
		_thaw_step(delta)
	time += delta
	var view := view_rect(200.0)
	sway.update(time, view)
	_attend_things(view)
	for i in _snowfalls.size():
		var spot := data.skylights[i].spot
		_snowfalls[i].emitting = view.grow(spot.reach() + 200.0).has_point(spot.center)
	geysers.clock = clock
	steam.gusts = NelvarWind.gusts_in(self)
	var mat := ground.backdrop_material()
	mat.set_shader_parameter("time", time)
	mat.set_shader_parameter("snow_clock", snow_clock)
	var cracks: Array[Vector4] = []
	for crack in hazards.cracks:
		var stage := 1.0 + crack.held_time / NelvarIceHazards.CRACK_LINGER if crack.held \
			else crack.age / NelvarIceHazards.CRACK_TIME
		cracks.append(Vector4(crack.center.x / STEP, crack.center.y / STEP,
			(NelvarIceHazards.CRACK_REACH + 6.0) / STEP, stage))
	_send_spots(mat, &"cracks", &"crack_count", cracks, MAX_CRACKS)
	var holes: Array[Vector4] = []
	for hole in data.holes:
		holes.append(Vector4(hole.center.x / STEP, hole.center.y / STEP, hole.radius / STEP, hole.freeze))
	_send_spots(mat, &"holes", &"hole_count", holes, MAX_HOLES)
	_send_spots(mat, &"ripples", &"ripple_count", floaters.ripples().slice(0, MAX_RIPPLES), MAX_RIPPLES)
	var at := player.global_position / STEP
	mat.set_shader_parameter("strain", Vector3(at.x, at.y, strain))
	# The light: Тайник's sunlight, the geysers' warmth, the eruptions' flashes.
	# Not a ternary: its untyped [] is not made Array[Vector4] (an error on maps without Тайник).
	var flares: Array[Vector4] = []
	if sun_beam != null:
		flares = sun_beam.flares(view)
	var heat: Array[Vector4] = []
	if sun_beam != null and not sun_beam.opened and sun_beam.melt > 0.0:
		var mouth := data.cache.mouth / STEP
		heat.append(Vector4(mouth.x, mouth.y, 20.0, sun_beam.melt))
	var center := player.global_position
	for geyser in _nearest_geysers(center):
		var stage := geyser.stage_at(clock)
		var progress := geyser.progress_at(clock)
		var g := geyser.position / STEP
		heat.append(Vector4(g.x, g.y, geyser.radius / STEP, geyser.heat_scale(clock)))
		if stage == 2:
			flares.append(Vector4(g.x, g.y - 4.0, 46.0, 1.1 * (1.0 - progress)))
		elif stage == 1:
			flares.append(Vector4(g.x, g.y - 2.0, 20.0, progress * 0.45))
	var flare_count := mini(flares.size(), MAX_FLARES)
	flares = flares.slice(0, flare_count)
	while flares.size() < MAX_FLARES:
		flares.append(Vector4.ZERO)
	var heat_count := mini(heat.size(), MAX_HEAT)
	heat = heat.slice(0, heat_count)
	while heat.size() < MAX_HEAT:
		heat.append(Vector4.ZERO)
	var dusk := shade.backdrop_material()
	dusk.set_shader_parameter("time", time)
	dusk.set_shader_parameter("flares", flares)
	dusk.set_shader_parameter("flare_count", flare_count)
	dusk.set_shader_parameter("heat", heat)
	dusk.set_shader_parameter("heat_count", heat_count)
	var glow := shine.backdrop_material()
	glow.set_shader_parameter("time", time)
	glow.set_shader_parameter("flares", flares)
	glow.set_shader_parameter("flare_count", flare_count)
	glow.set_shader_parameter("heat", heat)
	glow.set_shader_parameter("heat_count", heat_count)


## `spots` and their number to a shader's array of `size`. It reads none past the number: with
## no spots, as mostly, only that is sent.
func _send_spots(mat: ShaderMaterial, array: StringName, count: StringName, spots: Array[Vector4], size: int) -> void:
	mat.set_shader_parameter(count, spots.size())
	if spots.is_empty():
		return
	while spots.size() < size:
		spots.append(Vector4.ZERO)
	mat.set_shader_parameter(array, spots)


## The MAX_HEAT geysers nearest `center`, nearest first.
func _nearest_geysers(center: Vector2) -> Array[NelvarCaveData.Geyser]:
	var nearest: Array[NelvarCaveData.Geyser] = []
	var distances := PackedFloat64Array()
	for geyser in data.geysers:
		var d := geyser.position.distance_squared_to(center)
		if nearest.size() == MAX_HEAT and d >= distances[MAX_HEAT - 1]:
			continue
		var k := distances.bsearch(d, false)
		nearest.insert(k, geyser)
		distances.insert(k, d)
		if nearest.size() > MAX_HEAT:
			nearest.resize(MAX_HEAT)
			distances.resize(MAX_HEAT)
	return nearest


## Every thing is told a few times a second whether it is near the screen, some each frame.
func _attend_things(view: Rect2) -> void:
	for _i in ceili(thing_nodes.size() / float(ATTEND_FRAMES)):
		_attended = (_attended + 1) % thing_nodes.size()
		thing_nodes[_attended].attend(view)


func _physics_process(delta: float) -> void:
	if data == null:
		return
	clock += delta
	snow_clock += delta
	data.path_origin = player.global_position
	data.tend_paths()
	hazards.measure_speed(delta)
	hazards.update_holes(delta)
	hazards.update_cracks(delta)
	hazards.enemies()
	_geysers()
	_watch_seals()
	snow_marks.set_clock(snow_clock)
	snow_marks.track_player(player.global_position, player.is_airborne() or player.is_falling() or hazards.falling)
	_melting(delta)
	hazards.step(delta)


## Melting ice gives under a slow player: the strain grows while they creep on it (faster
## standing still) and eases off it or on the move; at 1 a hole opens under them.
func _melting(delta: float) -> void:
	if hazards.falling or player.is_falling() or player.health <= 0.0:
		strain = 0.0
		return
	var point := player.global_position
	if not hazards.is_slow() or data.lake_at(point) < 0 or data.ice_at(point) != Surface.MELT:
		strain = maxf(0.0, strain - delta / STRAIN_TIME * 2.0)
		return
	var still := hazards.speed < STILL_SPEED
	strain += delta / STRAIN_TIME * (STAND_RATE if still else 1.0)
	if strain >= 1.0:
		strain = 0.0
		breaks += 1
		hazards.break_at(point)


## Geysers: the eruption (drawn by NelvarCaveGeysers, steam thrown up) throws the hoppers
## near the mouth back and tosses the Frozen Beast; the player is left alone.
func _geysers() -> void:
	for i in data.geysers.size():
		var geyser := data.geysers[i]
		var stage := geyser.stage_at(clock)
		if stage == 2 and _geyser_stage[i] != 2:
			eruptions += 1
			_blasted[i].clear()
			geysers.erupt(i)
			steam.puff(geyser.position + Vector2(0.0, -30.0), 8)
		if stage == 2:
			for enemy in NelvarEnemy.on_ground(get_tree()):
				if _blasted[i].has(enemy):
					continue
				var offset := enemy.global_position - geyser.position
				if offset.length() < BLAST_REACH:
					_blasted[i][enemy] = true
					if enemy is NelvarFrozenBeast:
						# Too heavy to push: the eruption tosses it (a slab off, stunned).
						(enemy as NelvarFrozenBeast).toss(geyser.position)
						continue
					var away := offset.normalized() if offset.length() > 0.1 else Vector2.from_angle(randf() * TAU)
					enemy.apply_knockback(away * BLAST_PUSH)
		_geyser_stage[i] = stage


## F3: the colliders (the outlines show on their own).
func _set_debug(shown: bool) -> bool:
	for node in thing_nodes:
		if node.thing.solid:
			node.show_collision = shown
			node.queue_redraw()
	return true
