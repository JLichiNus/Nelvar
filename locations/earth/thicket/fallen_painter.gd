class_name NelvarFallenPainter
extends NelvarGiantArt
## Paints the fallen giant (a hollow trunk lying sunk into the ground) and its root plate
## standing on edge, cut into pieces that each sort by their own lowest point.

const ROT: Array[Color] = [Color8(30, 20, 16), Color8(46, 32, 24), Color8(64, 46, 32), Color8(86, 62, 42)]
const SPLINTER: Array[Color] = [Color8(112, 88, 64), Color8(152, 126, 92), Color8(190, 164, 124)]
const FERN: Array[Color] = [Color8(30, 76, 46), Color8(46, 104, 54), Color8(76, 138, 66)]
const STONE: Array[Color] = [Color8(84, 84, 82), Color8(120, 118, 110), Color8(160, 156, 144)]
## The root plate is cut in bands of columns this wide, not of BAND_ROWS rows (it is
## narrow and tall).
const PLATE_COLUMNS := 4


class FallenPlan extends NelvarGiantArt.Plan:
	var fallen: NelvarThicketData.Fallen
	var axis := Vector2.ZERO
	var normal := Vector2.ZERO
	var start := Vector2.ZERO
	var length := 0.0
	var radius := 0.0
	var tunnel := 0.0
	var sink := 0.0
	var hollow_center := 0.0
	var top := 0.0
	var ground_half := 0.0
	var open := 0.0
	var pieces := 0
	var origins: Array[Vector2] = []
	var alongs := PackedFloat32Array()


## The root plate, painted in bands of PLATE_COLUMNS columns (its strands rise up the
## columns, so the bands share no pixels).
class PlatePlan extends NelvarGiantArt.Plan:
	var fallen: NelvarThicketData.Fallen
	var axis := Vector2.ZERO
	var normal := Vector2.ZERO
	var center := Vector2.ZERO
	var depth := 0.0
	var half := 0.0
	var tall := 0.0

	## The bands' columns: (first, last), left to right.
	func columns() -> Array[Vector2i]:
		var result: Array[Vector2i] = []
		var width := maxi(1, to.x - from.x + 1)
		for first in range(0, width, PLATE_COLUMNS):
			result.append(Vector2i(first, mini(first + PLATE_COLUMNS, width) - 1))
		return result


## The fallen giant: a hollow trunk sunk a little into the ground, its bark half gone, moss,
## fungi and ferns on it; the broken end is open from above (its splintered rim, the rotten
## wood inside); breaches in the south side show the dark inside. Cut along its length. In
## one go here; plan_fallen(), paint_fallen_rows() for each band and finish_fallen() paint the
## same on several threads. Only tests paint in one go.
func paint_fallen(fallen: NelvarThicketData.Fallen) -> Array[Piece]:
	var plan := plan_fallen(fallen)
	var bands := []
	for rows in plan.bands():
		bands.append(paint_fallen_rows(plan, rows))
	return finish_fallen(plan, bands)


func plan_fallen(fallen: NelvarThicketData.Fallen) -> FallenPlan:
	var plan := FallenPlan.new()
	plan.fallen = fallen
	var rng := plan.rng
	rng.seed = fallen.appearance_seed
	plan.salt = rng.randi() & 0xffff
	var axis := fallen.axis()
	var normal := fallen.normal()
	var start := fallen.start / STEP
	var length := fallen.length() / STEP
	# The trunk lies sunk into the ground: its footprint (the collision) is fallen.radius
	# across, the hollow's floor fallen.tunnel.
	var radius := fallen.radius / STEP / sqrt(1.0 - 0.35 * 0.35)
	var tunnel := fallen.tunnel / STEP / sqrt(1.0 - 0.4 * 0.4)
	var sink := radius * 0.35
	var top := sink + radius
	var ground_half := fallen.radius / STEP
	plan.axis = axis
	plan.normal = normal
	plan.start = start
	plan.length = length
	plan.radius = radius
	plan.tunnel = tunnel
	plan.sink = sink
	plan.hollow_center = tunnel * 0.4
	plan.top = top
	plan.ground_half = ground_half
	plan.open = rng.randf_range(34.0, 52.0)
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for corner: Vector2 in [start + normal * ground_half, start - normal * ground_half,
			start + axis * length + normal * ground_half, start + axis * length - normal * ground_half]:
		lo = lo.min(corner)
		hi = hi.max(corner)
	lo -= Vector2(4.0, top + 6.0)
	hi += Vector2(4.0, 4.0)
	plan.from = Vector2i(lo.floor())
	plan.to = Vector2i(hi.ceil()).max(plan.from)
	plan.pieces = int(fallen.length() / NelvarThicketData.PIECE) + 1
	for k in plan.pieces:
		var s0 := k * NelvarThicketData.PIECE / STEP
		var s1 := minf((k + 1) * NelvarThicketData.PIECE / STEP, length)
		var a := start + axis * s0 + normal * ground_half
		var b := start + axis * s1 + normal * ground_half
		var low := a if a.y > b.y else b
		plan.origins.append(Vector2((a.x + b.x) * 0.5, low.y + 1.0) * STEP)
		plan.alongs.append(k * NelvarThicketData.PIECE)
	return plan


