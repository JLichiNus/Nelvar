class_name NelvarThicketMain
extends NelvarLocation
## The giant forest (developer setting "Запускать игру на Земле"): the floor of a
## forest of giants, the player the size of a beetle. Trunks wider than the screen go up
## into the dark of the crowns; grass blades are taller than the player, an acorn is a
## boulder, a mushroom's cap a roof. The sun comes through the crowns in flecks and in rays
## over the clearings. The plants are alive and dangerous: puffballs burst into clouds of
## spores (and a few of them are Mushrooms that wake and shoot), acorns and branches fall
## from the oaks. The player's wind turns it all against the enemies.
##
## The ring of giants closes the floor in (a low bank of roots on the south side). The water
## is a fall, not a wall: lily pads hold, the leaves drifting round a pond carry whoever
## stands on them, the small ones sink under a standing player. A trunk, the fallen giant and
## a mushroom's cap thin out while the player is behind or under them.
##
## Loading paints everything on several cores (NelvarThicketArt); the floor, the crowns'
## shade and the light are drawn on the GPU (NelvarThicketLight). The game starts once the
## floor's maps, the puffballs' looks and the art near the start are painted; the trunks and the
## things stand and collide from the start, the rest of the art comes in nearest first while
## the game runs. The walls are NelvarThicketWalls.
##
## Now and then Тайник (GDD §3.9, «Цепочка дождевиков»): the chain of old puffballs before a
## giant (NelvarOldPuffballs), the sleeping bud at its foot (NelvarSleepingBud) that grows into
## a fly agaric; its cap throws the Wanderer up into the hollow (_enter_hollow()), into the
## room inside the trunk (NelvarHollowRoom, far below the floor): the Источник (NelvarDewDrop)
## and two Линьки. The hole in its far wall lets them out onto the cap and off it
## (_leave_hollow()).

const STEP := NelvarEarthData.PIXEL
## The water: the player holds for a moment, then goes in.
const WATER_TIME := NelvarThicketData.COYOTE_TIME
const WATER_DAMAGE := 10.0
const WATER_TINT := Color(0.12, 0.34, 0.24, 0.0)
const FALL_TIME := 0.6
const HINT_WATER := "Вода не держит. Иди по кувшинкам и листьям, разбегись (Ctrl) или взлети (Shift)"
const HINT_SINK := "Маленький лист тонет под весом. Не стой на нём"
const HINT_WEB := "Липкая сеть. Волна её рвёт"
const SPIDER_SCENE := preload("res://enemies/spider/spider.tscn")
const RHINO_SCENE := preload("res://enemies/rhino_beetle/rhino_beetle.tscn")
const MUSHROOM_SCENE := preload("res://enemies/mushroom/mushroom.tscn")
## The boss bar's colours on the earth maps (not the Void's).
const BOSS_HUD_STYLE := preload("res://locations/earth/common/boss_hud_style.tres")
## The meter stopped at the cap while the Rhino Beetle lives.
const HINT_CAP := "Чаща держится за своего хозяина"
## An ant of a trail squashed underfoot: the enemy ants rage this long (NelvarAnt.enrage_all()),
## and a column of them comes for the player at most once in this long.
const ANT_RAGE_TIME := 15.0
const ANT_RAGE_COLUMN_GAP := 20.0
const ANT_SCENE := preload("res://enemies/ants/ant.tscn")
const WHISTLER_SCENE := preload("res://enemies/whistler/whistler.tscn")
const ANT_HURT := preload("res://assets/audio/sfx/ant_hurt.tres")
const WHISTLER_HURT := preload("res://assets/audio/sfx/whistler_hurt.tres")
## A spider sits this far out from the bark of its giant.
const PERCH_OUT := 16.0
const DEW_SPLASH := Color(0.74, 0.9, 0.96)
## The console's Линька (put_shed()) clings to a giant's bark at most this far away.
const SHED_REACH := 400.0
## Тайник: the hint; standing on the agaric's cap this long throws the Wanderer up into the
## hollow; how long the throw, the fade into the room or out of it, the fall back on the cap
## and the hop off it take, and how high the hop goes.
const HINT_CACHE := "Где-то в стволе капает вода"
const CACHE_CHIME := preload("res://assets/audio/sfx/cache_chime_earth.wav")
const CAP_HOLD := 0.5
const HOLLOW_RISE := 0.6
const HOLLOW_FADE := 0.3
const HOLLOW_FALL := 0.45
const HOLLOW_HOP := 0.5
const HOP_HEIGHT := 70.0
const VEIL_DARK := Color(0.0, 0.0, 0.0, 0.0)
const VEIL_LIGHT := Color(0.96, 0.98, 0.88, 0.0)

