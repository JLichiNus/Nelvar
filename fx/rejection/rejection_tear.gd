class_name NelvarRejectionTear
extends CanvasLayer
## The Rejection on screen (GameFlow.reject(), GDD §1.2), in place of the curtain.
##
## cover(): time slows down round the Wanderer — they too lose their speed — the old reality
## greys; then cracks crawl out from them (NelvarCrackWeb), sparks flying off the tips,
## the screen shaking harder and harder; then the cracks part, chips breaking off their
## edges, and through them the next map shows: the real one, made ahead by GameFlow
## (show_preview()), black while it is not in. When it fills the screen GameFlow changes
## the maps under it — the map made for the run is the one seen — and reveal() lands the
## Wanderer: a flash, a shockwave over the new map, a burst of sparks, time picking up.
##
## A map with an expulsion of its own (NelvarExpulsion) throws the Wanderer out first:
## slow_down(), the expulsion, then a cover() that only cracks and parts. One with a landing
## of its own (NelvarLanding) is shown before reveal(), by open_up(), for the fall.
##
## The picture is rejection_tear.gdshader; this drives it. It runs in real time: neither
## the slow motion it causes nor the pause under it holds it back.

const SHADER := preload("res://fx/rejection/rejection_tear.gdshader")
const CRACKLE := preload("res://assets/audio/sfx/rejection_tear_crackle.wav")
const OPEN := preload("res://assets/audio/sfx/rejection_tear_open.wav")
const ARRIVE := preload("res://assets/audio/sfx/rejection_arrive.wav")
## World units per art pixel (NelvarPixelArt.PIXEL).
const WORLD_PIXEL := 4.0
## Real seconds of cover(): time slows to SLOW, then the cracks crawl, then they part.
const SLOW_TIME := 1.0
const SLOW := 0.1
const OMEN_TIME := 0.7
const CRACK_START := 0.85
const CRACK_TIME := 1.25
const OPEN_START := 2.05
const OPEN_TIME := 1.45
## reveal(): the shockwave's run, the flash, time picking up from ARRIVE_SLOW.
const ARRIVE_TIME := 0.95
const FLASH_TIME := 0.45
const ARRIVE_SLOW := 0.3
const RAMP_TIME := 0.9
## reveal() waits at most this many frames for one shorter than STEADY_FRAME seconds.
const STEADY_FRAMES := 12
const STEADY_FRAME := 0.05
## The next map seen through the cracks is drawn every this many frames.
const PREVIEW_EVERY := 3
## How often the shake picks a new offset, a second.
const SHAKE_RATE := 30.0
const SPARK := Color(0.96, 0.92, 1.0)
const GLOW := Color(0.62, 0.38, 1.0)
const CHIP := Color(0.14, 0.09, 0.2)

enum Phase { IDLE, COVER, ARRIVE }

var phase := Phase.IDLE

var _rect: ColorRect
var _material: ShaderMaterial
var _mask_view: SubViewport
var _web: NelvarCrackWeb
var _sparks: NelvarSparks
var _preview_view: SubViewport
var _crackle: AudioStreamPlayer
var _open: AudioStreamPlayer
var _arrive: AudioStreamPlayer
var _time := 0.0
## The camera that shakes and its player; where the player is on screen (canvas units).
var _player: NelvarPlayer
var _camera: Camera2D
var _origin := Vector2.ZERO
## Screen units per art pixel.
var _art := 4.0
## The shake's strength (art pixels) and the time to its next offset.
var _shake := 0.0
var _shake_wait := 0.0
var _tween: Tween
var _frame := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_mask_view = SubViewport.new()
	_mask_view.name = "Mask"
	_mask_view.disable_3d = true
	_mask_view.transparent_bg = true
	_mask_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_mask_view)
	_web = NelvarCrackWeb.new()
	_web.name = "Cracks"
	_mask_view.add_child(_web)
	_rect = ColorRect.new()
	_rect.name = "Picture"
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"mask", _mask_view.get_texture())
	_rect.material = _material
	add_child(_rect)
	_sparks = NelvarSparks.new()
	_sparks.name = "Sparks"
	_sparks.real_time = true
	add_child(_sparks)
	_crackle = _sound(CRACKLE, -3.0)
	_open = _sound(OPEN, -1.0)
	_arrive = _sound(ARRIVE, 0.0)
	set_process(false)


