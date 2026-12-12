class_name NelvarAntArt
extends RefCounted
## The ant's pixel art (NelvarAnt), seen from the side and facing right (the sprite is
## flipped to face left): a dark gaster, the petiole, a rust-red thorax and head, an eye,
## mandibles, two elbowed antennae and six legs, the far ones darker. Poses: four steps of
## a tripod gait, rearing (the front of the body raised high, mandibles wide, front legs
## up: a taller silhouette that reads from afar) and the bite (the head thrust forward and
## down). The colours and the pixel size are the ant's exports; one texture per look is
## kept for every ant (NelvarEnemyArt). Images are NelvarAnt.CANVAS texels.
## A soldier (NelvarAnt.is_soldier()) has a bigger head and heavy dark mandibles.

## A soldier's head is this much bigger.
const SOLDIER_HEAD := 1.35

## Light from the upper left, towards the viewer.
const LIGHT := Vector3(-0.45, -0.65, 0.61)


static func body(a: NelvarAnt, pose: NelvarAnt.Pose) -> ImageTexture:
	return _texture(a, "body", pose, paint.bind(a, pose))


static func shadow(a: NelvarAnt) -> ImageTexture:
	return _texture(a, "shadow", 0, func() -> Image: return NelvarEnemyArt.shadow(Vector2(9.0, 2.4), a.shadow_color))


static func _texture(a: NelvarAnt, kind: String, variant: int, painter: Callable) -> ImageTexture:
	var key := "ant|%s|%s|%d|%d|%s" % [kind, "soldier" if a.is_soldier() else "worker", variant, a.pixel_size, [
		a.outline_color, a.shade_color, a.base_color, a.light_color, a.gaster_shade, a.gaster_base,
		a.gaster_light, a.eye_color, a.eye_shine, a.leg_color, a.leg_far_color, a.mandible_color,
		a.shadow_color, a.soldier_mandible_color]]
	return NelvarEnemyArt.texture(key, painter)


static func paint(a: NelvarAnt, pose: NelvarAnt.Pose) -> Image:
	var image := Image.create(NelvarAnt.CANVAS.x, NelvarAnt.CANVAS.y, false, Image.FORMAT_RGBA8)
	var shape := _shape(pose)
	var legs: Array = shape["legs"]
	# The far side first: three legs and an antenna, darker.
	for i in 3:
		_polyline(image, legs[i], a.leg_far_color)
	_polyline(image, shape["antennae"][1], a.leg_far_color)
	var gaster := [a.outline_color, a.gaster_shade, a.gaster_base, a.gaster_light]
	var red := [a.outline_color, a.shade_color, a.base_color, a.light_color]
	_blob(image, shape["gaster"][0], shape["gaster"][1], gaster)
	_blob(image, shape["petiole"], Vector2(1.4, 1.2), red)
	_blob(image, shape["thorax"][0], shape["thorax"][1], red)
	var soldier := a.is_soldier()
	var head: Vector2 = shape["head"][0]
	var head_radii: Vector2 = shape["head"][1]
	if soldier:
		# The bigger head swells forward, away from the thorax.
		head += Vector2(head_radii.x * (SOLDIER_HEAD - 1.0) * 0.6, 0.0)
		head_radii *= SOLDIER_HEAD
	_blob(image, head, head_radii, red)
	# The eye: dark, with a glint.
	var eye := Vector2i((head + Vector2(0.8, -0.9)).floor())
	_put(image, eye, a.eye_color)
	_put(image, eye + Vector2i.RIGHT, a.eye_color)
	_put(image, eye + Vector2i.DOWN, a.eye_color)
	_put(image, eye + Vector2i(1, 1), a.eye_color)
	_put(image, eye, a.eye_shine)
	for mandible: PackedVector2Array in shape["mandibles"]:
		if soldier:
			# Heavy and dark: pushed out with the head, two pixels thick.
			var heavy := _shift(mandible, head_radii.x * (SOLDIER_HEAD - 1.0))
			_polyline(image, heavy, a.soldier_mandible_color)
			_polyline(image, _shift(heavy, -1.0), a.soldier_mandible_color)
		else:
			_polyline(image, mandible, a.mandible_color)
	_polyline(image, shape["antennae"][0], a.leg_color)
	for i in range(3, 6):
		_polyline(image, legs[i], a.leg_color)
	return image