@export var config: NelvarThicketConfig = preload("res://locations/earth/thicket/thicket_config.tres")

var data: NelvarThicketData
var walls: NelvarThicketWalls
var art: NelvarThicketArt
var light: NelvarThicketLight
## The art's nodes (NelvarThicketArt).
var thing_nodes: Array[NelvarThicketThing]:
	get: return art.thing_nodes
var trunk_nodes: Array[NelvarGiantTrunk]:
	get: return art.trunk_nodes
var fallen_pieces: Array[NelvarGiantTrunk.Piece]:
	get: return art.fallen_pieces
## The spiders the map put in the crowns (freed when killed) and their webs.
var spiders: Array[NelvarSpider] = []
var web_nodes: Array[NelvarSpiderWeb] = []
## A preview's spiders, out of the tree until _let_loose().
var _held_spiders: Array[NelvarSpider] = []
## The Mushrooms the map put among the puffballs (freed when killed); a preview's are out of
## the tree until _let_loose().
var mushrooms: Array[NelvarMushroom] = []
var _held_mushrooms: Array[NelvarMushroom] = []
## The map's mini-boss in its lair (null on a map where no lair fitted), and the lair's
## dug ground; a preview's beetle is out of the tree until _let_loose().
var beetle: NelvarRhinoBeetle
var lair_node: NelvarThicketLair
var _held_beetle := false
## Линька (GDD §3.6): its circle and the cicada's cast skin on the bark; null where none fitted.
var shed: NelvarShed
var shed_look: NelvarCicadaShell
## Тайник (null on a map without one): its hint, the Источник and the two Линьки in the room,
## the old puffballs, the bud (its gate), the room.
var cache: NelvarCache
var spring: NelvarSpring
var cache_sheds: Array[NelvarShed] = []
var old_puffballs: NelvarOldPuffballs
var bud: NelvarSleepingBud
var room: NelvarHollowRoom
## In the room; being carried into it or out of it.
var inside := false
var carried := false
## The clouds of spores the puffballs and the Mushrooms let out (beside `spores`).
var spore_clouds: NelvarSporeClouds
## Falls into the water.
var guard: NelvarFallGuard
## Falls into the water so far.
var plunges := 0

## A column of enraged ants may be called in (ANT_RAGE_COLUMN_GAP).
var _rage_column_ready := true
var _riding: NelvarThicketData.Raft
var _hinted := {}
## How long the Wanderer has stood on the agaric's cap.
var _on_cap := 0.0
## The screen going dark (into the hollow) or light (out of it).
var _veil: ColorRect

@onready var ground: NelvarCloudSea = $Ground
@onready var world_layer: Node2D = $World
@onready var rafts: NelvarLeafRafts = $World/Rafts
@onready var actors: Node2D = $Actors
@onready var puffballs: NelvarPuffballs = $Puffballs
@onready var falling: NelvarFalling = $Falling
@onready var spores: NelvarSmoke = $Spores
@onready var leaves: NelvarLeaves = $Leaves
@onready var ants: NelvarAnts = $Ants
@onready var pollen_layer: Node2D = $Pollen
@onready var shade: NelvarCloudSea = $Shade
@onready var shine: NelvarCloudSea = $Shine


func _entry_point(_entry: StringName) -> Vector2:
	return data.spawn_position


## The generator, ahead of the map (NelvarLocation.prepare_scene()).
static func prepare(scene: PackedScene, run_seed: int) -> Variant:
	return NelvarThicketGenerator.new().generate(scene_value(scene, &"config"), run_seed)


