class_name NelvarCraterMain
extends NelvarLocation
## The volcano (developer setting "Запускать игру в Огне"): the top of one
## huge mountain. The player runs round the crater's broad rim; the crater is a lake of
## lava crowded with floes of magma crust; below the summit's edge clouds of ash drift
## far down.
##
## Nothing here but the summit's edge is a wall. The floes drift slowly on the lava; they hold the player,
## unharmed, and carry them along; some sink now and then (their seams flare first) and
## come up again. A step into the lava holds for a moment (NelvarCraterData.COYOTE_TIME,
## sparks hiss under the player), then the player burns and comes back where they last
## stood safely (on the rim or on a floe that never sinks), hurt. The summit's outer edge
## holds the player: they walk along it but never off it.
## Geysers erupt and throw whoever stands in them up and along their run-up. Lava
## splashes over the shores: the fresh lava burns and slows, then sets into a safe crust.
## Hoppers burn in the lava and die off the edge, the wind can blow them either way.
## The Fire Giant, the map's mini-boss, lies in its lair on a far floe (_giant()).
##
## Loading builds the ground map and paints what lies near the start on several cores
## (NelvarPaintQueue): the things and the floes' masks; the rest is painted while the game
## runs. The floor, the clouds below, the floes, the light and the heat haze are drawn on
## the GPU.

const STEP := NelvarFireData.PIXEL
## The first frame waits for the art this near the start (world units); the rest fades in
## over APPEAR seconds as it is painted.
const READY_REACH := 700.0
const APPEAR := 0.35
## Floes this far outside the view are still kept in place on screen.
const FLOE_VIEW_MARGIN := 400.0
## How strong the lava's light is (`strength` in fire_glow.gdshader).
const GLOW_STRENGTH := 0.62
const MOLTEN_SHADER := preload("res://locations/fire/common/fire_molten.gdshader")
## Burning in the lava.
const LAVA_DAMAGE := 20.0
const SINK_TIME := 0.45
const LAVA_TINT := Color(1.0, 0.45, 0.12, 0.0)
## The player's centre stays this far in from the summit's edge.
const EDGE_INSET := 4.0
## Safe ground keeps this much to spare from the lava, the edge and the geysers.
const SAFE_MARGIN := 18.0
## Geysers: damage (before the throw: in the air nothing hurts), the throw.
const GEYSER_DAMAGE := 6.0
const GEYSER_ENEMY_DAMAGE := 20.0
const LAUNCH_TIME := 1.1
const LAUNCH_HEIGHT := 64.0
const LAUNCH_BOOST := 1.25
## Splashes: the blow, the fresh lava's burn and how it slows.
const SPLASH_DAMAGE := 10.0
const SPLASH_PUSH := 520.0
## A fire hopper's blot: a lighter blow without a push; enemies lose at most a third of
## their health to it (else hoppers burn each other down).
const BLOT_DAMAGE := 6.0
const BLOT_ENEMY_SHARE := 1.0 / 3.0
const FRESH_DAMAGE := 4.0
const FRESH_INTERVAL := 0.5
const FRESH_SLOW := 0.6
const MAX_GEYSERS := 10
const MAX_FLARES := 8
const GIANT_SCENE := preload("res://enemies/fire_giant/fire_giant.tscn")
const PTERO_SCENE := preload("res://enemies/pterodactyl/pterodactyl.tscn")
const SHARK_SCENE := preload("res://enemies/shark/shark.tscn")
const PTERO_HURT := preload("res://assets/audio/sfx/ptero_hurt.tres")
const SHARK_HURT := preload("res://assets/audio/sfx/shark_hurt.tres")
## The boss bar's colours on the fire maps.
const BOSS_HUD_STYLE := preload("res://locations/fire/common/boss_hud_style.tres")
## The meter stopped at the cap while the Fire Giant lives.
const HINT_CAP := "Вулкан не отпустит, пока жив его великан"
## Тайник (GDD §3.9): its hint.
const HINT_CACHE := "Где-то в огне живёт дерево"
const CACHE_CHIME := preload("res://assets/audio/sfx/cache_chime_fire.wav")

@export var config: NelvarCraterConfig = preload("res://locations/fire/crater/crater_config.tres")

var data: NelvarCraterData
var thing_nodes: Array[NelvarFireThing] = []
var isle_nodes: Array[NelvarCraterIsland] = []
## Falls into the lava.
var guard: NelvarFallGuard
## Falls into the lava so far; eruptions.
var burns: int:
	get:
		return guard.falls if guard != null else 0
var eruptions := 0
## 0..1: the lake before the volcano erupts (NelvarCraterExpulsion): it brightens, boils and
## swells along its shores, the floes rock on it. Only looks: no shore moves, nothing hurts.
var unrest := 0.0

var _painter := NelvarFirePainter.new()
var _queue: NelvarPaintQueue
var _field: NelvarCraterField
var _molten_material: ShaderMaterial
## The floe that never sinks the player last stood safely on (null: the rim); the guard's
## safe_position is then relative to it, as it drifts.
var _safe_floe: NelvarCraterData.Isle
## The floe the player stands on (null on the rim).
var _riding: NelvarCraterData.Isle
var _geyser_stage := PackedInt32Array()
## Per geyser: who its eruption has already thrown (one eruption, one hit each).
var _geyser_thrown: Array[Dictionary] = []
var _fresh_timer := 0.0
## The map's mini-boss in its lair (null where no lair fitted) and the lair's crust; a
## preview's giant is out of the tree until _let_loose().
var giant: NelvarFireGiant
var lair_node: NelvarCraterLair
var _held_giant := false
## Линька (GDD §3.6): its circle and the empty stone husk in the ash; null where none fitted.
var shed: NelvarShed
var shed_look: NelvarStoneHusk
## Тайник (GDD §3.9): its hint, the lava bubbles on the shore (the real one first, its
## `gate`), the Источник (the fruit under the living tree) and the two Линьки under the real
## one's roof (hidden and held until it falls in), and the old Fire Shark that keeps to the
## bubbles. Null and empty on a map without one.
var cache: NelvarCache
var bubbles: Array[NelvarLavaBubble] = []
var spring: NelvarSpring
var cache_sheds: Array[NelvarShed] = []
var keeper: NelvarShark
## What the real bubble hides until its roof falls: the living tree and the husks.
var _hidden: Array[Node2D] = []
var _held_keeper := false
var _hinted := {}
## What stands on a broad floe and floats with it (Линька, the marks, the nests, the lava
## bubbles and what the real one hides, the things there): [node, floe, its global place while
## the floe rests at its place] each.
var _riders: Array = []

