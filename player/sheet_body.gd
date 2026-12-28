@abstract
class_name NelvarSheetBody
extends NelvarWandererBody
## A Wanderer's body drawn from a 3D model as one sprite (the Sculptor, the Frostbound): one
## sheet per animation, a row per view (VIEWS), a column per frame. The body does not
## mirror: it looks at the cursor by the nearest view.
## Standing it plays `idle`, moving either way `move`. A body with a `tilt` sheet leans
## between them smoothly: its lean is a vector in the body's own frame (x — the way it looks,
## y — to its right) that runs toward the way it moves (or back to zero) over TILT_TIME, and
## while it is shorter than full, the sprite holds the `tilt` frame for that much lean (the
## frames are the lean's steps, evenly between the two), so tapping a key does not snap the
## body over. A body that also has `move_b`, `move_l`, `move_r` (and their `tilt_b`, …) leans
## the way it goes: backing away it leans back, sideways it leans aside; turning from one to
## another, the lean passes through the steps between.
## Attacks (play_attack()) play over
## them and go back when done; a higher priority is not cut by a lower one. `hurt` (the
## lowest) is cut by any attack. Animations in held_attacks() wait on their last frame
## till stop_attack(). Death plays `death` and fades the body to DEAD_COLOR.
##
## The SpriteFrames are cut from the sheets the first time they are needed (frames()) and
## live as long as the game. The flash (flash()) is a shader on the sprite, not the
## modulate: the modulate blinks with mutations.
##
## A concrete body tells its animations: sheet_path(), frame_size(), frame_counts(),
## frame_rates(), attack_priority(), rate_scaled(), held_attacks().

const BASES: Array[StringName] = [&"idle", &"move", &"death"]
const LOOPS: Array[StringName] = [&"idle", &"move", &"move_b", &"move_l", &"move_r"]
## The ways a body may lean while it moves, by the angle from where it looks: suffixes of
## the `move` and `tilt` sheets.
const LEAN_SIDES: Array[String] = ["", "_r", "_b", "_l"]
## A body with a `tilt` sheet leans from idle to move (and back) over this long.
const TILT_TIME := 0.2
## Death fades the body to DEAD_COLOR over this long.
const DEATH_FADE := 1.1
const FLASH_SHADER := preload("res://player/sheet_flash.gdshader")

## Sheet path pattern -> its SpriteFrames, for the whole game.
static var _cache := {}

## The current attack animation; empty — none.
var attack := &""
var _attack_rate := 1.0
var _dead := false
var _flash_tween: Tween
var _material: ShaderMaterial
var _hide_shadow := false
## The lean in the body's own frame (x — ahead, y — to its right): zero upright, length 1 —
## leaning as in move; only for a body with a `tilt` sheet.
var _lean := Vector2.ZERO
## The idle/move cycle's frame when the tilt took over: it goes on from there after.
var _loop_frame := 0
var _loop_progress := 0.0

@onready var sprite: AnimatedSprite2D = $Sprite


## The sheets: a pattern with %s for the animation.
@abstract func sheet_path() -> String
## One frame on a sheet, pixels.
@abstract func frame_size() -> Vector2i
## Animation -> frames (every animation the sheets have, bases included).
@abstract func frame_counts() -> Dictionary
## Animation -> frames a second.
@abstract func frame_rates() -> Dictionary
## Attack animation -> priority.
@abstract func attack_priority() -> Dictionary


## Attacks that speed up with the rate of attacks.
func rate_scaled() -> Array[StringName]:
	return []


## Attacks that wait on their last frame till stop_attack() (a stance).
func held_attacks() -> Array[StringName]:
	return []


## The files of the sheets, one per animation.
func sheets() -> Array[String]:
	var files: Array[String] = []
	for base: StringName in frame_counts():
		files.append(sheet_path() % base)
	return files


## Every animation in every view, cut from the sheets.
func frames() -> SpriteFrames:
	return cut_sheets(sheet_path(), frame_counts(), frame_rates(), frame_size())


## The SpriteFrames of the sheets `path` (a pattern with %s for the animation): `counts`
## frames of `size` at `rates` per animation, a row per view. Cut once for the whole game.
static func cut_sheets(path: String, counts: Dictionary, rates: Dictionary, size: Vector2i) -> SpriteFrames:
	if _cache.has(path):
		return _cache[path]
	var built := SpriteFrames.new()
	built.remove_animation(&"default")
	for base: StringName in counts:
		var sheet := load(path % base) as Texture2D
		var count: int = counts[base]
		for row in VIEWS:
			var animation := StringName("%s_%d" % [base, row])
			built.add_animation(animation)
			built.set_animation_speed(animation, rates[base])
			built.set_animation_loop(animation, base in LOOPS)
			for i in count:
				var atlas := AtlasTexture.new()
				atlas.atlas = sheet
				atlas.region = Rect2(Vector2(i * size.x, row * size.y), size)
				built.add_frame(animation, atlas)
	_cache[path] = built
	return built


func sprites() -> Array[AnimatedSprite2D]:
	return [sprite]


func _ready() -> void:
	super()
	sprite.sprite_frames = frames()
	sprite.animation_finished.connect(_on_animation_finished)
	_material = ShaderMaterial.new()
	_material.shader = FLASH_SHADER
	_material.set_shader_parameter(&"hide_shadow", _hide_shadow)
	sprite.material = _material
	_play(&"idle")


