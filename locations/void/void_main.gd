class_name NelvarVoidMain
extends NelvarLocation
## The Void (developer setting "Запускать игру в Пустоте"): the player wakes on
## debris of the four realities and makes their way to the monolith.
##
## There are no walls here. Ground is wherever debris is (NelvarVoidData.support_at);
## off the ground the player keeps going for a moment (NelvarVoidData.coyote_time()),
## longer is a fall: they sink into the Void and come back where they last stood
## firmly, a little worse for it. Flight carries them over anything, a stream of white
## light (NelvarVoidStream) over the gap it lies on. Threads of light (NelvarVoidThreads)
## mark the route, and a fall at a crossing that needs
## more than a step says what it takes.

const FALL_TIME := 0.75
const FALL_DAMAGE := 10.0
## A spot counts as firm footing this far from the edge of a still piece (the
## body radius plus a little: narrow logs count too).
const SAFE_CLEARANCE := 16.0
const OPENING_LINES: Array[String] = [
	"Здесь нет ни земли, ни неба.",
	"Только то, что от них осталось.",
]
const ARENA_LINES: Array[String] = [
	"Здесь тебя ждали.",
]
## The words under the Only One's name when it forms (and when the Wanderer takes its place).
const FORMED_SUBTITLE := "Пустота обрела форму"
const DISTANT_DEBRIS := 46
## A stream takes the player, and sets them down.
const RIDE_TAKE := preload("res://assets/audio/sfx/flight_lift.tres")
const RIDE_LAND := preload("res://assets/audio/sfx/flight_land.tres")
## The monolith must reach this far past the view to count as covering it: a shake moves the
## camera after the check.
const COVER_MARGIN := 24.0
## Said after a fall at a crossing that needs more than a step.
const HINT_LEAP := "Слишком далеко для шага. Разбегись: Ctrl на ходу."
const HINT_FLIGHT := "Так далеко не прыгнуть. Шагни на белые точки: они понесут."
const HINT_FERRY := "Обломок плывёт. Дождись, пока он подойдёт."
const HINT_RIDE := "Дождись, пока обломок доплывёт до следующего."
const HINT_FLICKER := "Осколок то есть, то нет. Ступай, пока он виден."

var data: NelvarVoidData
## The end of the run, once the Only One is defeated (NelvarVoidEnding); null before.
var ending: NelvarVoidEnding
var debris_nodes: Array[NelvarVoidDebris] = []
var monolith_node: NelvarVoidDebris
## The streams over the widest gaps; the one carrying the player now (null: none).
var streams: Array[NelvarVoidStream] = []
var riding: NelvarVoidStream

## Falls into the Void.
var guard: NelvarFallGuard
## Falls so far.
var falls: int:
	get:
		return guard.falls if guard != null else 0

var _time := 0.0
## The route piece the player last stood on; a fall is explained by its crossing.
var _last_route_index := 0
var _sky_material: ShaderMaterial
## Worker painting the monolith (it is big; the player is far from it at first);
## its result is picked up in _process once the task is done.
var _monolith_task := -1
var _monolith_result: NelvarDebrisPainter.Art
## The debris' art while it is painted (_paint_debris()): the route's, the far-off pieces'
## (planned first: [piece, place, depth] each).
var _route_arts: Array[NelvarDebrisPainter.Art] = []
var _distant_plan: Array = []
var _distant_arts: Array[NelvarDebrisPainter.Art] = []
var _painter := NelvarDebrisPainter.new()
var _queue: NelvarPaintQueue

@onready var sky: NelvarCloudSea = $Sky
@onready var distant: Parallax2D = $Distant
@onready var world_layer: Node2D = $World
@onready var actors: Node2D = $Actors
@onready var arena: NelvarVoidArena = $Actors/Arena
@onready var motes: NelvarWindParticles = $Motes
@onready var shade: ColorRect = $Shade/Vignette
## The Only One's bar and the titles of the fight.
@onready var boss_hud: NelvarBossHud = $BossHud


func _entry_point(_entry: StringName) -> Vector2:
	return data.spawn_position


## The generator, ahead of the map (NelvarLocation.prepare_scene()).
static func prepare(_scene: PackedScene, run_seed: int) -> Variant:
	return NelvarVoidGenerator.new().generate(run_seed)