@onready var below: NelvarCloudSea = $Below
@onready var ground: NelvarCloudSea = $Ground
@onready var smoke_shadows: NelvarCloudSea = $SmokeShadows
@onready var glow: NelvarCloudSea = $Glow
@onready var heat_haze: NelvarHeatHaze = $HeatHaze
@onready var world_layer: Node2D = $World
@onready var splashes: NelvarLavaSplashes = $World/Splashes
@onready var actors: Node2D = $Actors
@onready var geysers: NelvarGeysers = $Geysers
@onready var embers: NelvarEmbers = $Embers
@onready var smoke: NelvarSmoke = $Smoke
@onready var critters: NelvarFireCritters = $Critters


func _entry_point(_entry: StringName) -> Vector2:
	return data.spawn_position


## The generator, ahead of the map (NelvarLocation.prepare_scene()).
static func prepare(scene: PackedScene, run_seed: int) -> Variant:
	return NelvarCraterGenerator.new().generate(scene_value(scene, &"config"), run_seed)


func _build() -> void:
	# NelvarCloudSea puts every layer at -1; the clouds lie under the floor.
	below.layer = -2
	var started := Time.get_ticks_msec()
	data = prepared if prepared != null else NelvarCraterGenerator.new().generate(config, world_seed)
	prepared = null
	if data == null:
		fail("Вулкан не сложился")
		return
	add_outlines(_draw_outlines)
	splashes.setup(data)
	# Fire hoppers' landings crack the rock and the lava comes out (NelvarLavaSplashes.add_blot).
	data.landing_host = splashes
	# Hot gusts over the top; plants lean with them.
	sway = NelvarSway.new(Vector4(0.65, 0.004, 0.0015, 1.4), Vector4(0.35, 0.012, -0.005, 2.3))
	await _paint_world()
	_setup_ground()
	_setup_sky()
	await breathe()
	player.set_collision_mask_value(NelvarFireData.LAVA_LAYER_NUMBER, false)
	guard = NelvarFallGuard.new(self, player, NelvarCraterData.COYOTE_TIME, SINK_TIME, 0.25)
	guard.spot = _safe_spot
	guard.safe_position = enter_player()
	_geyser_stage.resize(data.geysers.size())
	_geyser_thrown.clear()
	for _i in data.geysers.size():
		_geyser_thrown.append({})
	splashes.struck.connect(_on_splash)
	_giant()
	await breathe()
	_shed()
	await breathe()
	await _marks()
	await _nests()
	await _cache()
	await breathe()
	_float_riders()
	_watch_cap()
	enemy_spawner.start(data)
	show_seed()
	_update_status()
	print("Nelvar volcano seed: %d | floes: %d (%d sink) | capes: %d | geysers: %d | boils: %d | giant's lair: %s | shed: %s | marks: %d | nests: %d | cache: %s | things: %d | %d ms" % [
		data.world_seed, data.floes.size(), data.floes.filter(func(floe: NelvarCraterData.Isle) -> bool: return floe.sinks()).size(),
		data.capes.size(), data.geysers.size(), data.boils.size(),
		str(data.giant_lair.rest.round()) if data.giant_lair != null else "none",
		str(data.shed.spot.round()) if data.shed != null else "none", data.marks.size(), data.nests.size(),
		str(data.cache.bubble.center.round()) if data.cache != null else "none", data.things.size(), Time.get_ticks_msec() - started])


func _exit_tree() -> void:
	if relocating:
		return
	if _queue != null:
		_queue.stop()


## The Fire Giant lying in its lair by the lava, a column of steam over it; the map's
## mini-boss.
func _giant() -> void:
	var lair := data.giant_lair
	if lair == null:
		return
	lair_node = NelvarCraterLair.new()
	lair_node.name = "Lair"
	lair_node.setup(lair)
	world_layer.add_child(lair_node)
	if lair.floe == null:
		world_layer.move_child(lair_node, 0)
	else:
		# Over the floes (those painted later go in under it), under the splashes. Moved by
		# whole art pixels, so its cells stay on the floe's.
		world_layer.move_child(lair_node, splashes.get_index())
		_ride(lair_node, lair.floe, lair.floe.center - (lair.floe.center / STEP).round() * STEP)
	for i in 3:
		smoke.add_wisp(lair.rest + Vector2(-20.0 + 20.0 * i, -30.0 - 10.0 * i))
	giant = GIANT_SCENE.instantiate() as NelvarFireGiant
	giant.ground = data
	giant.splashes = splashes
	giant.lair_rest = lair.rest
	giant.lair_face = lair.face
	giant.hud_style = BOSS_HUD_STYLE
	_lay_giant()
	set_mini_boss(giant)
	if visit.preview:
		_held_giant = true
	else:
		actors.add_child(giant)


## The giant where its lair is now; from then on the floe carries it (_carry()).
func _lay_giant() -> void:
	var lair := data.giant_lair
	var shift := lair.floe.offset_at(clock) if lair.floe != null else Vector2.ZERO
	giant.position = actors.to_local(lair.rest + shift)


## Линька: the empty stone husk among the actors, its circle on the rock before it.
func _shed() -> void:
	var spec := data.shed
	if spec == null:
		return
	shed_look = NelvarStoneHusk.new()
	shed_look.name = "ShedHusk"
	shed_look.setup(spec.appearance_seed)
	shed_look.position = actors.to_local(spec.husk)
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
	_ride(shed_look, spec.floe, spec.husk)
	_ride(shed, spec.floe, spec.spot)