## The next map's view to show through the cracks (GameFlow: once it is made); null: black.
func show_preview(view: SubViewport) -> void:
	_preview_view = view if is_instance_valid(view) else null
	_material.set_shader_parameter(&"has_preview", _preview_view != null)
	_material.set_shader_parameter(&"preview", _preview_view.get_texture() if _preview_view != null else null)
	if _preview_view != null and visible:
		_preview_view.render_target_update_mode = SubViewport.UPDATE_ONCE


## Time slows down as in cover(), before it: for the map's own expulsion.
func slow_down() -> void:
	_tween = NelvarExpulsion.real_tween(self)
	_slow(_tween)


## The reality breaks round `player`. Returns when the next map fills the screen. `thrown`:
## after the map's own expulsion, time slow already, so the cracks come at once.
func cover(player: NelvarPlayer, thrown := false) -> void:
	if _tween != null:
		_tween.kill()
	phase = Phase.COVER
	var skipped := CRACK_START if thrown else 0.0
	_player = player
	_camera = player.camera
	var viewport := player.get_viewport()
	var screen := viewport.get_visible_rect().size
	_art = WORLD_PIXEL * viewport.get_canvas_transform().get_scale().x
	_origin = player.get_global_transform_with_canvas().origin
	_mask_view.size = Vector2i((screen / _art).ceil())
	_web.scale = Vector2.ONE / _art
	_web.position = Vector2.ZERO
	_web.grow_from(_origin, Rect2(Vector2.ZERO, screen), _art, randi())
	_sparks.pixel = _art
	_sparks.clear()
	for parameter: StringName in [&"omen", &"widen", &"glitch", &"arrive", &"flash"]:
		_put(0.0, parameter)
	_material.set_shader_parameter(&"origin", _origin / screen)
	_mask_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	visible = true
	show_preview(_preview_view)
	set_process(true)

	_tween = NelvarExpulsion.real_tween(self)
	_tween.tween_method(_put.bind(&"omen"), 0.0, 1.0, OMEN_TIME).set_ease(Tween.EASE_OUT)
	_slow(_tween)
	if not thrown:
		_tween.tween_property(self, "_shake", 1.0, SLOW_TIME)
	_tween.tween_callback(_crackle.play).set_delay(CRACK_START - skipped)
	_tween.tween_property(_web, "reach", _web.longest * 1.02, CRACK_TIME).set_delay(CRACK_START - skipped) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_property(self, "_shake", 2.6, CRACK_TIME).set_delay(CRACK_START - skipped)
	_tween.tween_method(_put.bind(&"glitch"), 0.0, 1.0, CRACK_TIME).set_delay(CRACK_START - skipped)
	_tween.tween_callback(_open.play).set_delay(OPEN_START - 0.15 - skipped)
	_tween.tween_property(_web, "widen", 1.0, OPEN_TIME).set_delay(OPEN_START - skipped) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(self, "_shake", 4.0, OPEN_TIME * 0.6).set_delay(OPEN_START - skipped)
	_tween.tween_method(_put.bind(&"glitch"), 1.0, 0.2, OPEN_TIME).set_delay(OPEN_START - skipped)
	await _tween.finished
	_shake = 0.0
	_still()


## The frames that built the map are long ones: the next map stays on screen through them, and
## the landing waits for the frames to run smooth again (a few at most).
func steady() -> void:
	for i in STEADY_FRAMES:
		await get_tree().process_frame
		if i >= 1 and get_process_delta_time() / maxf(Engine.time_scale, 0.001) < STEADY_FRAME:
			break


