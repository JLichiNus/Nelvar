class_name NelvarTrunkPainter
extends NelvarGiantArt
## Paints a giant's trunk: a wall wider than the screen, its foot with the flare and the
## buttresses, the bark of its kind going up out of the top of the screen, its top fading out
## smoothly (giant_trunk.gdshader); moss at the foot, shelf fungi, resin, chaga, a hollow.

## The foot of a trunk this many art pixels high never thins out.
const FOOT_BAND := 40.0
## The bark goes this far (world units) above the front of a trunk's base, its top TOP_FADE
## of it fading out (giant_trunk.gdshader): solid past the top of the screen at the default
## zoom wherever the foot is on screen.
const TRUNK_REACH := 1500.0
const TOP_FADE := 700.0
## Size of a pine's bark plate, art pixels (around the trunk, along it).
const PINE_PLATE := Vector2(12.0, 40.0)
const FOOT_MOSS: Array[Color] = [Color8(36, 50, 30), Color8(50, 70, 38), Color8(70, 92, 48), Color8(94, 114, 60)]
const HOLLOW := Color8(14, 10, 10)
const RESIN: Array[Color] = [Color8(150, 82, 18), Color8(214, 142, 36), Color8(248, 206, 104)]
const BIRCH_MARK := Color8(36, 34, 38)
const CHAGA: Array[Color] = [Color8(24, 18, 16), Color8(46, 34, 28), Color8(70, 52, 40)]
## How much a trunk's foot flares out.
const FLARE := 0.16


class TrunkPlan extends NelvarGiantArt.Plan:
	var giant: NelvarThicketData.Giant
	var r := 0.0
	var h := 0.0
	var tall := 0.0
	var center := Vector2.ZERO
	var colors: Array
	var slant := 0.0
	## Per column: the height of the base (the front of the circle) and the buttress running
	## down there: its ridge on the base, the column across it (-1..1), its reach and height.
	var bottoms := PackedFloat64Array()
	var ridges := PackedFloat64Array()
	var ridge_dx := PackedFloat64Array()
	var ridge_reach := PackedFloat64Array()
	var ridge_height := PackedFloat64Array()


## How high above its centre a trunk is painted (world units).
static func trunk_top(giant: NelvarThicketData.Giant) -> float:
	return maxf(giant.height + TOP_FADE * 0.5, TRUNK_REACH - giant.radius)


## A giant's trunk: the foot along the front of its base circle with a flare, the bark of
## its kind lit from the right with a bright rim, moss at the foot, shelf fungi, now and then
## a hollow; plain bark above the seen height up to trunk_top(). `eye` is the hollow's
## middle. In one go here; plan_trunk(), paint_trunk_rows() for each band of
## TrunkPlan.bands() (on any threads) and finish_trunk() paint the same.
## Only tests paint in one go.
func paint_trunk(giant: NelvarThicketData.Giant) -> NelvarSpriteArt:
	var plan := plan_trunk(giant)
	var bands := []
	for rows in plan.bands():
		bands.append(paint_trunk_rows(plan, rows))
	return finish_trunk(plan, bands)


