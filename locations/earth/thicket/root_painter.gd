class_name NelvarRootPainter
extends NelvarGiantArt
## Paints the giants' roots lying along the ground, cut into pieces that each sort by their
## own lowest point.


## A root lying along the ground: a ridge of bark, lit from above and the right, moss on
## top, soil and rootlets at its flanks; an arch stands off the ground; under a trail only a
## hump of soil shows. Cut into pieces of NelvarThicketData.PIECE along it.
func paint_root(root: NelvarThicketData.Root, species: int) -> Array[Piece]:
	var rng := RandomNumberGenerator.new()
	rng.seed = root.appearance_seed
	var colors: Array = BARK[species] if species != Wood.DEAD else BARK[Wood.OAK]
	if species == Wood.BIRCH:
		colors = [Color8(70, 66, 62), Color8(112, 106, 98), Color8(158, 152, 140), Color8(196, 190, 178), Color8(222, 218, 206)]
	var salt := rng.randi() & 0xffff
	var points := PackedVector2Array()
	for p in root.points:
		points.append(p / STEP)
	var lo := Vector2.INF
	var hi := -Vector2.INF
	var tallest := 0.0
	for i in points.size():
		var half := root.widths[i] / STEP * 0.5 + 2.0
		lo = lo.min(points[i] - Vector2.ONE * half)
		hi = hi.max(points[i] + Vector2.ONE * half)
		tallest = maxf(tallest, root.heights[i])
	lo.y -= tallest + 2.0
	var sheet := Sheet.new(Vector2i(lo.floor()), Vector2i(hi.ceil()))
	# The ground under the root: for each pixel the nearest point on the line.
	var count := sheet.size.x * sheet.size.y
	var distance := PackedFloat32Array()
	distance.resize(count)
	distance.fill(INF)
	var along := PackedFloat32Array()
	along.resize(count)
	var side := PackedVector2Array()
	side.resize(count)
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var reach := maxf(root.widths[i], root.widths[i + 1]) / STEP * 0.5 + 1.0
		var from := Vector2i((a.min(b) - Vector2.ONE * reach).floor()) - sheet.corner
		var to := Vector2i((a.max(b) + Vector2.ONE * reach).ceil()) - sheet.corner
		var ab := b - a
		var length_squared := maxf(ab.length_squared(), 0.0001)
		var normal := ab.normalized().orthogonal()
		for y in range(maxi(0, from.y), mini(sheet.size.y, to.y + 1)):
			for x in range(maxi(0, from.x), mini(sheet.size.x, to.x + 1)):
				var p := Vector2(sheet.corner + Vector2i(x, y)) + Vector2(0.5, 0.5)
				var t := clampf((p - a).dot(ab) / length_squared, 0.0, 1.0)
				var d := p.distance_to(a + ab * t)
				var index := y * sheet.size.x + x
				if d < distance[index]:
					distance[index] = d
					along[index] = (i + t) * NelvarThicketData.ROOT_STEP
					side[index] = normal * signf((p - a).dot(normal))
	var pieces := int(root.length() / NelvarThicketData.PIECE) + 1
	var origins: Array[Vector2] = []
	origins.resize(pieces)
	origins.fill(Vector2.INF)
	var alongs := PackedFloat32Array()
	alongs.resize(pieces)
	# Columns of the ridge, from the back rows to the front ones: the front covers the back.
	# (The root's and the sheet's arrays in locals: see NelvarTrunkPainter.paint_trunk_rows().)
	var widths := root.widths
	var heights := root.heights
	var lifts := root.lifts
	var parts := root.parts
	var corner := sheet.corner
	var width := sheet.size.x
	for y in sheet.size.y:
		for x in width:
			var index := y * width + x
			if distance[index] == INF:
				continue
			var s := along[index]
			var k := clampi(int(s / NelvarThicketData.ROOT_STEP), 0, points.size() - 2)
			var t := s / NelvarThicketData.ROOT_STEP - k
			var half := lerpf(widths[k], widths[k + 1], t) / STEP * 0.5
			var across := distance[index] / half
			if across > 1.0:
				continue
			var part := parts[k] if t < 0.5 else parts[k + 1]
			var top := lerpf(heights[k], heights[k + 1], t)
			var lift := lerpf(lifts[k], lifts[k + 1], t)
			var profile := sqrt(1.0 - across * across)
			var low := 0.0
			var high := top * profile
			if lift > 0.0:
				var body := top - lift
				low = lift + body * 0.5 * (1.0 - profile)
				high = lift + body * (0.5 + 0.5 * profile)
			var piece := clampi(int(s / NelvarThicketData.PIECE), 0, pieces - 1)
			var ground := Vector2(corner + Vector2i(x, y)) + Vector2(1.0, 1.0)
			if not origins[piece].is_finite() or ground.y * STEP > origins[piece].y:
				origins[piece] = ground * STEP
				alongs[piece] = s
			var normal: Vector2 = side[index] * across
			var shade := normal.x * SUN.x + normal.y * SUN.y + profile * SUN.z
			var level := 0.25 + shade * 0.55
			var gx := corner.x + x
			var gy := corner.y + y
			var steps := maxi(1, int(round(high - low)) + 1)
			for z in steps:
				var height := high - z
				var py := y - int(round(height))
				var color: Color
				if part == Part.PASS:
					color = ramp(SOIL, level + 0.15, gx, gy) if NelvarPixelArt.value_noise(gx * 0.6, gy * 0.6, salt) < 0.6 \
						else ramp(colors, level, gx, gy)
				elif z == 0:
					color = _root_top(colors, s, across, level, gx, gy, salt, top)
				else:
					color = ramp(colors, level - 0.22 - z * 0.015, gx, gy - z)
					if height < 1.5 and lift <= 0.0:
						color = ramp(SOIL, 0.35 + NelvarPixelArt.value_noise(gx, gy, salt + 3) * 0.4, gx, gy)
				sheet.put(x, py, color, 255, piece, level - (0.0 if z == 0 else 0.3))
	sheet.outline(OUTLINE, 0.42)
	_rootlets(sheet, root, points, salt)
	return sheet.cut(pieces, origins, alongs)


