class_name NelvarTreePainter
extends RefCounted
## Wind-swept trees in the style of the air-realm menu: the crown is stacked tiers of flat
## leaf pads, each lit like a sphere from the upper right, Bayer-dithered, with a cool
## outline only on shaded edges. Pixels are baked on the world grid.

const WOBBLE := 0.16
const LEAF_TEXTURE := 0.18
const OUTLINE_LEVEL := 0.6

## Pale airy foliage (bushes share these ramps), dark to light.
const MINT: Array[Color] = [Color("529e88"), Color("6ab696"), Color("8ccea8"),
	Color("b6e6c6"), Color("def8e4")]
const MEADOW: Array[Color] = [Color("5e9c70"), Color("78b67e"), Color("9ace92"),
	Color("c0e4ae"), Color("e8f6d2")]
const TEAL: Array[Color] = [Color("46907e"), Color("5aa68c"), Color("78be9c"),
	Color("a2dab8"), Color("ccf0d6")]
const OUTLINES: Array[Color] = [Color("3e4a64"), Color("3c5052"), Color("384a5a")]
const TRUNK: Array[Color] = [Color("6e5c5e"), Color("8a7470"), Color("a69286")]

class LeafMass:
	var center: Vector2
	var axes: Vector2
	var phase: Vector2
	var salt: int
	var bias: float


func paint(tree: NelvarForestData.TreeSpec, style: NelvarTerrainStyle) -> NelvarTreeArt:
	var art := NelvarTreeArt.new()
	art.pixel_size = maxi(1, style.pixel_size)
	var step := float(art.pixel_size)
	var rng := RandomNumberGenerator.new()
	rng.seed = tree.appearance_seed
	var masses := _build_crown(tree, rng)
	var bounds := Rect2(Vector2(minf(0.0, tree.lean) - tree.trunk_radius * 1.8, -tree.trunk_height),
		Vector2(absf(tree.lean) + tree.trunk_radius * 3.6, tree.trunk_height + tree.trunk_radius))
	for mass in masses:
		var reach := mass.axes * (1.0 + WOBBLE)
		bounds = bounds.merge(Rect2(mass.center - reach, reach * 2.0))
	bounds = bounds.grow(step * 2.0)
	var world_origin := ((tree.position + bounds.position) / step).floor() * step
	var size := ((tree.position + bounds.end - world_origin) / step).ceil()
	art.local_rect = Rect2(world_origin - tree.position, size * step)
	var grid := Vector2i((world_origin / step).round())
	var salt := tree.appearance_seed & 0xffff
	# The pixels as bytes, the image made once at the end: painters run on many threads,
	# where every call (set_pixel() too) costs.
	var w := int(size.x)
	var h := int(size.y)
	var data := PackedByteArray()
	data.resize(w * h * 4)
	data.fill(0)
	_paint_trunk(data, w, h, art.local_rect.position, tree, step, grid, salt)
	var leaves := foliage(tree.palette)
	var outline := OUTLINES[clampi(tree.palette, 0, OUTLINES.size() - 1)]
	for mass in masses:
		_paint_mass(data, w, h, art.local_rect.position, mass, step, grid, leaves, outline)
	_drop_stray_outline(data, w, h, outline, leaves[0])
	art.image = Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)
	return art


## The trunk, and the shadow round its foot where no trunk is (_trunk() and _shadow()
## written out: no calls per pixel but the trunk's grain).
func _paint_trunk(data: PackedByteArray, w: int, h: int, corner: Vector2, tree: NelvarForestData.TreeSpec,
		step: float, grid: Vector2i, salt: int) -> void:
	var top := tree.canopy_center().y
	var lean := tree.lean
	var trunk_radius := tree.trunk_radius
	var reach := Vector2(trunk_radius * 1.7, trunk_radius * 0.5 + step * 0.5)
	var bayer := NelvarPixelArt.BAYER
	var bark := NelvarSpriteCanvas.bytes_of(TRUNK)
	var edge := NelvarSpriteCanvas.bytes_of([OUTLINES[0]])
	var shade := NelvarSpriteCanvas.bytes_of([NelvarPixelArt.SHADOW])
	for y in h:
		for x in w:
			var point := corner + Vector2(x + 0.5, y + 0.5) * step
			var cx := grid.x + x
			var cy := grid.y + y
			var at := (y * w + x) * 4
			if point.y >= top and point.y <= step * 0.5:
				var progress := clampf(point.y / top, 0.0, 1.0)
				var center := lean * pow(progress, 1.4)
				var width := trunk_radius * (0.58 - 0.18 * progress)
				if point.y > -step * 2.5:
					width += step
				if point.y > -step:
					width += step
				var across := (point.x - center) / width
				if absf(across) <= 1.0:
					if (point.x - step - center) / width < -1.0:
						data[at] = edge[0]
						data[at + 1] = edge[1]
						data[at + 2] = edge[2]
						data[at + 3] = edge[3]
						continue
					var grain := NelvarPixelArt.value_noise(cx * 0.6, cy * 0.22, salt) - 0.5
					# NelvarPixelArt.ramp(TRUNK, …) written out.
					var t := clampf(0.15 + (across + 1.0) * 0.375 + grain * 0.35, 0.0, 0.9999) * (TRUNK.size() - 1)
					var index := int(t)
					if (t - index) * 16.0 > bayer[(cy & 3) * 4 + (cx & 3)] + 0.5:
						index += 1
					data[at] = bark[index * 4]
					data[at + 1] = bark[index * 4 + 1]
					data[at + 2] = bark[index * 4 + 2]
					data[at + 3] = bark[index * 4 + 3]
					continue
			# NelvarPixelArt.shadow_at(point, Vector2.ZERO, reach, cell)
			var d := ((point - Vector2.ZERO) / reach).length_squared()
			if d > 1.0:
				continue
			if d > 0.55 and (1.0 - (d - 0.55) / 0.45) * 16.0 <= bayer[(cy & 3) * 4 + (cx & 3)] + 0.5:
				continue
			data[at] = shade[0]
			data[at + 1] = shade[1]
			data[at + 2] = shade[2]
			data[at + 3] = shade[3]


