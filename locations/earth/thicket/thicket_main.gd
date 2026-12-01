class_name NelvarThicketMain
extends NelvarLocation
## The giant forest (developer setting "Запускать игру на Земле"): the floor of a
## forest of giants, the player the size of a beetle. Trunks wider than the screen go up
## into the dark of the crowns; grass blades are taller than the player, an acorn is a
## boulder, a mushroom's cap a roof. The sun comes through the crowns in flecks and in rays
## over the clearings. The plants are alive and dangerous: flytraps snap, puffballs burst
## into clouds of spores, acorns and branches fall from the oaks, resin pools at the pines'
## feet, loose earth over the hollows under the roots gives way. The player's wind turns it
## all against the enemies.
##
## The ring of giants closes the floor in (a low bank of roots on the south side). Roots are
## walls near their trunk (layer 1), low further out (layer 6: the flight passes over), lift
## into arches here and there, dip under the trails. The water is a fall, not a wall: lily
## pads hold, the leaves drifting round a pond carry whoever stands on them, the small ones
## sink under a standing player. Loose earth holds a moving player, not a standing one: a
## stander cracks it in STAND_TIME, then it gives (BREAK_TIME) into a pit that stays. Resin
## halves the speed and grips. A trunk, the fallen giant and a mushroom's cap thin out while
## the player is behind or under them.
##
## Loading paints everything on several cores (NelvarThicketArt); the floor, the crowns'
## shade and the light are drawn on the GPU (NelvarThicketLight). The game starts once the
## floor's maps, the traps' looks and the art near the start are painted; the trunks and the
## things stand and collide from the start, the rest of the art comes in nearest first while
## the game runs. The walls are NelvarThicketWalls.

const STEP := NelvarEarthData.PIXEL
const Part = NelvarThicketData.Part
## The water: the player holds for a moment, then goes in.
const WATER_TIME := NelvarThicketData.COYOTE_TIME
const WATER_DAMAGE := 10.0
const WATER_TINT := Color(0.12, 0.34, 0.24, 0.0)
## Loose earth: standing this long within STILL_REACH cracks it, BREAK_TIME more opens a pit.
const STAND_TIME := 0.6
const BREAK_TIME := 0.5
const STILL_REACH := 30.0
const PIT_TIME := 0.09
const PIT_DAMAGE := 12.0
const EARTH_TINT := Color(0.32, 0.22, 0.14, 0.0)
const FALL_TIME := 0.6
## Resin: speed and grip; a hopper landing in it sticks for HOLD seconds.
const RESIN_SPEED := 0.5
const RESIN_GRIP := 2.0
const HOLD := 1.5
const HINT_LOOSE := "Рыхлая земля не держит, если стоять. Двигайся"
const HINT_WATER := "Вода не держит. Иди по кувшинкам и листьям, разбегись (Ctrl) или взлети (Shift)"
const HINT_SINK := "Маленький лист тонет под весом. Не стой на нём"
const DEW_SPLASH := Color(0.74, 0.9, 0.96)
const CRUMBLE := preload("res://assets/audio/sfx/earth_crumble.tres")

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
var root_pieces: Array[NelvarGiantTrunk.Piece]:
	get: return art.root_pieces
var fallen_pieces: Array[NelvarGiantTrunk.Piece]:
	get: return art.fallen_pieces
## Falls into the water and the pits.
var guard: NelvarFallGuard
## Falls so far: into the water, into the loose earth.
var plunges := 0
var pit_falls := 0

var _riding: NelvarThicketData.Raft
var _stand_anchor := Vector2.INF
var _stand_time := 0.0
## The crack spreading under a standing player: stage 0..1 (0: none).
var crack_stage := 0.0
var _held := {}
var _hinted := {}

@onready var ground: NelvarCloudSea = $Ground
@onready var world_layer: Node2D = $World
@onready var rafts: NelvarLeafRafts = $World/Rafts
@onready var actors: Node2D = $Actors
@onready var flytraps: NelvarFlytraps = $Flytraps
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
static func prepare(scene: PackedScene, world_seed: int) -> Variant:
	return NelvarThicketGenerator.new().generate(scene_value(scene, &"config"), world_seed)


