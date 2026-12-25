class_name NelvarTheOneBody
extends Node2D
## The look of the Only One: one figure that the four phases bend out of shape
## instead of four models.
##
##   I   — a hunched humanoid with uneven arms and an empty face; it walks, now and
##         then freezing in a pose no body should take.
##   II  — the limbs come loose: an empty gap opens between shoulder and arm, the
##         arm moves on as if attached. The cracks burn brighter.
##   III — it stretches and squashes in jerks, parts blink out and come back, every
##         movement snaps instead of flowing.
##   IV  — only a humanoid silhouette is left, edges crawling, fragments of the old
##         form inside; it hardly touches the ground.
##
## Throughout, its contours lag behind it: each part leaves its outline where it
## was a moment ago, as if space could not keep up (see _draw_ghosts).
## The boss (NelvarTheOne) sets `pose`, `aim` and `phase`; the origin is the ground
## between its feet.

const ATMOSPHERE := preload("res://locations/void/boss/the_one_body_atmosphere.gd")
const FORM_SHADER := preload("res://locations/void/boss/the_one_form.gdshader")
const WINDOW_SHADER := preload("res://locations/void/boss/the_one_window.gdshader")
## Light it casts on the arena, per phase; sparks rising from its cracks, per phase.
const LIGHT_ENERGY: Array[float] = [0.85, 1.0, 1.15, 1.3]
## The glowing rim along its silhouette, per phase.
const RIM: Array[float] = [0.4, 0.5, 0.6, 0.0]
const SPARKS: Array[int] = [10, 18, 28, 40]
const LIGHT_HEIGHT := 80.0
const TEXEL := NelvarTheOnePainter.TEXEL
const PART_ORDER: Array[String] = ["leg_r", "leg_l", "arm_r", "torso", "head", "arm_l"]
## The parts hung on the torso, and the legs on the hips.
const UPPER_PARTS: Array[String] = ["head", "arm_l", "arm_r"]
const LEGS: Array[String] = ["leg_l", "leg_r"]
## How far behind its part a contour lags, seconds, per phase.
const GHOST_DELAY: Array[float] = [0.09, 0.12, 0.16, 0.22]
const HISTORY_TIME := 0.7
const GLOW_STRENGTH: Array[float] = [0.3, 0.7, 0.85, 1.0]
## Phase II: the empty gap between torso and limbs, texels.
const LIMB_GAP := 5.0

## The current action; see _aim_pose for the list.
var pose := &"idle"
## Direction to the player (world); the body faces it and aims the arms along it.
var aim := Vector2.DOWN
var phase := 0
## Stretch of the left arm (it grows longer when it strikes).
var reach := 1.0
## 1 = solid, 0 = gone (blinking across the arena, dying).
var presence := 1.0

var _form: CanvasGroup
var _rig: Node2D
var _pool: Node2D
var _aura_light: Node2D
var _aura_center := Vector2.ZERO
var _core_position := Vector2.ZERO
var _charge := 0.0
var _hit := 0.0
var _light: PointLight2D
var _flare := 0.0
var _ash: CPUParticles2D
var _sparks: CPUParticles2D
var _window_material: ShaderMaterial
var _shown_phase := -1
var _ghosts: Node2D
var _material: ShaderMaterial
var _sprites := {}
var _glows := {}
var _contours := {}
var _rest := {}
## The pose to move towards, per part (rotation, offset, scale): filled in place each frame.
var _target := {}
var _time := 0.0
var _flip := 1.0
var _flash_tween: Tween
## Pose snapshot used in phase III: updated in jerks (a copy of _target, once taken).
var _snap_time := 0.0
var _snapped := {}
var _has_snapped := false
## Recent global transforms of the parts, oldest first from _history_start: the times, and
## per time one Transform2D per part (in PART_ORDER).
var _history_times := PackedFloat64Array()
var _history_transforms: Array[Transform2D] = []
var _history_start := 0
## Per part: extra lag while its contour "sticks" in place.
var _stutter := {}
var _next_stutter := 2.0
var _vanish := {}
var _next_vanish := 1.0
var _stretch := 1.0
var _next_stretch := 0.6
var _twitch := 0.0
var _twitch_left := 0.0
var _next_twitch := 2.5
var _glitch := 0.0