## The rows (first, last) of the fallen giant: a band of its picture.
func paint_fallen_rows(plan: FallenPlan, rows: Vector2i) -> Sheet:
	var sheet := plan.band(rows)
	var fallen := plan.fallen
	var salt := plan.salt
	var axis := plan.axis
	var normal := plan.normal
	var start := plan.start
	var length := plan.length
	var radius := plan.radius
	var tunnel := plan.tunnel
	var sink := plan.sink
	var hollow_center := plan.hollow_center
	var top := plan.top
	var open := plan.open
	var pieces := plan.pieces
	var c := normal.y
	# All the loop reads is in locals, and _span(), Sheet.put() and _fallen_bark() are
	# written out (as in paint_trunk_rows).
	var corner := sheet.corner
	var width := sheet.size.x
	var data := sheet.data
	var owner := sheet.owner
	var levels := sheet.level
	var bayer := NelvarPixelArt.BAYER
	var moss: Array = MOSS
	var dead: Array = BARK[Wood.DEAD]
	var oak: Array = BARK[Wood.OAK]
	var span_a := c * c + 1.0
	for y in sheet.size.y:
		for x in width:
			var p := Vector2(corner + Vector2i(x, y)) + Vector2(0.5, 0.5)
			var q := (p - start).dot(normal)
			# _span(q, c, sink, radius): a Vector2, so float32 as it was.
			var b := 2.0 * (q * c - sink)
			var disc := b * b - 4.0 * span_a * (q * q + sink * sink - radius * radius)
			if disc < 0.0:
				continue
			var root := sqrt(disc)
			var outer := Vector2((-b - root) / (2.0 * span_a), (-b + root) / (2.0 * span_a))
			if outer.y < 0.0:
				continue
			var z := outer.y
			var s := (p - start).dot(axis) + z * axis.y
			var cut := INF
			if s > length - open:
				var t := (s - (length - open)) / open
				cut = top * (1.0 - t * 0.55) - NelvarPixelArt.value_noise(s * 0.4, 0.0, salt) * top * 0.3 * t
			var surface := 0
			if z > cut:
				z = cut
				surface = 1
			if z < maxf(outer.x, 0.0):
				continue
			var hollow := Vector2(0.0, -1.0)
			b = 2.0 * (q * c - hollow_center)
			disc = b * b - 4.0 * span_a * (q * q + hollow_center * hollow_center - tunnel * tunnel)
			if disc >= 0.0:
				root = sqrt(disc)
				hollow = Vector2((-b - root) / (2.0 * span_a), (-b + root) / (2.0 * span_a))
			if hollow.y >= 0.0 and z > hollow.x and z < hollow.y and surface == 1:
				# Looking into the hollow: its rotten bottom, or the floor of the tunnel.
				z = hollow.x
				surface = 2
				if z < 0.5:
					continue
			s = (p - start).dot(axis) + z * axis.y
			if s < 0.0 or s > length:
				continue
			var across := q + z * c
			var gx := corner.x + x
			var gy := corner.y + y
			var piece := clampi(int(s * STEP / NelvarThicketData.PIECE), 0, pieces - 1)
			var color: Color
			var level := 0.5
			match surface:
				0:
					var n := Vector3(normal.x * across / radius, normal.y * across / radius, (z - sink) / radius)
					var shade := n.x * SUN.x + n.y * SUN.y + n.z * SUN.z
					level = 0.28 + shade * 0.5
					# _fallen_bark(): a palette and a level, ramped below, or the outline.
					var palette := oak
					var tone := level
					var cracked := false
					if level > 0.5 and z > radius * 0.9 and NelvarPixelArt.value_noise(gx * 0.12, gy * 0.12, salt + 3) > 0.45:
						palette = moss
						tone = level - 0.15
					elif NelvarPixelArt.value_noise(s * 0.05, across * 0.08, salt + 1) > 0.7:
						# Bark gone: grey wood with long cracks along the trunk.
						if absf(NelvarPixelArt.value_noise(s * 0.012, across * 0.4, salt + 2) - 0.5) < 0.04:
							cracked = true
						palette = dead
					else:
						var furrow := NelvarPixelArt.value_noise(s * 0.03, across * 0.35, salt + 4)
						tone = level - 0.35 if furrow < 0.34 else level + (furrow - 0.5) * 0.3
					if cracked:
						color = OUTLINE
					else:
						var t := clampf(tone, 0.0, 0.9999) * (palette.size() - 1)
						var shade_index := int(t)
						if (t - shade_index) * 16.0 > bayer[(gy & 3) * 4 + (gx & 3)] + 0.5:
							shade_index += 1
						color = palette[mini(shade_index, palette.size() - 1)]
					if across > tunnel * 0.6 and z < top * 0.62 and fallen.in_breach(s * STEP):
						var breach := _breach_at(fallen, s * STEP)
						var arch := (1.0 - pow(absf(s * STEP - breach.x) / (breach.y * 0.5), 2.0)) * top * 0.62
						if z < arch - 1.0:
							color = NelvarPixelArt.ramp(DARK_HOLE, z / maxf(arch, 1.0), Vector2i(gx, gy))
							level = 0.1
						elif z < arch + 1.0:
							color = NelvarPixelArt.ramp(SPLINTER, 0.6, Vector2i(gx, gy))
				1:
					color = NelvarPixelArt.ramp(SPLINTER, 0.55 + NelvarPixelArt.value_noise(gx * 0.5, gy * 0.5, salt) * 0.4, Vector2i(gx, gy))
					level = 0.8
				2:
					color = NelvarPixelArt.ramp(ROT, 0.25 + z / maxf(1.0, tunnel) * 0.5
						+ NelvarPixelArt.value_noise(gx * 0.3, gy * 0.3, salt + 2) * 0.3, Vector2i(gx, gy))
					level = 0.3
					if NelvarPixelArt.hash01(floori(s / 5.0), floori(z / 3.0), salt + 4) < 0.05:
						color = SPLINTER[1]
					# Scratches on the walls, from the inside: three strokes at a time.
					var group := floori(s / 22.0)
					if NelvarPixelArt.hash01(group, 9, salt) < 0.3:
						var u := fposmod(s, 22.0)
						var stroke := fposmod(u - z * 0.6, 4.0)
						if u < 12.0 and stroke < 1.0 and z > tunnel * 0.3 and z < tunnel * 1.2:
							color = SPLINTER[2]
			var i := y * width + x
			data[i * 4] = color.r8
			data[i * 4 + 1] = color.g8
			data[i * 4 + 2] = color.b8
			data[i * 4 + 3] = 255 if z < 3.0 else FADES
			owner[i] = piece
			levels[i] = level
	return sheet