## Where everything is in a pose: blobs as [centre, radii], legs (far front, mid, hind,
## then near front, mid, hind), antennae (near, far) and mandibles as polylines.
static func _shape(pose: NelvarAnt.Pose) -> Dictionary:
	var g := float(NelvarAnt.GROUND_ROW)
	match pose:
		NelvarAnt.Pose.REAR:
			var raised := [PackedVector2Array([Vector2(17, 13), Vector2(19.5, 10.5), Vector2(22, 11)]),
				PackedVector2Array([Vector2(15, 13.5), Vector2(16, 12), Vector2(16.5, g)]),
				PackedVector2Array([Vector2(13.5, 13.5), Vector2(11, 12), Vector2(9.5, g)])]
			return {
				"gaster": [Vector2(7.0, 14.6), Vector2(5.2, 3.5)],
				"petiole": Vector2(11.6, 13.6),
				"thorax": [Vector2(15.2, 11.6), Vector2(3.2, 2.5)],
				"head": [Vector2(19.6, 6.6), Vector2(3.2, 2.8)],
				"legs": [_shift(raised[0], 1.0), _shift(raised[1], 1.0), _shift(raised[2], 1.0)] + raised,
				"antennae": [PackedVector2Array([Vector2(20, 4), Vector2(19, 1), Vector2(22, 0)]),
					PackedVector2Array([Vector2(19, 4), Vector2(17, 1), Vector2(19, 0)])],
				"mandibles": [PackedVector2Array([Vector2(22, 6), Vector2(24.5, 4.5), Vector2(26, 5.5)]),
					PackedVector2Array([Vector2(22, 8.5), Vector2(24.5, 10), Vector2(25.5, 8.5)])],
			}
		NelvarAnt.Pose.BITE:
			return {
				"gaster": [Vector2(7.6, 14.0), Vector2(5.2, 3.6)],
				"petiole": Vector2(12.6, 14.6),
				"thorax": [Vector2(16.4, 14.0), Vector2(3.4, 2.3)],
				"head": [Vector2(22.4, 13.6), Vector2(3.2, 2.8)],
				"legs": _legs(g, [6.5, 1.5, -6.0], [0.0, 0.0, 0.0], 1.0) + _legs(g, [6.5, 1.5, -6.0], [0.0, 0.0, 0.0], 0.0),
				"antennae": [PackedVector2Array([Vector2(23, 11), Vector2(25, 8), Vector2(28, 8)]),
					PackedVector2Array([Vector2(22, 11), Vector2(23, 8), Vector2(26, 7)])],
				"mandibles": [PackedVector2Array([Vector2(25, 14), Vector2(27, 15), Vector2(26, 16)]),
					PackedVector2Array([Vector2(25, 15.5), Vector2(26.5, 16.5)])],
			}
	# Walking: tripods A (near front, far mid, near hind) and B swing in turn.
	var step := int(pose) - int(NelvarAnt.Pose.WALK_0)
	var swing_a: float = [1.5, 0.0, -1.5, 0.0][step]
	var lift_a: float = [0.0, 1.5, 0.0, 0.0][step]
	var lift_b: float = [0.0, 0.0, 0.0, 1.5][step]
	var shape := {
		"gaster": [Vector2(7.0, 14.0), Vector2(5.2, 3.6)],
		"petiole": Vector2(12.0, 14.6),
		"thorax": [Vector2(15.5, 13.8), Vector2(3.4, 2.3)],
		"head": [Vector2(21.0, 12.4), Vector2(3.2, 2.8)],
		"antennae": [PackedVector2Array([Vector2(21.5, 10), Vector2(23, 6.5), Vector2(26, 5.5)]),
			PackedVector2Array([Vector2(20.5, 10), Vector2(21, 6.5), Vector2(23.5, 5)])],
		"mandibles": [PackedVector2Array([Vector2(23.8, 13.5), Vector2(25.5, 14.5), Vector2(25, 15.5)])],
	}
	# Far legs: front and hind in B, the middle in A; near legs the other way round.
	var far := _legs(g, [5.0 - swing_a, 1.0 + swing_a, -5.5 - swing_a], [lift_b, lift_a, lift_b], 1.0)
	var near := _legs(g, [5.0 + swing_a, 1.0 - swing_a, -5.5 + swing_a], [lift_a, lift_b, lift_a], 0.0)
	shape["legs"] = far + near
	return shape


## Front, middle and hind legs: from the thorax up to a knee and down to the foot `reach`
## ahead of the hip, the foot `lift` off the ground; `shift` moves them back (the far side).
static func _legs(g: float, reach: Array, lift: Array, shift: float) -> Array:
	var hips := [Vector2(17.5, 14.6), Vector2(15.5, 15.0), Vector2(13.8, 14.6)]
	var result := []
	for i in 3:
		var hip: Vector2 = hips[i] + Vector2(shift, 0.0)
		var foot := Vector2(hip.x + float(reach[i]), g - float(lift[i]))
		var knee := Vector2(hip.x + float(reach[i]) * 0.45, hip.y - 1.5)
		result.append(PackedVector2Array([hip, knee, foot]))
	return result


static func _shift(line: PackedVector2Array, by: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for p in line:
		result.append(p + Vector2(by, 0.0))
	return result


## A lit ellipse: outlined where a neighbour is outside, shaded by its normal.
static func _blob(image: Image, center: Vector2, radii: Vector2, ramp: Array) -> void:
	var light := LIGHT.normalized()
	var x0 := maxi(int(center.x - radii.x) - 1, 0)
	var x1 := mini(int(center.x + radii.x) + 1, image.get_width() - 1)
	var y0 := maxi(int(center.y - radii.y) - 1, 0)
	var y1 := mini(int(center.y + radii.y) + 1, image.get_height() - 1)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2(x + 0.5, y + 0.5)
			if not _inside(p, center, radii):
				continue
			var color: Color = ramp[0]
			if _inside(p + Vector2.RIGHT, center, radii) and _inside(p + Vector2.LEFT, center, radii) \
					and _inside(p + Vector2.DOWN, center, radii) and _inside(p + Vector2.UP, center, radii):
				var d := (p - center) / radii
				var normal := Vector3(d.x, d.y, sqrt(maxf(0.0, 1.0 - d.length_squared())))
				var brightness := normal.dot(light)
				color = ramp[1] if brightness < 0.2 else (ramp[2] if brightness < 0.75 else ramp[3])
			image.set_pixel(x, y, color)


static func _inside(p: Vector2, center: Vector2, radii: Vector2) -> bool:
	return ((p - center) / radii).length_squared() <= 1.0


static func _polyline(image: Image, points: PackedVector2Array, color: Color) -> void:
	for i in points.size() - 1:
		var from := points[i]
		var to := points[i + 1]
		var steps := maxi(int(maxf(absf(to.x - from.x), absf(to.y - from.y))), 1)
		for k in steps + 1:
			_put(image, Vector2i(from.lerp(to, float(k) / steps).floor()), color)


static func _put(image: Image, at: Vector2i, color: Color) -> void:
	if at.x >= 0 and at.y >= 0 and at.x < image.get_width() and at.y < image.get_height():
		image.set_pixelv(at, color)
