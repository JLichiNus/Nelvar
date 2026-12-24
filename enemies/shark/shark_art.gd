class_name NelvarSharkArt
extends RefCounted
## The Fire Shark's pixel art (NelvarShark), seen from the side, nose to the right (the
## sprite is flipped to swim left). Every pose is the same body: placed, tilted, its tail
## bent and its jaw opened, and cut off at the lava's line when it is in the lava, where a
## bright crest rings it. Swimming, only the dorsal fin is above the line: dark crust with
## a glowing leading edge, so it shows on the bright lava. The colours and the pixel size
## are the shark's exports; one texture per look is kept for every shark (NelvarEnemyArt).
## Images are NelvarShark.CANVAS texels, the lava line (or the ground) at NelvarShark.PIVOT.

## Half the body's length and its greatest half-height, texels.
const HALF_LENGTH := 18.0
const HALF_HEIGHT := 6.5
## The body's place across the canvas from PIVOT: the tail fin reaches further back than
## the nose forward, so the body sits a little forward to keep the whole in the middle.
const BODY_X := 2.0

## Per pose: the body's middle from PIVOT (x, y), its tilt (radians, + nose down), whether
## the lava cuts it, how far the jaw is open (0..1) and the tail's bend (+ up).
const POSES := {
	NelvarShark.Pose.FIN_0: [BODY_X, 7.0, 0.06, true, 0.0, 0.15],
	NelvarShark.Pose.FIN_1: [BODY_X, 6.5, 0.0, true, 0.0, 0.0],
	NelvarShark.Pose.FIN_2: [BODY_X, 7.0, -0.06, true, 0.0, -0.15],
	NelvarShark.Pose.BOIL: [BODY_X, 5.5, 0.0, true, 0.0, 0.0],
	NelvarShark.Pose.SURFACE: [BODY_X, 3.0, -0.3, true, 0.25, 0.0],
	NelvarShark.Pose.SPIT: [BODY_X, 0.0, -0.55, true, 1.0, -0.3],
	NelvarShark.Pose.OUT: [BODY_X, 1.0, -0.35, true, 0.7, -0.2],
	NelvarShark.Pose.DIVE: [BODY_X, 3.0, 0.6, true, 0.0, 0.4],
	NelvarShark.Pose.LUNGE: [BODY_X, -9.0, -0.15, false, 1.0, -0.3],
	NelvarShark.Pose.LINGER_0: [BODY_X, -6.5, 0.06, false, 0.6, 0.7],
	NelvarShark.Pose.LINGER_1: [BODY_X, -6.5, -0.06, false, 0.25, -0.7],
}

enum Part { NONE, BODY, FIN, MOUTH }


static func body(s: NelvarShark, pose: int) -> ImageTexture:
	var key := "shark|%d|%d|%s|%s" % [pose, s.pixel_size, [s.outline_color, s.fin_color, s.fin_glow,
		s.body_color, s.body_light, s.seam_color, s.mouth_color, s.tooth_color, s.wake_crest],
		s.crust_color if s.crusted else ""]
	return NelvarEnemyArt.texture(key, paint.bind(s, pose))


## The body pixel by pixel in its own frame, then an outline round it and the lava's
## crest where the line cuts it.
static func paint(s: NelvarShark, pose: int) -> Image:
	var size := NelvarShark.CANVAS
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var spec: Array = POSES[pose]
	var center := NelvarShark.PIVOT + Vector2(spec[0], spec[1])
	var tilt: float = spec[2]
	var cut: bool = spec[3]
	var line := int(NelvarShark.PIVOT.y)
	var filled := PackedByteArray()
	filled.resize(size.x * size.y)
	for y in size.y:
		if cut and y >= line:
			break
		for x in size.x:
			var local := (Vector2(x + 0.5, y + 0.5) - center).rotated(-tilt)
			var color := _color_at(s, local, spec[4], spec[5])
			if color.a > 0.0:
				image.set_pixel(x, y, color)
				filled[y * size.x + x] = 1
	# The outline: empty pixels next to the body (above the lava's line).
	for y in size.y:
		if cut and y >= line:
			break
		for x in size.x:
			if filled[y * size.x + x] != 0:
				continue
			for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n := Vector2i(x, y) + offset
				if n.x >= 0 and n.y >= 0 and n.x < size.x and n.y < size.y and (not cut or n.y < line) \
						and filled[n.y * size.x + n.x] == 1:
					image.set_pixel(x, y, s.outline_color)
					break
	if cut and line < size.y:
		# The crest: where the body goes into the lava, a bright ridge, a little wider.
		for x in size.x:
			if filled[(line - 1) * size.x + x] == 0:
				continue
			for dx in [-2, -1, 0, 1, 2]:
				var cx: int = x + dx
				if cx >= 0 and cx < size.x:
					image.set_pixel(cx, line, s.wake_crest)
			if x > 0 and filled[(line - 1) * size.x + x - 1] == 0:
				_put(image, Vector2i(x - 1, line - 1), s.wake_crest)
	return image


