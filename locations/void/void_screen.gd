class_name NelvarVoidScreen
extends CanvasLayer
## Screen effects of the Void fight: shockwaves from a point in the world, the
## picture tearing (glitch), a flash, and slow motion. The full-screen pass is only
## drawn while one of them runs; a shockwave alone redraws only the ring it bends. Found by others through the group "void_screen"
## (see NelvarVoidFx).

const GameSettingsScript := preload("res://core/game_settings.gd")
const SHADER := preload("res://locations/void/void_screen.gdshader")
const SHOCK_TIME := 0.75
## Sides of the ring mesh. Its outer corners stand out a little, so the sides between them
## still clear the wave.
const RING_SIDES := 96

var _rect: ColorRect
var _ring: MeshInstance2D
var _material: ShaderMaterial
var _time := 0.0
var _shock_at := Vector2.ZERO
var _shock_age := 99.0
var _shock_power := 0.0
var _glitch_left := 0.0
var _glitch_power := 0.0
var _flash_tween: Tween
var _flash := 0.0
var _slow_until := 0.0
var _base_time_scale := 1.0


func _ready() -> void:
	add_to_group("void_screen")
	layer = 1
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_rect.material = _material
	_rect.visible = false
	add_child(_rect)
	_ring = MeshInstance2D.new()
	_ring.mesh = _ring_mesh()
	_ring.material = _material
	_ring.visible = false
	add_child(_ring)
	# The shader places it: the mesh's own bounds say nothing.
	RenderingServer.canvas_item_set_custom_rect(_ring.get_canvas_item(), true,
		Rect2(-1.0e5, -1.0e5, 2.0e5, 2.0e5))


## A closed band of directions; void_screen.gdshader puts its edges around the wave.
static func _ring_mesh() -> ArrayMesh:
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in RING_SIDES + 1:
		var direction := Vector2.from_angle(TAU * i / RING_SIDES)
		points.append_array([direction, direction / cos(PI / RING_SIDES)])
		uvs.append_array([Vector2.ZERO, Vector2.RIGHT])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	return mesh


func shock(at: Vector2, strength: float) -> void:
	# A stronger or newer wave replaces a fading one.
	if _shock_age < SHOCK_TIME * 0.5 and strength < _shock_power:
		return
	_shock_at = at
	_shock_age = 0.0
	_shock_power = clampf(strength, 0.0, 1.5)
	if strength > 0.7:
		glitch(0.18, strength * 0.4)


## `strength` is dimmed with the flashes (GameSettings.flash_scale()).
func glitch(duration: float, strength: float) -> void:
	strength *= GameSettingsScript.flash_scale()
	_glitch_left = maxf(_glitch_left, duration)
	_glitch_power = maxf(_glitch_power if _glitch_left > 0.0 else 0.0, strength)


## `amount` is dimmed by GameSettings.flash_scale() (the setting «Приглушать вспышки»).
func flash(color: Color, amount: float, duration: float) -> void:
	amount *= GameSettingsScript.flash_scale()
	if _flash_tween != null:
		_flash_tween.kill()
	_material.set_shader_parameter("flash_color", color)
	_flash = amount
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "_flash", 0.0, duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


## Slows the game to `time_scale` for `duration` real seconds.
func slow_motion(time_scale: float, duration: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now >= _slow_until:
		_base_time_scale = Engine.time_scale
	_slow_until = maxf(_slow_until, now + duration)
	Engine.time_scale = _base_time_scale * time_scale


func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.001)
	_time += real
	if _slow_until > 0.0 and Time.get_ticks_msec() / 1000.0 >= _slow_until:
		_slow_until = 0.0
		Engine.time_scale = _base_time_scale
	_shock_age += real
	_glitch_left = maxf(0.0, _glitch_left - real)
	var shock_on := _shock_age < SHOCK_TIME
	var everywhere := _glitch_left > 0.0 or _flash > 0.005
	_rect.visible = everywhere
	_ring.visible = shock_on and not everywhere
	if not everywhere and not shock_on:
		return
	var viewport := get_viewport()
	var size := viewport.get_visible_rect().size
	var on_screen := viewport.get_canvas_transform() * _shock_at
	var k := clampf(_shock_age / SHOCK_TIME, 0.0, 1.0)
	_material.set_shader_parameter("shock_center", on_screen / size)
	_material.set_shader_parameter("shock_radius", 0.08 + k * 0.7)
	_material.set_shader_parameter("shock_strength", _shock_power * (1.0 - k) if shock_on else 0.0)
	_material.set_shader_parameter("glitch", _glitch_power * clampf(_glitch_left * 4.0, 0.0, 1.0))
	_material.set_shader_parameter("time", _time)
	_material.set_shader_parameter("ring_only", _ring.visible)
	_material.set_shader_parameter("view_size", size)
	_material.set_shader_parameter("flash_amount", _flash)


func _exit_tree() -> void:
	# Never leave the game slowed down.
	if _slow_until > 0.0:
		Engine.time_scale = _base_time_scale
		_slow_until = 0.0
