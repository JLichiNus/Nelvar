class_name NelvarCraterField
extends NelvarFireField
## What the volcano's ground shader reads besides the shapes it computes itself (the
## lake and the capes are worked out there as in NelvarCraterData), one
## pixel per art pixel round the summit:
##   R — 0 (unused);
##   G — distance from a road's centre line in its half widths × 64, 255 far away;
##   B — 255 (unused);
##   A — 1..100 sulfur round the vents and the geysers, 0 bare ground.
## The coarse light map, one texel per GLOW_SCALE art pixels (the glow and the heat haze
## filter it):
##   R — the lava's light: moderate over the open lake, strong along its shores and over
##       the vent, falling off over GLOW_REACH on the rock, gone past the edge;
##   G — the boiling patches' and the vent's glow;
##   B — where the air shimmers (heat_haze.gdshader): over the vent,
##       the boiling patches and the smoke banks only; the open lake stays still.
## A lookup table, `edge`: the summit's radius in each of its profile's directions (R),
## world units; the shader finds the edge and the mountain's side under it from it.
## Built on the main thread before the painters start, its rows on all of them.

## Light over the open lake (the shores and the vent get the full light).
const LAKE_LIGHT := 0.5
## World units from the shore over which the shore's strong light fades into it.
const SHORE_GLOW := 150.0

var edge: PackedFloat32Array
## What the light rows read (_light_row()), flat: the summit's edge (its profile's radii),
## the lake (a NelvarRadial), the capes, the vent, the boiling patches, the smoke banks.
var _summit_center := Vector2.ZERO
var _summit_radii := PackedFloat32Array()
var _lake_center := Vector2.ZERO
var _lake_axes := Vector2.ONE
var _lake_amplitudes := PackedFloat32Array()
var _lake_phases := PackedFloat32Array()
var _cape_base := PackedVector2Array()
var _cape_tip := PackedVector2Array()
## Per cape: half width at the base and at the tip, wobble, wobble phase.
var _cape_shape := PackedFloat64Array()
var _vent := Vector2.ZERO
var _vent_radius := 0.0
var _boils := PackedVector3Array()
var _banks := PackedVector3Array()


## On the main thread before the painters start: its rows run on all of them.
static func build_crater(crater: NelvarCraterData) -> NelvarCraterField:
	var field := NelvarCraterField.new()
	var bounds := Rect2(crater.boundary[0], Vector2.ZERO)
	for point in crater.boundary:
		bounds = bounds.expand(point)
	field.origin = Vector2i((bounds.position / STEP).floor()) - Vector2i.ONE * MARGIN
	field.size = Vector2i((bounds.size / STEP).ceil()) + Vector2i.ONE * MARGIN * 2
	var blank := Image.create(field.size.x, field.size.y, false, Image.FORMAT_RGBA8)
	blank.fill(Color(0.0, 1.0, 1.0, 0.0))
	field.data = blank.get_data()
	# The image let go, so `data` is the buffer's only owner before the rows write into it.
	blank = null
	field._flows(crater)
	field._deposits(crater)
	field._geysers(crater)
	field._fill_ground()
	field._crater_light(crater)
	field._edge(crater)
	return field


func edge_texture() -> ImageTexture:
	var image := Image.create_from_data(edge.size(), 1, false, Image.FORMAT_RF, edge.to_byte_array())
	return ImageTexture.create_from_image(image)


## Sulfur round the geysers' mouths, wider than a vent's.
func _geysers(crater: NelvarCraterData) -> void:
	for geyser in crater.geysers:
		_sulfur(geyser.position, geyser.radius * 2.6, 70.0)


func _crater_light(crater: NelvarCraterData) -> void:
	glow_origin = Vector2i((Vector2(origin) / GLOW_SCALE).floor()) * GLOW_SCALE
	glow_size = Vector2i((Vector2(size) / GLOW_SCALE).ceil()) + Vector2i.ONE * 2
	glow = PackedByteArray()
	glow.resize(glow_size.x * glow_size.y * 4)
	glow.fill(0)
	_summit_center = crater.summit.center
	_summit_radii = crater.summit.radii
	_lake_center = crater.lake.center
	_lake_axes = crater.lake.axes
	_lake_amplitudes = crater.lake.amplitudes
	_lake_phases = crater.lake.phases
	for cape in crater.capes + crater.rocks:
		_cape_base.append(cape.base)
		_cape_tip.append(cape.tip)
		_cape_shape.append_array([cape.half_width, cape.tip_width, cape.wobble, cape.wobble_phase])
	_vent = crater.vent
	_vent_radius = crater.vent_radius
	_boils = PackedVector3Array(crater.boils)
	_banks = PackedVector3Array(crater.smoke_banks)
	var group := WorkerThreadPool.add_group_task(_light_row, glow_size.y, NelvarPaintQueue.threads, true, "Volcano light")
	WorkerThreadPool.wait_for_group_task_completion(group)