## A Линька from the console (/shed here): the husk and its circle just south of `near`
## (global), over whatever is there.
func put_shed(near: Vector2) -> NelvarShed:
	var husk := near + Vector2.DOWN * (NelvarCraterThingStage.SHED_HUSK + 16.0)
	var look := NelvarStoneHusk.new()
	look.name = "ConsoleShedHusk"
	look.setup(randi())
	actors.add_child(look)
	look.global_position = husk
	return NelvarShed.put(self, look, husk + Vector2.DOWN * config.shed_out, config.shed_radius)

## Следы версий: each circle on the rock, its light among the actors over it.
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
		_ride(look, spec.floe, spec.spot)
		_ride(mark, spec.floe, spec.spot)
		await breathe()


## Гнёзда: each nest among the actors at its spot, its look the snag or the clutch, its kind the
## spawner's own.
func _nests() -> void:
	for spec in data.nests:
		var first := spec.kind == NelvarCraterData.Nest.Kind.PTERODACTYL
		var nest := put_nest(_spawner_kind(PTERO_SCENE if first else SHARK_SCENE), spec.spot, spec.appearance_seed)
		if nest != null:
			_ride(nest, spec.floe, spec.spot)
		await breathe()


## A nest of `kind` (the Pterodactyls' or the Fire Sharks'; null for any other) at `at` among the actors, hit over
## its whole look; also the console's (/nest). Held while the map is a preview.
func put_nest(kind: NelvarEnemyKind, at: Vector2, appearance_seed: int) -> NelvarNest:
	if kind == null or kind.scene != PTERO_SCENE and kind.scene != SHARK_SCENE:
		return null
	var first := kind.scene == PTERO_SCENE
	var nest := NelvarNest.new()
	nest.name = "Nest%d" % nests.size()
	nest.kind = kind
	nest.radius = config.snag_nest_radius if first else config.clutch_radius
	nest.release = Vector2i(2, 3) if first else Vector2i(2, 3)
	nest.hum_pitch = 0.8 if first else 0.65
	nest.hurt_stream = PTERO_HURT if first else SHARK_HURT
	nest.spawner = enemy_spawner
	nest.held = visit.preview
	nest.position = actors.to_local(at)
	var look: NelvarNestLook
	if first:
		look = NelvarSnagNest.new()
		nest.hit_rect = NelvarSnagNest.drawn()
	else:
		look = NelvarMagmaClutch.new()
		nest.hit_rect = NelvarMagmaClutch.drawn()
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


## Тайник: the lava bubbles on the shore (on the world layer, under the actors); under the real
## one's roof the husks of its two Линьки, the living tree and the fruit under it (hidden and
## silent until the roof falls in); the old Fire Shark that keeps to the bubbles; the hint
## that the map has it.
func _cache() -> void:
	var spec := data.cache
	if spec == null:
		return
	for bubble_spec in data.bubbles:
		var bubble := NelvarLavaBubble.new()
		bubble.name = "Bubble%d" % bubbles.size()
		await aside(bubble.setup.bind(bubble_spec, data))
		bubble.splashes = splashes
		bubble.embers = embers
		bubble.smoke = smoke
		bubble.held = visit.preview
		bubble.position = bubble_spec.center
		world_layer.add_child(bubble)
		bubbles.append(bubble)
		_ride(bubble, bubble_spec.floe, bubble_spec.center)
		await breathe()
	var floe := spec.bubble.floe
	var real := bubbles[0]
	real.others.assign(bubbles.slice(1))
	real.opened.connect(_on_cache_opened)
	for i in spec.sheds.size():
		var shed_spec := spec.sheds[i]
		var look := NelvarStoneHusk.new()
		look.name = "CacheHusk%d" % i
		look.setup(shed_spec.appearance_seed)
		look.position = actors.to_local(shed_spec.husk)
		look.visible = false
		actors.add_child(look)
		_hidden.append(look)
		_ride(look, floe, shed_spec.husk)
		var made := NelvarShed.new()
		made.name = "CacheShed%d" % i
		made.radius = shed_spec.radius
		made.position = shed_spec.spot
		made.look = look
		made.map = self
		made.held = true
		made.visible = false
		add_child(made)
		cache_sheds.append(made)
		_ride(made, floe, shed_spec.spot)
		await breathe()
	for node in thing_nodes:
		if node.thing.kind == NelvarFireData.Kind.TREE and node.thing.position == spec.tree:
			node.visible = false
			_hidden.append(node)
	var fruit := NelvarEmberFruit.new()
	fruit.name = "Fruit"
	fruit.setup(spec.spring_radius, spec.appearance_seed)
	spring = NelvarSpring.new()
	spring.name = "Spring"
	spring.radius = spec.spring_radius
	spring.squash = NelvarEmberFruit.SQUASH
	spring.position = spec.spring
	spring.look = fruit
	spring.held = true
	spring.visible = false
	spring.add_child(fruit)
	add_child(spring)
	_ride(spring, floe, spec.spring)
	_keeper()
	cache = NelvarCache.new()
	cache.name = "Cache"
	cache.map = self
	cache.text = HINT_CACHE
	cache.chime = CACHE_CHIME
	cache.contains = spec.contains
	cache.where = spec.bubble.center
	cache.entrance = spec.bubble.center
	cache.gate = real
	cache.spring = spring
	cache.held = visit.preview
	add_child(cache)
	cache.taken()


## The real bubble's roof fell in: what it hid shows, the Линьки and the Источник come to life
## (on a preview, at _let_loose()).
func _on_cache_opened() -> void:
	for node in _hidden:
		node.visible = true
	spring.visible = true
	for made in cache_sheds:
		made.visible = true
	if not visit.preview or not cache.held:
		_release_cache()


func _release_cache() -> void:
	spring.release()
	for made in cache_sheds:
		made.release()


## The old Fire Shark of the bubbles: its own, one on the map, not the spawner's, in the lava
## by one of them (held out of the tree on a preview).
func _keeper() -> void:
	var start := data.bubbles[data.cache.appearance_seed % data.bubbles.size()].shore_lava
	keeper = SHARK_SCENE.instantiate() as NelvarShark
	keeper.name = "OldShark"
	keeper.keeper = true
	keeper.crusted = true
	keeper.pixel_size = 4
	keeper.max_health = 90.0
	keeper.away_time = config.keeper_away
	keeper.tether_radius = config.keeper_leash
	keeper.ground = data
	keeper.position = actors.to_local(start)
	if enemy_spawner != null:
		keeper.location_number = enemy_spawner.map_number()
		enemy_spawner.dress(keeper, _spawner_kind(SHARK_SCENE))
	if visit.preview:
		_held_keeper = true
	else:
		actors.add_child(keeper)