func _ready() -> void:
	# Keep the atmosphere behind the sprite so the arms and head read through it.
	ATMOSPHERE.prepare()
	_pool = Node2D.new()
	_pool.name = "Pool"
	_pool.z_index = -1
	_pool.draw.connect(_draw_pool)
	add_child(_pool)
	_aura_light = Node2D.new()
	_aura_light.name = "CoronaLight"
	_aura_light.z_index = -1
	var aura_material := CanvasItemMaterial.new()
	aura_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	aura_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_aura_light.material = aura_material
	_aura_light.draw.connect(_draw_aura_light)
	add_child(_aura_light)
	_light = NelvarVoidFx.make_light(NelvarVoidFx.VIOLET, LIGHT_ENERGY[0], 400.0)
	_light.position = Vector2(0.0, -LIGHT_HEIGHT * 0.5)
	add_child(_light)
	# Dark ash drifting off the body, violet sparks rising from the cracks.
	_ash = NelvarVoidFx.spark_emitter(Color(0.04, 0.02, 0.08, 0.9), false)
	_sparks = NelvarVoidFx.spark_emitter(NelvarVoidFx.VIOLET)
	for emitter: CPUParticles2D in [_ash, _sparks]:
		emitter.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		emitter.emission_rect_extents = Vector2(20.0, 52.0)
		emitter.position = Vector2(0.0, -72.0)
		emitter.direction = Vector2(0.0, -1.0)
		emitter.spread = 25.0
		emitter.gravity = Vector2(0.0, -30.0)
		emitter.initial_velocity_min = 10.0
		emitter.initial_velocity_max = 45.0
		emitter.lifetime = 1.6
		emitter.emitting = true
		add_child(emitter)
	_ash.amount = 26
	_sparks.amount = SPARKS[0]
	_sparks.lifetime = 1.1
	_form = CanvasGroup.new()
	_form.name = "Form"
	_form.fit_margin = 16.0
	_form.clear_margin = 16.0
	_material = ShaderMaterial.new()
	_material.shader = FORM_SHADER
	_form.material = _material
	add_child(_form)
	_rig = Node2D.new()
	_rig.name = "Rig"
	_form.add_child(_rig)
	var parts := NelvarTheOnePainter.parts()
	for part_name: String in PART_ORDER:
		var part: NelvarTheOnePainter.Part = parts[part_name]
		var sprite := Sprite2D.new()
		sprite.name = part_name
		sprite.texture = part.texture
		sprite.centered = false
		sprite.offset = -part.pivot
		sprite.scale = Vector2.ONE * TEXEL
		var glow := Sprite2D.new()
		glow.texture = part.glow
		glow.centered = false
		glow.offset = -part.pivot
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		glow.material = add
		sprite.add_child(glow)
		if part.hole != null:
			# The hole in the chest looks into the Void, not at the floor behind it.
			var window := Sprite2D.new()
			window.name = "Window"
			window.texture = part.hole
			window.centered = false
			window.offset = -part.pivot
			_window_material = ShaderMaterial.new()
			_window_material.shader = WINDOW_SHADER
			window.material = _window_material
			sprite.add_child(window)
		_rig.add_child(sprite)
		_sprites[part_name] = sprite
		_glows[part_name] = glow
		_contours[part_name] = part.contour
		_rest[part_name] = {"rotation": 0.0, "offset": Vector2.ZERO, "scale": 1.0}
		_target[part_name] = {"rotation": 0.0, "offset": Vector2.ZERO, "scale": 1.0}
		_snapped[part_name] = {"rotation": 0.0, "offset": Vector2.ZERO, "scale": 1.0}
		_stutter[part_name] = 0.0
		_vanish[part_name] = 0.0
	_ghosts = Node2D.new()
	_ghosts.name = "Contours"
	_ghosts.top_level = true
	_ghosts.draw.connect(_draw_ghosts)
	add_child(_ghosts)
	_update(0.0)