## The new map itself on screen in a flash that fades, no shockwave yet, the game slow: the
## Wanderer is still to fall on it (NelvarLanding), reveal() comes as they hit the ground.
func open_up() -> void:
	phase = Phase.ARRIVE
	_mask_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	Engine.time_scale = ARRIVE_SLOW
	# The shockwave as if run out already: the shader then shows the map as it is.
	_put(1.0, &"arrive")
	_tween = NelvarExpulsion.real_tween(self)
	_tween.tween_method(_put.bind(&"flash"), 0.9 * GameSettings.flash_scale(), 0.0, FLASH_TIME).set_ease(Tween.EASE_OUT)


## After the change: the Wanderer lands on the new map, `player`'s. Returns when it settles.
func reveal(player: NelvarPlayer) -> void:
	if _tween != null:
		_tween.kill()
	phase = Phase.ARRIVE
	_player = player
	_camera = player.camera
	var viewport := player.get_viewport()
	var screen := viewport.get_visible_rect().size
	_art = WORLD_PIXEL * viewport.get_canvas_transform().get_scale().x
	_origin = player.get_global_transform_with_canvas().origin
	_material.set_shader_parameter(&"origin", _origin / screen)
	_mask_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_sparks.pixel = _art
	_arrive.play()
	_burst_arrival()
	Engine.time_scale = ARRIVE_SLOW
	_shake = 3.0
	_tween = NelvarExpulsion.real_tween(self)
	_tween.tween_method(_put.bind(&"arrive"), 0.001, 1.0, ARRIVE_TIME).set_trans(Tween.TRANS_QUAD) \
		.set_ease(Tween.EASE_OUT)
	_tween.tween_method(_put.bind(&"flash"), 0.9 * GameSettings.flash_scale(), 0.0, FLASH_TIME).set_ease(Tween.EASE_OUT)
	_tween.tween_property(Engine, "time_scale", 1.0, RAMP_TIME).set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_IN)
	_tween.tween_property(self, "_shake", 0.0, ARRIVE_TIME * 0.7)
	await _tween.finished
	_settle()


## The sparks of the arrival fly on over the new map; then the tear is put away.
func _settle() -> void:
	_still()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_camera = null
	while phase == Phase.ARRIVE and not _sparks.is_empty():
		await get_tree().process_frame
	if phase == Phase.ARRIVE:
		_finish()


## The change failed: the cracks close, the reality heals.
func abort() -> void:
	if _tween != null:
		_tween.kill()
	_tween = NelvarExpulsion.real_tween(self)
	_tween.tween_property(_web, "widen", 0.0, 0.4)
	_tween.tween_property(_web, "reach", 0.0, 0.5)
	_tween.tween_method(_put.bind(&"omen"), _param(&"omen"), 0.0, 0.5)
	await _tween.finished
	_finish()


func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.001)
	_time += real
	_material.set_shader_parameter(&"time", _time)
	_shake_camera(real)
	if phase == Phase.COVER:
		# The next map is drawn every few frames only: time crawls, it hardly moves, and it
		# is a whole second map to draw. Not once it fills the screen: it leaves its view then
		# (GameFlow), and the last picture must stay, not an empty one.
		_frame += 1
		if _preview_view != null and _web.widen < 1.0 and _frame % PREVIEW_EVERY == 0:
			_preview_view.render_target_update_mode = SubViewport.UPDATE_ONCE
		_material.set_shader_parameter(&"widen", _web.widen)
		_gather()
		_spark(real)


func _finish() -> void:
	phase = Phase.IDLE
	visible = false
	set_process(false)
	_still()
	_mask_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_web.clear()
	_sparks.clear()
	_player = null
	_camera = null


## Until the cracks come out, light is drawn in to the Wanderer from all round: motes
## flying in from a ring and dying on them.
func _gather() -> void:
	if _web.reach > _art * 20.0:
		return
	for i in 3:
		var from := Vector2.from_angle(randf_range(-PI, PI)) * randf_range(_art * 14.0, _art * 34.0)
		var life := randf_range(0.35, 0.6)
		var color := SPARK if randf() < 0.4 else GLOW
		_sparks.emit(_origin + from, -from / life, color, life, Color(color, 0.25))