func _build() -> void:
	# Nelvar's laws do not hold in the Void: no mutation ripens here (LORE §6, GDD §5.1).
	var director := player.get_node_or_null(^"Mutations") as NelvarMutationDirector
	if director != null:
		director.dormant = true
	data = prepared if prepared != null else NelvarVoidGenerator.new().generate(world_seed)
	prepared = null
	if data == null:
		fail("Пустота не сложилась")
		return
	var screen := NelvarVoidScreen.new()
	screen.name = "Screen"
	add_child(screen)
	_plan_distant()
	await _paint_debris()
	await _build_world()
	var threads := NelvarVoidThreads.new()
	threads.name = "Threads"
	streams = NelvarVoidStream.along_route(data)
	threads.setup(data, streams)
	world_layer.add_child(threads)
	await breathe()
	_build_distant()
	await breathe()
	_sky_material = sky.backdrop_material()
	sky.set_world_seed(world_seed)
	sky.view_updated.connect(_on_view_updated)
	motes.color = Color(0.66, 0.52, 1.0, 0.5)
	arena.setup(data, player, monolith_node, world_layer)
	arena.fight_started.connect(_on_fight_started)
	arena.fight_won.connect(_on_fight_won)
	guard = NelvarFallGuard.new(self, player, NelvarVoidData.COYOTE_TIME, FALL_TIME, 0.35)
	guard.safe_position = enter_player()
	_last_route_index = data.route.find(data.support_at(player.position, 0.0).id) \
		if data.support_at(player.position, 0.0) != null else 0
	show_seed()
	status_label.text = "%d обломков на пути · %d всего · %d разбегов · %d перелётов" % [
		data.route.size(), data.debris.size(), data.count_gaps(NelvarVoidData.Gap.LEAP),
		data.count_gaps(NelvarVoidData.Gap.FLIGHT)]
	print("Nelvar Void seed: %d | route: %d | debris: %d | leaps: %d | flights: %d | ferries: %d | flickers: %d" % [
		data.world_seed, data.route.size(), data.debris.size(), data.count_gaps(NelvarVoidData.Gap.LEAP),
		data.count_gaps(NelvarVoidData.Gap.FLIGHT), data.count_motion(NelvarVoidData.Motion.FERRY),
		data.count_motion(NelvarVoidData.Motion.FLICKER)])
	say_lines(OPENING_LINES, message_hold, 1.2)


## The route's debris and the far-off ones, all painted on several cores before the
## first frame (NelvarPaintQueue); the monolith after, on its own (it is big, and the player
## is far from it at first).
func _paint_debris() -> void:
	_route_arts.resize(data.debris.size())
	_distant_arts.resize(_distant_plan.size())
	_queue = paint_queue(_paint_job, _lay, "Void art")
	for i in data.debris.size():
		_queue.add(["route", i])
	for i in _distant_plan.size():
		_queue.add(["distant", i])
	_queue.start()
	await painted(_queue)


## Runs on the painters: pixels only.
func _paint_job(job: Array) -> Variant:
	var i: int = job[1]
	if job[0] == "route":
		return _painter.paint_images(data.debris[i])
	return _painter.paint_images(_distant_plan[i][0])


## On the main thread: the textures made, the art kept in its place.
func _lay(job: Array, result: Variant, _late: bool) -> void:
	var art: NelvarDebrisPainter.Art = result.bake()
	if job[0] == "route":
		_route_arts[job[1]] = art
	else:
		_distant_arts[job[1]] = art


func _build_world() -> void:
	monolith_node = NelvarVoidDebris.new()
	monolith_node.setup(data.monolith, NelvarDebrisPainter.cached_monolith())
	world_layer.add_child(monolith_node)
	if monolith_node.art == null:
		_monolith_task = WorkerThreadPool.add_task(_paint_monolith, false, "Void monolith")
	for i in data.debris.size():
		var node := NelvarVoidDebris.new()
		node.setup(data.debris[i], _route_arts[i])
		world_layer.add_child(node)
		debris_nodes.append(node)
		await breathe()
	_route_arts = []


## The camera has moved. On the arena the monolith often fills the whole view: the sky and
## the far-off debris under it are not drawn then.
func _on_view_updated(_shift: Vector2, _breath: float) -> void:
	var view := get_viewport().get_canvas_transform().affine_inverse() * get_viewport().get_visible_rect()
	var hidden := monolith_node.covers(view.grow(COVER_MARGIN))
	sky.covered = hidden
	distant.visible = not hidden


## Runs on a worker thread: pixels only, textures are made on the main thread.
func _paint_monolith() -> void:
	_monolith_result = NelvarDebrisPainter.new().paint_images(data.monolith)