func flash() -> void:
	if _flash_tween != null:
		_flash_tween.kill()
	_hit = 1.0
	_material.set_shader_parameter("flash", _hit)
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "_hit", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Its light flares up for a moment (an attack, a hit, a phase change).
func flare(amount: float) -> void:
	_flare = maxf(_flare, amount)


## A full violet copy of the body where it stands now, fading out (dashes).
func afterimage() -> void:
	var image := Afterimage.new()
	image.top_level = true
	for part_name: String in PART_ORDER:
		var sprite: Sprite2D = _sprites[part_name]
		image.parts.append([sprite.texture, sprite.global_transform, sprite.offset])
	image.z_index = -1
	add_child(image)


class Afterimage:
	extends Node2D
	var parts: Array = []
	var age := 0.0
	const LIFE := 0.4

	func _process(delta: float) -> void:
		age += delta
		if age >= LIFE:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var fade := 1.0 - age / LIFE
		for part: Array in parts:
			draw_set_transform_matrix(part[1])
			draw_texture(part[0], part[2], Color(0.55, 0.3, 1.0, 0.55 * fade))
		draw_set_transform_matrix(Transform2D.IDENTITY)


## The body convulses for `duration`: everything jerks, contours lag far behind.
func glitch(duration: float) -> void:
	_glitch = maxf(_glitch, duration)


func _process(delta: float) -> void:
	_update(delta)


func _update(delta: float) -> void:
	_time += delta
	_glitch = maxf(0.0, _glitch - delta)
	_flare = maxf(0.0, _flare - delta * 2.5)
	var charge_target := 0.0
	if pose == &"windup":
		charge_target = 1.0
	elif pose == &"cast":
		charge_target = 0.62
	_charge = lerpf(_charge, charge_target, 1.0 - exp(-delta * 9.0))
	if absf(aim.x) > 0.15:
		_flip = signf(aim.x)
	_update_quirks(delta)
	_aim_pose()
	var targets := _target
	# Phase III and convulsions: the pose jumps in steps instead of flowing.
	var jerky := phase >= 2 or _glitch > 0.0
	if jerky:
		_snap_time -= delta
		if _snap_time <= 0.0 or not _has_snapped:
			for part_name: String in PART_ORDER:
				(_snapped[part_name] as Dictionary).merge(_target[part_name], true)
			_has_snapped = true
			_snap_time = 0.11 if phase >= 2 else 0.06
		targets = _snapped
	var rate := 1.0 - exp(-(40.0 if jerky else 13.0) * delta)
	for part_name: String in PART_ORDER:
		var target: Dictionary = targets[part_name]
		var rest: Dictionary = _rest[part_name]
		rest["rotation"] = lerp_angle(rest["rotation"], target["rotation"], rate)
		rest["offset"] = (rest["offset"] as Vector2).lerp(target["offset"], rate)
		rest["scale"] = lerpf(rest["scale"], target["scale"], rate)
	_apply()
	_record()
	_ghosts.queue_redraw()