func plan_trunk(giant: NelvarThicketData.Giant) -> TrunkPlan:
	var plan := TrunkPlan.new()
	plan.giant = giant
	var rng := plan.rng
	rng.seed = giant.appearance_seed
	var r := giant.radius / STEP
	plan.r = r
	plan.h = giant.height / STEP
	plan.tall = trunk_top(giant) / STEP
	var center := giant.center / STEP
	plan.center = center
	var reach := r * (1.0 + FLARE) + 14.0
	plan.from = Vector2i((center + Vector2(-reach, -plan.tall)).floor())
	plan.to = Vector2i((center + Vector2(reach, r + 3.0)).ceil()).max(plan.from)
	plan.colors = BARK[giant.species]
	plan.salt = rng.randi() & 0xffff
	plan.slant = rng.randf_range(-0.05, 0.05)
	# Buttresses: ridges of the foot running down into the roots (x, half width, reach, height).
	var buttresses: Array[Vector4] = []
	for i in rng.randi_range(5, 7):
		var at := lerpf(-0.92, 0.92, (i + rng.randf_range(0.2, 0.8)) / 6.5)
		buttresses.append(Vector4(at * r * (1.0 + FLARE), r * rng.randf_range(0.1, 0.18),
			r * rng.randf_range(0.08, 0.2), r * rng.randf_range(0.35, 0.7)))
	# Height above the ground in each column: the base is the front of the circle, pushed out
	# where a buttress runs down (the highest one there).
	var width := plan.to.x - plan.from.x + 1
	plan.bottoms.resize(width)
	plan.ridges.resize(width)
	plan.ridge_dx.resize(width)
	plan.ridge_reach.resize(width)
	plan.ridge_height.resize(width)
	for x in width:
		var local_x := (Vector2(plan.from + Vector2i(x, 0)) + Vector2(0.5, 0.5) - center).x
		plan.bottoms[x] = r * sqrt(maxf(0.0, 1.0 - pow(local_x / (r * (1.0 + FLARE)), 2.0)))
		var ridge := 0.0
		for b in buttresses:
			var dx := (local_x - b.x) / b.y
			if absf(dx) < 1.0:
				var bump := (1.0 - dx * dx)
				if bump * b.z > ridge:
					ridge = bump * b.z
					plan.ridge_dx[x] = dx
					plan.ridge_reach[x] = b.z
					plan.ridge_height[x] = b.w
		plan.ridges[x] = ridge
	return plan


