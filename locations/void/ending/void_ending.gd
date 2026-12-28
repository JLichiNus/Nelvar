class_name NelvarVoidEnding
extends Node2D
## The end of the run: the replacement (LORE, Part II §7). The Only One has come apart and
## the Void is left without a form; the Wanderer who destroyed it takes its place.
##
##   quiet    — the Only One is gone. For a few seconds the Wanderer is free, the Void
##              falls silent and its music fades; the seal stays, there is no way back.
##   call     — the sigil wakes again, the Void streams to its centre and draws the
##              Wanderer in: the keys no longer answer (NelvarPlayer.held), the HUD goes.
##   versions — the Wanderer's bonds to the four versions of its unity (each lives in a
##              body of its own, in its own reality: LORE §4) come out of it as lights of their
##              realities' colours (NelvarVersionLight), the player's own first, at the
##              top. The three others are torn away into the Void one by one, their threads
##              snapping, and the colour drains from the body with each. The player's own
##              version (the Wanderer's element: `own_version`) sinks back in, tints the
##              body and glows in its chest, a small ember.
##   form     — the Void fills the body (wanderer_form.gdshader) and swallows the ember, its contours start to lag
##              behind it (NelvarWandererEcho), and a pillar of light rises from the sigil
##              as when the Only One formed, with the same sound. The title gives the
##              Wanderer its new name, with the words that once announced the Only One.
##   after    — the seal lights up again for the next Wanderer, the Void's music starts
##              over, the camera draws back from the lone figure, the picture goes black.
##
## Then `finished`: the map hands the run back (GameFlow). Everything runs on the map's own
## time (tweens of this node): the pause menu stops it, and leaving the map ends it.

signal finished

const FORM_SHADER := preload("res://locations/void/ending/wanderer_form.gdshader")
const QUIET_LINES: Array[String] = ["Единственный распался.", "Пустота снова молчит."]
const CALL_LINE := "Но Пустоте нужна форма."
const ALONE_LINE := "Ты остался один."
const LAST_LINE := "Теперь ждать будешь ты."
## Seconds a line of the ending stays up.
const LINE_HOLD := 2.8
## The quiet before the sigil wakes; the call's line comes once the quiet's lines are said.
const QUIET_TIME := 7.5
const CALL_LINE_AT := 10.6
## How high the Void lifts the body, and how close the camera comes.
const LIFT := 24.0
const CLOSE_ZOOM := 1.6
const FORMED_ZOOM := 1.4
const FAR_ZOOM := 0.75
## The camera rises this far above the Wanderer once it is taken, so the titles in the
## middle of the screen stay clear of it.
const FRAME_RISE := 80.0
const ORBIT_RADIUS := 74.0
const ORBIT_SPEED := 0.9
## A version's own pitch, for the sounds of its leaving.
const PITCH: Array[float] = [1.0, 0.79, 0.89, 1.12]
## How much of its own element the body holds once the version is back in it, and how bright
## the ember in its chest is.
const OWN_TINT := 0.6
const EMBER := 0.85
## The chest of the smallest body (Air's), the others are measured against: chest_offset().
const CHEST_HEIGHT := 18.0
## The fade to black at the very end: over the HUD and the titles, under GameFlow's curtain.
const FADE_LAYER := 100
const FADE_TIME := 3.5

var map: NelvarVoidMain
var player: NelvarPlayer
var arena: NelvarVoidArena
var center := Vector2.ZERO
## The body's material (wanderer_form.gdshader) once the versions start to leave.
var form: ShaderMaterial
var echo: NelvarWandererEcho
## The current stage (see the class comment): quiet, call, versions, form, after, done.
var stage := &""
## The player's own version (NelvarMutationDirector.player_version), the one that stays; read
## from the Wanderer when the ending starts, Air if it has no director.
var own_version: int = NelvarMutation.Version.AIR

## Seconds since play() (the map's time).
var _clock := 0.0
## The versions' lights while they circle the body: {light, angle, radius}.
var _orbit: Array[Dictionary] = []
## The player's own version, back in the chest till the Void fills the body.
var _ember: NelvarVersionLight
var _form_group: CanvasGroup
var _remains: Array[CPUParticles2D] = []
var _presence: AudioStreamPlayer2D
var _presence_level := 0.0
var _fade: ColorRect


func _ready() -> void:
	z_index = 2