func _build() -> void:
	var started := Time.get_ticks_msec()
	data = prepared if prepared != null else NelvarThicketGenerator.new().generate(config, world_seed)
	prepared = null
	if data == null:
		fail("Лес не сложился")
		return
	walls = NelvarThicketWalls.build(data, world_layer)
	add_outlines(_draw_outlines)
	# The wind high up in the crowns; the grass and the flecks of sun move with it.
	sway = NelvarSway.new(Vector4(0.65, 0.0045, 0.0012, 1.5), Vector4(0.35, 0.011, -0.006, 2.4))
	var field := _paint_world()
	light = NelvarThicketLight.new(data, ground, shade, shine, pollen_layer)
	light.setup(field, art.glows)
	guard = NelvarFallGuard.new(self, player, WATER_TIME, FALL_TIME)
	guard.safe_position = enter_player()
	falling.setup(data, player, actors, puffballs)
	leaves.setup(data.world_seed, player)
	ants.setup(data, player)
	flytraps.snapped.connect(_on_snap)
	puffballs.burst.connect(_update_status.unbind(1))
	enemy_spawner.start(data)
	show_seed()
	_update_status()
	print("Nelvar giant forest seed: %d | giants: %d inside, %d in the ring | roots: %d (%d arches) | clearings: %d | trails: %d | ponds: %d (%d lily pads, %d rafts) | fallen giant: %s | flytraps: %d | puffballs: %d | loose: %d | resin: %d | things: %d | %d ms" % [
		data.world_seed, data.inner_giants().size(), data.giants.size() - data.inner_giants().size(), data.roots.size(),
		data.arch_count(), data.clearings.size(), data.trails.size(), data.ponds.size(), data.lilies.size(),
		data.rafts.size(), "yes" if data.fallen != null else "no", data.flytraps.size(), data.puffballs.size(),
		data.loose.size(), data.resin.size(), data.things.size(), Time.get_ticks_msec() - started])


func _update_status() -> void:
	status_label.text = "%d исполинов · %d полян · %d мухоловок · %d дождевиков · %d прудов · жёлудей: %d · падений: %d" % [
		data.inner_giants().size(), data.clearings.size(), data.flytraps.size(), data.puffballs.size(), data.ponds.size(),
		falling.acorns, plunges + pit_falls]


## F3: the ring's edge and the trunks' circles, the roots coloured by part (wall, low, arch,
## under a trail), the clearings and the trails, the oaks' reach, resin, loose earth and the
## pits, the traps (their own), the spore clouds, the rafts now, the tunnel's walls.
func _draw_outlines(on: NelvarDebugOutlines) -> void:
	on.draw_loop(data.boundary, NelvarProp.DEBUG_COLOR, 3.0)
	for giant in data.giants:
		on.draw_arc(giant.center, giant.radius, 0.0, TAU, 64, NelvarProp.DEBUG_COLOR, 3.0)
		if giant.species == NelvarThicketData.Wood.OAK and not giant.ring:
			on.draw_arc(giant.center, giant.crown, 0.0, TAU, 96, Color(0.8, 0.6, 0.2, 0.6), 2.0)
	var part_colors: Array[Color] = [Color.RED, Color.ORANGE, Color.CYAN, Color.YELLOW]
	for root in data.roots:
		for i in root.points.size() - 1:
			on.draw_line(root.points[i], root.points[i + 1], part_colors[root.parts[i]], 4.0)
	for clearing in data.clearings:
		on.draw_arc(clearing.center, clearing.radius, 0.0, TAU, 64, Color.GOLD, 2.0)
	for trail in data.trails:
		on.draw_polyline(trail.points, Color(1.0, 0.9, 0.6, 0.6), trail.half_width * 2.0)
	for pool in data.resin:
		on.draw_arc(pool.center, pool.radius, 0.0, TAU, 32, Color.ORANGE, 2.0)
	for patch in data.loose:
		on.draw_loop(patch.polygon(48), Color.SADDLE_BROWN, 3.0)
	for pit in data.pits:
		on.draw_arc(pit.center, pit.radius, 0.0, TAU, 24, Color.BLACK, 3.0)
	for cloud in puffballs.clouds:
		on.draw_arc(cloud.center, cloud.size(), 0.0, TAU, 32, Color.YELLOW_GREEN, 2.0)
	for p in data.pond_polygons:
		on.draw_loop(p, Color.DODGER_BLUE, 2.0)
	for lily in data.lilies:
		on.draw_arc(lily.center, lily.radius, 0.0, TAU, 32, Color.GREEN, 2.0)
	walls.draw_outlines(on)