## The fallen giant from its bands (in order): its outline, fungi and ferns, cut in pieces.
func finish_fallen(plan: FallenPlan, bands: Array) -> Array[Piece]:
	var sheet := plan.sheet(bands)
	sheet.outline(OUTLINE, 0.36)
	_fallen_growth(sheet, plan.fallen, plan.rng, plan.start, plan.axis, plan.normal, plan.length, plan.top, plan.sink,
		plan.radius, plan.ground_half)
	return sheet.cut(plan.pieces, plan.origins, plan.alongs)


func _breach_at(fallen: NelvarThicketData.Fallen, along: float) -> Vector2:
	for breach in fallen.breaches:
		if absf(along - breach.x) < breach.y * 0.5:
			return breach
	return Vector2(along, 1.0)


## Shelf fungi on the south side, ferns and grass on the top.
func _fallen_growth(sheet: Sheet, _fallen: NelvarThicketData.Fallen, rng: RandomNumberGenerator, start: Vector2,
		axis: Vector2, normal: Vector2, length: float, top: float, sink: float, radius: float, _ground_half: float) -> void:
	var salt := rng.randi() & 0xffff
	for i in rng.randi_range(4, 7):
		var s := rng.randf_range(20.0, length - 40.0)
		var z := rng.randf_range(0.2, 0.6) * top
		var across := sqrt(maxf(0.0, radius * radius - pow(z - sink, 2.0)))
		var at := start + axis * s + normal * across - Vector2(0.0, z)
		_shelf(sheet, at, Vector2(rng.randf_range(5.0, 10.0), rng.randf_range(2.0, 4.0)), salt + i)
	for i in rng.randi_range(6, 10):
		var s := rng.randf_range(16.0, length - 50.0)
		var base := start + axis * s - Vector2(0.0, top - 1.0)
		var fronds := rng.randi_range(3, 6)
		for f in fronds:
			var angle := lerpf(-PI + 0.5, -0.5, (f + 0.5) / fronds)
			var reach := rng.randf_range(5.0, 11.0)
			for k in int(reach * 1.3):
				var t := k / (reach * 1.3)
				var point := base + Vector2.from_angle(angle) * t * reach + Vector2(0.0, t * t * reach * 0.5)
				var p := Vector2i(point.floor()) - sheet.corner
				if sheet.inside(p.x, p.y):
					var piece := clampi(int(s * STEP / NelvarThicketData.PIECE), 0, 9999)
					sheet.put(p.x, p.y, FERN[clampi(int(t * 3.0), 0, 2)], FADES, piece, 0.6)


