class_name NelvarVoidMain
extends NelvarLocation
## The Void (developer setting "Запускать игру в Пустоте"): the player wakes on
## debris of the four realities and makes their way to the monolith.
##
## There are no walls here. Ground is wherever debris is (NelvarVoidData.support_at);
## off the ground the player keeps going for a moment (NelvarVoidData.COYOTE_TIME),
## longer is a fall: they sink into the Void and come back where they last stood
## firmly, a little worse for it. Flight carries them over anything. Threads of
## light (NelvarVoidThreads) mark the route, and a fall at a crossing that needs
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
const VICTORY_LINES: Array[String] = [
	"Единственный распался.",
	"Пустота снова молчит.",
]
const DISTANT_DEBRIS := 46
## Said after a fall at a crossing that needs more than a step.
const HINT_LEAP := "Слишком далеко для шага. Разбегись: Ctrl на ходу."
const HINT_FLIGHT := "Шагом здесь не пройти. Взлети: Shift."
const HINT_FERRY := "Обломок плывёт. Дождись, пока он подойдёт."
const HINT_RIDE := "Дождись, пока обломок доплывёт до следующего."
const HINT_FLICKER := "Осколок то есть, то нет. Ступай, пока он виден."

var data: NelvarVoidData
var debris_nodes: Array[NelvarVoidDebris] = []
var monolith_node: NelvarVoidDebris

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


func _build() -> void:
	data = NelvarVoidGenerator.new().generate(world_seed)
	if data == null:
		fail("Пустота не сложилась")
		return
	var screen := NelvarVoidScreen.new()
	screen.name = "Screen"
	add_child(screen)
	_build_world()
	var threads := NelvarVoidThreads.new()
	threads.name = "Threads"
	threads.setup(data)
	world_layer.add_child(threads)
	_build_distant()
	_sky_material = sky.backdrop_material()
	sky.set_world_seed(world_seed)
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


func _build_world() -> void:
	var painter := NelvarDebrisPainter.new()
	monolith_node = NelvarVoidDebris.new()
	monolith_node.setup(data.monolith, NelvarDebrisPainter.cached_monolith())
	world_layer.add_child(monolith_node)
	if monolith_node.art == null:
		_monolith_task = WorkerThreadPool.add_task(_paint_monolith, false, "Void monolith")
	for piece in data.debris:
		var node := NelvarVoidDebris.new()
		node.setup(piece, painter.paint(piece))
		world_layer.add_child(node)
		debris_nodes.append(node)


## Runs on a worker thread: pixels only, textures are made on the main thread.
func _paint_monolith() -> void:
	_monolith_result = NelvarDebrisPainter.new().paint_images(data.monolith)


func _process(_delta: float) -> void:
	if _monolith_task >= 0 and WorkerThreadPool.is_task_completed(_monolith_task):
		WorkerThreadPool.wait_for_task_completion(_monolith_task)
		_monolith_task = -1
		var art := _monolith_result.bake()
		NelvarDebrisPainter.remember_monolith(art)
		monolith_node.set_art(art)


func _exit_tree() -> void:
	if _monolith_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_monolith_task)
		_monolith_task = -1


## Far-off debris drifting deep in the Void: dim silhouettes on a slow parallax layer.
func _build_distant() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:distant" % world_seed).hash()
	var painter := NelvarDebrisPainter.new()
	var size := distant.repeat_size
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
		var art := painter.paint(piece)
		var sprite := Sprite2D.new()
		sprite.texture = art.underside
		sprite.centered = false
		sprite.scale = Vector2.ONE * NelvarDebrisPainter.PIXEL
		var top := Sprite2D.new()
		top.texture = art.surface
		top.centered = false
		top.scale = sprite.scale
		var holder := Node2D.new()
		holder.position = Vector2(rng.randf() * size.x, rng.randf() * size.y)
		holder.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		# Deeper means darker and more violet.
		var depth := rng.randf()
		holder.modulate = Color(0.32, 0.27, 0.42).lerp(Color(0.14, 0.11, 0.2), depth)
		sprite.position = art.rect.position
		top.position = art.rect.position
		holder.add_child(sprite)
		holder.add_child(top)
		distant.add_child(holder)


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
		return
	if guard.update(delta, support != null or player.is_airborne(), _is_firm(support)):
		_fall()
		return
	if support != null and support.on_route:
		_last_route_index = data.route.find(support.id)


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
	boss_hud.show_title(NelvarTheOne.DISPLAY_NAME.to_upper(), "Пустота обрела форму", 1.4)
	var tween := create_tween().set_parallel()
	tween.tween_method(_set_dread, 0.0, 1.0, 6.0).set_trans(Tween.TRANS_SINE)
	tween.tween_property(shade, "modulate:a", 1.0, 3.0)
	_shake(0.7, 6.0)


func _on_boss_phase(phase: int) -> void:
	boss_hud.set_phase_line(arena.boss.phase_title())
	boss_hud.show_title(NelvarTheOne.PHASE_TITLES[phase].to_upper(), NelvarTheOne.PHASE_NUMERALS[phase], 0.9)
	_shake(0.9, 9.0)
	# The Void flinches with it.
	var tween := create_tween()
	tween.tween_method(_set_dread, 1.0, 1.6, 0.4)
	tween.tween_method(_set_dread, 1.6, 1.0, 1.2)


func _on_fight_won() -> void:
	say_lines(VICTORY_LINES, message_hold, 2.6)
	boss_hud.show_title("ЕДИНСТВЕННЫЙ РАСПАЛСЯ", "", 1.4)
	boss_hud.fade_out(2.0)
	var tween := create_tween().set_parallel()
	tween.tween_method(_set_dread, 1.0, 0.0, 5.0)
	tween.tween_property(shade, "modulate:a", 0.75, 4.0)
	_shake(1.0, 7.0)


func _set_dread(value: float) -> void:
	_sky_material.set_shader_parameter("dread", value)


## A short quake of the camera; whole pixels only.
func _shake(duration: float, strength: float) -> void:
	var tween := create_tween()
	var steps := int(duration / 0.05)
	for i in steps:
		var fade := 1.0 - float(i) / steps
		var offset := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * strength * fade
		tween.tween_property(player.camera, "offset", offset.round(), 0.05)
	tween.tween_property(player.camera, "offset", Vector2.ZERO, 0.05)