## The art painted on several cores (NelvarThicketArt): waits for the floor's maps, the
## traps', puffballs' and rafts' looks and everything near the start; the traps, the
## puffballs and the rafts get their looks. Returns the floor's maps.
func _paint_world() -> NelvarThicketField:
	art = NelvarThicketArt.new(data, player, actors, sway)
	var field := art.paint()
	flytraps.setup(data, art.trap_arts, player, actors)
	puffballs.setup(data, art.puff_arts, player, actors, spores)
	spores.palette = NelvarPuffballs.SPORES
	spores.plume_palette = NelvarPuffballs.JET
	spores.setup(data, PackedVector2Array(), PackedVector2Array())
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
	puffballs.gusts = gusts
	spores.gusts = gusts
	_pop_dew(gusts)
	var crack := Vector4(_stand_anchor.x, _stand_anchor.y, crack_stage, 60.0) if crack_stage > 0.0 else Vector4.ZERO
	light.update(time, view, player.global_position, crack)


func _physics_process(delta: float) -> void:
	if data == null:
		return
	var next := clock + delta
	_carry(next)
	clock = next
	data.now = clock
	rafts.step(delta, _riding)
	flytraps.step(delta)
	puffballs.step(delta)
	falling.step(clock, delta)
	_enemies()
	for pit in data.pits:
		pit.age += delta
	if guard.is_down():
		return
	if player.is_airborne():
		# The flight passes over the water, the resin and the loose earth.
		player.move_scale = 1.0
		player.traction = 1.0
		guard.update(delta, true, false)
		_stand_anchor = Vector2.INF
		crack_stage = 0.0
		return
	var point := player.global_position
	var in_resin := data.resin_at(point)
	player.move_scale = RESIN_SPEED if in_resin else 1.0
	player.traction = RESIN_GRIP if in_resin else 1.0
	var water := data.water_at(point, clock)
	var ground := not water and data.pit_at(point) == null
	if ground:
		_loose(point, delta)
	if guard.update(delta, ground, ground and _riding == null and data.is_safe_spot(point),
			WATER_TIME if water else PIT_TIME):
		if water:
			_plunge()
		else:
			_fall_in_pit()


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


## Loose earth: a stander cracks it, then it gives into a pit under them.
func _loose(point: Vector2, delta: float) -> void:
	if not data.is_loose(point):
		_stand_anchor = Vector2.INF
		crack_stage = 0.0
		return
	if not _stand_anchor.is_finite() or point.distance_to(_stand_anchor) > STILL_REACH:
		_stand_anchor = point
		_stand_time = 0.0
		crack_stage = 0.0
		return
	_stand_time += delta
	if _stand_time < STAND_TIME:
		return
	if crack_stage == 0.0:
		NelvarOneShotSound.play(self, CRUMBLE, _stand_anchor, -2.0)
	crack_stage = clampf((_stand_time - STAND_TIME) / BREAK_TIME, 0.01, 1.0)
	if Engine.get_physics_frames() % 4 == 0:
		_puff(_stand_anchor + Vector2(randf_range(-20.0, 20.0), randf_range(-8.0, 8.0)), Color(0.36, 0.26, 0.18), 2)
	if _stand_time >= STAND_TIME + BREAK_TIME:
		open_pit(point)
		crack_stage = 0.0
		_stand_anchor = Vector2.INF
		_fall_in_pit()


