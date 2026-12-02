class_name NelvarWhistlerArt
extends RefCounted
## The Whistler's pixel art (NelvarWhistler): the reed sack with its eyes looking each
## way (or shut), the tube turned to each of NelvarWhistler.DIRECTIONS and the shadow.
## The colours and the pixel size are the Whistler's exports; one texture per look is
## kept for every Whistler (NelvarEnemyArt). Images are NelvarWhistler.CANVAS texels, the
## sack's centre at NelvarWhistler.SACK_CENTER.

const SACK_RADII := Vector2(7.6, 6.6)
const NOZZLE_BASE := Vector2(15.5, 21.5)
## The tube grows out of the sack this far from NOZZLE_BASE and ends (the mouth) at
## NelvarWhistler.NOZZLE_LENGTH, so it never crosses the face.
const NOZZLE_START := 4.0
const NOZZLE_HALF_WIDTH := 2.2
const MOUTH_RADIUS := 2.9
## How far the eyes look sideways, per NelvarWhistler.Eyes (LEFT, CENTER, RIGHT, CLOSED).
const LOOK: Array[int] = [-1, 0, 1, 0]


static func body(w: NelvarWhistler, eyes: NelvarWhistler.Eyes) -> ImageTexture:
	return _texture(w, "body", eyes, paint_body.bind(w, eyes))


static func nozzle(w: NelvarWhistler, index: int) -> ImageTexture:
	return _texture(w, "nozzle", index, paint_nozzle.bind(w, index))


static func shadow(w: NelvarWhistler) -> ImageTexture:
	return _texture(w, "shadow", 0, _paint_shadow.bind(w))


static func _texture(w: NelvarWhistler, kind: String, variant: int, painter: Callable) -> ImageTexture:
	var key := "whistler|%s|%d|%d|%s" % [kind, variant, w.pixel_size, [
		w.outline_color, w.shade_color, w.base_color, w.light_color, w.highlight_color,
		w.eye_color, w.reed_color, w.reed_outline, w.cattail_color, w.leaf_color,
		w.leaf_light, w.mouth_rim, w.mouth_rim_light, w.mouth_hole, w.shadow_color]]
	return NelvarEnemyArt.texture(key, painter)


# Behind: reed stalks with cattail tips and two leaves at the base. Then the
# sack — outline, three tones lit from the upper left, two faint ribs like reed
# segments, a highlight — and two eyes looking the way the tube points.
static func paint_body(w: NelvarWhistler, eyes: NelvarWhistler.Eyes) -> Image:
	var image := Image.create(NelvarWhistler.CANVAS.x, NelvarWhistler.CANVAS.y, false, Image.FORMAT_RGBA8)
	# Leaves: flat ellipses on both sides of the base.
	for leaf in [[Vector2(9.5, 28.2), -0.35], [Vector2(21.5, 28.2), 0.35]]:
		_paint_leaf(w, image, leaf[0], leaf[1])
	# Stalks: (x at the sack, top y, lean per texel up).
	for stalk in [[12.5, 9.0, -0.2], [16.0, 6.5, 0.05], [19.0, 10.0, 0.24]]:
		_paint_stalk(w, image, stalk[0], stalk[1], stalk[2])

	var light := Vector3(-0.45, -0.65, 0.61).normalized()
	for y in NelvarWhistler.CANVAS.y:
		for x in NelvarWhistler.CANVAS.x:
			var p := Vector2(x + 0.5, y + 0.5)
			if not _in_sack(p):
				continue
			var color := w.outline_color
			if _in_sack(p + Vector2.RIGHT) and _in_sack(p + Vector2.LEFT) \
					and _in_sack(p + Vector2.DOWN) and _in_sack(p + Vector2.UP):
				var d := (p - NelvarWhistler.SACK_CENTER) / SACK_RADII
				var normal := Vector3(d.x, d.y, sqrt(maxf(0.0, 1.0 - d.length_squared())))
				var brightness := normal.dot(light)
				var tone := 0 if brightness < 0.3 else (1 if brightness < 0.82 else 2)
				# Ribs: a tone darker along two vertical lines.
				if absf(absf(p.x - NelvarWhistler.SACK_CENTER.x) - 4.5) < 0.5 and absf(d.y) < 0.75:
					tone = maxi(tone - 1, 0)
				color = [w.shade_color, w.base_color, w.light_color][tone]
			image.set_pixel(x, y, color)

	var spot := Vector2i((NelvarWhistler.SACK_CENTER - SACK_RADII * Vector2(0.45, 0.55)).floor())
	for offset in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN]:
		image.set_pixelv(spot + offset, w.highlight_color)

	var look: int = LOOK[eyes]
	var eye_y := int(NelvarWhistler.SACK_CENTER.y) - 4
	for eye_x in [int(NelvarWhistler.SACK_CENTER.x) - 3 + look, int(NelvarWhistler.SACK_CENTER.x) + 3 + look]:
		if eyes == NelvarWhistler.Eyes.CLOSED:
			image.set_pixel(eye_x - 1, eye_y + 1, w.eye_color)
			image.set_pixel(eye_x, eye_y + 1, w.eye_color)
		else:
			image.set_pixel(eye_x, eye_y, w.eye_color)
			image.set_pixel(eye_x, eye_y + 1, w.eye_color)
	return image