func _build() -> void:
	var started := Time.get_ticks_msec()
	data = prepared if prepared != null else NelvarThicketGenerator.new().generate(config, world_seed)
	prepared = null
	if data == null:
		fail("Лес не сложился")
		return
	walls = NelvarThicketWalls.build(data, world_layer)
	await breathe()
	add_outlines(_draw_outlines)
	# The wind high up in the crowns; the grass and the flecks of sun move with it.
	sway = NelvarSway.new(Vector4(0.65, 0.0045, 0.0012, 1.5), Vector4(0.35, 0.011, -0.006, 2.4))
	var field: NelvarThicketField = await _paint_world()
	light = NelvarThicketLight.new(data, ground, shade, shine, pollen_layer)
	light.setup(field, art.glows)
	await breathe()
	guard = NelvarFallGuard.new(self, player, WATER_TIME, FALL_TIME)
	guard.safe_position = enter_player()
	falling.setup(data, player, actors, puffballs)
	await breathe()
	leaves.setup(data.world_seed, player)
	await breathe()
	ants.setup(data, player)
	ants.squashed.connect(_on_ant_squashed)
	await _spiders()
	await _mushrooms()
	_beetle()
	await breathe()
	_shed()
	await breathe()
	await _marks()
	await _nests()
	_cache()
	await breathe()
	_watch_cap()
	puffballs.burst.connect(_update_status.unbind(1))
	enemy_spawner.start(data)
	show_seed()
	_update_status()
	print("Nelvar giant forest seed: %d | giants: %d inside, %d in the ring | clearings: %d | trails: %d | ponds: %d (%d lily pads, %d rafts) | fallen giant: %s | puffballs: %d | mushrooms: %d | spiders: %d (%d webs) | beetle lair: %s | things: %d | %d ms" % [
		data.world_seed, data.inner_giants().size(), data.giants.size() - data.inner_giants().size(),
		data.clearings.size(), data.trails.size(), data.ponds.size(), data.lilies.size(),
		data.rafts.size(), "yes" if data.fallen != null else "no", data.puffballs.size(), data.mushrooms.size(), spiders.size() + _held_spiders.size(),
		web_nodes.size(), (str(data.beetle_lair.spots[0].round()) if data.beetle_lair != null else "none")
			+ " | shed: " + (str(data.shed.spot.round()) if data.shed != null else "none")
			+ " | marks: %d | nests: %d | cache: %s" % [data.marks.size(), data.nests.size(),
				str(data.cache.bud.round()) if data.cache != null else "none"], data.things.size(),
		Time.get_ticks_msec() - started])


func _update_status() -> void:
	status_label.text = "%d исполинов · %d полян · %d дождевиков · %d прудов · жёлудей: %d · падений: %d" % [
		data.inner_giants().size(), data.clearings.size(), data.puffballs.size(), data.ponds.size(),
		falling.acorns, plunges]


## The webs at the giants' feet and a spider in the crown of each such giant, sitting over
## the middle of its webs just out from the bark.
func _spiders() -> void:
	var by_giant := {}
	for web in data.webs:
		if not by_giant.has(web.giant):
			by_giant[web.giant] = []
		by_giant[web.giant].append(web)
	for id: int in by_giant:
		var giant := data.giants[id]
		var spider := SPIDER_SCENE.instantiate() as NelvarSpider
		var facing := Vector2.ZERO
		for web: NelvarThicketData.Web in by_giant[id]:
			var node := NelvarSpiderWeb.new()
			node.setup(web.roots, web.appearance_seed)
			node.stuck.connect(_on_web_stuck)
			actors.add_child(node)
			web_nodes.append(node)
			spider.webs.append(node)
			facing += Vector2.from_angle(web.angle)
		spider.perch = giant.center + facing.normalized() * (giant.radius + PERCH_OUT)
		spider.crown_cover = data
		spider.ground = data
		spider.position = actors.to_local(spider.perch)
		if visit.preview:
			_held_spiders.append(spider)
		else:
			actors.add_child(spider)
			spiders.append(spider)
		await breathe()


## The Mushrooms asleep among the puffballs (NelvarMushroom), with the map's spore clouds.
func _mushrooms() -> void:
	for spec in data.mushrooms:
		var mushroom := MUSHROOM_SCENE.instantiate() as NelvarMushroom
		mushroom.ground = data
		mushroom.spore_clouds = spore_clouds
		mushroom.appearance_seed = spec.appearance_seed
		mushroom.look_radius = spec.radius
		mushroom.position = actors.to_local(spec.center)
		if visit.preview:
			_held_mushrooms.append(mushroom)
		else:
			actors.add_child(mushroom)
			mushrooms.append(mushroom)
		await breathe()


## The Rhino Beetle at its lair's first spot, digging; the map's mini-boss.
func _beetle() -> void:
	var lair := data.beetle_lair
	if lair == null:
		return
	lair_node = NelvarThicketLair.new()
	lair_node.name = "Lair"
	lair_node.setup(lair)
	add_child(lair_node)
	beetle = RHINO_SCENE.instantiate() as NelvarRhinoBeetle
	beetle.falling = falling
	beetle.puffballs = puffballs
	beetle.ground = data
	beetle.lair_spots = lair.spots
	beetle.lair_faces = lair.faces
	beetle.hud_style = BOSS_HUD_STYLE
	beetle.position = actors.to_local(lair.spots[0])
	set_mini_boss(beetle)
	if visit.preview:
		_held_beetle = true
	else:
		actors.add_child(beetle)


## Линька: the cicada's cast skin on the bark among the actors, its circle on the floor.
func _shed() -> void:
	var spec := data.shed
	if spec == null:
		return
	shed_look = NelvarCicadaShell.new()
	shed_look.name = "ShedSkin"
	shed_look.setup(spec.appearance_seed)
	shed_look.position = actors.to_local(spec.bark)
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