## Places the parts: torso on the hips, head and arms on the torso, legs below.
func _apply() -> void:
	var hover := 0.0
	if phase >= 3:
		hover = -14.0 + 3.0 * sin(_time * 2.1)
	_rig.scale = Vector2(_flip / sqrt(_stretch), _stretch)
	_rig.position = Vector2(0.0, hover)
	if _glitch > 0.0:
		_rig.position += Vector2(randf_range(-4.0, 4.0), randf_range(-3.0, 3.0)).round()
	if _hit > 0.12:
		var kick := -_flip if _hit > 0.45 else _flip
		_rig.position.x += kick * TEXEL
	var torso: Sprite2D = _sprites["torso"]
	var torso_rest: Dictionary = _rest["torso"]
	torso.position = Vector2(0.0, -NelvarTheOnePainter.HIP_HEIGHT) + torso_rest["offset"]
	torso.rotation = torso_rest["rotation"]
	torso.scale = Vector2.ONE * TEXEL * Vector2(1.0, torso_rest["scale"])
	var torso_transform := _rig.transform * torso.transform
	_core_position = torso_transform * NelvarTheOnePainter.CORE_FROM_HIP
	_aura_center = _core_position + Vector2(0.0, -10.0)
	var gap := Vector2.ZERO
	if phase >= 1:
		gap = Vector2(LIMB_GAP, -1.5) * TEXEL
	for part_name: String in UPPER_PARTS:
		var sprite: Sprite2D = _sprites[part_name]
		var rest: Dictionary = _rest[part_name]
		var anchor := NelvarTheOnePainter.NECK
		if part_name == "arm_l":
			anchor = NelvarTheOnePainter.SHOULDER_L + gap
		elif part_name == "arm_r":
			anchor = NelvarTheOnePainter.SHOULDER_R + Vector2(-gap.x, gap.y)
		anchor.y *= torso_rest["scale"]
		sprite.position = torso.position + anchor.rotated(torso.rotation) + rest["offset"]
		sprite.rotation = torso.rotation + rest["rotation"]
		var length: float = rest["scale"] * (reach if part_name == "arm_l" else 1.0)
		sprite.scale = Vector2.ONE * TEXEL * Vector2(1.0, length)
	for part_name: String in LEGS:
		var sprite: Sprite2D = _sprites[part_name]
		var rest: Dictionary = _rest[part_name]
		var hip := NelvarTheOnePainter.HIP_L if part_name == "leg_l" else NelvarTheOnePainter.HIP_R
		if phase >= 1:
			hip.y += 1.5 * TEXEL
		sprite.position = Vector2(0.0, -NelvarTheOnePainter.HIP_HEIGHT) + hip + rest["offset"]
		sprite.rotation = rest["rotation"]
		sprite.scale = Vector2.ONE * TEXEL * Vector2(1.0, rest["scale"])
	# Visibility: parts blinking out (III), dangling legs and the silhouette (IV).
	for part_name: String in PART_ORDER:
		var sprite: Sprite2D = _sprites[part_name]
		var alpha := 0.0 if _vanish[part_name] > 0.0 else 1.0
		if phase >= 3 and part_name.begins_with("leg"):
			alpha *= 0.4
		sprite.self_modulate.a = alpha
		var glow: Sprite2D = _glows[part_name]
		var strength: float = GLOW_STRENGTH[phase]
		strength *= 0.75 + 0.25 * sin(_time * 3.0 + part_name.length())
		strength += _flare * 0.32 + _charge * (0.82 if part_name == "arm_l" else 0.36)
		glow.modulate.a = alpha * minf(strength, 1.0)
	_form.modulate.a = presence
	_pool.queue_redraw()
	_aura_light.queue_redraw()
	NelvarVoidFx.set_energy(_light, (LIGHT_ENERGY[phase] * (0.85 + 0.15 * sin(_time * 2.3)) + _flare) * presence)
	_light.position.y = _rig.position.y - LIGHT_HEIGHT
	if _shown_phase != phase:
		_shown_phase = phase
		_sparks.amount = SPARKS[phase]
		_sparks.color = NelvarVoidFx.PALE if phase >= 3 else NelvarVoidFx.VIOLET
	_ash.emitting = presence > 0.3
	_sparks.emitting = presence > 0.3
	if _window_material != null:
		_window_material.set_shader_parameter("time", _time)
		_window_material.set_shader_parameter("charge", clampf(_charge * 0.8 + _flare * 0.42, 0.0, 1.0))
		_window_material.set_shader_parameter("visibility", _sprites["torso"].self_modulate.a)
	_material.set_shader_parameter("time", _time)
	_material.set_shader_parameter("flash", _hit)
	var split := 0.65 if phase == 2 else 0.3 if phase == 3 else 0.0
	_material.set_shader_parameter("split", maxf(split, maxf(_hit, 0.8 if _glitch > 0.0 else 0.0)))
	_material.set_shader_parameter("void_amount", 1.0 if phase >= 3 else 0.0)
	_material.set_shader_parameter("rim_amount", clampf(RIM[phase] * (0.8 + 0.2 * sin(_time * 3.0)) + _flare * 0.3, 0.0, 1.0))
	var crawl := 0.0
	if phase >= 3:
		crawl = 1.0
	elif phase >= 2:
		crawl = 0.28
	if _glitch > 0.0:
		crawl = 1.0
	_material.set_shader_parameter("distort", crawl)