## The ground shadow baked into the sheets (if any) is not drawn: for a body standing on a
## shadow of its own (the Wanderer choice in the menu).
func hide_baked_shadow() -> void:
	_hide_shadow = true
	if _material != null:
		_material.set_shader_parameter(&"hide_shadow", true)


func animate(direction: Vector2, aim_direction: Vector2, _airborne: bool, _running: bool) -> void:
	if _dead:
		return
	if aim_direction.length_squared() > 0.0001:
		view = view_for(aim_direction)
	var moving := direction.length_squared() > 0.01
	var tilts := frame_counts().has(&"tilt")
	if tilts:
		var look := aim_direction.angle() if aim_direction.length_squared() > 0.0001 else 0.0
		var target := direction.normalized().rotated(-look) if moving else Vector2.ZERO
		_lean = _lean.move_toward(target, get_physics_process_delta_time() / TILT_TIME)
	if attack != &"":
		_play(attack)
		return
	if not tilts:
		_play(&"move" if moving else &"idle")
		return
	var amount := _lean.length()
	if amount < 0.001:
		_play(&"idle")
	elif amount >= 0.999:
		_play(StringName("move" + lean_side()))
	else:
		_show_tilt(amount)


## How far the body leans now: 0 upright, 1 as in move.
func tilt() -> float:
	return _lean.length()


## Which way it leans: "" ahead, "_b" back, "_l" / "_r" to its left / right — or "" for a
## body with only the one `move`.
func lean_side() -> String:
	if not frame_counts().has(&"move_b"):
		return ""
	var quarter := posmod(roundi(_lean.angle() / (PI / 2.0)), 4)
	return LEAN_SIDES[quarter]


# The `tilt` frame for the lean now, held (not played): its frames are the lean's steps.
func _show_tilt(amount: float) -> void:
	var base := "tilt" + lean_side()
	var count: int = frame_counts()[StringName(base)]
	var index := clampi(roundi(amount * (count + 1)) - 1, 0, count - 1)
	var animation := StringName("%s_%d" % [base, view])
	var current := String(sprite.animation)
	if StringName(current.substr(0, current.rfind("_"))) in LOOPS:
		_loop_frame = sprite.frame
		_loop_progress = sprite.frame_progress
	if sprite.animation != animation:
		sprite.animation = animation
	sprite.pause()
	sprite.frame = index


## The sprite flares `color` and fades back over `time` (a hit taken, a layer grown).
func flash(color: Color, strength := 1.0, time := 0.18) -> void:
	if _material == null:
		return
	if _flash_tween != null:
		_flash_tween.kill()
	_material.set_shader_parameter(&"flash_color", color)
	_material.set_shader_parameter(&"flash", strength)
	_flash_tween = create_tween()
	_flash_tween.tween_method(func(value: float) -> void: _material.set_shader_parameter(&"flash", value),
		strength, 0.0, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func play_attack(animation_name: StringName) -> void:
	var priority := attack_priority()
	if _dead or not priority.has(animation_name):
		return
	if attack != &"" and priority[attack] > priority[animation_name]:
		return
	attack = animation_name
	sprite.speed_scale = _attack_rate if attack in rate_scaled() else 1.0
	_play(attack, true)


func set_attack_rate(rate: float) -> void:
	_attack_rate = rate
	if attack in rate_scaled():
		sprite.speed_scale = rate


## Back to idle at once (a stance was called off).
func stop_attack() -> void:
	attack = &""
	sprite.speed_scale = 1.0
	_play(&"idle")


func die() -> void:
	attack = &""
	_dead = true
	sprite.speed_scale = 1.0
	_play(&"death", true)
	stop_tween()
	position = rest_position
	scale = _rest_scale
	_restart_tween().tween_property(self, "modulate", DEAD_COLOR, DEATH_FADE) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func recover() -> void:
	_dead = false
	super()


# Animation `base` in the current view. A change of view goes on from the same frame;
# another animation (or `restart`) starts from the beginning.
func _play(base: StringName, restart := false) -> void:
	var animation := StringName("%s_%d" % [base, view])
	if sprite.animation == animation and not restart:
		if sprite.is_playing() or not base in LOOPS:
			return
	var current := String(sprite.animation)
	var current_base := StringName(current.substr(0, current.rfind("_")))
	# The same animation in another view; idle and move are one cycle: going between them
	# keeps the phase, and so does a lean between them (tilt).
	var same := current_base == base or (base in LOOPS and current_base in LOOPS)
	var frame := sprite.frame
	var progress := sprite.frame_progress
	if base in LOOPS and String(current_base).begins_with("tilt"):
		same = true
		frame = _loop_frame
		progress = _loop_progress
	sprite.play(animation)
	if restart:
		sprite.set_frame_and_progress(0, 0.0)
	elif same:
		sprite.set_frame_and_progress(mini(frame, int(frame_counts()[base]) - 1), progress)


# The attack has played out: back to idle. A held one waits on its last frame.
func _on_animation_finished() -> void:
	if attack != &"" and not attack in held_attacks():
		stop_attack()