## One row of the light map: (lava light, magma light, haze) at each texel's centre. The
## queries are written out (NelvarCraterData.rim_depth, lava_depth with the capes and
## smooth_max, NelvarRadial.radius_at), with the same float32 vector math.
func _light_row(y: int) -> void:
	var out := glow
	var width := glow_size.x
	var corner := Vector2(glow_origin)
	var summit_center := _summit_center
	var summit_radii := _summit_radii
	var summit_count := summit_radii.size()
	var lake_center := _lake_center
	var ax := _lake_axes.x
	var ay := _lake_axes.y
	var amplitudes := _lake_amplitudes
	var phases := _lake_phases
	var cape_base := _cape_base
	var cape_tip := _cape_tip
	var cape_shape := _cape_shape
	var vent := _vent
	var vent_radius := _vent_radius
	var boils := _boils
	var banks := _banks
	var blend := NelvarCraterData.CAPE_BLEND
	for x in width:
		var point := (corner + (Vector2(x, y) + Vector2(0.5, 0.5)) * GLOW_SCALE) * STEP
		var index := (y * width + x) * 4
		out[index + 3] = 255
		# rim_depth(): the summit's profile, radius against distance from its centre.
		var offset := point - summit_center
		var angle := 0.0
		var distance := 0.0
		if offset.length_squared() >= 0.0001:
			angle = offset.angle()
			distance = offset.length()
		var t := fposmod(angle, TAU) / TAU * summit_count
		var i := int(t)
		var f := t - float(i)
		i = i % summit_count
		var edge_depth := lerpf(summit_radii[i], summit_radii[(i + 1) % summit_count], f) - distance
		if edge_depth < -GLOW_REACH:
			continue
		# lava_depth(): the lake's outline, then the capes blended in.
		offset = point - lake_center
		angle = 0.0
		distance = 0.0
		if offset.length_squared() >= 0.0001:
			angle = offset.angle()
			distance = offset.length()
		var c := cos(angle)
		var s := sin(angle)
		var radius := ax * ay / sqrt(ay * ay * c * c + ax * ax * s * s)
		var bend := 1.0
		for k in amplitudes.size():
			bend += amplitudes[k] * cos(float(k + 2) * angle + phases[k])
		var ground := -(radius * bend - distance)
		if ground <= 600.0:
			for k in cape_base.size():
				var base := cape_base[k]
				var axis := cape_tip[k] - base
				var along := clampf((point - base).dot(axis) / maxf(axis.length_squared(), 0.0001), 0.0, 1.0)
				var cape := lerpf(cape_shape[k * 4], cape_shape[k * 4 + 1], along) \
					* (1.0 + cape_shape[k * 4 + 2] * sin(along * 9.0 + cape_shape[k * 4 + 3])) \
					- point.distance_to(base + axis * along)
				var h := maxf(blend - absf(ground - cape), 0.0) / blend
				ground = maxf(ground, cape) + h * h * blend * 0.25
		var depth := -ground
		var to_vent := point.distance_to(vent)
		var lava := 0.0
		if depth >= 0.0:
			lava = LAKE_LIGHT + (1.0 - LAKE_LIGHT) * (1.0 - smoothstep(0.0, SHORE_GLOW, depth))
			lava = maxf(lava, 1.0 - smoothstep(vent_radius, vent_radius + 300.0, to_vent))
		else:
			lava = pow(1.0 - clampf(-depth / GLOW_REACH, 0.0, 1.0), 2.0)
		# The light stops at the edge: nothing below is lit by the lake.
		lava *= smoothstep(-24.0, 40.0, edge_depth)
		var magma := (1.0 - smoothstep(vent_radius * 0.5, vent_radius + 220.0, to_vent)) * 0.9
		var haze := 1.0 - smoothstep(vent_radius + 80.0, vent_radius + 280.0, to_vent)
		for boil in boils:
			var d := point.distance_to(Vector2(boil.x, boil.y))
			magma = maxf(magma, (1.0 - smoothstep(boil.z * 0.5, boil.z * 1.8, d)) * 0.7)
			haze = maxf(haze, 1.0 - smoothstep(boil.z, boil.z + 90.0, d))
		for bank in banks:
			var d := point.distance_to(Vector2(bank.x, bank.y))
			haze = maxf(haze, (1.0 - smoothstep(bank.z * 0.6, bank.z * 1.15, d)) * 0.75)
		# Through a Vector3 as the light used to be (float32: 0.7 * 255 rounds down then).
		var light := Vector3(lava, magma, haze)
		out[index] = roundi(clampf(light.x, 0.0, 1.0) * 255.0)
		out[index + 1] = roundi(clampf(light.y, 0.0, 1.0) * 255.0)
		out[index + 2] = roundi(clampf(light.z, 0.0, 1.0) * 255.0)


## The summit's radii as its profile has them (the shader interpolates them the same way).
func _edge(crater: NelvarCraterData) -> void:
	edge = crater.summit.radii.duplicate()
