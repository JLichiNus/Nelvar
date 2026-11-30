class_name NelvarThicketField
extends RefCounted
## What the giant forest's floor shader needs to know, one pixel per art pixel:
##   R — depth into a pond: 128 + art pixels (above 128 is water), 0 far from ponds;
##   G — distance from a trail's centre line in its half widths × 64, 255 far away;
##   B — shade cast by the roots (south-west of a high root, under an arch);
##   A — churned soil along the roots' flanks (255 at the flank).
## And a coarse light map, one texel per LIGHT_SCALE art pixels:
##   R — sun through the crowns (NelvarThicketData.sun_at);
##   G — damp (damp_at);
##   B — loose earth, a signed distance: 128 + world units / 2 (above 128 is loose);
##   A — resin, the same way (resin_depth).
## The logic asks the same queries; the test checks the map against them.
## Built in bands of rows on worker threads (start(), build_band() for each band, finish());
## the textures are made on the main thread.

const STEP := NelvarEarthData.PIXEL
const LIGHT_SCALE := 4
## Ground kept round the floor so the ring's foot is covered.
const MARGIN := 96
## The way roots' shadows fall (the sun is up and to the right).
const SHADOW_DIRECTION := Vector2(-0.55, 0.83)


## Rows of both maps built on one thread, each map's in its own bytes: art pixel rows
## first..last of the floor's map, light_first..light_last of the light map.
class Band:
	var first := 0
	var last := -1
	var data := PackedByteArray()
	var light_first := 0
	var light_last := -1
	var light := PackedByteArray()
	var near := PackedByteArray()


var origin: Vector2i
var size: Vector2i
var data: PackedByteArray
var light_origin: Vector2i
var light_size: Vector2i
var light: PackedByteArray
var _bands: Array[Band] = []


## On one thread.
static func build(thicket: NelvarThicketData) -> NelvarThicketField:
	var field := start(thicket, 1)
	field.build_band(thicket, 0)
	field.finish()
	return field


## The maps' bounds, cut into `bands` bands of rows to build.
static func start(thicket: NelvarThicketData, bands: int) -> NelvarThicketField:
	var field := NelvarThicketField.new()
	var bounds := Rect2(thicket.boundary[0], Vector2.ZERO)
	for point in thicket.boundary:
		bounds = bounds.expand(point)
	field.origin = Vector2i((bounds.position / STEP).floor()) - Vector2i.ONE * MARGIN
	field.size = Vector2i((bounds.size / STEP).ceil()) + Vector2i.ONE * MARGIN * 2
	field.light_origin = Vector2i((Vector2(field.origin) / LIGHT_SCALE).floor())
	field.light_size = Vector2i((Vector2(field.size) / LIGHT_SCALE).ceil()) + Vector2i.ONE
	var count := clampi(bands, 1, field.size.y)
	for i in count:
		var band := Band.new()
		band.first = field.size.y * i / count
		band.last = field.size.y * (i + 1) / count - 1
		band.light_first = field.light_size.y * i / count
		band.light_last = field.light_size.y * (i + 1) / count - 1
		field._bands.append(band)
	return field


func band_count() -> int:
	return _bands.size()


## Builds one band; the bands build on any threads at once.
func build_band(thicket: NelvarThicketData, index: int) -> void:
	var band := _bands[index]
	var blank := Image.create(size.x, band.last - band.first + 1, false, Image.FORMAT_RGBA8)
	blank.fill(Color(0.0, 1.0, 0.0, 0.0))
	var bytes := blank.get_data()
	blank = null
	_ponds(thicket, band, bytes)
	_trails(thicket, band, bytes)
	_roots(thicket, band, bytes)
	band.data = bytes
	_light(thicket, band)


## Lays the built bands together.
func finish() -> void:
	data = PackedByteArray()
	light = PackedByteArray()
	for band in _bands:
		data.append_array(band.data)
		light.append_array(band.light)
	_bands.clear()


func texture() -> ImageTexture:
	return ImageTexture.create_from_image(Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, data))


func light_texture() -> ImageTexture:
	return ImageTexture.create_from_image(
		Image.create_from_data(light_size.x, light_size.y, false, Image.FORMAT_RGBA8, light))


func _pixel(point: Vector2) -> Vector2i:
	return Vector2i((point / STEP).floor()) - origin


## The rows of the band within from.y..to.y, and the clipped columns.
func _clip(band: Band, from: Vector2i, to: Vector2i) -> Array:
	return [Vector2i(from.x, maxi(from.y, band.first)), Vector2i(to.x, mini(to.y, band.last))]