## The rows (first, last) of a trunk: a band of its picture.
func paint_trunk_rows(plan: TrunkPlan, rows: Vector2i) -> Sheet:
	# All the loop reads is in locals, and Sheet.put() is written out: in the editor's build
	# each call and each read of another object's property takes a lock all threads share.
	var sheet := plan.band(rows)
	var species := plan.giant.species
	var birch := species == Wood.BIRCH
	var r := plan.r
	var center := plan.center
	var colors := plan.colors
	var bright: Color = colors[colors.size() - 1]
	var salt := plan.salt
	var tall := plan.tall
	var slant := plan.slant
	var bottoms := plan.bottoms
	var ridges := plan.ridges
	var ridge_dx := plan.ridge_dx
	var ridge_reach := plan.ridge_reach
	var ridge_height := plan.ridge_height
	var corner := sheet.corner
	var width := sheet.size.x
	var data := sheet.data
	var owner := sheet.owner
	var levels := sheet.level
	var bayer := NelvarPixelArt.BAYER
	var foot_limit := 23.0 * (0.5 if birch else 1.0)
	# NelvarPixelArt.value_noise() and hash01() are written out in the loop on these (not
	# those only looked up at the foot or now and then); the salts already multiplied.
	var nx := 0.0
	var ny := 0.0
	var ix := 0
	var iy := 0
	var sx := 0.0
	var sy := 0.0
	var hc := 0
	var hh := 0
	var na := 0.0
	var nb := 0.0
	var nc := 0.0
	var nd := 0.0
	var salt_0 := salt * 2246822519
	var salt_3 := (salt + 3) * 2246822519
	var salt_4 := (salt + 4) * 2246822519
	var salt_5 := (salt + 5) * 2246822519
	var salt_6 := (salt + 6) * 2246822519
	var salt_8 := (salt + 8) * 2246822519
	var salt_9 := (salt + 9) * 2246822519
	# A pine's plates: the jittered middle of each cell of the plate grid this band can reach
	# and its tone, worked out once here, not nine times a pixel (`around` is within ±r·π/2,
	# the warp within ±5; two cells to spare each way).
	var plate_from := Vector2i.ZERO
	var plates_wide := 0
	var plate_points := PackedVector2Array()
	var plate_tones := PackedFloat64Array()
	if species == Wood.PINE:
		var reach := r * PI * 0.5 + 5.0
		var top := float(corner.y) + 0.5 - center.y
		plate_from = Vector2i(floori(-reach / PINE_PLATE.x) - 2, floori(top / PINE_PLATE.y) - 2)
		var plate_to := Vector2i(floori(reach / PINE_PLATE.x) + 2,
			floori((top + sheet.size.y) / PINE_PLATE.y) + 2)
		plates_wide = plate_to.x - plate_from.x + 1
		for cy in range(plate_from.y, plate_to.y + 1):
			for cx in range(plate_from.x, plate_to.x + 1):
				plate_points.append(Vector2(Vector2i(cx, cy)) + Vector2(
					0.15 + 0.7 * NelvarPixelArt.hash01(cx, cy, salt + 1),
					0.1 + 0.8 * NelvarPixelArt.hash01(cx, cy, salt + 2)))
				plate_tones.append(NelvarPixelArt.hash01(cx, cy, salt + 3) - 0.5)
	for y in sheet.size.y:
		for x in width:
			var world := Vector2(corner + Vector2i(x, y))
			var local := world + Vector2(0.5, 0.5) - center
			var bottom := bottoms[x]
			var ridge := ridges[x]
			var ridge_side := 0.0
			if ridge > 0.0:
				ridge_side = ridge_dx[x] * minf(1.0, ridge_height[x] / maxf(1.0, bottom + ridge_reach[x] - local.y))
			bottom += ridge
			var above := bottom - local.y
			if above < 0.0 or local.y < -tall:
				continue
			var half := r * (1.0 + FLARE * exp(-above / (r * 0.32)))
			var lean := slant * maxf(0.0, -local.y)
			var u := (local.x - lean) / half
			if absf(u) > 1.0:
				continue
			var gx := corner.x + x
			var gy := corner.y + y
			var nz := sqrt(maxf(0.0, 1.0 - u * u))
			var lit := u * SUN.x + nz * 0.72
			var level := 0.3 + lit * 0.5
			if ridge > 0.0 and above < r * 0.7:
				# The flanks of a buttress: lit on the right, shaded on the left.
				level += ridge_side * 0.35 * (1.0 - above / (r * 0.7))
			# Around the trunk, along its bark: the pattern of each kind (_bark() written out:
			# it picks a palette and a level, ramped once below, or a colour of its own).
			var around := asin(clampf(u, -1.0, 1.0)) * r
			var ly := local.y
			var palette: Array = colors
			var shade := level
			var color := Color()
			var fixed := false
			match species:
				Wood.OAK:
					nx = around * 0.32
					ny = ly * 0.035
					ix = floori(nx)
					iy = floori(ny)
					sx = nx - ix
					sy = ny - iy
					sx = sx * sx * (3.0 - 2.0 * sx)
					sy = sy * sy * (3.0 - 2.0 * sy)
					hc = ix * 374761393 + iy * 668265263 + salt_0
					hh = hc & 0xffffffff
					hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
					na = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
					hh = (hc + 374761393) & 0xffffffff
					hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
					nb = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
					hh = (hc + 668265263) & 0xffffffff
					hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
					nc = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
					hh = (hc + 374761393 + 668265263) & 0xffffffff
					hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
					nd = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
					var furrow := na + (nb - na) * sx + (nc - na) * sy + (na - nb - nc + nd) * sx * sy
					nx = around * 0.32
					ny = ly * 0.16
					ix = floori(nx)
					iy = floori(ny)
					sx = nx - ix
					sy = ny - iy
					sx = sx * sx * (3.0 - 2.0 * sx)
					sy = sy * sy * (3.0 - 2.0 * sy)
					hc = ix * 374761393 + iy * 668265263 + salt_3
					hh = hc & 0xffffffff
					hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
					na = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
					hh = (hc + 374761393) & 0xffffffff
					hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
					nb = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
					hh = (hc + 668265263) & 0xffffffff
					hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
					nc = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
					hh = (hc + 374761393 + 668265263) & 0xffffffff
					hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
					nd = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
					var plates := na + (nb - na) * sx + (nc - na) * sy + (na - nb - nc + nd) * sx * sy
					if furrow < 0.36:
						if furrow < 0.3 and above < 120.0 and NelvarPixelArt.value_noise(around * 0.5, ly * 0.08, salt + 5) > 0.55:
							palette = MOSS
							shade = level - 0.05
						else:
							shade = level - 0.4
					elif plates < 0.2:
						shade = level - 0.25
					else:
						shade = level + (furrow - 0.5) * 0.4
				Wood.PINE:
					# Thick plates of an old pine: irregular, much longer than wide, split by furrows
					# that wander up the trunk (cells of a jittered grid measured stretched along
					# the trunk).
					nx = around * 0.04
					ny = ly * 0.015
					ix = floori(nx)
					iy = floori(ny)
					sx = nx - ix
					sy = ny - iy
					sx = sx * sx * (3.0 - 2.0 * sx)
					sy = sy * sy * (3.0 - 2.0 * sy)
					hc = ix * 374761393 + iy * 668265263 + salt_0
					hh = hc & 0xffffffff
					hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
					na = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
					hh = (hc + 374761393) & 0xffffffff
					hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
					nb = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
					hh = (hc + 668265263) & 0xffffffff
					hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
					nc = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
					hh = (hc + 374761393 + 668265263) & 0xffffffff
					hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
					nd = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
					var warp_noise := na + (nb - na) * sx + (nc - na) * sy + (na - nb - nc + nd) * sx * sy
					var warp := (warp_noise - 0.5) * 10.0
					var q := Vector2(around + warp, ly) / PINE_PLATE
					var base := Vector2i(q.floor())
					var f1 := INF
					var f2 := INF
					var near := Vector2.ZERO
					var second := Vector2.ZERO
					var plate := Vector2i.ZERO
					for j in range(-1, 2):
						for i in range(-1, 2):
							var c := base + Vector2i(i, j)
							var p := plate_points[(c.y - plate_from.y) * plates_wide + c.x - plate_from.x]
							var d := q.distance_to(p)
							if d < f1:
								f2 = f1
								second = near
								f1 = d
								near = p
								plate = c
							elif d < f2:
								f2 = d
								second = p
					# Distance to the furrow in art pixels (roughly). The furrows between plates side
					# by side run up the trunk wide and deep; the cracks between plates one above
					# the other are thin.
					var normal := (second - near).normalized() * PINE_PLATE
					var edge := (f2 - f1) * 0.5 * normal.length()
					var across := absf(normal.normalized().x)
					nx = around * 0.2
					ny = ly * 0.05
					ix = floori(nx)
					iy = floori(ny)
					sx = nx - ix
					sy = ny - iy
					sx = sx * sx * (3.0 - 2.0 * sx)
					sy = sy * sy * (3.0 - 2.0 * sy)
					hc = ix * 374761393 + iy * 668265263 + salt_6
					hh = hc & 0xffffffff
					hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
					na = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
					hh = (hc + 374761393) & 0xffffffff
					hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
					nb = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
					hh = (hc + 668265263) & 0xffffffff
					hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
					nc = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
					hh = (hc + 374761393 + 668265263) & 0xffffffff
					hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
					nd = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
					var width_noise := na + (nb - na) * sx + (nc - na) * sy + (na - nb - nc + nd) * sx * sy
					var furrow := (0.7 + width_noise * 1.6) * lerpf(0.4, 1.0, across)
					if edge < furrow:
						shade = level - (0.75 if edge < furrow * 0.5 and across > 0.5 else 0.55)
					else:
						var o := q - near
						var tone := plate_tones[(plate.y - plate_from.y) * plates_wide + plate.x - plate_from.x]
						# A flat plate, its edge along a deep furrow lit on the right side, shaded on
						# the left; its lower lip in shadow.
						var plate_shade := tone * 0.25 + o.x * 0.12
						if edge < furrow + 1.5:
							if across > 0.5:
								plate_shade += 0.15 if second.x < near.x else -0.18
							elif second.y > near.y:
								plate_shade -= 0.15
						# Fibres along the trunk, and the orange underneath where the top layer
						# flaked off.
						nx = around * 0.6
						ny = ly * 0.07
						ix = floori(nx)
						iy = floori(ny)
						sx = nx - ix
						sy = ny - iy
						sx = sx * sx * (3.0 - 2.0 * sx)
						sy = sy * sy * (3.0 - 2.0 * sy)
						hc = ix * 374761393 + iy * 668265263 + salt_4
						hh = hc & 0xffffffff
						hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
						na = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
						hh = (hc + 374761393) & 0xffffffff
						hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
						nb = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
						hh = (hc + 668265263) & 0xffffffff
						hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
						nc = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
						hh = (hc + 374761393 + 668265263) & 0xffffffff
						hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
						nd = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
						var fibre := na + (nb - na) * sx + (nc - na) * sy + (na - nb - nc + nd) * sx * sy
						nx = around * 0.15
						ny = ly * 0.04
						ix = floori(nx)
						iy = floori(ny)
						sx = nx - ix
						sy = ny - iy
						sx = sx * sx * (3.0 - 2.0 * sx)
						sy = sy * sy * (3.0 - 2.0 * sy)
						hc = ix * 374761393 + iy * 668265263 + salt_5
						hh = hc & 0xffffffff
						hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
						na = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
						hh = (hc + 374761393) & 0xffffffff
						hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
						nb = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
						hh = (hc + 668265263) & 0xffffffff
						hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
						nc = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
						hh = (hc + 374761393 + 668265263) & 0xffffffff
						hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
						nd = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
						var flake := na + (nb - na) * sx + (nc - na) * sy + (na - nb - nc + nd) * sx * sy
						if flake > 0.72 and tone > -0.2:
							shade = level + 0.25 + (fibre - 0.5) * 0.2
						else:
							shade = level + plate_shade + (fibre - 0.5) * 0.25
				Wood.BIRCH:
					var chaga := false
					# The noise is 0..1: no need to look it up higher than 110.
					if above < 110.0 and above < 90.0 * NelvarPixelArt.value_noise(around * 0.1, 0.0, salt + 2) + 20.0:
						# The rough black foot of an old birch.
						if NelvarPixelArt.value_noise(around * 0.4, ly * 0.05, salt) < 0.45:
							chaga = true
							palette = CHAGA
					if not chaga:
						hh = (floori(around / 4.0) * 374761393 + gy * 668265263 + salt_9) & 0xffffffff
						hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
						var mark := float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
						if mark < 0.05 or (mark < 0.12 and NelvarPixelArt.value_noise(around * 0.3, ly * 0.5, salt + 4) > 0.6):
							color = BIRCH_MARK
							fixed = true
						else:
							shade = level + 0.1
				_:
					# Dead: bare grey wood, long cracks, a scrap of bark here and there.
					nx = around * 0.5
					ny = ly * 0.012
					ix = floori(nx)
					iy = floori(ny)
					sx = nx - ix
					sy = ny - iy
					sx = sx * sx * (3.0 - 2.0 * sx)
					sy = sy * sy * (3.0 - 2.0 * sy)
					hc = ix * 374761393 + iy * 668265263 + salt_0
					hh = hc & 0xffffffff
					hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
					na = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
					hh = (hc + 374761393) & 0xffffffff
					hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
					nb = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
					hh = (hc + 668265263) & 0xffffffff
					hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
					nc = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
					hh = (hc + 374761393 + 668265263) & 0xffffffff
					hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
					nd = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
					var crack := na + (nb - na) * sx + (nc - na) * sy + (na - nb - nc + nd) * sx * sy
					if absf(crack - 0.5) < 0.03:
						color = OUTLINE
						fixed = true
					else:
						nx = around * 0.08
						ny = ly * 0.03
						ix = floori(nx)
						iy = floori(ny)
						sx = nx - ix
						sy = ny - iy
						sx = sx * sx * (3.0 - 2.0 * sx)
						sy = sy * sy * (3.0 - 2.0 * sy)
						hc = ix * 374761393 + iy * 668265263 + salt_8
						hh = hc & 0xffffffff
						hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
						na = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
						hh = (hc + 374761393) & 0xffffffff
						hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
						nb = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
						hh = (hc + 668265263) & 0xffffffff
						hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
						nc = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
						hh = (hc + 374761393 + 668265263) & 0xffffffff
						hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
						nd = float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
						var scrap := na + (nb - na) * sx + (nc - na) * sy + (na - nb - nc + nd) * sx * sy
						if scrap > 0.72:
							palette = BARK[Wood.OAK]
							shade = level - 0.1
			if not fixed:
				# ramp(palette, shade, gx, gy) written out.
				var t := clampf(shade, 0.0, 0.9999) * (palette.size() - 1)
				var index := int(t)
				if (t - index) * 16.0 > bayer[(gy & 3) * 4 + (gx & 3)] + 0.5:
					index += 1
				color = palette[mini(index, palette.size() - 1)]
			if u > 0.88 and not birch:
				color = color.lerp(bright, 0.45)
			# Moss and soil at the foot, in patches, more on the shaded side (the foot is never
			# higher than foot_limit: the noise is only looked up below it).
			if above < foot_limit:
				var foot := 3.0 + NelvarPixelArt.value_noise(around * 0.15, 0.0, salt + 7) * 12.0 + (1.0 - u) * 4.0
				if above < foot * (0.5 if birch else 1.0):
					if above < 2.5:
						color = NelvarPixelArt.ramp(SOIL, level - 0.1, Vector2i(gx, gy))
					elif NelvarPixelArt.value_noise(gx * 0.3, gy * 0.3, salt + 13) > 0.42:
						color = NelvarPixelArt.ramp(FOOT_MOSS, level, Vector2i(gx, gy))
			if absf(u) > 0.97:
				color = OUTLINE if u < 0.0 else color.lerp(bright, 0.6)
			if above < 1.0:
				color = color.darkened(0.45)
			var i := y * width + x
			data[i * 4] = color.r8
			data[i * 4 + 1] = color.g8
			data[i * 4 + 2] = color.b8
			data[i * 4 + 3] = FADES if above > FOOT_BAND else 255
			owner[i] = -1
			levels[i] = level
	return sheet