## The old shark goes to the bubble the Wanderer is near (keeper_call of its middle, not open
## yet): down and up again in the lava by it, and stays there. Near none, it lives as any.
func _tend_keeper() -> void:
	if keeper == null or _held_keeper or not is_instance_valid(keeper):
		return
	var near: NelvarLavaBubble = null
	var best := config.keeper_call
	for bubble in bubbles:
		var distance := bubble.global_position.distance_to(player.global_position)
		if not bubble.is_dead() and distance < best:
			best = distance
			near = bubble
	if near != null:
		keeper.tether_to(near.shore_lava())
	elif keeper.tether.is_finite():
		keeper.tether_to(Vector2.INF)


## A Источник from the console (/cache here): fruit just below `near` (global).
func put_spring(near: Vector2) -> NelvarSpring:
	var fruit := NelvarEmberFruit.new()
	fruit.name = "ConsoleFruit"
	fruit.setup(config.fruit_radius, randi())
	var made := NelvarSpring.put(self, fruit, near + Vector2.DOWN * config.fruit_radius * 1.2, config.fruit_radius)
	made.squash = NelvarEmberFruit.SQUASH
	return made


## The meter stops at the cap: the map says why (once).
func _watch_cap() -> void:
	if rejection != null and has_mini_boss and not rejection.capped.is_connected(_on_capped):
		rejection.capped.connect(_on_capped)


func _on_capped() -> void:
	if not _hinted.has(HINT_CAP):
		_hinted[HINT_CAP] = true
		say(HINT_CAP)


func _let_loose() -> void:
	if _held_giant:
		_held_giant = false
		_lay_giant()
		actors.add_child(giant)
	if shed != null:
		shed.release()
	for mark in marks:
		mark.release()
	for nest in nests:
		nest.release_preview()
	if cache != null:
		cache.release()
		for bubble in bubbles:
			bubble.release()
		if bubbles[0].is_dead():
			_release_cache()
		if _held_keeper:
			_held_keeper = false
			actors.add_child(keeper)
	_watch_cap()


## A preview dropped before it was played: its giant and old shark were never in the tree.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _held_giant and is_instance_valid(giant):
		giant.free()
	if what == NOTIFICATION_PREDELETE and _held_keeper and is_instance_valid(keeper):
		keeper.free()


func _update_status() -> void:
	status_label.text = "%d плит магмы · %d гейзеров · выплесков: %d · падений: %d" % [
		data.floes.size(), data.geysers.size(), splashes.count, burns]


# --- Building -------------------------------------------------------------------

## F3: the summit's edge and the shore, the floes as they are now (sunk parts left out;
## the ones that sink in cyan), the geysers' mouths and the splashes' tongues.
func _draw_outlines(on: NelvarDebugOutlines) -> void:
	on.draw_loop(data.boundary, NelvarObstacle.DEBUG_COLOR, 3.0)
	on.draw_loop(data.lake_polygons[0], Color.ORANGE, 2.0)
	for cape in data.capes:
		var outline := PackedVector2Array()
		var axis := cape.tip - cape.base
		var side := axis.normalized().orthogonal()
		for i in 13:
			var t := i / 12.0
			outline.append(cape.base + axis * t + side * cape.width_at(t))
		for i in 9:
			outline.append(cape.tip + Vector2.from_angle(side.angle() - PI * i / 8.0) * cape.width_at(1.0))
		for i in 13:
			var t := 1.0 - i / 12.0
			outline.append(cape.base + axis * t - side * cape.width_at(t))
		on.draw_polyline(outline, Color.ORANGE, 2.0)
	for isle in data.floes:
		var at := isle.position_at(clock)
		var sink := isle.sink_at(clock) * isle.sink_depth()
		var outline := PackedVector2Array()
		for i in isle.radii.size() + 1:
			var k := i % isle.radii.size()
			outline.append(at + Vector2.from_angle(TAU * k / isle.radii.size()) * maxf(0.0, isle.radii[k] - sink))
		on.draw_polyline(outline, Color.CYAN if isle.sinks() else Color.ORANGE_RED, 2.0)
	for geyser in data.geysers:
		on.draw_arc(geyser.position, geyser.radius + NelvarPlayer.BODY_RADIUS, 0.0, TAU, 24,
			Color.YELLOW if geyser.stage_at(clock) == 2 else Color.KHAKI, 2.0)
	for splash in splashes.splashes:
		var origin := splash.world_origin(clock)
		if splash.crack:
			on.draw_polyline(PackedVector2Array([origin, origin + splash.to]), Color.RED, splash.width)
			continue
		if splash.round:
			on.draw_arc(origin, splash.radius, 0.0, TAU, 24, Color.RED, 2.0)
			continue
		var outline := PackedVector2Array()
		for i in 17:
			var angle := -PI * 0.5 + PI * i / 16.0
			outline.append(origin + splash.direction * cos(angle) * splash.reach
				+ splash.direction.orthogonal() * sin(angle) * splash.width * 0.5)
		on.draw_polyline(outline, Color.RED, 2.0)
	if shed != null:
		on.draw_arc(shed.global_position, shed.radius, 0.0, TAU, 32, Color.WHEAT, 2.0)
		on.draw_line(shed_look.global_position, shed.global_position, Color.WHEAT, 1.0)
	for mark in marks:
		on.draw_arc(mark.global_position, mark.radius, 0.0, TAU, 32, mark.color(), 2.0)
		on.draw_arc(mark.global_position, mark.zone, 0.0, TAU, 96, Color(mark.color(), 0.5), 1.0)
	for bubble in bubbles:
		var spec := bubble.spec
		var shift := bubble.shift()
		var tint := (Color.GOLD if cache.found else Color.ORANGE) if spec.real else Color.ORANGE_RED
		var outline := spec.outline(64)
		outline.append(outline[0])
		for i in outline.size():
			outline[i] += shift
		on.draw_polyline(outline, tint, 2.0)
		for i in spec.seams.size():
			var reach := NelvarLavaBubble.SEAM_HIT if i == NelvarLavaBubble.SHORE else NelvarLavaBubble.SEAM_CATCH
			on.draw_arc(spec.seams[i] + shift, reach, 0.0, TAU, 16, Color.DIM_GRAY if bubble.burnt[i] else Color.LIME, 2.0)
			on.draw_arc(spec.stands[i] + shift, NelvarPlayer.BODY_RADIUS, 0.0, TAU, 12, Color.LIME, 1.0)
		on.draw_line(bubble.shore_lava(), spec.stands[0] + shift, Color(Color.YELLOW, 0.6), 1.0)
		if keeper != null and is_instance_valid(keeper) and keeper.tether.is_finite():
			on.draw_arc(keeper.tether, keeper.tether_radius, 0.0, TAU, 64, Color(Color.CYAN, 0.4), 1.0)
	for nest in nests:
		var tint := Color.SADDLE_BROWN if not nest.broken else Color(0.5, 0.4, 0.3, 0.5)
		on.draw_arc(nest.global_position, nest.radius, 0.0, TAU, 32, tint, 2.0)
		if not nest.broken and enemy_spawner != null:
			on.draw_arc(nest.global_position, enemy_spawner.nest_reach, 0.0, TAU, 128, Color(tint, 0.35), 1.0)


