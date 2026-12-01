class_name NelvarThicketLight
extends RefCounted
## The giant forest's floor and light, drawn on the GPU: the floor's shader (its maps from
## NelvarThicketField, the giants' feet, the valley, the fallen giant, the pits and the
## crack spreading in the loose earth), the crowns' shade multiplied over everything and the
## light added on top (the flecks of sun, the rays over the clearings, the glowing
## mushrooms), and the pollen drifting in the light over the clearings.

const STEP := NelvarEarthData.PIXEL
const MAX_GLOWS := 16
const GLOW := Color(0.18, 0.42, 0.44)
## How near the player a glowing mushroom lights up (world units).
const GLOW_REACH := 1000.0

var _data: NelvarThicketData
var _ground: NelvarCloudSea
var _shade: NelvarCloudSea
var _shine: NelvarCloudSea
var _pollen_layer: Node2D
## The tops of the glowing mushrooms.
var _glows: Array[Vector2] = []
var _motes: Array[CPUParticles2D] = []
## What the shaders were last sent: the pits (padded to MAX_PITS), the crack, the glows near
## the player (indices into _glows; [-1] before the first send).
var _pits: Array[Vector4] = []
var _pit_count := -1
var _crack := Vector4(INF, 0.0, 0.0, 0.0)
var _near_glows := PackedInt32Array([-1])


func _init(data: NelvarThicketData, ground: NelvarCloudSea, shade: NelvarCloudSea, shine: NelvarCloudSea,
		pollen_layer: Node2D) -> void:
	_data = data
	_ground = ground
	_shade = shade
	_shine = shine
	_pollen_layer = pollen_layer
	_pits.resize(NelvarThicketData.MAX_PITS)


## Once the floor's maps are built: the floor, the shade and the shine, the pollen.
func setup(field: NelvarThicketField, glows: Array[Vector2]) -> void:
	_glows = glows
	_setup_ground(field)
	_setup_light()
	_setup_pollen()


## The floor: its maps, the giants, the valley, the fallen giant; the light map for the
## floor, the shade and the shine.
func _setup_ground(field: NelvarThicketField) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:thicket:floor" % _data.world_seed).hash()
	var noise_offset := Vector2(rng.randi_range(-4096, 4096), rng.randi_range(-4096, 4096))
	var material := _ground.backdrop_material()
	material.set_shader_parameter("texel_size", float(STEP))
	material.set_shader_parameter("noise_offset", noise_offset)
	material.set_shader_parameter("field_tex", field.texture())
	material.set_shader_parameter("field_origin", Vector2(field.origin))
	material.set_shader_parameter("field_size", Vector2(field.size))
	material.set_shader_parameter("valley_center", _data.valley.center)
	material.set_shader_parameter("valley_axes", _data.valley.axes)
	material.set_shader_parameter("valley_amp", _data.valley.amplitudes)
	material.set_shader_parameter("valley_phase", _data.valley.phases)
	var giants: Array[Vector4] = []
	var heights := PackedFloat32Array()
	for giant in _data.giants.slice(0, 24):
		giants.append(Vector4(giant.center.x, giant.center.y, giant.radius, giant.species))
		heights.append(giant.height)
	material.set_shader_parameter("giant_count", giants.size())
	while giants.size() < 24:
		giants.append(Vector4.ZERO)
		heights.append(0.0)
	material.set_shader_parameter("giants", giants)
	material.set_shader_parameter("giant_height", heights)
	if _data.fallen != null:
		var fallen := _data.fallen
		material.set_shader_parameter("fallen_start", fallen.start)
		material.set_shader_parameter("fallen_axis", fallen.axis())
		material.set_shader_parameter("fallen_size", Vector3(fallen.length(), fallen.radius, fallen.tunnel))
		material.set_shader_parameter("plate_pit", Vector3(fallen.plate_center.x, fallen.plate_center.y, 0.0)
			+ Vector3(-fallen.axis().x, -fallen.axis().y, 0.0) * (fallen.plate_depth + 110.0) + Vector3(0.0, 0.0, 150.0))
	var light := field.light_texture()
	for target in [material, _shade.backdrop_material(), _shine.backdrop_material()]:
		target.set_shader_parameter("light_tex", light)
		target.set_shader_parameter("light_origin", Vector2(field.light_origin * NelvarThicketField.LIGHT_SCALE))
		target.set_shader_parameter("light_size", Vector2(field.light_size))
		target.set_shader_parameter("light_scale", float(NelvarThicketField.LIGHT_SCALE))
		target.set_shader_parameter("noise_offset", noise_offset)
		target.set_shader_parameter("texel_size", float(STEP))
	_ground.texel_size = STEP