func is_painting() -> bool:
	return _queue != null and _queue.busy()


func paint_on() -> void:
	if _queue != null:
		_queue.lay_in(player.global_position, false)


func _process(_delta: float) -> void:
	if _monolith_task >= 0 and WorkerThreadPool.is_task_completed(_monolith_task):
		WorkerThreadPool.wait_for_task_completion(_monolith_task)
		_monolith_task = -1
		var art := _monolith_result.bake()
		NelvarDebrisPainter.remember_monolith(art)
		monolith_node.set_art(art)


func _exit_tree() -> void:
	if relocating:
		return
	if _queue != null:
		_queue.stop()
	if _monolith_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_monolith_task)
		_monolith_task = -1


## Far-off debris drifting deep in the Void: the pieces, where they float and how deep, drawn
## from their own generator in the order they always were (painted in _paint_debris()).
func _plan_distant() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:distant" % world_seed).hash()
	var size := distant.repeat_size
	_distant_plan.clear()
	for i in DISTANT_DEBRIS:
		var piece := NelvarVoidData.Debris.new()
		piece.kind = rng.randi_range(NelvarVoidData.Kind.EARTH, NelvarVoidData.Kind.SHARD) as NelvarVoidData.Kind
		piece.appearance_seed = rng.randi()
		var radius := rng.randf_range(14.0, 46.0)
		piece.polygon = PackedVector2Array()
		var corners := rng.randi_range(5, 9)
		for c in corners:
			piece.polygon.append(Vector2.from_angle(TAU * (c + rng.randf_range(-0.3, 0.3)) / corners)
				* radius * rng.randf_range(0.65, 1.0))
		piece.radius = radius
		var place := Vector2(rng.randf() * size.x, rng.randf() * size.y)
		_distant_plan.append([piece, place, rng.randf()])


## The far-off debris: dim silhouettes on a slow parallax layer.
func _build_distant() -> void:
	for i in _distant_plan.size():
		var art := _distant_arts[i]
		var sprite := Sprite2D.new()
		sprite.texture = art.underside
		sprite.centered = false
		sprite.scale = Vector2.ONE * NelvarDebrisPainter.PIXEL
		var top := Sprite2D.new()
		top.texture = art.surface
		top.centered = false
		top.scale = sprite.scale
		var holder := Node2D.new()
		holder.position = _distant_plan[i][1]
		# Deeper means darker and more violet.
		var depth: float = _distant_plan[i][2]
		holder.modulate = Color(0.32, 0.27, 0.42).lerp(Color(0.14, 0.11, 0.2), depth)
		sprite.position = art.rect.position
		top.position = art.rect.position
		holder.add_child(sprite)
		holder.add_child(top)
		distant.add_child(holder)
	_distant_plan = []
	_distant_arts = []


func _physics_process(delta: float) -> void:
	if data == null:
		return
	# Ground under the player as it was during the move they just made.
	var support := data.support_at(player.global_position, _time)
	var next_time := _time + delta
	# A drifting piece carries whoever stands on it.
	if support != null and support.motion == NelvarVoidData.Motion.FERRY and not player.is_falling():
		player.global_position += support.offset_at(next_time) - support.offset_at(_time)
	_time = next_time
	monolith_node.sync(_time)
	for node in debris_nodes:
		node.sync(_time)
	if guard.is_down():
		_let_go()
		return
	_ride(support == null)
	if guard.update(delta, support != null or player.is_airborne() or riding != null, _is_firm(support),
			NelvarVoidData.coyote_time(player.stats.value(&"move_speed"))):
		_fall()
		return
	if support != null and support.on_route:
		_last_route_index = data.route.find(support.id)


## The stream carrying the player: it holds them till they come to its end or steer out of its
## width; otherwise one takes them once they are over the abyss (`over_abyss`) on it. Not in a
## flight, a dash or a throw of their own: it takes them when that ends.
func _ride(over_abyss: bool) -> void:
	var feet := player.global_position
	var free := not (player.held or player.is_ability_active(&"flight") \
		or riding == null and player.is_airborne())
	if riding != null:
		var there := riding.ends(feet, riding.carrying)
		if not free or there or not riding.holds(feet):
			if there:
				NelvarOneShotSound.play(self, RIDE_LAND, feet, -6.0, 1.0, 0.1)
			_let_go()
	elif free and over_abyss:
		for stream in streams:
			if stream.takes(feet):
				riding = stream
				riding.carrying = stream.sense_at(feet, player.velocity)
				NelvarOneShotSound.play(self, RIDE_TAKE, feet, -4.0, 1.0, 0.1)
				break
	if riding != null:
		player.ride(riding.flow(feet, riding.carrying))