## The ground map, then the things and the floes' masks within READY_REACH of the start, on
## several cores before the first frame (NelvarPaintQueue); the rest after. Each thing
## stands at once and gets its art when painted; each floe comes with its mask. Sparks and
## smoke from the things start as their art comes in.
func _paint_world() -> void:
	_molten_material = ShaderMaterial.new()
	_molten_material.shader = MOLTEN_SHADER
	var wisps := PackedVector2Array()
	for geyser in data.geysers:
		wisps.append(geyser.position + Vector2(0.0, -4.0))
	embers.setup(data, PackedVector2Array())
	embers.flame_spots.append(Vector3(data.vent.x, data.vent.y, data.vent_radius + 30.0))
	embers.flame_spots.append_array(data.boils)
	smoke.setup(data, wisps, PackedVector2Array([data.vent]))
	await breathe()
	critters.setup(data, player, embers)
	geysers.setup(data, embers)
	# The ground map first, its rows on all the painters (none of the queue's run yet).
	await breathe()
	_field = await aside(NelvarCraterField.build_crater.bind(data))
	_queue = paint_queue(_paint_job, _lay, "Volcano art")
	for floe in data.floes:
		_queue.add_at(["floe", floe], Rect2(floe.center, Vector2.ZERO), floe.outer + floe.drift_reach())
	for thing in data.things:
		var node := NelvarFireThing.new()
		node.setup(thing)
		actors.add_child(node)
		thing_nodes.append(node)
		# The living tree and the ember grass of a lava bubble at a floe's edge float with it.
		_ride(node, data.floe_under(thing.position), node.global_position)
		var size := maxf(thing.radius, maxf(thing.size.x, thing.size.y))
		_queue.add_at(["thing", thing, node], Rect2(thing.position, Vector2.ZERO), size)
		await breathe()
	_queue.start(READY_REACH, data.spawn_position)
	await painted(_queue)


## Runs on the painters.
func _paint_job(job: Array) -> Variant:
	match job[0]:
		"floe":
			return NelvarCraterIsland.bake_mask(job[1])
	return _painter.paint(job[1])


## On the main thread: a floe onto the lake, the art onto its thing.
func _lay(job: Array, result: Variant, late: bool) -> void:
	match job[0]:
		"floe":
			var node := NelvarCraterIsland.new()
			node.setup(job[1], result)
			world_layer.add_child(node)
			world_layer.move_child(node, 0)
			isle_nodes.append(node)
			splashes.isle_nodes[node.isle.id] = node
			node.sync(clock, time)
			if late:
				node.fade_in(APPEAR)
		"thing":
			var node: NelvarFireThing = job[2]
			var art: NelvarFireArt = result
			if art == null:
				thing_nodes.erase(node)
				node.queue_free()
				return
			art.bake()
			node.set_art(art)
			if art.molten:
				node.material = _molten_material
			if art.sway > 0:
				sway.add(node)
			if art.vent.is_finite():
				smoke.add_wisp(node.position + art.vent * STEP)
			embers.sources.append_array(node.spark_points())
			if late:
				node.modulate.a = 0.0
				node.create_tween().tween_property(node, "modulate:a", 1.0, APPEAR)


## Waits until all the art is painted and laid in (the tests).
func finish_painting() -> void:
	if _queue != null:
		_queue.finish()


func is_painting() -> bool:
	return _queue != null and _queue.busy() \
		or bubbles.any(func(bubble: NelvarLavaBubble) -> bool: return bubble.is_baking())


func paint_on() -> void:
	if _queue != null:
		_queue.lay_in(player.global_position, false)
	for bubble in bubbles:
		if bubble.is_baking():
			bubble.bake_on()
			break