## A Линька from the console (/shed here): the skin on the bark of the giant nearest
## `near` (global) whose south foot is within SHED_REACH, its circle below it; null when
## no giant is that near (the skin clings to a trunk).
func put_shed(near: Vector2) -> NelvarShed:
	var bark := Vector2.INF
	var south := NelvarThicketHazardStage.LAIR_SOUTH
	for giant in data.giants:
		var angle := clampf(rad_to_deg((near - giant.center).angle()), south.x + 5.0, south.y - 5.0)
		var at := NelvarThicketHazardStage.shed_bark(giant, deg_to_rad(angle))
		if at.distance_to(near) < minf(SHED_REACH, bark.distance_to(near)):
			bark = at
	if not bark.is_finite():
		return null
	var look := NelvarCicadaShell.new()
	look.name = "ConsoleShedSkin"
	look.setup(randi())
	actors.add_child(look)
	look.global_position = bark
	return NelvarShed.put(self, look, bark + Vector2.DOWN * config.shed_out, config.shed_radius)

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


## Гнёзда: each nest among the actors at its spot, its look the hill or the bubbles (drawn
## up the bark from where they cling), its kind the spawner's own.
func _nests() -> void:
	for spec in data.nests:
		var of_ants := spec.kind == NelvarThicketData.Nest.Kind.ANTS
		var offset := spec.bark - spec.spot if spec.bark.is_finite() else Vector2.ZERO
		put_nest(_spawner_kind(ANT_SCENE if of_ants else WHISTLER_SCENE), spec.spot, spec.appearance_seed, offset)
		await breathe()


## A nest of `kind` (the ants' or the Whistlers'; null for any other) at `at` among the
## actors, with its look `look_offset` from it (the bubbles up on the bark) and hit over the
## whole look; also the console's (/nest). Held while the map is a preview.
func put_nest(kind: NelvarEnemyKind, at: Vector2, appearance_seed: int, look_offset := Vector2.ZERO) -> NelvarNest:
	if kind == null or kind.scene != ANT_SCENE and kind.scene != WHISTLER_SCENE:
		return null
	var of_ants := kind.scene == ANT_SCENE
	var nest := NelvarNest.new()
	nest.name = "Nest%d" % nests.size()
	nest.kind = kind
	nest.radius = config.anthill_radius if of_ants else config.bubbles_radius
	nest.release = Vector2i(3, 5) if of_ants else Vector2i(2, 3)
	nest.hum_pitch = 0.9 if of_ants else 1.25
	nest.hurt_stream = ANT_HURT if of_ants else WHISTLER_HURT
	nest.spawner = enemy_spawner
	nest.held = visit.preview
	nest.position = actors.to_local(at)
	if of_ants:
		var hill := NelvarAnthill.new()
		hill.setup(appearance_seed)
		nest.look = hill
		nest.hit_rect = NelvarAnthill.drawn()
	else:
		var bubbles := NelvarBubbleNest.new()
		bubbles.setup(appearance_seed)
		nest.look = bubbles
		nest.hit_rect = NelvarBubbleNest.drawn()
	nest.look.position = look_offset
	nest.hit_rect.position += look_offset
	nest.add_child(nest.look)
	actors.add_child(nest)
	keep_nest(nest)
	return nest


## Тайник: the old puffballs among the actors (an acorn shakes them too), the bud at the giant's
## foot (its hollow glints cold), the room far below with the drop of dew and the two cicadas'
## skins on its far wall, the hint that the map has it, the veil for going in and out.
func _cache() -> void:
	var spec := data.cache
	if spec == null:
		return
	old_puffballs = NelvarOldPuffballs.new()
	old_puffballs.name = "OldPuffballs"
	add_child(old_puffballs)
	old_puffballs.setup(data, player, actors, spore_clouds, config.chain_reach + 5.0)
	old_puffballs.held = visit.preview
	puffballs.shaken.connect(old_puffballs.shake)
	bud = NelvarSleepingBud.new()
	bud.name = "Bud"
	bud.setup(spec, old_puffballs)
	bud.position = actors.to_local(spec.bud)
	bud.held = visit.preview
	actors.add_child(bud)
	old_puffballs.reached_bud.connect(bud.wake)
	for node in trunk_nodes:
		if node.giant.id == spec.giant:
			node.cold = true
	room = NelvarHollowRoom.new()
	room.setup(spec)
	room.visible = false
	add_child(room)
	var drop := NelvarDewDrop.new()
	drop.name = "Drop"
	drop.position = Vector2(0.0, 20.0)
	spring = NelvarSpring.new()
	spring.name = "Spring"
	spring.radius = NelvarThicketData.Cache.SPRING_RADIUS
	spring.squash = NelvarThicketData.Cache.SPRING_SQUASH
	spring.position = spec.spring
	spring.look = drop
	spring.held = visit.preview
	spring.add_child(drop)
	add_child(spring)
	for i in spec.sheds.size():
		var shed_spec := spec.sheds[i]
		var look := NelvarCicadaShell.new()
		look.name = "CacheSkin%d" % i
		look.setup(shed_spec.appearance_seed)
		look.position = actors.to_local(shed_spec.bark)
		actors.add_child(look)
		var made := NelvarShed.new()
		made.name = "CacheShed%d" % i
		made.radius = shed_spec.radius
		made.position = shed_spec.spot
		made.look = look
		made.map = self
		made.held = visit.preview
		add_child(made)
		cache_sheds.append(made)
	cache = NelvarCache.new()
	cache.name = "Cache"
	cache.map = self
	cache.text = HINT_CACHE
	cache.chime = CACHE_CHIME
	cache.contains = func(point: Vector2) -> bool: return spec.in_room(point)
	cache.where = spec.hollow
	cache.entrance = spec.bud
	cache.gate = bud
	cache.spring = spring
	cache.held = visit.preview
	add_child(cache)
	cache.taken()
	var layer := CanvasLayer.new()
	layer.name = "Veil"
	layer.layer = 4
	add_child(layer)
	_veil = ColorRect.new()
	_veil.color = VEIL_DARK
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_veil)