static func foliage(palette: int) -> Array[Color]:
	if palette == 1:
		return MEADOW
	if palette == 2:
		return TEAL
	return MINT


## Tiers of wide, overlapping pads; upper tiers drift downwind (to the right).
func _build_crown(tree: NelvarForestData.TreeSpec, rng: RandomNumberGenerator) -> Array[LeafMass]:
	var axes := tree.canopy_axes()
	var center := tree.canopy_center()
	# Tier count follows the crown size: a sapling has two pads, an old tree five or six.
	var tiers := clampi(roundi(axes.y / 22.0), 2, 6)
	var tier_step := axes.y * 2.0 / (float(tiers) + 0.7)
	var tier_height := tier_step * 0.95
	var drift := axes.x * 0.16
	var masses: Array[LeafMass] = []
	for k in tiers:
		var v := float(k) / float(tiers - 1)
		var half_width := axes.x * (0.80 + 0.24 * sin(PI * v) - 0.08 * v) * rng.randf_range(0.92, 1.04)
		var tier_x := center.x + drift * (v - 0.35) + rng.randf_range(-0.05, 0.05) * axes.x
		var tier_y := center.y + axes.y - tier_height - tier_step * k
		var count := clampi(roundi(half_width / (tier_height * 1.6)) + int(rng.randf() < 0.3), 1, 3)
		var segment := half_width * 2.0 / count
		for i in count:
			var mass := _mass(rng, 0.04 * v)
			var x := tier_x - half_width + segment * (i + 0.5) + rng.randf_range(-0.12, 0.12) * segment
			var spread := absf(x - tier_x) / half_width
			mass.axes.y = tier_height * rng.randf_range(0.82, 1.04)
			mass.axes.x = maxf(segment * 0.5 * rng.randf_range(1.2, 1.5), mass.axes.y * 1.5)
			mass.center = Vector2(x, tier_y + mass.axes.y * (0.2 * spread + rng.randf_range(-0.1, 0.1)))
			masses.append(mass)
		if k == tiers / 2:
			# A small pad blown out on the downwind side, like a flag.
			var tip := _mass(rng, 0.04 * v)
			tip.axes = Vector2(tier_height * 0.95, tier_height * 0.55)
			tip.center = Vector2(tier_x + half_width + tip.axes.x * 0.1,
				tier_y + rng.randf_range(-0.2, 0.1) * tier_height)
			masses.append(tip)
	# Lower pads first, so each upper pad's shaded rim cuts a line across the ones below.
	masses.sort_custom(func(a: LeafMass, b: LeafMass) -> bool: return a.center.y > b.center.y)
	return masses


func _mass(rng: RandomNumberGenerator, bias: float) -> LeafMass:
	var mass := LeafMass.new()
	mass.phase = Vector2(rng.randf_range(0.0, 64.0), rng.randf_range(0.0, 64.0))
	mass.salt = rng.randi() & 0xffff
	mass.bias = bias
	return mass