## The root plate torn out with the fallen giant: a wall of tangled roots and earth standing
## on edge, stones caught in it, rootlets hanging off. In one go here; plan_plate(),
## paint_plate_columns() for each of PlatePlan.columns() (on any threads) and finish_plate()
## paint the same: a ground pixel paints only up its own column, so the columns never meet.
## Only tests paint in one go.
func paint_plate(fallen: NelvarThicketData.Fallen) -> Piece:
	var plan := plan_plate(fallen)
	var bands := []
	for columns in plan.columns():
		bands.append(paint_plate_columns(plan, columns))
	return finish_plate(plan, bands)


func plan_plate(fallen: NelvarThicketData.Fallen) -> PlatePlan:
	var plan := PlatePlan.new()
	plan.fallen = fallen
	plan.rng.seed = fallen.appearance_seed + 17
	plan.salt = plan.rng.randi() & 0xffff
	plan.axis = fallen.axis()
	plan.normal = fallen.normal()
	plan.center = fallen.plate_center / STEP
	plan.depth = fallen.plate_depth / STEP
	plan.half = fallen.plate_half / STEP
	plan.tall = plan.half * 0.95
	var reach := plan.half + plan.depth + 4.0
	plan.from = Vector2i((plan.center - Vector2(reach, reach + plan.tall + 4.0)).floor())
	plan.to = Vector2i((plan.center + Vector2(reach, reach + 2.0)).ceil())
	return plan


