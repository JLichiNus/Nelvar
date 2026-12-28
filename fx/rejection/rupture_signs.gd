class_name NelvarRuptureSigns
extends Node
## What every tearing reality has in common (GDD §1.2), whatever its expulsion shows on the
## ground: the screen's edges beating violet with the meter and violet streaks rising from the
## ground (rupture_vignette.gdshader), a low loop swelling, the camera trembling harder and
## harder and kicking when asked (kick()). A child of the expulsion (NelvarExpulsion).
##
## The camera is left alone once the Rejection begins: it is the expulsion's and the tear's.

const VIGNETTE := preload("res://fx/rejection/rupture_vignette.gdshader")
## World units per art pixel.
const PIXEL := NelvarPixelArt.PIXEL
## The loop's volume at the rupture's start and end, dB.
const VOLUME := Vector2(-28.0, -5.0)
## The camera's tremble at the end, and a kick, in art pixels.
const TREMBLE := 1.6
const KICK := 2.5
const KICK_TIME := 0.3
const SHAKE_RATE := 30.0
## Screen layer of the vignette: over the world, under the tear and the HUD.
const VIGNETTE_LAYER := 2
## Not GameSettings: the tests compile this before the autoloads exist.
const GameSettingsScript := preload("res://core/game_settings.gd")

## The meter's beat now, 0..1 (NelvarRifts.beat()).
var pulse := 0.0

var _rejection: NelvarRejection
var _stream: AudioStreamWAV
var _vignette: ShaderMaterial
var _loop: AudioStreamPlayer
var _kick := 0.0
var _shake_wait := 0.0
var _time := 0.0


## `stream` is played as a seamless loop.
func setup(rejection: NelvarRejection, stream: AudioStreamWAV) -> void:
	_rejection = rejection
	_stream = stream


func _ready() -> void:
	name = "Signs"
	var layer := CanvasLayer.new()
	layer.name = "RuptureVignette"
	layer.layer = VIGNETTE_LAYER
	add_child(layer)
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette = ShaderMaterial.new()
	_vignette.shader = VIGNETTE
	rect.material = _vignette
	layer.add_child(rect)
	_loop = AudioStreamPlayer.new()
	_loop.stream = NelvarSoundLoop.of(_stream)
	_loop.bus = &"SFX"
	_loop.volume_db = VOLUME.x
	add_child(_loop)
	_loop.play()


func _exit_tree() -> void:
	var player := _rejection.player if _rejection != null else null
	# Healed by the console the reality is no longer tearing as this goes.
	if is_instance_valid(player) and _rejection.phase != NelvarRejection.Phase.REJECTED:
		player.camera.offset = Vector2.ZERO


## The camera jolts and settles.
func kick() -> void:
	_kick = 1.0


func _process(delta: float) -> void:
	var progress := _rejection.rupture_progress()
	pulse = NelvarRifts.beat(_rejection.rupture_time, progress)
	_time += delta
	var viewport := get_viewport()
	var art := PIXEL * viewport.get_canvas_transform().get_scale().x \
		* viewport.get_final_transform().get_scale().x
	var view := NelvarViewRect.of(viewport)
	_vignette.set_shader_parameter(&"amount", minf(progress * 3.0, 1.0) * (0.35 + 0.25 * progress))
	_vignette.set_shader_parameter(&"beat", pulse)
	_vignette.set_shader_parameter(&"pixel", maxf(roundf(art), 1.0))
	_vignette.set_shader_parameter(&"streaks", minf(progress * 1.6, 1.0))
	_vignette.set_shader_parameter(&"world", (view.position / PIXEL).floor())
	_vignette.set_shader_parameter(&"time", _time)
	_loop.volume_db = lerpf(VOLUME.x, VOLUME.y, sqrt(progress))
	_loop.pitch_scale = lerpf(0.9, 1.15, progress) * maxf(Engine.time_scale, 0.25)
	_shake(delta, progress)


func _shake(delta: float, progress: float) -> void:
	var player := _rejection.player
	if not is_instance_valid(player) or _rejection.phase != NelvarRejection.Phase.RUPTURE:
		return
	_kick = maxf(_kick - delta / KICK_TIME, 0.0)
	_shake_wait -= delta
	if _shake_wait > 0.0:
		return
	_shake_wait = 1.0 / SHAKE_RATE
	var reach := (TREMBLE * progress * progress + KICK * _kick) * GameSettingsScript.camera_shake_scale()
	player.camera.offset = Vector2(roundf(randf_range(-reach, reach)), roundf(randf_range(-reach, reach))) * PIXEL