## Тайник each physics frame: the old puffballs; on the agaric's cap CAP_HOLD seconds the
## Wanderer is thrown into the hollow; in the room, at the hole in its far wall, they leave.
func _tend_cache(delta: float) -> void:
	old_puffballs.step(delta)
	if carried or visit.preview:
		return
	var point := player.global_position
	if inside:
		if point.distance_to(data.cache.exit()) < NelvarThicketData.Cache.EXIT_REACH and player.is_grabbable():
			_leave_hollow()
		return
	if bud.on_cap(point) and player.is_grabbable():
		_on_cap += delta
		if _on_cap >= CAP_HOLD:
			_on_cap = 0.0
			_enter_hollow()
	else:
		_on_cap = 0.0


## The cap squats and throws the Wanderer (held by it: NelvarPlayer.grab()) up the trunk to the
## hollow, the screen goes dark, and they are in the room.
func _enter_hollow() -> void:
	if not player.grab(bud):
		return
	carried = true
	var spec := data.cache
	var from := player.global_position
	var cap := spec.bud + Vector2(0.0, 2.0)
	# In front of the trunk's foot (sorted over it, not behind it).
	var foot := spec.bark + Vector2(0.0, 8.0)
	var rise := foot.y - spec.hollow.y
	bud.squat()
	var flight := _flight()
	flight.tween_method(func(t: float) -> void: player.carry_to(from.lerp(cap, t), 0.0), 0.0, 1.0, 0.12)
	flight.tween_method(func(t: float) -> void:
		player.carry_to(cap.lerp(foot, t), rise * (1.0 - pow(1.0 - t, 2.0))), 0.0, 1.0, HOLLOW_RISE)
	flight.tween_callback(func() -> void: _veil.color = VEIL_DARK)
	flight.tween_property(_veil, "color:a", 1.0, HOLLOW_FADE)
	flight.tween_callback(func() -> void:
		_go_inside(true)
		_set_down(spec.arrival()))
	flight.tween_property(_veil, "color:a", 0.0, 0.4)


## Into the hole in the far wall: the screen goes light, the Wanderer falls from the hollow
## onto the cap and hops off it onto the ground before the trunk, unhurt.
func _leave_hollow() -> void:
	if not player.grab(room):
		return
	carried = true
	var spec := data.cache
	var cap := spec.bud + Vector2(0.0, 2.0)
	var foot := spec.bark + Vector2(0.0, 8.0)
	var rise := foot.y - spec.hollow.y
	_veil.color = VEIL_LIGHT
	var flight := _flight()
	flight.tween_property(_veil, "color:a", 1.0, HOLLOW_FADE)
	flight.tween_callback(func() -> void:
		_go_inside(false)
		player.carry_to(foot, rise))
	flight.tween_property(_veil, "color:a", 0.0, 0.25)
	flight.tween_method(func(t: float) -> void: player.carry_to(foot.lerp(cap, t), rise * (1.0 - t * t)),
		0.0, 1.0, HOLLOW_FALL)
	flight.tween_callback(bud.squat)
	flight.tween_method(func(t: float) -> void:
		player.carry_to(cap.lerp(spec.landing, t), HOP_HEIGHT * sin(PI * t)), 0.0, 1.0, HOLLOW_HOP)
	flight.tween_callback(_set_down.bind(spec.landing))