## The crowns' shade multiplied over everything, then the light added on top.
func _setup_light() -> void:
	_shade.texel_size = STEP
	var multiply := CanvasItemMaterial.new()
	multiply.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	_shade.use_as_overlay(1, multiply)
	if _data.fallen != null:
		var dusk := _shade.backdrop_material()
		dusk.set_shader_parameter("tunnel_start", _data.fallen.start)
		dusk.set_shader_parameter("tunnel_axis", _data.fallen.axis())
		dusk.set_shader_parameter("tunnel_size", Vector2(_data.fallen.length(), _data.fallen.tunnel))
	_shine.texel_size = STEP
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_shine.use_as_overlay(1, add)


## Pollen drifting in the light over each clearing (only near the screen).
func _setup_pollen() -> void:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	for clearing in _data.clearings:
		var motes := CPUParticles2D.new()
		motes.name = "Pollen_%d" % _motes.size()
		motes.position = clearing.center + Vector2(0.0, -60.0)
		motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		motes.emission_sphere_radius = clearing.radius
		motes.amount = clampi(int(clearing.radius * clearing.radius / 2600.0), 16, 70)
		motes.lifetime = 5.0
		motes.preprocess = 5.0
		motes.direction = Vector2(0.6, -1.0)
		motes.spread = 40.0
		motes.gravity = Vector2(4.0, -3.0)
		motes.initial_velocity_min = 6.0
		motes.initial_velocity_max = 16.0
		motes.scale_amount_min = STEP
		motes.scale_amount_max = STEP
		motes.color = Color(1.0, 0.94, 0.62, 0.85)
		motes.color_ramp = fade
		motes.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_pollen_layer.add_child(motes)
		_motes.append(motes)


## Every frame: the pollen near the screen, the time, the pits, the crack under a standing
## player (x, y, stage, size; zero: none), the glowing mushrooms near the player. Only what
## changed is sent to the shaders.
func update(time: float, view: Rect2, player_point: Vector2, crack: Vector4) -> void:
	for i in _motes.size():
		var near := view.grow(_data.clearings[i].radius).has_point(_data.clearings[i].center)
		if _motes[i].emitting != near:
			_motes[i].emitting = near
	var material := _ground.backdrop_material()
	material.set_shader_parameter("time", time)
	# The pits age every frame, so they go while there are any (and once more when none are left).
	if not _data.pits.is_empty() or _pit_count != 0:
		_pit_count = _data.pits.size()
		_pits.fill(Vector4.ZERO)
		for i in _pit_count:
			var pit := _data.pits[i]
			_pits[i] = Vector4(pit.center.x, pit.center.y, pit.radius, pit.age)
		material.set_shader_parameter("pit_count", _pit_count)
		material.set_shader_parameter("pits", _pits)
	if crack != _crack:
		_crack = crack
		material.set_shader_parameter("crack", crack)
	_shade.backdrop_material().set_shader_parameter("time", time)
	var glow := _shine.backdrop_material()
	glow.set_shader_parameter("time", time)
	_update_glows(glow, player_point)


## The glowing mushrooms within reach of the player (the first MAX_GLOWS), sent when the set changes.
func _update_glows(glow: ShaderMaterial, player_point: Vector2) -> void:
	var near := PackedInt32Array()
	for i in _glows.size():
		if _glows[i].distance_squared_to(player_point) < GLOW_REACH * GLOW_REACH:
			near.append(i)
			if near.size() == MAX_GLOWS:
				break
	if near == _near_glows:
		return
	_near_glows = near
	var glows: Array[Vector4] = []
	var tints := PackedVector3Array()
	glows.resize(MAX_GLOWS)
	tints.resize(MAX_GLOWS)
	for k in near.size():
		var p := _glows[near[k]]
		glows[k] = Vector4(p.x / STEP, p.y / STEP, 16.0, 0.9)
		tints[k] = Vector3(GLOW.r, GLOW.g, GLOW.b)
	glow.set_shader_parameter("glow_count", near.size())
	glow.set_shader_parameter("glows", glows)
	glow.set_shader_parameter("glow_tint", tints)