func _setup_ground() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:crater:floor" % data.world_seed).hash()
	var noise_offset := Vector2(rng.randi_range(-4096, 4096), rng.randi_range(-4096, 4096))
	var glow_texture := _field.glow_texture()
	var mat := ground.backdrop_material()
	mat.set_shader_parameter("texel_size", float(STEP))
	mat.set_shader_parameter("noise_offset", noise_offset)
	mat.set_shader_parameter("field_tex", _field.texture())
	mat.set_shader_parameter("field_origin", Vector2(_field.origin))
	mat.set_shader_parameter("field_size", Vector2(_field.size))
	mat.set_shader_parameter("lake_center", data.lake.center)
	mat.set_shader_parameter("lake_axes", data.lake.axes)
	mat.set_shader_parameter("lake_amp", data.lake.amplitudes)
	mat.set_shader_parameter("lake_phase", data.lake.phases)
	mat.set_shader_parameter("edge_tex", _field.edge_texture())
	mat.set_shader_parameter("edge_count", _field.edge.size())
	var lines: Array[Vector4] = []
	var forms: Array[Vector4] = []
	for cape in data.capes:
		lines.append(Vector4(cape.base.x, cape.base.y, cape.tip.x, cape.tip.y))
		forms.append(Vector4(cape.half_width, cape.tip_width, cape.wobble, cape.wobble_phase))
	mat.set_shader_parameter("cape_count", lines.size())
	while lines.size() < 6:
		lines.append(Vector4.ZERO)
		forms.append(Vector4.ZERO)
	mat.set_shader_parameter("cape_line", lines)
	mat.set_shader_parameter("cape_form", forms)
	mat.set_shader_parameter("cape_blend", NelvarCraterData.CAPE_BLEND)
	mat.set_shader_parameter("vent", Vector3(data.vent.x, data.vent.y, data.vent_radius))
	var boils: Array[Vector3] = data.boils.duplicate()
	mat.set_shader_parameter("boil_count", boils.size())
	while boils.size() < 6:
		boils.append(Vector3(0.0, 0.0, 1.0))
	mat.set_shader_parameter("boils", boils.slice(0, 6))
	mat.set_shader_parameter("geyser_count", mini(data.geysers.size(), MAX_GEYSERS))
	ground.texel_size = STEP
	below.texel_size = STEP
	below.set_world_seed(data.world_seed)
	# The floor finds the clouds below where they are on screen, to hide the mountain's
	# foot behind them.
	mat.set_shader_parameter("below_holes", below.hole_amount)
	# The mountain's side sinks in perspective round the screen's centre, down to the
	# clouds' parallax.
	mat.set_shader_parameter("below_parallax", below.parallax)
	below.view_updated.connect(func(shift: Vector2, breath: float) -> void:
		mat.set_shader_parameter("below_shift", shift)
		mat.set_shader_parameter("below_breath", breath)
		var view := get_viewport()
		var center := view.get_canvas_transform().affine_inverse() * (view.get_visible_rect().size * 0.5)
		mat.set_shader_parameter("view_center", center / float(STEP)))
	var light := glow.backdrop_material()
	light.set_shader_parameter("texel_size", float(STEP))
	light.set_shader_parameter("noise_offset", noise_offset)
	light.set_shader_parameter("glow_tex", glow_texture)
	light.set_shader_parameter("glow_origin", Vector2(_field.glow_origin))
	light.set_shader_parameter("glow_size", Vector2(_field.glow_size))
	light.set_shader_parameter("glow_scale", float(NelvarFireField.GLOW_SCALE))
	glow.texel_size = STEP
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.use_as_overlay(1, add)
	var haze := heat_haze.material()
	haze.set_shader_parameter("glow_tex", glow_texture)
	haze.set_shader_parameter("glow_origin", Vector2(_field.glow_origin))
	haze.set_shader_parameter("glow_size", Vector2(_field.glow_size))
	haze.set_shader_parameter("glow_scale", float(NelvarFireField.GLOW_SCALE))
	haze.set_shader_parameter("texel_size", float(STEP))
	_field = null


## Shadows of the smoke drifting over the top.
func _setup_sky() -> void:
	smoke_shadows.texel_size = STEP
	smoke_shadows.set_world_seed(data.world_seed)
	var shadow := smoke_shadows.backdrop_material()
	shadow.set_shader_parameter("shade", Vector3(0.8, 0.74, 0.78))
	shadow.set_shader_parameter("cover", 0.24)
	var multiply := CanvasItemMaterial.new()
	multiply.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	smoke_shadows.use_as_overlay(1, multiply)


# --- Every frame --------------------------------------------------------------------

func _process(delta: float) -> void:
	if data == null:
		return
	if _queue.busy():
		_queue.lay_in(player.global_position)
	time += delta
	# After the player's own move this frame: never drawn past the edge.
	_hold_on_summit()
	var view := view_rect(200.0)
	sway.update(time, view)
	# Floes off screen wait (there are a couple of hundred); they only drift. Judged by the
	# floe's place, its size and how far it strays, not by where it was last drawn: a broad
	# floe drifting in from the edge must not show with a stale time and place.
	var floe_view := view.grow(FLOE_VIEW_MARGIN)
	for node in isle_nodes:
		var isle := node.isle
		if floe_view.grow(isle.outer + isle.drift_reach()).has_point(isle.center):
			node.sync(clock, time, unrest)
	var gusts := NelvarWind.gusts_in(self)
	embers.gusts = gusts
	smoke.gusts = gusts
	geysers.clock = clock
	var states: Array[Vector4] = []
	var flares: Array[Vector4] = []
	for i in mini(data.geysers.size(), MAX_GEYSERS):
		var geyser := data.geysers[i]
		var stage := geyser.stage_at(clock)
		var progress := geyser.progress_at(clock)
		states.append(Vector4(geyser.position.x / STEP, geyser.position.y / STEP, geyser.radius / STEP,
			stage + progress))
		if stage == 2:
			flares.append(Vector4(geyser.position.x / STEP, geyser.position.y / STEP, 22.0, 1.6 * (1.0 - progress)))
		elif stage == 1:
			flares.append(Vector4(geyser.position.x / STEP, geyser.position.y / STEP, 12.0, progress * 0.6))
	for splash in splashes.splashes:
		var stage := splash.stage_at(clock)
		var at := splash.center_at(clock)
		if stage == NelvarLavaSplashes.Stage.WARN:
			flares.append(Vector4(at.x / STEP, at.y / STEP, splash.extent() / STEP, splash.age(clock) / splash.warn_time * 0.7))
		elif stage == NelvarLavaSplashes.Stage.FRESH:
			flares.append(Vector4(at.x / STEP, at.y / STEP, splash.extent() / STEP * 1.2, 1.0))
	# Lava boiling round a Fire Shark before it strikes; the Fire Giant's seams and steam.
	for flare in NelvarShark.flares() + NelvarFireGiant.flares():
		flares.append(Vector4(flare.x / STEP, flare.y / STEP, flare.z / STEP, flare.w))
	while states.size() < MAX_GEYSERS:
		states.append(Vector4.ZERO)
	var mat := ground.backdrop_material()
	mat.set_shader_parameter("time", time)
	mat.set_shader_parameter("unrest", unrest)
	mat.set_shader_parameter("geysers", states)
	# The nearest flares to the player light and shimmer.
	var center := player.global_position
	flares.sort_custom(func(a: Vector4, b: Vector4) -> bool:
		return Vector2(a.x, a.y).distance_squared_to(center / STEP) < Vector2(b.x, b.y).distance_squared_to(center / STEP))
	var count := mini(flares.size(), MAX_FLARES)
	var near: Array[Vector4] = flares.slice(0, count)
	while near.size() < MAX_FLARES:
		near.append(Vector4.ZERO)
	heat_haze.material().set_shader_parameter("flares", near)
	heat_haze.material().set_shader_parameter("flare_count", count)
	var lit: Array[Vector4] = near.slice(0, count)
	lit.append(Vector4(data.vent.x / STEP, data.vent.y / STEP, (data.vent_radius + 60.0) / STEP,
		0.7 + 0.2 * sin(time * 1.3)))
	var lit_count := lit.size()
	while lit.size() < 16:
		lit.append(Vector4.ZERO)
	glow.backdrop_material().set_shader_parameter("time", time)
	glow.backdrop_material().set_shader_parameter("strength", GLOW_STRENGTH + 0.16 * unrest)
	glow.backdrop_material().set_shader_parameter("flares", lit)
	glow.backdrop_material().set_shader_parameter("flare_count", lit_count)