## In the room (`on`) or back on the floor: the room shown, the crowns' shade and light, the
## leaves and the pollen hidden there, and no enemy comes while the Wanderer is in.
func _go_inside(on: bool) -> void:
	inside = on
	_on_cap = 0.0
	room.visible = on
	shade.visible = not on
	shine.visible = not on
	leaves.visible = not on
	pollen_layer.visible = not on
	if enemy_spawner != null:
		enemy_spawner.set_process(not on)


## Set down at `to` softly, no harm; it is where a fall brings them back now.
func _set_down(to: Vector2) -> void:
	player.carry_to(to, 0.0)
	player.release(0.01, 0.0)
	guard.safe_position = to
	carried = false


## The map's own tween, on the physics frames (the player is moved there): if the map is left
## meanwhile, it goes with it.
func _flight() -> Tween:
	return create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)


## A Источник from the console (/cache here): a drop of dew just below `near`.
func put_spring(near: Vector2) -> NelvarSpring:
	var drop := NelvarDewDrop.new()
	drop.name = "ConsoleDrop"
	drop.position = Vector2(0.0, 20.0)
	var made := NelvarSpring.put(self, drop, near + Vector2.DOWN * 96.0, NelvarThicketData.Cache.SPRING_RADIUS)
	made.squash = NelvarThicketData.Cache.SPRING_SQUASH
	return made


func _spawner_kind(scene: PackedScene) -> NelvarEnemyKind:
	if enemy_spawner != null:
		for kind in enemy_spawner.enemy_kinds:
			if kind.scene == scene:
				return kind
	return null


## An ant of a trail squashed: the forest takes revenge. Every enemy ant rages and a column
## of enraged ants comes. The Rhino Beetle does not care.
func _on_ant_squashed(_at: Vector2) -> void:
	if visit.preview:
		return
	if _rage_column_ready and enemy_spawner != null:
		for kind in enemy_spawner.enemy_kinds:
			if kind.scene == ANT_SCENE:
				_rage_column_ready = false
				enemy_spawner.spawn_group(kind)
				get_tree().create_timer(ANT_RAGE_COLUMN_GAP, false).timeout.connect(func() -> void: _rage_column_ready = true)
				break
	NelvarAnt.enrage_all(ANT_RAGE_TIME)


## The meter stops at the cap: the map says why (once).
func _watch_cap() -> void:
	if rejection != null and has_mini_boss and not rejection.capped.is_connected(_on_capped):
		rejection.capped.connect(_on_capped)


func _on_capped() -> void:
	if not _hinted.has(HINT_CAP):
		_hinted[HINT_CAP] = true
		say(HINT_CAP)


func _let_loose() -> void:
	for spider in _held_spiders:
		actors.add_child(spider)
		spiders.append(spider)
	_held_spiders.clear()
	for mushroom in _held_mushrooms:
		actors.add_child(mushroom)
		mushrooms.append(mushroom)
	_held_mushrooms.clear()
	if _held_beetle:
		_held_beetle = false
		actors.add_child(beetle)
	if shed != null:
		shed.release()
	for mark in marks:
		mark.release()
	for nest in nests:
		nest.release_preview()
	if cache != null:
		cache.release()
		spring.release()
		for made in cache_sheds:
			made.release()
		old_puffballs.release()
		bud.release()
	_watch_cap()


## A preview dropped before it was played: its spiders, Mushrooms and beetle were never in
## the tree.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for spider in _held_spiders:
			spider.free()
		for mushroom in _held_mushrooms:
			mushroom.free()
		if _held_beetle and is_instance_valid(beetle):
			beetle.free()


func _on_web_stuck() -> void:
	if not _hinted.has(HINT_WEB):
		_hinted[HINT_WEB] = true
		say(HINT_WEB)