## The pose to move towards (_target): rotation, offset and length per part.
func _aim_pose() -> void:
	var t := _time
	var local_aim := Vector2(aim.x * _flip, aim.y).normalized()
	var aim_angle := local_aim.angle() - PI / 2.0
	var result := _target
	for part_name: String in PART_ORDER:
		var part: Dictionary = result[part_name]
		part["rotation"] = 0.0
		part["offset"] = Vector2.ZERO
		part["scale"] = 1.0
	# Hunched by default, the head hanging aside.
	result["torso"]["rotation"] = 0.14 + 0.03 * sin(t * 1.3)
	result["torso"]["offset"] = Vector2(0.0, roundf(sin(t * 1.7)) * TEXEL * 0.5)
	result["head"]["rotation"] = 0.42 + _twitch
	# Rotation > 0 swings a hanging limb backwards (away from the player it faces).
	result["arm_l"]["rotation"] = -0.08 + 0.05 * sin(t * 1.1)
	result["arm_r"]["rotation"] = 0.12 + 0.04 * sin(t * 1.4 + 1.0)
	result["leg_l"]["rotation"] = -0.14
	result["leg_r"]["rotation"] = 0.12
	match pose:
		&"walk":
			var swing := sin(t * 6.5)
			result["leg_l"]["rotation"] = 0.38 * swing
			result["leg_r"]["rotation"] = -0.38 * swing
			result["arm_l"]["rotation"] = -0.08 - 0.12 * swing
			result["arm_r"]["rotation"] = 0.12 + 0.2 * swing
			result["torso"]["offset"] = Vector2(0.0, -absf(swing) * TEXEL)
		&"windup":
			result["torso"]["rotation"] = -0.2
			result["torso"]["scale"] = 0.9
			result["arm_l"]["rotation"] = 1.0
			result["arm_r"]["rotation"] = 0.7
			result["leg_l"]["rotation"] = 0.3
			result["leg_r"]["rotation"] = -0.4
			result["head"]["rotation"] = 0.9
		&"dash":
			result["torso"]["rotation"] = 0.55
			result["arm_l"]["rotation"] = 1.35
			result["arm_r"]["rotation"] = 1.1
			result["leg_l"]["rotation"] = 0.7
			result["leg_r"]["rotation"] = 0.9
			result["head"]["rotation"] = 0.15
		&"cast":
			result["torso"]["rotation"] = -0.05
			result["arm_l"]["rotation"] = -2.6 + 0.1 * sin(t * 9.0)
			result["arm_r"]["rotation"] = 2.7 + 0.1 * sin(t * 8.0)
			result["head"]["rotation"] = -0.35
		&"swipe":
			result["torso"]["rotation"] = 0.35
			result["arm_l"]["rotation"] = aim_angle
			result["arm_r"]["rotation"] = 0.6
			result["head"]["rotation"] = 0.8
		&"spread":
			result["torso"]["rotation"] = 0.0
			result["arm_l"]["rotation"] = -1.55 + 0.08 * sin(t * 4.0)
			result["arm_r"]["rotation"] = 1.55 - 0.08 * sin(t * 4.0)
			result["head"]["rotation"] = 0.0
			result["leg_l"]["rotation"] = 0.2
			result["leg_r"]["rotation"] = -0.2
	# Phase II: loose limbs keep swaying on their own.
	if phase >= 1:
		result["arm_l"]["offset"] = Vector2(sin(t * 2.3), cos(t * 1.9)) * TEXEL
		result["arm_r"]["offset"] = Vector2(cos(t * 2.1), sin(t * 2.7)) * TEXEL
	if _glitch > 0.0:
		for part_name: String in PART_ORDER:
			result[part_name]["rotation"] += randf_range(-0.5, 0.5)