## The trunk from its bands (in order): the marks on its bark, its hollow.
func finish_trunk(plan: TrunkPlan, bands: Array) -> NelvarSpriteArt:
	var giant := plan.giant
	var sheet := plan.sheet(bands)
	var art := NelvarSpriteArt.new()
	_trunk_marks(sheet, giant, plan.rng, plan.r, plan.h, plan.center, plan.salt)
	art.eye = _hollow(sheet, giant, plan.rng, plan.r, plan.h, plan.center)
	art.image = sheet.image()
	art.local_rect = Rect2(Vector2(sheet.corner) * STEP - giant.center, Vector2(sheet.size) * STEP)
	return art


## Shelf fungi on the bark; streaks of resin down a pine; lumps of chaga on a birch.
func _trunk_marks(sheet: Sheet, giant: NelvarThicketData.Giant, rng: RandomNumberGenerator, r: float, h: float,
		center: Vector2, salt: int) -> void:
	for i in rng.randi_range(2, 4):
		var u := rng.randf_range(-0.95, 0.95)
		var at := center + Vector2(u * r, -rng.randf_range(0.12, 0.55) * h)
		var axes := Vector2(rng.randf_range(6.0, 12.0), rng.randf_range(2.5, 4.5))
		if absf(u) > 0.8:
			at.x += signf(u) * axes.x * 0.5
		_shelf(sheet, at, axes, salt + i)
	if giant.species == Wood.PINE:
		for i in rng.randi_range(4, 7):
			var x := center.x + rng.randf_range(-0.8, 0.8) * r
			var from := center.y - rng.randf_range(0.1, 0.6) * h
			var length := rng.randf_range(10.0, 44.0)
			for k in int(length):
				var p := Vector2i(Vector2(x + sin(k * 0.3) * 0.6, from + k).floor()) - sheet.corner
				if sheet.is_body(p.x, p.y):
					var t := float(k) / length
					sheet.put(p.x, p.y, RESIN[2] if k == 0 else (RESIN[1] if t < 0.7 else RESIN[0]), FADES)
					if k % 3 == 0 and sheet.is_body(p.x + 1, p.y):
						sheet.put(p.x + 1, p.y, RESIN[0], FADES)
	elif giant.species == Wood.BIRCH:
		for i in rng.randi_range(1, 3):
			var at := center + Vector2(rng.randf_range(-0.8, 0.8) * r, -rng.randf_range(0.15, 0.5) * h)
			var size := rng.randf_range(3.0, 6.0)
			for y in range(-int(size) - 1, int(size) + 2):
				for x in range(-int(size) - 1, int(size) + 2):
					var d := Vector2(x, y).length() / (size * (0.8 + NelvarPixelArt.value_noise(x * 0.7, y * 0.7, salt) * 0.4))
					var p := Vector2i(at.floor()) + Vector2i(x, y) - sheet.corner
					if d < 1.0 and sheet.inside(p.x, p.y):
						sheet.put(p.x, p.y, NelvarPixelArt.ramp(CHAGA, 0.6 - y / size * 0.3 + x / size * 0.2, Vector2i(p.x, p.y)), FADES)