## (The loops read only locals and work out each art pixel's middle in place: in the editor's
## build each call and each read of another object's property takes a lock all threads share.)
## (NelvarRadial.signed_distance written out over the flat ponds, term for term.)
func _ponds(thicket: NelvarThicketData, band: Band, bytes: PackedByteArray) -> void:
	var first := band.first
	var width := size.x
	var corner := origin
	var shapes := NelvarRadial.flatten(thicket.ponds)
	var centers: PackedVector2Array = shapes[0]
	var all_axes: PackedVector2Array = shapes[1]
	var amplitudes: PackedFloat32Array = shapes[2]
	var phases: PackedFloat32Array = shapes[3]
	var from: PackedInt32Array = shapes[4]
	for p in thicket.ponds.size():
		var pond := thicket.ponds[p]
		var reach := Vector2.ONE * (pond.reach() + 48.0)
		var span := _clip(band, _pixel(pond.center - reach).max(Vector2i.ZERO), _pixel(pond.center + reach).min(size - Vector2i.ONE))
		var center := centers[p]
		var ax := all_axes[p]
		var q0 := from[p]
		var q1 := from[p + 1]
		for y in range(span[0].y, span[1].y + 1):
			for x in range(span[0].x, span[1].x + 1):
				var offset := (Vector2(corner + Vector2i(x, y)) + Vector2(0.5, 0.5)) * STEP - center
				var angle := 0.0
				var away := 0.0
				if offset.length_squared() >= 0.0001:
					angle = offset.angle()
					away = offset.length()
				var c := cos(angle)
				var s := sin(angle)
				var bend := 1.0
				for q in range(q0, q1):
					bend += amplitudes[q] * cos(float(q - q0 + 2) * angle + phases[q])
				var depth := (ax.x * ax.y / sqrt(ax.y * ax.y * c * c + ax.x * ax.x * s * s) * bend - away) / STEP
				if depth < -40.0:
					continue
				var index := ((y - first) * width + x) * 4
				bytes[index] = maxi(bytes[index], clampi(128 + roundi(depth), 0, 255))


func _trails(thicket: NelvarThicketData, band: Band, bytes: PackedByteArray) -> void:
	var first := band.first
	for trail in thicket.trails:
		var half_width := trail.half_width
		var reach := half_width * 2.0
		for i in trail.points.size() - 1:
			var a := trail.points[i]
			var b := trail.points[i + 1]
			var span := _clip(band, _pixel(a.min(b) - Vector2.ONE * reach).max(Vector2i.ZERO),
				_pixel(a.max(b) + Vector2.ONE * reach).min(size - Vector2i.ONE))
			var along := b - a
			var length_squared := maxf(along.length_squared(), 0.0001)
			for y in range(span[0].y, span[1].y + 1):
				for x in range(span[0].x, span[1].x + 1):
					var point := (Vector2(origin + Vector2i(x, y)) + Vector2(0.5, 0.5)) * STEP
					var t := clampf((point - a).dot(along) / length_squared, 0.0, 1.0)
					var value := roundi(point.distance_to(a + along * t) / half_width * 64.0)
					if value > 254:
						continue
					var index := ((y - first) * size.x + x) * 4 + 1
					bytes[index] = mini(bytes[index], value)


## The roots' shade and the churned soil along them.
func _roots(thicket: NelvarThicketData, band: Band, bytes: PackedByteArray) -> void:
	var first := band.first
	for root in thicket.roots:
		for i in root.points.size() - 1:
			var part := root.parts[i]
			if part == NelvarThicketData.Part.PASS:
				continue
			var a := root.points[i]
			var b := root.points[i + 1]
			var half := maxf(root.widths[i], root.widths[i + 1]) * 0.5
			var height := maxf(root.heights[i], root.heights[i + 1]) * STEP
			var shift := SHADOW_DIRECTION * height * 0.55
			var casts := part == NelvarThicketData.Part.HIGH or part == NelvarThicketData.Part.ARCH
			var arch := part == NelvarThicketData.Part.ARCH
			var shade := 190 if part == NelvarThicketData.Part.HIGH else 150
			var reach := half + 30.0 + (shift.length() if casts else 0.0)
			var span := _clip(band, _pixel(a.min(b) - Vector2.ONE * reach).max(Vector2i.ZERO),
				_pixel(a.max(b) + Vector2.ONE * reach).min(size - Vector2i.ONE))
			var along := b - a
			var length_squared := maxf(along.length_squared(), 0.0001)
			for y in range(span[0].y, span[1].y + 1):
				for x in range(span[0].x, span[1].x + 1):
					var point := (Vector2(origin + Vector2i(x, y)) + Vector2(0.5, 0.5)) * STEP
					var t := clampf((point - a).dot(along) / length_squared, 0.0, 1.0)
					var distance := point.distance_to(a + along * t) - half
					var index := ((y - first) * size.x + x) * 4
					if distance < 30.0:
						bytes[index + 3] = maxi(bytes[index + 3], roundi(clampf(1.0 - distance / 30.0, 0.0, 1.0) * 255.0))
					if casts:
						var shaded := point - shift
						var ts := clampf((shaded - a).dot(along) / length_squared, 0.0, 1.0)
						var inside := shaded.distance_to(a + along * ts) - half
						if inside < 0.0 or (arch and distance < 0.0):
							bytes[index + 2] = maxi(bytes[index + 2], shade)