func _let_go() -> void:
	if riding != null:
		riding.carrying = 0.0
		riding = null


## Firm footing: well inside a still piece.
func _is_firm(support: NelvarVoidData.Debris) -> bool:
	if support == null or support.motion != NelvarVoidData.Motion.STILL:
		return false
	var local := player.global_position - support.position
	return Geometry2D.is_point_in_polygon(local, support.polygon) \
		and NelvarVoidData.distance_to_outline(local, support.polygon) >= SAFE_CLEARANCE


## The player sinks into the Void and comes back where they last stood firmly; a fall at
## a crossing that needs more than a step says what it takes (every time).
func _fall() -> void:
	if not await guard.fall(NelvarPlayer.ABYSS_TINT, FALL_DAMAGE):
		return
	var hint := _fall_hint()
	if not hint.is_empty():
		say(hint, 2.6, 0.2)


## What the crossing the player fell at takes, if more than a step.
func _fall_hint() -> String:
	if _last_route_index < 0 or _last_route_index >= data.route.size():
		return ""
	var here := data.debris[data.route[_last_route_index]]
	if here.motion == NelvarVoidData.Motion.FERRY:
		return HINT_RIDE
	if _last_route_index + 1 < data.route.size():
		var there := data.debris[data.route[_last_route_index + 1]]
		if there.motion == NelvarVoidData.Motion.FERRY:
			return HINT_FERRY
		if there.motion == NelvarVoidData.Motion.FLICKER:
			return HINT_FLICKER
	if here.gap == NelvarVoidData.Gap.LEAP:
		return HINT_LEAP
	if here.gap == NelvarVoidData.Gap.FLIGHT:
		return HINT_FLIGHT
	return ""


func _on_fight_started() -> void:
	say_lines(ARENA_LINES, message_hold, 0.6)
	var boss := arena.boss
	boss.phase_changed.connect(_on_boss_phase)
	boss_hud.track(boss, NelvarTheOne.DISPLAY_NAME, NelvarTheOne.PHASE_COUNT)
	boss_hud.set_phase_line(boss.phase_title())
	boss_hud.show_title(NelvarTheOne.DISPLAY_NAME.to_upper(), FORMED_SUBTITLE, 1.4)
	var tween := create_tween().set_parallel()
	tween.tween_method(set_dread, 0.0, 1.0, 6.0).set_trans(Tween.TRANS_SINE)
	tween.tween_property(shade, "modulate:a", 1.0, 3.0)
	shake(0.7, 6.0)


## The Only One breaks into its next phase: the Wanderer gets all its health back.
func _on_boss_phase(phase: int) -> void:
	player.heal(player.get_max_health())
	boss_hud.set_phase_line(arena.boss.phase_title())
	boss_hud.show_title(NelvarTheOne.PHASE_TITLES[phase].to_upper(), NelvarTheOne.PHASE_NUMERALS[phase], 0.9)
	shake(0.9, 9.0)
	# The Void flinches with it.
	var tween := create_tween()
	tween.tween_method(set_dread, 1.0, 1.6, 0.4)
	tween.tween_method(set_dread, 1.6, 1.0, 1.2)


## The Only One is defeated: the end of the run plays (NelvarVoidEnding), then the run is
## handed back to GameFlow (its summary, as won) if this map is the one played.
func _on_fight_won() -> void:
	if player.is_dead():
		return
	ending = NelvarVoidEnding.new()
	ending.name = "Ending"
	add_child(ending)
	ending.finished.connect(_on_ending_finished)
	ending.play(self)


func _on_ending_finished() -> void:
	if GameFlow.location == self:
		GameFlow.finish_run(true)


## How awake the Void's sky is: 0 calm, 1 the fight, more for a moment (a flinch).
func set_dread(value: float) -> void:
	_sky_material.set_shader_parameter("dread", value)


## A short quake of the camera; whole pixels only.
func shake(duration: float, strength: float) -> void:
	var tween := create_tween()
	var steps := int(duration / 0.05)
	for i in steps:
		var fade := 1.0 - float(i) / steps
		var offset := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * strength * fade
		tween.tween_property(player.camera, "offset", offset.round(), 0.05)
	tween.tween_property(player.camera, "offset", Vector2.ZERO, 0.05)