## Now and then a hollow: dark inside, a ring of swollen bark; its middle (art pixels from
## the trunk's origin), or INF without one. Тайник's giant always has one, where the
## generator put it (Giant.hollow), a little bigger.
func _hollow(sheet: Sheet, giant: NelvarThicketData.Giant, rng: RandomNumberGenerator, r: float, h: float,
		center: Vector2) -> Vector2:
	var at: Vector2
	var axes: Vector2
	if giant.hollow.is_finite():
		at = center + giant.hollow / STEP
		axes = Vector2(7.0, 10.0)
	else:
		if rng.randf() > 0.45 or giant.species == Wood.BIRCH:
			return Vector2.INF
		at = center + Vector2(rng.randf_range(-0.5, 0.5) * r, -rng.randf_range(0.2, 0.45) * h)
		axes = Vector2(rng.randf_range(4.0, 7.0), rng.randf_range(6.0, 10.0))
	var colors: Array = BARK[giant.species]
	for y in range(-int(axes.y) - 2, int(axes.y) + 3):
		for x in range(-int(axes.x) - 2, int(axes.x) + 3):
			var d := (Vector2(x, y) / axes).length()
			var p := Vector2i(at.floor()) + Vector2i(x, y) - sheet.corner
			if not sheet.is_body(p.x, p.y):
				continue
			if d < 1.0:
				sheet.put(p.x, p.y, HOLLOW if y > -axes.y * 0.6 else NelvarPixelArt.ramp(DARK_HOLE, 0.5, Vector2i(p.x, p.y)), FADES)
			elif d < 1.35:
				sheet.put(p.x, p.y, NelvarPixelArt.ramp(colors, 0.75 - y / axes.y * 0.2 + x / axes.x * 0.2, Vector2i(p.x, p.y)), FADES)
	return at.floor() - center