## A pit opens at the point (it stays till the end of the run).
func open_pit(point: Vector2) -> NelvarThicketData.Pit:
	if data.pits.size() >= NelvarThicketData.MAX_PITS:
		data.pits.remove_at(0)
	var pit := NelvarThicketData.Pit.new()
	pit.center = point
	data.pits.append(pit)
	_puff(point, Color(0.3, 0.22, 0.14), 16)
	return pit


func _fall_in_pit() -> void:
	pit_falls += 1
	_fall(EARTH_TINT, PIT_DAMAGE, HINT_LOOSE)


func _plunge() -> void:
	plunges += 1
	_puff(player.global_position, Color(0.6, 0.8, 0.74), 16)
	_fall(WATER_TINT, WATER_DAMAGE, HINT_WATER)


## The player goes down and comes back where they last stood safely, hurt; the first fall
## of a kind says what to do.
func _fall(tint: Color, damage: float, hint: String) -> void:
	_update_status()
	if await guard.fall(tint, damage, hint):
		_stand_anchor = Vector2.INF


## Hoppers blown into the water or a pit die; one in resin sticks for a moment.
func _enemies() -> void:
	var seen := {}
	for enemy in NelvarEnemy.on_ground(get_tree()):
		var point := enemy.global_position
		var under := data.fall_at(point)
		if under == NelvarThicketData.Fall.WATER:
			_puff(point, Color(0.6, 0.8, 0.74), 12)
			enemy.fall()
		elif under == NelvarThicketData.Fall.PIT:
			_puff(point, Color(0.3, 0.22, 0.14), 10)
			enemy.fall()
		elif data.resin_at(point):
			var id := enemy.get_instance_id()
			seen[id] = true
			if not _held.has(id):
				enemy.apply_hold(HOLD)
	_held = seen


## A drop of dew bursts at the player's touch, their shot or wave.
func _pop_dew(gusts: Array) -> void:
	var point := player.global_position
	for i in range(art.dews.size() - 1, -1, -1):
		var node := art.dews[i]
		var spot := node.position + Vector2(0.0, -node.thing.radius)
		var burst := not player.is_airborne() and point.distance_to(node.position) < node.thing.radius + NelvarPlayer.BODY_RADIUS
		for gust: Array in gusts:
			if (gust[0] as Vector2).distance_to(spot) < float(gust[2]) * 0.6 + node.thing.radius:
				burst = true
		if burst:
			art.dews.remove_at(i)
			art.thing_nodes.erase(node)
			_puff(spot, DEW_SPLASH, 8)
			node.queue_free()


func _on_snap(_trap: NelvarThicketData.Flytrap, _eaten: int, _hurt: bool) -> void:
	_update_status()


## Bits thrown up (earth, water, spores).
func _puff(point: Vector2, color: Color, count: int) -> void:
	var particles := CPUParticles2D.new()
	particles.one_shot = true
	particles.explosiveness = 0.9
	particles.amount = count
	particles.lifetime = 0.6
	particles.direction = Vector2.UP
	particles.spread = 70.0
	particles.initial_velocity_min = 50.0
	particles.initial_velocity_max = 140.0
	particles.gravity = Vector2(0.0, 320.0)
	particles.scale_amount_min = STEP
	particles.scale_amount_max = STEP
	particles.color = color
	particles.position = point
	particles.z_index = 20
	particles.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	particles.finished.connect(particles.queue_free)
	add_child(particles)
	particles.emitting = true


## F3: the colliders (the outlines show on their own).
func _set_debug(shown: bool) -> bool:
	art.set_debug(shown)
	flytraps.set_debug(shown)
	puffballs.set_debug(shown)
	rafts.set_debug(shown)
	return true