## Runs the ending on `void_map`, whose arena has just been won.
func play(void_map: NelvarVoidMain) -> void:
	map = void_map
	player = map.player
	arena = map.arena
	center = map.data.arena_center
	var director := player.get_node_or_null(^"Mutations") as NelvarMutationDirector
	if director != null:
		own_version = director.player_version
	_quiet()
	if not await _wait(QUIET_TIME):
		return
	if not await _call():
		return
	if not await _versions():
		return
	if not await _form():
		return
	if not await _after():
		return
	stage = &"done"
	finished.emit()


func _process(delta: float) -> void:
	_clock += delta
	var chest := chest_position()
	for state in _orbit:
		state["angle"] += ORBIT_SPEED * delta
		var light: NelvarVersionLight = state["light"]
		var angle: float = state["angle"]
		var radius: float = state["radius"]
		light.global_position = chest + Vector2(cos(angle), sin(angle) * 0.55) * radius
		light.anchor = chest
	if form != null:
		form.set_shader_parameter("time", _clock)
	if is_instance_valid(_presence):
		_presence_level = move_toward(_presence_level, 1.0, delta * 0.4)
		NelvarBossSound.set_level(_presence, _presence_level)


## The versions in the order they come out: the player's own, then the others in the
## enum's order.
func version_order() -> Array[int]:
	var order: Array[int] = [own_version]
	order.append_array(torn_versions())
	return order


## The versions the Void tears away: all but the player's own, in the enum's order.
func torn_versions() -> Array[int]:
	var torn: Array[int] = []
	for version in NelvarMutation.Version.values():
		if version != own_version:
			torn.append(version)
	return torn


## The chest of the Wanderer's body, global (where the versions come out).
func chest_position() -> Vector2:
	return player.body_visual.global_position + chest_offset()


## The chest above the body's origin (the player's Body node): where the Wanderer aims from,
## as tall as this one is.
func chest_offset() -> Vector2:
	return Vector2(0.0, player.aim_pivot.position.y - player.body_visual.rest_position.y)


# --- Quiet ---------------------------------------------------------------------

func _quiet() -> void:
	stage = &"quiet"
	map.say_lines(QUIET_LINES, LINE_HOLD, 2.0)
	map.boss_hud.show_title("ЕДИНСТВЕННЫЙ РАСПАЛСЯ", "", 1.4)
	map.boss_hud.fade_out(2.0)
	GameMusic.stop(4.0)
	var tween := create_tween().set_parallel()
	tween.tween_method(map.set_dread, 1.0, 0.0, 5.0)
	tween.tween_property(map.shade, "modulate:a", 0.75, 4.0)
	map.shake(1.0, 7.0)
	# What is left of the Only One hangs where it fell: dark ash and a few sparks.
	for colour: Color in [NelvarVoidFx.DARK, NelvarVoidFx.VIOLET]:
		var remains := NelvarVoidFx.spark_emitter(colour, colour != NelvarVoidFx.DARK)
		remains.position = to_local(arena.fallen_at + Vector2(0.0, -60.0))
		remains.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		remains.emission_sphere_radius = 46.0
		remains.amount = 34 if colour == NelvarVoidFx.DARK else 14
		remains.lifetime = 2.6
		remains.gravity = Vector2(0.0, -10.0)
		remains.initial_velocity_min = 2.0
		remains.initial_velocity_max = 12.0
		remains.spread = 180.0
		remains.emitting = true
		add_child(remains)
		_remains.append(remains)


# --- Call ----------------------------------------------------------------------

