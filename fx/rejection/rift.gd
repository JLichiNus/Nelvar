class_name NelvarRift
extends Node2D
## One rift of a tearing reality (NelvarRifts): it snaps open as a crack, widens into a
## jagged tear with the Void behind it and keeps growing as the Rejection nears. Only a
## sign: nothing falls into it. The picture is rift.gdshader.

const SHADER := preload("res://fx/rejection/rift.gdshader")
const CRACK_SOUND := preload("res://assets/audio/sfx/rejection_rift_open.wav")
const PIXEL := NelvarPixelArt.PIXEL
## Seconds the crack takes to run its length, then to open into a tear.
const SNAP_TIME := 0.22
const OPEN_TIME := 0.75
## A rift grows by this share more as the rupture runs to its end.
const GROWTH := 0.5
## Art pixels round the rift for its cracks and the light it spills.
const PADDING := 8.0
## The Void behind a rift moves at this share of the camera's speed: it lies deep.
const DEPTH := 0.85
const MOTE_COLOR := Color(0.72, 0.56, 1.0)
const CHIP_COLOR := Color(0.1, 0.05, 0.16)

## Its half-length and widest half-width once open, art pixels (before the growth).
var half_length := 10.0
var half_width := 3.0
var axis := Vector2.RIGHT
var salt := 0.0
## Seconds since it began to open.
var age := 0.0

var _material: ShaderMaterial
var _extent := 0.0
var _motes: CPUParticles2D


func setup(length: float, width: float, direction: Vector2, rift_salt: float) -> void:
	half_length = length
	half_width = width
	axis = direction.normalized()
	salt = rift_salt


func _ready() -> void:
	# Over the ground and what lies flat on it (World, -10), under the actors and props (0).
	z_index = -5
	# A rift's art pixels sit on the world's grid.
	position = position.snapped(Vector2.ONE * PIXEL)
	var grown := half_length * (1.0 + GROWTH)
	_extent = ceilf((grown + grown * 0.45 + _crack_length(1.0) + PADDING) * 2.0 / 2.0) * 2.0
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"extent", _extent)
	_material.set_shader_parameter(&"axis", axis)
	_material.set_shader_parameter(&"salt", salt)
	material = _material
	_motes = _make_motes()
	add_child(_motes)
	NelvarOneShotSound.play(self, CRACK_SOUND, global_position, -4.0, randf_range(0.85, 1.15), 0.08)
	if get_parent().has_method(&"kick"):
		get_parent().call(&"kick", position, half_length)
	NelvarPixelBurst.spawn(get_parent(), position, CHIP_COLOR, 10, Vector2(40.0, 110.0), 0.5, 160.0, 260.0)
	NelvarPixelBurst.spawn(get_parent(), position, MOTE_COLOR, 8, Vector2(20.0, 70.0), 0.7, 120.0, 60.0)


## One frame of the rupture: `progress` 0..1 to the Rejection, `beat` the meter's beat,
## `camera` the screen's centre in the world, `target` the Wanderer.
func advance(delta: float, progress: float, beat: float, camera: Vector2, target: Vector2) -> void:
	age += delta
	var growth := 1.0 + GROWTH * progress
	var snap := clampf(age / SNAP_TIME, 0.0, 1.0)
	var opening := clampf((age - SNAP_TIME) / OPEN_TIME, 0.0, 1.0)
	opening = 1.0 + 2.2 * pow(opening - 1.0, 3.0) + 1.2 * pow(opening - 1.0, 2.0) if opening > 0.0 else 0.0
	_material.set_shader_parameter(&"half_length", half_length * growth * (0.3 + 0.7 * snap))
	_material.set_shader_parameter(&"half_width", half_width * growth * opening)
	_material.set_shader_parameter(&"crack", _crack_length(snap) * growth)
	_material.set_shader_parameter(&"time", age + salt * 10.0)
	_material.set_shader_parameter(&"beat", beat)
	_material.set_shader_parameter(&"dread", progress)
	var middle := (global_position / PIXEL).floor()
	_material.set_shader_parameter(&"deep", middle - (camera * DEPTH / PIXEL).floor())
	var to_target := target - global_position
	_material.set_shader_parameter(&"look", to_target.normalized() if to_target.length() > 1.0 else Vector2.DOWN)
	_motes.emitting = opening > 0.3


func _draw() -> void:
	var side := _extent * PIXEL
	draw_rect(Rect2(Vector2.ONE * -side / 2.0, Vector2.ONE * side), Color.WHITE)


func _crack_length(snap: float) -> float:
	return (3.0 + half_length * 0.5) * snap


## Violet motes rising out of the tear and fading.
func _make_motes() -> CPUParticles2D:
	var motes := CPUParticles2D.new()
	motes.name = "Motes"
	motes.amount = int(clampf(half_length * 0.8, 4.0, 18.0))
	motes.lifetime = 1.6
	motes.emitting = false
	motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_POINTS
	var points := PackedVector2Array()
	for i in 9:
		var along := (i / 8.0 - 0.5) * 1.4 * half_length * PIXEL
		points.append((axis * along).snapped(Vector2.ONE * PIXEL))
	motes.emission_points = points
	motes.direction = Vector2.UP
	motes.spread = 25.0
	motes.initial_velocity_min = 8.0
	motes.initial_velocity_max = 26.0
	motes.gravity = Vector2(0.0, -18.0)
	motes.scale_amount_min = PIXEL
	motes.scale_amount_max = PIXEL
	var fade := Gradient.new()
	fade.set_color(0, MOTE_COLOR)
	fade.set_color(1, Color(MOTE_COLOR, 0.0))
	motes.color_ramp = fade
	# Over the actors: the motes rise in front of what stands by the rift.
	motes.z_as_relative = false
	motes.z_index = 18
	return motes