## F3: the ring's edge and the trunks' circles, the clearings and the trails, the oaks'
## reach, the puffballs (their own), the spore clouds, the rafts now, the webs (their
## outline and the spider's alarm round it), the spiders' perches and leashes, the
## Mushrooms (the body, where it wakes, its cloud's reach and its volley's range), the
## tunnel's walls.
func _draw_outlines(on: NelvarDebugOutlines) -> void:
	on.draw_loop(data.boundary, NelvarObstacle.DEBUG_COLOR, 3.0)
	for giant in data.giants:
		on.draw_arc(giant.center, giant.radius, 0.0, TAU, 64, NelvarObstacle.DEBUG_COLOR, 3.0)
		if giant.species == NelvarThicketData.Wood.OAK and not giant.ring:
			on.draw_arc(giant.center, giant.crown, 0.0, TAU, 96, Color(0.8, 0.6, 0.2, 0.6), 2.0)
	for clearing in data.clearings:
		on.draw_arc(clearing.center, clearing.radius, 0.0, TAU, 64, Color.GOLD, 2.0)
	for trail in data.trails:
		on.draw_polyline(trail.points, Color(1.0, 0.9, 0.6, 0.6), trail.half_width * 2.0)
	for cloud in spore_clouds.clouds:
		on.draw_arc(cloud.center, cloud.size(), 0.0, TAU, 32, Color.YELLOW_GREEN, 2.0)
	for p in data.pond_polygons:
		on.draw_loop(p, Color.DODGER_BLUE, 2.0)
	for lily in data.lilies:
		on.draw_arc(lily.center, lily.radius, 0.0, TAU, 32, Color.GREEN, 2.0)
	for node in web_nodes:
		var outline := node.polygon.duplicate()
		for i in outline.size():
			outline[i] += node.global_position
		on.draw_loop(outline, Color.WHITE if node.holds() else Color(1.0, 1.0, 1.0, 0.4), 2.0)
		for alarm in Geometry2D.offset_polygon(outline, node.alert_reach):
			on.draw_loop(alarm, Color(1.0, 0.4, 0.3, 0.5), 1.0)
	for spider in spiders:
		if is_instance_valid(spider) and not spider.is_dead():
			on.draw_arc(spider.perch, 10.0, 0.0, TAU, 16, Color.ORANGE_RED, 3.0)
			on.draw_arc(spider.perch, spider.leash, 0.0, TAU, 64, Color(1.0, 0.5, 0.2, 0.5), 1.0)
	for mushroom in mushrooms:
		if is_instance_valid(mushroom) and not mushroom.is_dead():
			var at := mushroom.global_position
			on.draw_arc(at, mushroom.body_radius, 0.0, TAU, 24, Color.ORANGE_RED, 3.0)
			on.draw_arc(at, mushroom.wake_radius, 0.0, TAU, 64, Color(1.0, 0.8, 0.3, 0.5), 1.0)
			on.draw_arc(at, mushroom.puff_reach, 0.0, TAU, 48, Color(0.8, 0.9, 0.3, 0.6), 1.0)
			on.draw_arc(at, mushroom.volley_range.y, 0.0, TAU, 96, Color(0.9, 0.7, 0.4, 0.35), 1.0)
	if shed != null:
		on.draw_arc(shed.global_position, shed.radius, 0.0, TAU, 32, Color.WHEAT, 2.0)
		on.draw_line(data.shed.bark, shed.global_position, Color.WHEAT, 1.0)
	for mark in marks:
		on.draw_arc(mark.global_position, mark.radius, 0.0, TAU, 32, mark.color(), 2.0)
		on.draw_arc(mark.global_position, mark.zone, 0.0, TAU, 96, Color(mark.color(), 0.5), 1.0)
	if data.cache != null:
		var spec := data.cache
		var reach := old_puffballs.reach
		on.draw_arc(spec.bud, reach, 0.0, TAU, 64, Color(1.0, 0.4, 0.3, 0.6), 1.0)
		on.draw_line(spec.bark, spec.hollow, Color.LIGHT_CYAN, 1.0)
		on.draw_arc(spec.landing, 16.0, 0.0, TAU, 16, Color.LIGHT_CYAN, 2.0)
		var previous := spec.bud
		for puff in spec.puffs:
			if not puff.spur:
				on.draw_line(previous, puff.place, Color(1.0, 1.0, 1.0, 0.5), 1.0)
				previous = puff.place
			on.draw_arc(puff.place, puff.radius, 0.0, TAU, 24, Color.ORANGE if puff.fuse else Color.WHITE, 1.0)
			if puff.loose:
				on.draw_line(puff.start, puff.place, Color(0.6, 0.9, 1.0, 0.6), 1.0)
		for i in old_puffballs.chain_now():
			on.draw_arc(old_puffballs.balls[i].global_position, 10.0, 0.0, TAU, 12, Color.YELLOW, 3.0)
		on.draw_arc(spec.exit(), NelvarThicketData.Cache.EXIT_REACH, 0.0, TAU, 32, Color.LIGHT_CYAN, 2.0)
	for nest in nests:
		var tint := Color.SADDLE_BROWN if not nest.broken else Color(0.5, 0.4, 0.3, 0.5)
		on.draw_arc(nest.global_position, nest.radius, 0.0, TAU, 32, tint, 2.0)
		if not nest.broken and enemy_spawner != null:
			on.draw_arc(nest.global_position, enemy_spawner.nest_reach, 0.0, TAU, 128, Color(tint, 0.35), 1.0)
	walls.draw_outlines(on)