# The colour of the body's frame point `p` (x along the body, nose +; y down), or none.
static func _color_at(s: NelvarShark, p: Vector2, mouth: float, bend: float) -> Color:
	var x := p.x
	var u := (x + HALF_LENGTH) / (HALF_LENGTH * 2.0)
	# The tail bends up or down, more toward its end.
	var y := p.y + bend * pow(clampf(1.0 - u, 0.0, 1.0), 2.0) * 7.0
	# The lower jaw drops: behind it the mouth's glowing inside and a row of teeth.
	var jaw_line := 1.5
	if mouth > 0.0 and x > 9.0 and y > jaw_line:
		var gap := mouth * (x - 9.0) * 0.5
		if y < jaw_line + gap:
			if absf(jaw_line) > _half_height(u) or x > HALF_LENGTH:
				return Color.TRANSPARENT
			if y < jaw_line + 1.0 or y > jaw_line + gap - 1.0:
				return s.tooth_color if int(x) % 2 == 0 else s.mouth_color
			return s.mouth_color
		y -= gap
	return _shape_color(s, x, y, u)


static func _shape_color(s: NelvarShark, x: float, y: float, u: float) -> Color:
	var h := _half_height(u)
	if h > 0.0 and absf(y) <= h:
		# The eye, a hot spark; the gills, glowing seams.
		if Vector2(x - 12.5, y + 1.8).length() < 0.9:
			return s.mouth_color
		for gill in [5.5, 7.2, 8.9]:
			if absf(x - gill) < 0.5 and absf(y) < h * 0.55:
				return s.seam_color
		if y < -h + 1.2:
			return s.body_light
		if y > h * 0.45:
			return s.body_color.lerp(s.seam_color, 0.3)
		# Cracks in the crust of the back, faintly glowing.
		if y < h * 0.3 and fposmod(x * 0.7 + sin(y * 0.9 + x * 0.2) * 2.2, 6.3) < 0.75:
			return s.body_color.lerp(s.seam_color, 0.55)
		return s.body_color
	# The tail fin, forked.
	if x >= -22.0 and x <= -14.5:
		var spread := 1.2 + (-14.5 - x) * 1.05
		if absf(y) <= spread and not (x < -19.0 and absf(y) < (-19.0 - x) * 1.5):
			return s.fin_glow if x < -21.0 else s.fin_color
	# The dorsal fin: its leading edge glows; an old shark's is lumpy with crust grown on it.
	if _in_dorsal(x, y):
		if s.crusted and fposmod(x * 1.7 + y * 1.1 + sin(y * 1.3) * 1.5, 3.4) < 1.3:
			return s.crust_color.lightened(0.15) if fposmod(x + y, 2.0) < 1.0 else s.crust_color
		return s.fin_glow if not _in_dorsal(x + 1.3, y) or not _in_dorsal(x + 0.7, y - 0.7) else s.fin_color
	# The pectoral fin, swept back below.
	var top := _half_height((x + HALF_LENGTH) / (HALF_LENGTH * 2.0))
	if x >= 2.0 and x <= 8.0 and y > top - 1.0 and y < top + 4.0 * (x - 2.0) / 6.0:
		return s.fin_color
	return Color.TRANSPARENT


## The dorsal fin: from the back (-top at x), its leading edge rising back from x = 7 to
## the tip over x = -1.5, the trailing edge falling steeply to x = -4.
static func _in_dorsal(x: float, y: float) -> bool:
	if x < -4.0 or x > 7.0:
		return false
	var back := -_half_height((x + HALF_LENGTH) / (HALF_LENGTH * 2.0))
	var height := 10.0 * (7.0 - x) / 8.5 if x >= -1.5 else 10.0 * (x + 4.0) / 2.5
	return y <= back + 1.0 and y >= back - height


## The body's half-height along it (u: 0 at the tail's root .. 1 at the nose).
static func _half_height(u: float) -> float:
	if u < 0.08 or u > 1.0:
		return 0.0
	return HALF_HEIGHT * 2.92 * pow(u, 0.8) * pow(1.0 - u, 0.75)


static func _put(image: Image, at: Vector2i, color: Color) -> void:
	if at.x >= 0 and at.y >= 0 and at.x < image.get_width() and at.y < image.get_height():
		image.set_pixelv(at, color)
