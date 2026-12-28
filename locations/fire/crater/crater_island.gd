class_name NelvarCraterIsland
extends Node2D
## A floe of magma crust on the volcano's lake on screen: dark plates with glowing seams
## drawn by crater_island.gdshader from a mask baked once:
##   R — how far in from the edge, in quarters of an art pixel (255 from about 64 in);
##       sinking eats it from the edge up to Isle.sink_depth() (the same rule as
##       NelvarCraterData.Isle.depth_at);
##   G — the south face: 1 on the lowest row above the lava, 2 on the one above it;
##   A — 255 on the floe.
## The pattern belongs to the floe and floats with it. The node sits on whole art
## pixels (the floe's exact place is the logic's); NelvarCraterMain syncs it with the
## shared clock every frame.

const SHADER := preload("res://locations/fire/crater/crater_island.gdshader")
const STEP := NelvarFireData.PIXEL

var isle: NelvarCraterData.Isle
var mask: ImageTexture
## Art pixels from the node's origin to the mask's corner.
var reach := 0

var _material: ShaderMaterial
var _rect := Rect2()
## The sink, warn and hot last sent to the shader.
var _state := Vector3(-1.0, -1.0, -1.0)
var _unrest := 0.0


func setup(spec: NelvarCraterData.Isle, image: Image) -> void:
	isle = spec
	name = "Isle_%d" % spec.id
	reach = (image.get_width() - 1) / 2
	mask = ImageTexture.create_from_image(image)
	_rect = Rect2(Vector2(-reach, -reach) * STEP, Vector2(image.get_size()) * STEP)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	var rng := RandomNumberGenerator.new()
	rng.seed = spec.appearance_seed
	_material.set_shader_parameter("seed_offset", Vector2(rng.randi_range(-4096, 4096), rng.randi_range(-4096, 4096)))
	_material.set_shader_parameter("sink_px", spec.sink_depth() / STEP)
	material = _material
	sync(0.0, 0.0)


## The floe alone as it looks now, a texel per art pixel, its middle at the node's origin: a
## copy to be drawn elsewhere (NelvarCraterExpulsion). It does not float.
func portrait() -> Sprite2D:
	var copy := Sprite2D.new()
	copy.texture = mask
	copy.material = _material.duplicate()
	copy.centered = false
	copy.offset = Vector2(-reach, -reach)
	return copy


## Painted after the first frame: shows over `seconds` (the shader ignores modulate).
func fade_in(seconds: float) -> void:
	_material.set_shader_parameter("appear", 0.0)
	create_tween().tween_method(func(value: float) -> void: _material.set_shader_parameter("appear", value),
		0.0, 1.0, seconds)


## The mask of a floe's shape (on a worker thread: no textures here). Isle.signed_distance()
## is written out and the bytes go straight into the image's data: masks are baked on many
## threads at once, where every GDScript call costs.
static func bake_mask(spec: NelvarCraterData.Isle) -> Image:
	var r := ceili(spec.outer / STEP) + 2
	var size := r * 2 + 1
	var radii := spec.radii
	var count := radii.size()
	var inside := PackedFloat32Array()
	inside.resize(size * size)
	for y in size:
		for x in size:
			var local := (Vector2(x - r, y - r) + Vector2(0.5, 0.5)) * STEP
			if local.length_squared() < 0.0001:
				inside[y * size + x] = radii[0]
				continue
			var t := fposmod(local.angle(), TAU) / TAU * count
			var i := int(t) % count
			inside[y * size + x] = lerpf(radii[i], radii[(i + 1) % count], t - floorf(t)) - local.length()
	var data := PackedByteArray()
	data.resize(size * size * 4)
	for y in size:
		for x in size:
			var depth := inside[y * size + x]
			if depth <= 0.0:
				continue
			var face := 0
			if y + 1 >= size or inside[(y + 1) * size + x] <= 0.0:
				face = 1
			elif y + 2 >= size or inside[(y + 2) * size + x] <= 0.0:
				face = 2
			var at := (y * size + x) * 4
			data[at] = clampi(roundi(depth / STEP * 4.0), 1, 255)
			data[at + 1] = face
			data[at + 3] = 255
	return Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, data)


func _draw() -> void:
	if mask != null:
		draw_texture_rect(mask, _rect, false)


## Place and state at `time` (the shared clock), on whole art pixels; `clock` animates;
## `unrest`: how the lake heaves before the eruption (NelvarCraterMain.unrest).
func sync(time: float, clock: float, unrest := 0.0) -> void:
	position = (isle.position_at(time) / STEP).round() * STEP
	_material.set_shader_parameter("time", clock)
	# Sent only when changed: a steady isle keeps 0, 0, 0.
	var state := Vector3(isle.sink_at(time), isle.warn_at(time), isle.hot_at(time))
	if state != _state:
		_state = state
		_material.set_shader_parameter("sink", state.x)
		_material.set_shader_parameter("warn", state.y)
		_material.set_shader_parameter("hot", state.z)
	if unrest != _unrest:
		_unrest = unrest
		_material.set_shader_parameter("unrest", unrest)