## The art painted on several cores (NelvarThicketArt): waits for the floor's maps, the
## puffballs' and rafts' looks and everything near the start; the puffballs and the rafts
## get their looks. Returns the floor's maps.
func _paint_world() -> NelvarThicketField:
	art = NelvarThicketArt.new(data, player, actors, sway)
	var field: NelvarThicketField = await art.paint(self)
	await breathe()
	spores.palette = NelvarSporeClouds.SPORES
	spores.plume_palette = NelvarSporeClouds.JET
	spores.setup(data, PackedVector2Array(), PackedVector2Array())
	spore_clouds = NelvarSporeClouds.new()
	spore_clouds.name = "SporeClouds"
	spore_clouds.player = player
	spore_clouds.setup(spores, data.world_seed)
	add_child(spore_clouds)
	await breathe()
	puffballs.setup(data, art.puff_arts, player, actors, spore_clouds)
	rafts.setup(data, art.raft_arts)
	return field


## Waits until all the art is painted and laid in (the tests).
func finish_painting() -> void:
	if art != null:
		art.finish()


func is_painting() -> bool:
	return art != null and art.busy()


## Leaving while still painting: the painters drop what is left, then the scene can go.
func _exit_tree() -> void:
	if relocating:
		return
	if art != null:
		art.stop()


# --- Every frame --------------------------------------------------------------------

func _process(delta: float) -> void:
	if data == null:
		return
	art.lay_in()
	time += delta
	var view := view_rect(200.0)
	sway.update(time, view)
	rafts.sync(clock)
	art.fade(player.global_position, delta)
	var gusts := NelvarWind.gusts_in(self)
	spores.gusts = gusts
	_pop_dew(gusts)
	light.update(time, view, player.global_position)


func _physics_process(delta: float) -> void:
	if data == null:
		return
	var next := clock + delta
	_carry(next)
	clock = next
	data.now = clock
	rafts.step(delta, _riding)
	puffballs.step(delta)
	falling.step(clock, delta)
	_enemies()
	if data.cache != null:
		_tend_cache(delta)
		if carried:
			return
	if guard.is_down():
		return
	if player.is_airborne():
		# The flight passes over the water.
		guard.update(delta, true, false)
		return
	var point := player.global_position
	var on_ground := not data.water_at(point, clock)
	if guard.update(delta, on_ground, on_ground and _riding == null and data.is_safe_spot(point), WATER_TIME):
		_plunge()


## Rafts carry whoever stands on them from `clock` to `next`.
func _carry(next: float) -> void:
	_riding = null
	if not player.is_falling() and not player.is_airborne() and not guard.falling:
		_riding = data.carrier_at(player.global_position, clock)
		if _riding != null:
			player.global_position += _riding.position_at(next) - _riding.position_at(clock)
			if _riding.small() and not _hinted.has(HINT_SINK) and _riding.sink > 0.2:
				_hinted[HINT_SINK] = true
				say(HINT_SINK)
	for enemy in NelvarEnemy.on_ground(get_tree()):
		var carrier := data.carrier_at(enemy.global_position, clock, 0.0)
		if carrier != null:
			enemy.global_position += carrier.position_at(next) - carrier.position_at(clock)


## The player goes into the water and comes back where they last stood safely, hurt; the
## first time says what to do.
func _plunge() -> void:
	plunges += 1
	NelvarPixelBurst.spawn(self, player.global_position, Color(0.6, 0.8, 0.74), 16)
	_update_status()
	guard.fall(WATER_TINT, WATER_DAMAGE, HINT_WATER)


## Hoppers blown into the water die.
func _enemies() -> void:
	for enemy in NelvarEnemy.on_ground(get_tree()):
		var point := enemy.global_position
		if data.fall_at(point) == NelvarThicketData.Fall.WATER:
			NelvarPixelBurst.spawn(self, point, Color(0.6, 0.8, 0.74), 12)
			enemy.fall()


## A drop of dew bursts at the player's touch, their shot or wave.
func _pop_dew(gusts: Array) -> void:
	var point := player.global_position
	for i in range(art.dews.size() - 1, -1, -1):
		var node := art.dews[i]
		var radius: float = node.thing.radius
		var spot := node.position + Vector2(0.0, -radius)
		var burst := not player.is_airborne() and point.distance_to(node.position) < radius + NelvarPlayer.BODY_RADIUS
		for gust: Array in gusts:
			if (gust[0] as Vector2).distance_to(spot) < float(gust[2]) * 0.6 + radius:
				burst = true
		if burst:
			art.dews.remove_at(i)
			art.thing_nodes.erase(node)
			NelvarPixelBurst.spawn(self, spot, DEW_SPLASH, 8)
			node.queue_free()


## F3: the colliders (the outlines show on their own).
func _set_debug(shown: bool) -> bool:
	art.set_debug(shown)
	puffballs.set_debug(shown)
	rafts.set_debug(shown)
	if old_puffballs != null:
		old_puffballs.set_debug(shown)
	return true