func _root_top(colors: Array, along: float, across: float, level: float, gx: int, gy: int, salt: int,
		height: float) -> Color:
	var ridge := NelvarPixelArt.value_noise(along * 0.08, across * 2.0, salt)
	if level > 0.45 and across < 0.6 and height > 6.0 and NelvarPixelArt.value_noise(gx * 0.18, gy * 0.18, salt + 11) > 0.58:
		return ramp(MOSS, level - 0.1, gx, gy)
	if ridge < 0.3:
		return ramp(colors, level - 0.3, gx, gy)
	return ramp(colors, level + (ridge - 0.5) * 0.3, gx, gy)


## Fine rootlets running off the flanks into the soil, in the pieces they leave from.
func _rootlets(sheet: Sheet, root: NelvarThicketData.Root, points: PackedVector2Array, salt: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = salt
	for i in range(2, points.size() - 1, 3):
		if root.parts[i] == Part.PASS or root.parts[i] == Part.ARCH:
			continue
		var direction := points[i].direction_to(points[i + 1])
		var normal := direction.orthogonal() * (1.0 if rng.randf() < 0.5 else -1.0)
		var at := points[i] + normal * (root.widths[i] / STEP * 0.5)
		var length := rng.randi_range(2, 5)
		var piece := clampi(int(i * NelvarThicketData.ROOT_STEP / NelvarThicketData.PIECE), 0, 9999)
		for k in length:
			var p := Vector2i((at + normal * k + direction * sin(k * 1.3) * 0.7).floor()) - sheet.corner
			if sheet.inside(p.x, p.y) and not sheet.is_body(p.x, p.y):
				sheet.put(p.x, p.y, SOIL[0] if k > 1 else OUTLINE, 255, piece, 0.2)