## Sparks off the crawling tips, chips off the parting edges, motes rising everywhere.
func _spark(real: float) -> void:
	for tip in _web.tips():
		if randf() < 0.7:
			var fly := Vector2.from_angle(randf_range(-PI, PI)) * randf_range(40.0, 170.0)
			_sparks.emit(tip, fly, SPARK, randf_range(0.2, 0.55),
				Color(GLOW, 0.0), Vector2.ONE, 160.0, 2.0)
	if _web.widen > 0.0:
		for i in int(ceilf(10.0 * minf(_web.widen * 4.0, 1.0))):
			var at := _web.random_point()
			var out := (at - _origin).normalized()
			_sparks.emit(at, out.rotated(randf_range(-0.8, 0.8)) * randf_range(60.0, 260.0), CHIP,
				randf_range(0.4, 0.9), Color(CHIP, 0.0), Vector2.ONE * (2.0 if randf() < 0.3 else 1.0), 240.0, 1.0)
			if randf() < 0.5:
				_sparks.emit(at, out * randf_range(30.0, 120.0), SPARK, randf_range(0.2, 0.45),
					Color(GLOW, 0.0), Vector2.ONE, 0.0, 3.0)
	var screen := _rect.size
	for i in int(randf() < 0.6) + int(randf() < real * 120.0):
		var at := Vector2(randf_range(0.0, screen.x), randf_range(screen.y * 0.2, screen.y))
		_sparks.emit(at, Vector2(0.0, -randf_range(50.0, 170.0)), Color(GLOW, 0.85), randf_range(0.5, 1.1),
			Color(SPARK, 0.0), Vector2(1.0, 3.0))


## The arrival: a ring of sparks and motes from the Wanderer.
func _burst_arrival() -> void:
	_sparks.burst(_origin, 90, Vector2(160.0, 520.0), SPARK, Vector2(0.35, 0.8), Color(GLOW, 0.0), 0.0)
	_sparks.burst(_origin, 50, Vector2(60.0, 200.0), GLOW, Vector2(0.6, 1.2), Color(GLOW, 0.0), -40.0)
	for i in 40:
		var at := _origin + Vector2.from_angle(randf_range(-PI, PI)) * randf_range(10.0, 160.0)
		_sparks.emit(at, Vector2(0.0, -randf_range(40.0, 140.0)), Color(GLOW, 0.9), randf_range(0.6, 1.3),
			Color(SPARK, 0.0), Vector2(1.0, 3.0))


## The camera jumps by whole art pixels, the cracks and sparks with the world under it.
func _shake_camera(real: float) -> void:
	if not is_instance_valid(_camera):
		return
	_shake_wait -= real
	if _shake_wait > 0.0:
		return
	_shake_wait = 1.0 / SHAKE_RATE
	var reach := int(roundf(_shake * GameSettings.camera_shake_scale()))
	var jump := Vector2(randi_range(-reach, reach), randi_range(-reach, reach)) if reach > 0 else Vector2.ZERO
	_camera.offset = jump * WORLD_PIXEL
	_web.position = -jump
	_sparks.position = -jump * _art


func _still() -> void:
	if is_instance_valid(_camera):
		_camera.offset = Vector2.ZERO
	_web.position = Vector2.ZERO
	_sparks.position = Vector2.ZERO


func _slow(tween: Tween) -> void:
	tween.tween_property(Engine, "time_scale", SLOW, SLOW_TIME).set_trans(Tween.TRANS_QUAD) \
		.set_ease(Tween.EASE_OUT)


func _sound(stream: AudioStream, volume: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = &"SFX"
	player.volume_db = volume
	add_child(player)
	return player


func _put(value: float, parameter: StringName) -> void:
	_material.set_shader_parameter(parameter, value)


func _param(parameter: StringName) -> float:
	var value: Variant = _material.get_shader_parameter(parameter)
	return value if value is float else 0.0