func _physics_process(delta: float) -> void:
	if data == null:
		return
	var next := clock + delta
	_hold_on_summit()
	_carry(next)
	clock = next
	data.now = clock
	_float_riders()
	_sinking(delta)
	_geysers()
	splashes.step(clock, player.global_position)
	data.fresh_lava = splashes.rim_hazards(clock)
	_splash_warnings()
	_enemies(delta)
	_tend_keeper()
	_fresh_lava(delta)
	if guard.is_down():
		return
	if player.is_airborne():
		guard.update(delta, true, false)
		return
	var point := player.global_position
	var over_lava := data.lava_depth_at(point, clock) > 0.0
	if over_lava and Engine.get_physics_frames() % 3 == 0:
		# Sparks hiss under the player: a step too far.
		embers.burst(point, 1, 0.35)
	# The safe spot is kept here, not by the guard: on a floe it drifts with it.
	if guard.update(delta, not over_lava, false):
		_burn()
	elif over_lava:
		return
	elif _is_safe(point):
		_safe_floe = null
		guard.safe_position = point
	elif _riding != null and _is_safe_on(_riding, point):
		_safe_floe = _riding
		guard.safe_position = point - _riding.position_at(clock)


## The summit's edge is a wall for the player (on foot and in the air): pulled back in
## along the radius, the push outward is dropped, the run along the edge kept.
func _hold_on_summit() -> void:
	var summit := data.summit
	var offset := player.global_position - summit.center
	var limit := summit.radius_at(offset.angle()) - EDGE_INSET
	if offset.length() <= limit:
		return
	var out := offset.normalized()
	player.global_position = summit.center + out * limit
	var outward := player.velocity.dot(out)
	if outward > 0.0:
		player.velocity -= out * outward


## Floes carry whoever stands on them from `clock` to `next`.
func _carry(next: float) -> void:
	_riding = null
	if not player.is_falling() and not player.is_airborne() and not guard.falling:
		_riding = data.carrier_at(player.global_position, clock)
		if _riding != null:
			player.global_position += _riding.position_at(next) - _riding.position_at(clock)
	for enemy in NelvarEnemy.on_ground(get_tree()):
		var carrier := data.carrier_at(enemy.global_position, clock, 0.0)
		if carrier != null:
			enemy.global_position += carrier.position_at(next) - carrier.position_at(clock)


## `node` stands at `at` (global) on `floe` while it rests at its place, and floats with it;
## nothing to do on the rim (`floe` null).
func _ride(node: Node2D, floe: NelvarCraterData.Isle, at: Vector2) -> void:
	if floe != null:
		_riders.append([node, floe, at])


## What stands on the floes goes where they are at `clock`, on whole art pixels as the floes
## are drawn (NelvarCraterIsland.sync): it keeps its place on the crust's pattern.
func _float_riders() -> void:
	for rider: Array in _riders:
		var node: Node2D = rider[0]
		if not is_instance_valid(node):
			continue
		var floe: NelvarCraterData.Isle = rider[1]
		node.global_position = rider[2] + (floe.position_at(clock) / STEP).round() * STEP - floe.center


## Firm ground: the rim, away from the lava, the edge, the geysers and any splash.
func _is_safe(point: Vector2) -> bool:
	var spare := NelvarPlayer.BODY_RADIUS + SAFE_MARGIN
	if data.rim_depth(point) < spare or data.lava_depth(point) > -spare:
		return false
	if data.geyser_at(point, spare + 10.0) != null:
		return false
	return not splashes.active_near(point, clock, spare) and splashes.fresh_at(point, clock) == null


## Firm ground on a floe: one that never sinks, well in from its edge, out of any splash.
func _is_safe_on(floe: NelvarCraterData.Isle, point: Vector2) -> bool:
	var spare := NelvarPlayer.BODY_RADIUS + SAFE_MARGIN
	if floe.sinks() or floe.depth_at(point, clock) < spare:
		return false
	return not splashes.active_near(point, clock, spare) and splashes.fresh_at(point, clock) == null


## Where a fall brings the player back.
func _safe_spot() -> Vector2:
	if _safe_floe != null:
		return _safe_floe.position_at(clock) + guard.safe_position
	return guard.safe_position


## Lava licks at the edges of the floes going down and warning (near the view only).
func _sinking(delta: float) -> void:
	var around := player.global_position
	for floe in data.floes:
		if not floe.sinks() or floe.center.distance_squared_to(around) > 1400.0 * 1400.0:
			continue
		var sink := floe.sink_at(clock)
		if (sink > 0.0 and sink < 1.0) or floe.warn_at(clock) > 0.3:
			if randf() < delta * 6.0:
				var angle := randf() * TAU
				var edge := floe.position_at(clock) + Vector2.from_angle(angle) \
					* maxf(0.0, floe.radius_at(angle) - sink * floe.sink_depth())
				embers.flame(edge, 1, 4.0)