## The coarse light map: each channel is the query at the texel's middle, near the things
## that make it (zero, or the far value, elsewhere).
func _light(thicket: NelvarThicketData, band: Band) -> void:
	var rows := band.light_last - band.light_first + 1
	if rows <= 0:
		return
	var bytes := PackedByteArray()
	bytes.resize(light_size.x * rows * 4)
	var near := PackedByteArray()
	near.resize(light_size.x * rows)
	var cell := float(STEP * LIGHT_SCALE)
	for clearing in thicket.clearings:
		_mark(band, near, clearing.center, clearing.radius + NelvarThicketData.SUN_EDGE + cell, 1)
	for window in thicket.windows:
		_mark(band, near, Vector2(window.x, window.y), window.z + NelvarThicketData.SUN_EDGE + cell, 1)
	for pond in thicket.ponds:
		_mark(band, near, pond.center, pond.reach() + NelvarThicketData.DAMP_POND + cell, 2)
	for giant in thicket.giants:
		_mark(band, near, giant.center, giant.radius + NelvarThicketData.DAMP_TRUNK + cell, 2)
	for puffball in thicket.puffballs:
		_mark(band, near, puffball.center, puffball.radius + NelvarThicketData.DAMP_SPOT + cell, 2)
	if thicket.fallen != null:
		var fallen := thicket.fallen
		_mark(band, near, fallen.start.lerp(fallen.end, 0.5), fallen.length() * 0.5 + fallen.radius + fallen.plate_half
			+ NelvarThicketData.DAMP_SPOT + 300.0, 2)
	for patch in thicket.loose:
		_mark(band, near, patch.center, patch.reach() + 300.0, 4)
	for pool in thicket.resin:
		_mark(band, near, pool.center, pool.radius + 300.0, 8)
	# sun_at() and damp_at() written out over flat copies of what they read (the loose earth
	# and the resin, rare, stay queries).
	var clearing_at := PackedVector2Array()
	var clearing_radius := PackedFloat64Array()
	for clearing in thicket.clearings:
		clearing_at.append(clearing.center)
		clearing_radius.append(clearing.radius)
	var windows := PackedVector3Array(thicket.windows)
	var ponds := NelvarRadial.flatten(thicket.ponds)
	var pond_centers: PackedVector2Array = ponds[0]
	var pond_axes: PackedVector2Array = ponds[1]
	var amplitudes: PackedFloat32Array = ponds[2]
	var phases: PackedFloat32Array = ponds[3]
	var pond_from: PackedInt32Array = ponds[4]
	var giant_at := PackedVector2Array()
	var giant_radius := PackedFloat64Array()
	for giant in thicket.giants:
		giant_at.append(giant.center)
		giant_radius.append(giant.radius)
	var puff_at := PackedVector2Array()
	var puff_radius := PackedFloat64Array()
	for puffball in thicket.puffballs:
		puff_at.append(puffball.center)
		puff_radius.append(puffball.radius)
	var fallen := thicket.fallen != null
	var fallen_start := Vector2.ZERO
	var fallen_axis := Vector2.ZERO
	var fallen_normal := Vector2.ZERO
	var fallen_length := 0.0
	var fallen_radius := 0.0
	var plate_at := Vector2.ZERO
	if fallen:
		fallen_start = thicket.fallen.start
		fallen_axis = thicket.fallen.axis()
		fallen_normal = thicket.fallen.normal()
		fallen_length = thicket.fallen.length()
		fallen_radius = thicket.fallen.radius
		plate_at = thicket.fallen.plate_center - thicket.fallen.axis() * (thicket.fallen.plate_depth + 90.0)
	var sun_edge := NelvarThicketData.SUN_EDGE
	var damp_pond := NelvarThicketData.DAMP_POND
	var damp_trunk := NelvarThicketData.DAMP_TRUNK
	var damp_spot := NelvarThicketData.DAMP_SPOT
	var width := light_size.x
	var corner := light_origin
	for row in rows:
		var y := band.light_first + row
		for x in width:
			var flags := near[row * width + x]
			var point := (Vector2(corner + Vector2i(x, y)) + Vector2(0.5, 0.5)) * cell
			var index := (row * width + x) * 4
			if flags & 1:
				var sun := 0.0
				for k in clearing_at.size():
					var d := clearing_radius[k] - point.distance_to(clearing_at[k])
					if d > -sun_edge:
						sun = maxf(sun, smoothstep(-sun_edge, sun_edge * 0.5, d))
				for window in windows:
					var d := window.z - point.distance_to(Vector2(window.x, window.y))
					if d > -sun_edge * 0.5:
						sun = maxf(sun, smoothstep(-sun_edge * 0.5, sun_edge * 0.25, d) * 0.8)
				bytes[index] = roundi(sun * 255.0)
			if flags & 2:
				var damp := 0.0
				for p in pond_centers.size():
					var offset := point - pond_centers[p]
					var angle := 0.0
					var away := 0.0
					if offset.length_squared() >= 0.0001:
						angle = offset.angle()
						away = offset.length()
					var c := cos(angle)
					var s := sin(angle)
					var ax := pond_axes[p]
					var bend := 1.0
					var q0 := pond_from[p]
					for q in range(q0, pond_from[p + 1]):
						bend += amplitudes[q] * cos(float(q - q0 + 2) * angle + phases[q])
					var d := -(ax.x * ax.y / sqrt(ax.y * ax.y * c * c + ax.x * ax.x * s * s) * bend - away)
					if d < damp_pond:
						damp = maxf(damp, 1.0 - smoothstep(0.0, damp_pond, d))
				for k in giant_at.size():
					var d := point.distance_to(giant_at[k]) - giant_radius[k]
					if d < damp_trunk:
						damp = maxf(damp, (1.0 - smoothstep(0.0, damp_trunk, d)) * 0.85)
				for k in puff_at.size():
					var d := point.distance_to(puff_at[k]) - puff_radius[k]
					if d < damp_spot:
						damp = maxf(damp, (1.0 - smoothstep(0.0, damp_spot, d)) * 0.8)
				if fallen:
					var offset := point - fallen_start
					var l := Vector2(offset.dot(fallen_axis), offset.dot(fallen_normal))
					var along := maxf(0.0, maxf(-l.x, l.x - fallen_length))
					var d := Vector2(along, maxf(0.0, absf(l.y) - fallen_radius)).length()
					if d < damp_spot:
						damp = maxf(damp, (1.0 - smoothstep(0.0, damp_spot, d)) * 0.9)
					var plate := point.distance_to(plate_at) - 150.0
					if plate < damp_spot:
						damp = maxf(damp, 1.0 - smoothstep(0.0, damp_spot, plate))
				bytes[index + 1] = roundi(damp * 255.0)
			if flags & 4:
				bytes[index + 2] = encode_depth(thicket.loose_depth(point))
			if flags & 8:
				bytes[index + 3] = encode_depth(thicket.resin_depth(point))
	band.light = bytes


func _mark(band: Band, near: PackedByteArray, center: Vector2, reach: float, bit: int) -> void:
	var cell := float(STEP * LIGHT_SCALE)
	var from := (Vector2i(((center - Vector2.ONE * reach) / cell).floor()) - light_origin).max(Vector2i.ZERO)
	var to := (Vector2i(((center + Vector2.ONE * reach) / cell).floor()) - light_origin).min(light_size - Vector2i.ONE)
	for y in range(maxi(from.y, band.light_first), mini(to.y, band.light_last) + 1):
		for x in range(from.x, to.x + 1):
			near[(y - band.light_first) * light_size.x + x] |= bit


## A signed distance (world units) as a byte: 128 at the edge, 2 units a step.
static func encode_depth(depth: float) -> int:
	if not is_finite(depth):
		return 0
	return clampi(128 + roundi(depth * 0.5), 0, 255)


## The light map's texel holding the world point (for the tests).
func light_texel(point: Vector2) -> Vector2i:
	return Vector2i((point / (STEP * LIGHT_SCALE)).floor()) - light_origin


func light_at(texel: Vector2i) -> Color:
	var index := (texel.y * light_size.x + texel.x) * 4
	return Color8(light[index], light[index + 1], light[index + 2], light[index + 3])