## Unnatural twitches (I+), contours sticking (all), stretching and parts blinking
## out (III+).
func _update_quirks(delta: float) -> void:
	_next_twitch -= delta
	_twitch_left -= delta
	if _twitch_left <= 0.0:
		_twitch = 0.0
	if _next_twitch <= 0.0:
		_twitch = [-1.1, 0.9, 1.4][randi() % 3]
		_twitch_left = randf_range(0.25, 0.5)
		_next_twitch = randf_range(2.0, 4.5)
	_next_stutter -= delta
	for part_name: String in PART_ORDER:
		_stutter[part_name] = maxf(0.0, _stutter[part_name] - delta)
		_vanish[part_name] = maxf(0.0, _vanish[part_name] - delta)
	if _next_stutter <= 0.0:
		_stutter[PART_ORDER.pick_random()] = randf_range(0.3, 0.5)
		_next_stutter = randf_range(0.8, 2.2) / (1.0 + phase * 0.6)
	if phase < 2:
		_stretch = 1.0
		return
	_next_vanish -= delta
	if _next_vanish <= 0.0:
		_vanish[PART_ORDER.pick_random()] = randf_range(0.1, 0.18)
		_next_vanish = randf_range(0.5, 1.1)
	_next_stretch -= delta
	if _next_stretch <= 0.0:
		_stretch = [0.8, 1.0, 1.0, 1.25][randi() % 4]
		_next_stretch = randf_range(0.35, 0.8)


func _record() -> void:
	_history_times.append(_time)
	for part_name: String in PART_ORDER:
		_history_transforms.append((_sprites[part_name] as Sprite2D).global_transform)
	while _history_times.size() - _history_start > 2 and _time - _history_times[_history_start] > HISTORY_TIME:
		_history_start += 1
	# What is forgotten is cut off now and then, not every frame.
	if _history_start >= 64:
		_history_times = _history_times.slice(_history_start)
		_history_transforms = _history_transforms.slice(_history_start * PART_ORDER.size())
		_history_start = 0


## Each part's contour, drawn where the part was `delay` seconds ago.
func _draw_ghosts() -> void:
	if _history_times.is_empty() or presence <= 0.01 and phase < 3:
		return
	var newest := (_history_times.size() - 1) * PART_ORDER.size()
	for part in PART_ORDER.size():
		var part_name := PART_ORDER[part]
		var delay: float = GHOST_DELAY[phase] + _stutter[part_name] + (0.15 if _glitch > 0.0 else 0.0)
		var then := _transform_at(part, delay)
		var now := _history_transforms[newest + part]
		var drift := then.origin.distance_to(now.origin) + absf(then.get_rotation() - now.get_rotation()) * 40.0
		# Keep the contours subdued beside the bright rim and orbiting shards.
		var alpha := clampf((drift - 1.5) * 0.045, 0.0, 0.5)
		if phase >= 3:
			alpha = maxf(alpha, 0.22)
			var jitter := NelvarPixelArt.hash01(part_name.length(), int(_time * 12.0), 0xD0)
			then.origin.x += roundf(jitter * 2.0 - 1.0) * TEXEL
		alpha *= maxf(presence, 0.35)
		var sprite: Sprite2D = _sprites[part_name]
		_ghosts.draw_set_transform_matrix(then)
		_ghosts.draw_texture(_contours[part_name], sprite.offset, Color(1.0, 1.0, 1.0, alpha))
	_ghosts.draw_set_transform_matrix(Transform2D.IDENTITY)


## Where part `part` (index in PART_ORDER) was `delay` seconds ago (or as long ago as is known).
func _transform_at(part: int, delay: float) -> Transform2D:
	var wanted := _time - delay
	var parts := PART_ORDER.size()
	for i in range(_history_times.size() - 1, _history_start - 1, -1):
		if _history_times[i] <= wanted:
			return _history_transforms[i * parts + part]
	return _history_transforms[_history_start * parts + part]


## The ground and corona use separate dark and additive layers.
func _draw_pool() -> void:
	if presence > 0.01:
		ATMOSPHERE.draw_shadow(_pool, _aura_center, _time, phase, presence,
			clampf(_flare, 0.0, 1.0), _rig.position)


func _draw_aura_light() -> void:
	if presence > 0.01:
		ATMOSPHERE.draw_light(_aura_light, _aura_center, _core_position, _time, phase, presence,
			clampf(_flare, 0.0, 1.0), _charge)
