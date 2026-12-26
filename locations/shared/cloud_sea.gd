class_name NelvarCloudSea
extends CanvasLayer
## Sea of clouds below the floating islands, drawn behind the world by
## cloud_sea.gdshader. The sea lies deeper than the islands: it follows the camera
## only by `parallax` and drifts with the wind, sliding smoothly underneath.
##
## The shader runs once per cloud pixel in a small viewport (a cloud pixel spans many
## screen pixels); a sprite stretches it over the screen, shifted by the sub-pixel
## remainder so the sea moves smoothly instead of in whole-pixel steps.
##
## Zoomed far out (the console's /zoom) a cloud pixel gets smaller than a screen pixel:
## then the viewport keeps one fragment per screen pixel at most and each takes every
## stride-th cloud pixel (sea_size stays the whole window in cloud pixels, so the shaders'
## `base_pixel + floor(UV * sea_size)` steps by the stride), on a grid fixed to the sea.

const SEA_SHADER := preload("res://locations/shared/cloud_sea.gdshader")

## The sea has followed the camera this frame. `shift`: what to add to a world art pixel
## (world / texel_size) to get the sea's pixel at the same place on screen, seed offset
## included; `breath`: its breath_time. Another layer's shader can find what this sea
## shows there (the volcano's floor hides the mountain's foot behind the clouds below).
signal view_updated(shift: Vector2, breath: float)

## 1 = moves together with the islands, 0 = fixed on screen.
@export_range(0.0, 1.0, 0.01) var parallax: float = 0.6
## Drift of the sea, world units per second. The wind blows to the right.
@export var wind := Vector2(9.0, 1.2)
## World units per cloud pixel; main.gd matches it to the terrain pixel size.
@export var texel_size: float = 4.0
## Share of the sea torn open to the sky below: 0 = solid cover.
@export_range(0.0, 0.6, 0.01) var hole_amount: float = 0.14:
	set(value):
		hole_amount = value
		if _material != null:
			_material.set_shader_parameter("hole_amount", value)
## What fills the backdrop; the Void draws its own sky with the same uniforms.
@export var shader: Shader = SEA_SHADER
## Keeps the shader's alpha: what lies below the layer shows through (the ice maps'
## lakes over NelvarIceDepths). Off, the backdrop is opaque.
@export var transparent := false

## Nothing of it can be seen now (the ground covers the whole view): neither painted nor
## drawn, but it drifts on and still tells its view (view_updated).
var covered := false:
	set(value):
		if covered == value:
			return
		covered = value
		visible = not value
		_viewport.render_target_update_mode = \
			SubViewport.UPDATE_DISABLED if value else SubViewport.UPDATE_WHEN_PARENT_VISIBLE

## In a map made ahead (NelvarLocation): _ready() leaves the layer empty and the map calls
## open(), one layer a frame (a viewport takes about a millisecond to make).
var waits := false

var _viewport: SubViewport
var _sea: ColorRect
var _sprite: Sprite2D
var _material: ShaderMaterial
var _drift := Vector2.ZERO
var _time := 0.0
var _seed_offset := Vector2.ZERO


func _ready() -> void:
	layer = -1
	# The sea keeps drifting under the pause menu. Late priority: read the camera
	# only after it has moved this frame, so the sea never lags behind it.
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100
	if not waits:
		open()


## Makes the layer's viewport and picture; until then it has no backdrop_material().
func open() -> void:
	waits = false
	_viewport = SubViewport.new()
	_viewport.name = "SeaPixels"
	_viewport.disable_3d = true
	_viewport.transparent_bg = transparent
	# Not in a map made ahead and seen by nobody: its own view is not drawn then.
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	_viewport.size = Vector2i(2, 2)
	add_child(_viewport)
	_material = ShaderMaterial.new()
	_material.shader = shader
	_material.set_shader_parameter("hole_amount", hole_amount)
	_sea = ColorRect.new()
	_sea.material = _material
	_viewport.add_child(_sea)
	_sprite = Sprite2D.new()
	_sprite.name = "Sea"
	_sprite.centered = false
	_sprite.texture = _viewport.get_texture()
	add_child(_sprite)
	_update_view()


## Each world gets its own cloud layout.
func set_world_seed(world_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:clouds" % world_seed).hash()
	_seed_offset = Vector2(rng.randi_range(-8192, 8192), rng.randi_range(-8192, 8192))
	_material.set_shader_parameter("seed_offset", _seed_offset)


## The backdrop's ShaderMaterial, for shader-specific parameters.
func backdrop_material() -> ShaderMaterial:
	return _material


## Draws over the world instead of behind it (cloud shadows):
## on canvas layer `on_layer`, blended by `blend` (e.g. a multiply CanvasItemMaterial).
func use_as_overlay(on_layer: int, blend: Material) -> void:
	layer = on_layer
	_sprite.material = blend


func _process(delta: float) -> void:
	if waits:
		return
	_drift += wind * delta
	_time += delta
	_update_view()


func _update_view() -> void:
	var viewport := get_viewport()
	var to_world := viewport.get_canvas_transform().affine_inverse()
	var screen := viewport.get_visible_rect().size
	var top_left := to_world * Vector2.ZERO
	var extent := to_world.basis_xform(screen)
	var center := top_left + extent * 0.5
	# Sea coordinates of the screen's top-left corner, in cloud pixels.
	var corner := (top_left + center * (parallax - 1.0) - _drift) / texel_size
	var pixel_on_screen := screen.x / extent.x * texel_size
	# Cloud pixels per fragment: a power of two, so it changes only now and then.
	var stride := 1
	while pixel_on_screen * stride < 1.0:
		stride *= 2
	var base := (corner / stride).floor() * stride
	var pixels := Vector2i((extent / texel_size / stride).ceil()) + Vector2i(2, 2)
	if _viewport.size != pixels:
		_viewport.size = pixels
		_sea.size = Vector2(pixels)
	_sprite.scale = Vector2.ONE * pixel_on_screen * stride
	_sprite.position = -(corner - base) * pixel_on_screen
	_material.set_shader_parameter("base_pixel", base)
	_material.set_shader_parameter("sea_size", Vector2(pixels * stride))
	_material.set_shader_parameter("breath_time", _time)
	view_updated.emit(corner - top_left / texel_size + _seed_offset, _time)