## One pad (_inside() and the ramp written out; the grain and the wobble stay calls).
func _paint_mass(data: PackedByteArray, w: int, h: int, corner: Vector2, mass: LeafMass, step: float,
		grid: Vector2i, leaves: Array[Color], outline: Color) -> void:
	var reach := mass.axes * (1.0 + WOBBLE)
	var from := ((mass.center - reach - corner) / step).floor()
	var to := ((mass.center + reach - corner) / step).ceil()
	var center := mass.center
	var axes := mass.axes
	var phase := mass.phase
	var bias := mass.bias
	var salt := mass.salt + 5
	var light := NelvarPixelArt.LIGHT
	var bayer := NelvarPixelArt.BAYER
	var palette := NelvarSpriteCanvas.bytes_of(leaves)
	var steps := leaves.size() - 1
	var rim := NelvarSpriteCanvas.bytes_of([outline])
	for y in range(maxi(0, int(from.y)), mini(h, int(to.y) + 1)):
		for x in range(maxi(0, int(from.x)), mini(w, int(to.x) + 1)):
			var point := corner + Vector2(x + 0.5, y + 0.5) * step
			var local := (point - center) / axes
			var distance := local.length()
			var edge := 1.0
			if distance > 0.0:
				var direction := local / distance
				edge += WOBBLE * (NelvarPixelArt.value_noise(direction.x * 1.7 + phase.x,
					direction.y * 1.7 + phase.y, 7) * 2.0 - 1.0)
			if distance > edge:
				continue
			local = local / edge
			var cx := grid.x + x
			var cy := grid.y + y
			var nz := sqrt(maxf(0.0, 1.0 - local.length_squared()))
			var lit := local.x * light.x + local.y * light.y + nz * light.z
			var grain := NelvarPixelArt.value_noise(cx * 0.45, cy * 0.45, salt) - 0.5
			var level := 0.32 + 0.5 * lit + bias + grain * LEAF_TEXTURE * 2.0
			var at := (y * w + x) * 4
			if level < OUTLINE_LEVEL and _on_edge(mass, point, step):
				data[at] = rim[0]
				data[at + 1] = rim[1]
				data[at + 2] = rim[2]
				data[at + 3] = rim[3]
				continue
			var t := clampf(level, 0.0, 0.9999) * steps
			var index := int(t)
			if (t - index) * 16.0 > bayer[(cy & 3) * 4 + (cx & 3)] + 0.5:
				index += 1
			data[at] = palette[index * 4]
			data[at + 1] = palette[index * 4 + 1]
			data[at + 2] = palette[index * 4 + 2]
			data[at + 3] = palette[index * 4 + 3]


## Tiny outline fragments inside the crown read as specks, not as pad rims (pieces of
## eight-connected outline pixels, on the bytes).
func _drop_stray_outline(data: PackedByteArray, w: int, h: int, outline: Color, replacement: Color) -> void:
	var mark := NelvarSpriteCanvas.bytes_of([outline])
	var instead := NelvarSpriteCanvas.bytes_of([replacement])
	var count := w * h
	var is_outline := PackedByteArray()
	is_outline.resize(count)
	is_outline.fill(0)
	for i in count:
		if data[i * 4] == mark[0] and data[i * 4 + 1] == mark[1] and data[i * 4 + 2] == mark[2] \
				and data[i * 4 + 3] == mark[3]:
			is_outline[i] = 1
	var seen := PackedByteArray()
	seen.resize(count)
	seen.fill(0)
	var piece := PackedInt32Array()
	var start := is_outline.find(1)
	while start >= 0:
		if seen[start] == 0:
			seen[start] = 1
			piece.clear()
			piece.append(start)
			var k := 0
			while k < piece.size():
				var p := piece[k]
				k += 1
				var px := p % w
				var py := p / w
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						var qx := px + dx
						var qy := py + dy
						if qx >= 0 and qy >= 0 and qx < w and qy < h:
							var q := qy * w + qx
							if seen[q] == 0 and is_outline[q] == 1:
								seen[q] = 1
								piece.append(q)
			if piece.size() < 4:
				for p in piece:
					data[p * 4] = instead[0]
					data[p * 4 + 1] = instead[1]
					data[p * 4 + 2] = instead[2]
					data[p * 4 + 3] = instead[3]
		start = is_outline.find(1, start + 1)


## Position inside the pad's wobbly ellipse in unit coordinates, or INF when outside.
func _inside(mass: LeafMass, point: Vector2) -> Vector2:
	var local := (point - mass.center) / mass.axes
	var distance := local.length()
	var edge := 1.0
	if distance > 0.0:
		var direction := local / distance
		edge += WOBBLE * (NelvarPixelArt.value_noise(direction.x * 1.7 + mass.phase.x,
			direction.y * 1.7 + mass.phase.y, 7) * 2.0 - 1.0)
	if distance > edge:
		return Vector2(INF, INF)
	return local / edge


func _on_edge(mass: LeafMass, point: Vector2, step: float) -> bool:
	for offset: Vector2 in [Vector2(step, 0), Vector2(-step, 0), Vector2(0, step), Vector2(0, -step)]:
		if _inside(mass, point + offset).x == INF:
			return true
	return false