## The columns (first, last) of the root plate: [its Sheet, the lowest ground row painted
## there (-INF: none), that row's first ground point].
func paint_plate_columns(plan: PlatePlan, columns: Vector2i) -> Array:
	# Locals only and Sheet.put() written out, as in NelvarTrunkPainter.paint_trunk_rows().
	var sheet := Sheet.new(Vector2i(plan.from.x + columns.x, plan.from.y), Vector2i(plan.from.x + columns.y, plan.to.y))
	var salt := plan.salt
	var axis := plan.axis
	var normal := plan.normal
	var center := plan.center
	var depth := plan.depth
	var half := plan.half
	var tall := plan.tall
	var corner := sheet.corner
	var width := sheet.size.x
	var rows := sheet.size.y
	var data := sheet.data
	var owner := sheet.owner
	var levels := sheet.level
	var bottom := -INF
	var origin := center
	for y in rows:
		for x in width:
			var ground := Vector2(corner + Vector2i(x, y)) + Vector2(0.5, 0.5)
			var local := Vector2((ground - center).dot(axis) / depth, (ground - center).dot(normal) / half)
			var d := local.length()
			if d > 1.0:
				continue
			if ground.y > bottom:
				bottom = ground.y
				origin = ground + Vector2(0.0, 0.5)
			var height := tall * sqrt(maxf(0.0, 1.0 - local.y * local.y)) * (0.75 + 0.25 * sqrt(maxf(0.0, 1.0 - local.x * local.x)))
			var gx := corner.x + x
			var gy := corner.y + y
			for z in int(height) + 1:
				var h := height - z
				var py := y - int(round(h))
				if py < 0 or py >= rows:
					continue
				# Strands of root fanning out from the stump's middle, earth between them.
				var spoke := atan2(h - tall * 0.45, local.y * half)
				var strand := sin(spoke * 11.0 + NelvarPixelArt.value_noise(local.y * 4.0, h * 0.08, salt) * 5.0)
				var level := 0.35 + local.y * 0.15 * normal.x + (h / tall) * 0.3 + (0.15 if z == 0 else -0.1)
				var color: Color
				if strand > 0.55:
					color = NelvarPixelArt.ramp(BARK[Wood.OAK], level + 0.1, Vector2i(gx, gy - z))
				elif NelvarPixelArt.hash01(floori(local.y * half / 3.0), floori(h / 3.0), salt) < 0.04:
					color = NelvarPixelArt.ramp(STONE, level, Vector2i(gx, gy - z))
				else:
					color = NelvarPixelArt.ramp(SOIL, level + NelvarPixelArt.value_noise(gx * 0.3, (gy - z) * 0.3, salt + 1) * 0.3, Vector2i(gx, gy - z))
				var i := py * width + x
				data[i * 4] = color.r8
				data[i * 4 + 1] = color.g8
				data[i * 4 + 2] = color.b8
				data[i * 4 + 3] = 255
				owner[i] = 0
				levels[i] = level
	return [sheet, bottom, origin]


## The root plate from its columns (in order): its outline, the rootlets, cut out.
func finish_plate(plan: PlatePlan, bands: Array) -> Piece:
	var sheet := Sheet.new(plan.from, plan.to)
	var data := PackedByteArray()
	var owner := PackedInt32Array()
	var level := PackedFloat32Array()
	for y in sheet.size.y:
		for band: Array in bands:
			var part: Sheet = band[0]
			var w := part.size.x
			data.append_array(part.data.slice(y * w * 4, (y + 1) * w * 4))
			owner.append_array(part.owner.slice(y * w, (y + 1) * w))
			level.append_array(part.level.slice(y * w, (y + 1) * w))
	sheet.data = data
	sheet.owner = owner
	sheet.level = level
	# The lowest row's first point, as painting row by row would find it.
	var bottom := -INF
	var origin := plan.center
	for band: Array in bands:
		if band[1] > bottom:
			bottom = band[1]
			origin = band[2]
	sheet.outline(OUTLINE, 0.4)
	# Rootlets hanging off the lower edge.
	var rng := plan.rng
	var center := plan.center
	var half := plan.half
	var tall := plan.tall
	for i in rng.randi_range(10, 18):
		var v := rng.randf_range(-0.9, 0.9)
		var at := center + plan.normal * v * half - Vector2(0.0, tall * sqrt(1.0 - v * v) * rng.randf_range(0.1, 0.9))
		for k in rng.randi_range(3, 8):
			var p := Vector2i((at + Vector2(sin(k * 0.9 + i) * 0.6, k)).floor()) - sheet.corner
			if sheet.inside(p.x, p.y):
				sheet.put(p.x, p.y, SOIL[0] if k % 2 == 0 else OUTLINE, 255, 0, 0.2)
	var origins: Array[Vector2] = [origin * STEP]
	var pieces := sheet.cut(1, origins, PackedFloat32Array([0.0]))
	return pieces[0] if not pieces.is_empty() else null