static func _paint_leaf(w: NelvarWhistler, image: Image, center: Vector2, tilt: float) -> void:
	var radii := Vector2(5.2, 1.9)
	for y in NelvarWhistler.CANVAS.y:
		for x in NelvarWhistler.CANVAS.x:
			var p := Vector2(x + 0.5, y + 0.5) - center
			p = p.rotated(-tilt)
			var d := p / radii
			if d.length_squared() > 1.0:
				continue
			var inner := (p / (radii - Vector2(0.9, 0.9))).length_squared() <= 1.0
			var color := w.reed_outline
			if inner:
				color = w.leaf_light if p.y < -0.3 else w.leaf_color
			image.set_pixel(x, y, color)


static func _paint_stalk(w: NelvarWhistler, image: Image, base_x: float, top_y: float, lean: float) -> void:
	var bottom := int(NelvarWhistler.SACK_CENTER.y)
	for y in range(int(top_y), bottom):
		var x := roundi(base_x + lean * (bottom - y))
		var is_tip := y < top_y + 3
		for dx in [-1, 0, 1]:
			var px: int = x + dx
			if px < 0 or px >= NelvarWhistler.CANVAS.x:
				continue
			var color := w.reed_outline
			if dx == 0:
				color = w.cattail_color if is_tip else w.reed_color
			image.set_pixel(px, y, color)
		if is_tip:
			image.set_pixel(x + 1, y, w.cattail_color if y > top_y else w.reed_outline)
	var top_x := roundi(base_x + lean * (bottom - top_y))
	image.set_pixel(top_x, int(top_y) - 1, w.reed_outline)


static func _in_sack(p: Vector2) -> bool:
	return ((p - NelvarWhistler.SACK_CENTER) / SACK_RADII).length_squared() <= 1.0


# The tube from the sack toward `index` of 16 directions: outline, a lit side
# and a shaded one; at its end the mouth — a pink rim around a dark hole, seen
# only when it is turned toward the viewer or sideways.
static func paint_nozzle(w: NelvarWhistler, index: int) -> Image:
	var image := Image.create(NelvarWhistler.CANVAS.x, NelvarWhistler.CANVAS.y, false, Image.FORMAT_RGBA8)
	var dir := Vector2.from_angle(index * TAU / NelvarWhistler.DIRECTIONS)
	var start := NOZZLE_BASE + dir * NOZZLE_START
	var tip := NOZZLE_BASE + dir * NelvarWhistler.NOZZLE_LENGTH
	var tube := NelvarWhistler.NOZZLE_LENGTH - NOZZLE_START
	var light_dir := Vector2(-0.6, -0.8)
	for y in NelvarWhistler.CANVAS.y:
		for x in NelvarWhistler.CANVAS.x:
			var p := Vector2(x + 0.5, y + 0.5)
			var s := clampf((p - start).dot(dir) / tube, 0.0, 1.0)
			var closest := start + dir * tube * s
			var off := p - closest
			var dist := off.length()
			var color := Color.TRANSPARENT
			if dist <= NOZZLE_HALF_WIDTH + 0.6:
				color = w.outline_color
				if dist <= NOZZLE_HALF_WIDTH - 0.4:
					var side := off.normalized().dot(light_dir) if dist > 0.01 else 0.0
					color = w.light_color if side > 0.45 else (w.shade_color if side < -0.45 else w.base_color)
			var to_tip := (p - tip).length()
			if to_tip <= MOUTH_RADIUS + 0.5:
				color = w.outline_color
				if to_tip <= MOUTH_RADIUS - 0.5:
					var lit := (p - tip).dot(light_dir) > 0.4
					color = w.mouth_rim_light if lit else w.mouth_rim
					if to_tip <= 1.3 and dir.y > -0.35:
						color = w.mouth_hole
			if color.a > 0.0:
				image.set_pixel(x, y, color)
	return image


static func _paint_shadow(w: NelvarWhistler) -> Image:
	return NelvarEnemyArt.shadow(Vector2(SACK_RADII.x * 1.15, SACK_RADII.x * 0.42), w.shadow_color)