func _call() -> bool:
	stage = &"call"
	arena.wake_sigil(3.0)
	for remains in _remains:
		remains.emitting = false
	NelvarBossSound.play(&"pull_spawn", self, center)
	NelvarBossSound.play(&"ending_call", self, center)
	NelvarVoidFx.burst(self, to_local(center), 80, NelvarVoidFx.VIOLET, -260.0, 2.4, 520.0)
	NelvarVoidFx.burst(self, to_local(center), 50, NelvarVoidFx.DARK, -200.0, 2.8, 420.0, false)
	create_tween().tween_method(map.set_dread, 0.0, 0.35, 3.0).set_trans(Tween.TRANS_SINE)
	# The Void takes the Wanderer once it stands on something (a flight lands first).
	var waited := 0.0
	while (player.is_airborne() or player.is_falling()) and waited < 6.0:
		if not await _wait(0.1):
			return false
		waited += 0.1
	player.held = true
	player.aim_pivot.visible = false
	# A shake of its own ability stops with its keys.
	create_tween().tween_property(player.camera, "offset", Vector2.ZERO, 0.3)
	# What burns around it dims, so that only its versions circle it next.
	create_tween().tween_method(player.set_aura, 1.0, 0.5, 2.0)
	var director := player.get_node_or_null(^"Mutations")
	if director != null:
		director.process_mode = Node.PROCESS_MODE_DISABLED
	map.ui.hide_hud(1.2)
	map.say_lines([CALL_LINE], LINE_HOLD, maxf(CALL_LINE_AT - _clock, 0.0))
	var glide := clampf(player.global_position.distance_to(center) / 110.0, 2.4, 5.0)
	var move := create_tween().set_parallel()
	move.tween_property(player, "global_position", center, glide) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	move.tween_property(player.camera, "zoom", Vector2.ONE * CLOSE_ZOOM, glide + 1.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	move.tween_property(player.camera, "position:y", player.camera.position.y - FRAME_RISE, glide + 1.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	player.body_visual.lift_off(LIFT, glide)
	NelvarBossSound.play(&"pull_charge", self, center)
	return await _wait(glide + 0.8)


# --- Versions ------------------------------------------------------------------

func _versions() -> bool:
	stage = &"versions"
	_take_form()
	var lights: Array[NelvarVersionLight] = []
	lights.resize(4)
	# Four lights out of one chest, one after another, each to its place in the circle: the
	# player's own first, at the top.
	var order := version_order()
	for place in order.size():
		var version := order[place]
		var light := NelvarVersionLight.new()
		light.name = "Version_%s" % NelvarMutation.VERSION_NAMES[version]
		light.color = NelvarVersionLight.COLORS[version]
		add_child(light)
		light.global_position = chest_position()
		light.anchor = chest_position()
		lights[version] = light
		var state := {"light": light, "angle": -PI / 2.0 + TAU * place / order.size(), "radius": 0.0}
		_orbit.append(state)
		var out := create_tween().set_parallel()
		out.tween_property(light, "brightness", 1.0, 0.35)
		out.tween_method(func(r: float) -> void: state["radius"] = r, 0.0, ORBIT_RADIUS, 0.9) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_jolt(light.color, 0.35)
		NelvarBossSound.play(&"version_part", self, chest_position(), 0.0, PITCH[version])
		if not await _wait(0.55):
			return false
	# Four versions, one body: a moment of it as it always was.
	if not await _wait(2.0):
		return false
	# Then the Void takes the three that are not the player's.
	var drained := 0.0
	var torn := torn_versions()
	for version in torn:
		var state := _orbit[_state_of(lights[version])]
		var light := lights[version]
		var pull := create_tween().set_parallel()
		pull.tween_method(func(r: float) -> void: state["radius"] = r, ORBIT_RADIUS, 190.0, 1.1) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		pull.tween_property(light, "strain", 1.0, 0.9)
		NelvarBossSound.play(&"version_strain", self, chest_position(), 0.0, PITCH[version])
		if not await _wait(1.1):
			return false
		_tear(state, light, version)
		drained += 0.8 / torn.size()
		create_tween().tween_method(_set_form.bind(&"drain"), drained - 0.8 / torn.size(), drained, 0.6)
		if not await _wait(1.25):
			return false
	# The player's own is all that is left: it sinks back into the body.
	if not await _wait(0.5):
		return false
	var own := lights[own_version]
	var own_state := _orbit[_state_of(own)]
	var back := create_tween().set_parallel()
	back.tween_method(func(r: float) -> void: own_state["radius"] = r, ORBIT_RADIUS, 0.0, 1.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	back.tween_property(own, "brightness", EMBER, 1.5)
	NelvarBossSound.play(&"version_return", self, chest_position(), 0.0, PITCH[own_version])
	if not await _wait(1.5):
		return false
	# It stays there (in _orbit, at no distance: it follows the chest).
	own.settle()
	_ember = own
	NelvarVersionLight.sparks(self, to_local(chest_position()), 18, own.color, 120.0, 0.6)
	NelvarVoidFx.flash_light(self, to_local(chest_position()), own.color, 1.6, 200.0, 0.8)
	_jolt(own.color, 0.55)
	form.set_shader_parameter("own_color", own.color)
	create_tween().tween_method(_set_form.bind(&"own_amount"), 0.0, OWN_TINT, 1.2)
	create_tween().tween_method(_set_form.bind(&"drain"), drained, 0.9, 1.2)
	map.say_lines([ALONE_LINE], LINE_HOLD, 0.4)
	return await _wait(4.2)


func _state_of(light: NelvarVersionLight) -> int:
	for i in _orbit.size():
		if _orbit[i]["light"] == light:
			return i
	return -1


## A version's thread snaps and the Void carries it off past the edge of the arena.
func _tear(state: Dictionary, light: NelvarVersionLight, version: int) -> void:
	_orbit.erase(state)
	light.snap()
	_jolt(light.color, 0.7)
	NelvarBossSound.play(&"version_tear", self, light.global_position, 0.0, PITCH[version])
	NelvarVoidFx.shock(self, light.global_position, 0.55)
	NelvarVoidFx.glitch(self, 0.2, 0.45)
	map.shake(0.35, 4.0)
	var away := center + center.direction_to(light.global_position) * 1200.0
	var gone := create_tween().set_parallel()
	gone.tween_property(light, "global_position", away, 1.0).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	gone.tween_property(light, "brightness", 0.0, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	gone.chain().tween_callback(light.queue_free)


## The body jolts with `colour` (a version leaving it).
func _jolt(colour: Color, amount: float) -> void:
	if form == null:
		return
	form.set_shader_parameter("flash_color", colour)
	create_tween().tween_method(_set_form.bind(&"flash"), amount, 0.0, 0.45) \
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


## The body goes into a canvas group drawn with wanderer_form.gdshader (as the Only One's
## form is), its contours start to be kept (NelvarWandererEcho).
func _take_form() -> void:
	var body := player.body_visual
	_form_group = CanvasGroup.new()
	_form_group.name = "Form"
	_form_group.fit_margin = 16.0
	_form_group.clear_margin = 16.0
	form = ShaderMaterial.new()
	form.shader = FORM_SHADER
	_form_group.material = form
	player.add_child(_form_group)
	player.move_child(_form_group, body.get_index())
	body.reparent(_form_group, false)
	echo = NelvarWandererEcho.new()
	echo.name = "Echo"
	echo.sources = body.sprites()
	add_child(echo)


func _set_form(value: float, parameter: StringName) -> void:
	if form != null:
		form.set_shader_parameter(parameter, value)


# --- Form ----------------------------------------------------------------------

func _form() -> bool:
	stage = &"form"
	var ground := player.global_position
	create_tween().tween_method(map.set_dread, 0.35, 1.0, 4.0).set_trans(Tween.TRANS_SINE)
	NelvarBossSound.play(&"ending_fill", self, chest_position())
	var pillar := NelvarVoidPillar.new()
	pillar.player = null
	pillar.damage = 0.0
	pillar.life = 3.6
	pillar.position = ground
	# Behind the body (hazards draw over the actors): the body is what is watched here.
	pillar.z_index = 0
	map.world_layer.add_child(pillar)
	# The Void streams into the body from all around.
	NelvarVoidFx.burst(self, to_local(chest_position()), 90, NelvarVoidFx.DARK, -340.0, 2.6, 300.0, false)
	NelvarVoidFx.burst(self, to_local(chest_position()), 50, NelvarVoidFx.VIOLET, -300.0, 2.4, 260.0)
	var fill := create_tween().set_parallel()
	fill.tween_method(_set_form.bind(&"void_amount"), 0.0, 1.0, 3.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	fill.tween_method(_set_form.bind(&"drain"), 0.9, 1.0, 3.2)
	fill.tween_method(_set_form.bind(&"rim_amount"), 0.0, 0.55, 3.2)
	fill.tween_method(_set_form.bind(&"distort"), 0.0, 0.3, 3.2).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	fill.tween_property(echo, "strength", 1.0, 3.0)
	fill.tween_method(player.set_aura, 0.5, 0.0, 3.0)
	# The ember goes out inside it: the new Only One shows none.
	fill.tween_property(_ember, "brightness", 0.0, 2.4).set_trans(Tween.TRANS_SINE)
	# The Only One's own sound of forming: its boom lands as the body fills.
	if not await _wait(0.6):
		return false
	NelvarBossSound.play(&"boss_intro", self, chest_position())
	# The body fights it twice, then gives in (the boom is 2.6 s into the sound).
	for gap: float in [0.5, 0.6]:
		if not await _wait(gap):
			return false
		NelvarVoidFx.glitch(self, 0.25, 0.45)
		map.shake(0.3, 4.0)
		create_tween().tween_method(_set_form.bind(&"split"), 0.7, 0.0, 0.35)
	if not await _wait(1.5):
		return false
	_orbit.clear()
	_ember.queue_free()
	_formed(ground)
	if not await _wait(1.0):
		return false
	map.boss_hud.show_title(NelvarTheOne.DISPLAY_NAME.to_upper(), NelvarVoidMain.FORMED_SUBTITLE, 2.6)
	return await _wait(4.4)


## The Void has its form: light breaks out of the new Only One, the floor cracks, the seal
## lights up again and its presence is heard.
func _formed(ground: Vector2) -> void:
	var chest := chest_position()
	NelvarVoidFx.slow_motion(self, 0.35, 0.6)
	NelvarVoidFx.flash(self, NelvarVoidFx.PALE, 0.55, 1.2)
	NelvarVoidFx.glitch(self, 0.45, 0.6)
	var burst := NelvarVoidBurst.new()
	burst.radius = 300.0
	burst.power = 1.1
	burst.position = ground
	burst.z_index = 0
	map.world_layer.add_child(burst)
	var cracks := NelvarVoidShatter.new()
	cracks.radius = 620.0
	cracks.cracks = 18
	cracks.life = 2.6
	cracks.position = ground
	cracks.z_index = 0
	map.world_layer.add_child(cracks)
	var rays := NelvarVoidRays.new()
	rays.count = 10
	rays.life = 2.2
	rays.length = 1100.0
	rays.position = chest
	map.world_layer.add_child(rays)
	NelvarVoidFx.burst(self, to_local(chest), 70, NelvarVoidFx.PALE, 520.0, 1.0)
	form.set_shader_parameter("flash_color", NelvarVoidFx.PALE)
	create_tween().tween_method(_set_form.bind(&"flash"), 1.0, 0.0, 0.8)
	create_tween().tween_method(_set_form.bind(&"split"), 0.8, 0.0, 1.2)
	map.shake(0.9, 10.0)
	player.camera.zoom = Vector2.ONE * (CLOSE_ZOOM * 0.92)
	create_tween().tween_property(player.camera, "zoom", Vector2.ONE * FORMED_ZOOM, 1.6) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	arena.reseal()
	create_tween().tween_property(map.shade, "modulate:a", 1.0, 2.0)
	# It shines and smoulders as the Only One did.
	var body := player.body_visual
	var light := NelvarVoidFx.make_light(NelvarVoidFx.VIOLET, 0.0, 420.0)
	light.position = body.position + chest_offset()
	_form_group.add_child(light)
	create_tween().tween_property(light, "energy", 1.1, 1.5)
	var size := -chest_offset().y / CHEST_HEIGHT
	for colour: Color in [Color(0.04, 0.02, 0.08, 0.9), NelvarVoidFx.VIOLET]:
		var emitter := NelvarVoidFx.spark_emitter(colour, colour == NelvarVoidFx.VIOLET)
		emitter.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		emitter.emission_rect_extents = Vector2(9.0, 16.0) * size
		emitter.position = body.position + chest_offset() + Vector2(0.0, -6.0)
		emitter.direction = Vector2(0.0, -1.0)
		emitter.spread = 25.0
		emitter.gravity = Vector2(0.0, -30.0)
		emitter.initial_velocity_min = 8.0
		emitter.initial_velocity_max = 34.0
		emitter.lifetime = 1.4
		emitter.amount = 7 if colour == NelvarVoidFx.VIOLET else 12
		emitter.emitting = true
		player.add_child(emitter)
	_presence = NelvarBossSound.hold(&"boss_presence", player, body.position + chest_offset(), 0.9)


# --- After ---------------------------------------------------------------------

func _after() -> bool:
	stage = &"after"
	GameMusic.start(&"void")
	create_tween().tween_property(player.camera, "zoom", Vector2.ONE * FAR_ZOOM, 10.0) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	map.say_lines([LAST_LINE], 3.4, 0.6)
	if not await _wait(5.6):
		return false
	var layer := CanvasLayer.new()
	layer.name = "Fade"
	layer.layer = FADE_LAYER
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.modulate.a = 0.0
	layer.add_child(_fade)
	create_tween().tween_property(_fade, "modulate:a", 1.0, FADE_TIME).set_trans(Tween.TRANS_SINE)
	if is_instance_valid(_presence):
		NelvarBossSound.fade_out(_presence, FADE_TIME)
		_presence = null
	return await _wait(FADE_TIME + 1.2)


# --- Time ----------------------------------------------------------------------

## Waits `seconds` of the map's time. A tween of this node, not a SceneTreeTimer: once the
## map is left the ending never resumes on a freed node. False if the ending is gone.
func _wait(seconds: float) -> bool:
	var tween := create_tween()
	tween.tween_interval(maxf(seconds, 0.0))
	await tween.finished
	return is_inside_tree()