## Geysers: the warning, the eruption, and the throw of whoever stands in the mouth.
func _geysers() -> void:
	for i in data.geysers.size():
		var geyser := data.geysers[i]
		var stage := geyser.stage_at(clock)
		if stage == 1 and randf() < 0.3:
			embers.burst(geyser.position, 1, 0.5)
		if stage == 2 and _geyser_stage[i] != 2:
			eruptions += 1
			_geyser_thrown[i].clear()
			geysers.erupt(i)
			smoke.puff(geyser.position + Vector2(0.0, -40.0), 7)
			embers.burst(geyser.position, 14, 1.6)
			embers.flame(geyser.position, 6, geyser.radius * 0.6)
		if stage == 2:
			var reach := geyser.radius + NelvarPlayer.BODY_RADIUS
			if not player.is_airborne() and not player.is_falling() and not guard.falling \
					and player.global_position.distance_to(geyser.position) < reach:
				# The damage first: in the air nothing hurts.
				player.take_damage(GEYSER_DAMAGE, geyser.position)
				player.launch(player.velocity * LAUNCH_BOOST, LAUNCH_HEIGHT, LAUNCH_TIME)
			for enemy in NelvarEnemy.on_ground(get_tree()):
				if _geyser_thrown[i].has(enemy):
					continue
				if enemy.global_position.distance_to(geyser.position) < geyser.radius + 22.0:
					_geyser_thrown[i][enemy] = true
					enemy.take_damage(GEYSER_ENEMY_DAMAGE)
					var away := geyser.position.direction_to(enemy.global_position)
					if away == Vector2.ZERO:
						away = Vector2.from_angle(randf() * TAU)
					enemy.apply_knockback(away * 320.0)
		_geyser_stage[i] = stage


## A splash comes over: whoever is in its tongue is hurt and thrown back from the lake.
func _on_splash(splash: NelvarLavaSplashes.Splash) -> void:
	_update_status()
	var origin := splash.world_origin(clock)
	if splash.round or splash.crack:
		_on_blot(splash)
		return
	for i in 10:
		embers.burst(splash.random_point(clock, 0.8), 2, 1.1)
	embers.flame(splash.center_at(clock), 8, splash.width * 0.3)
	if not player.is_airborne() and not player.is_falling() and splash.covers(player.global_position, clock):
		player.take_damage(SPLASH_DAMAGE, origin)
		player.velocity += splash.direction * SPLASH_PUSH
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if splash.covers(enemy.global_position, clock, 10.0):
			enemy.take_damage(SPLASH_DAMAGE)
			enemy.apply_knockback(splash.direction * SPLASH_PUSH * 0.6)


## A hopper's blot breaks open: a lighter blow, no push; the hopper that made it is spared.
## A Fire Shark's spit hits harder (its own damage). A Fire Giant's crack hurts enemies as
## much as the player.
func _on_blot(splash: NelvarLavaSplashes.Splash) -> void:
	var center := splash.center_at(clock)
	for i in 5:
		embers.burst(splash.random_point(clock, 0.8), 2, 0.9)
	embers.flame(center, 4, splash.radius * 0.5)
	if not player.is_airborne() and not player.is_falling() and splash.covers(player.global_position, clock):
		player.take_damage(splash.damage if splash.damage >= 0.0 else BLOT_DAMAGE, center)
	var enemy_damage := splash.damage if splash.crack and splash.damage >= 0.0 else BLOT_DAMAGE
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if enemy != splash.hopper and splash.covers(enemy.global_position, clock, 10.0):
			enemy.take_damage(minf(enemy_damage, enemy.max_health * BLOT_ENEMY_SHARE))


## Where lava is about to come over, sparks rise from the rock and the lava bubbles up.
func _splash_warnings() -> void:
	for splash in splashes.splashes:
		var stage := splash.stage_at(clock)
		if stage == NelvarLavaSplashes.Stage.WARN and randf() < 0.35:
			embers.burst(splash.random_point(clock, 0.9), 1, 0.6)
		elif stage == NelvarLavaSplashes.Stage.FRESH and randf() < 0.2:
			embers.flame(splash.random_point(clock, 0.75), 1, 4.0)


## Fresh lava burns now and then and slows whoever wades through it.
func _fresh_lava(delta: float) -> void:
	var fresh: NelvarLavaSplashes.Splash = null
	if not player.is_airborne() and not player.is_falling() and not guard.falling:
		fresh = splashes.fresh_at(player.global_position, clock)
	if fresh != null:
		player.slow_down(FRESH_SLOW)
	if fresh == null:
		_fresh_timer = 0.0
		return
	_fresh_timer -= delta
	if _fresh_timer <= 0.0:
		_fresh_timer = FRESH_INTERVAL
		player.take_damage(FRESH_DAMAGE, fresh.world_origin(clock))
		embers.flame(player.global_position, 2, 8.0)


## Hoppers in the lava burn up (floes hold them); off the edge they are gone. The Fire Giant
## neither burns nor drowns (its fall() decides; no sparks for it every frame).
func _enemies(_delta: float) -> void:
	for enemy in NelvarEnemy.on_ground(get_tree()):
		var point := enemy.global_position
		var under := data.fall_at(point)
		if enemy is NelvarFireGiant:
			if under != NelvarCraterData.Fall.NONE:
				enemy.fall()
			continue
		if under == NelvarCraterData.Fall.EDGE:
			smoke.puff(point, 3)
			enemy.fall()
		elif under == NelvarCraterData.Fall.LAVA:
			embers.burst(point, 18, 1.0)
			embers.flame(point, 4, 10.0)
			enemy.fall()


## Into the lava: the player sinks in a flash of sparks and comes back on safe ground,
## burnt.
func _burn() -> void:
	embers.burst(player.global_position, 24, 1.2)
	embers.flame(player.global_position, 6, 12.0)
	guard.fall(LAVA_TINT, LAVA_DAMAGE)
	_update_status()


## F3: the colliders (the outlines show on their own).
func _set_debug(shown: bool) -> bool:
	for node in thing_nodes:
		if node.thing.solid:
			node.show_collision = shown
			node.queue_redraw()
	return true
