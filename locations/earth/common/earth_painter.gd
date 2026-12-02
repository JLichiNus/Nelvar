class_name NelvarEarthPainter
extends RefCounted
## Bakes what stands on an earth map in the style of the "Земля" menu background: deep
## greens lit from the upper right, dark green-brown outlines on shaded edges, soft
## shadows on the grass. The earth's own things (rocks, statues) and its palettes and
## wood; a map's painter extends it with its own things (NelvarThicketPainter).
##
## Stateless: one painter can paint from many worker threads at once.

const Kind = NelvarEarthData.Kind
const STEP := NelvarEarthData.PIXEL

# Palettes of the menu's earth reality (tools/gen_menu_backgrounds.py, earth()), dark to light.
const OUTLINE := Color8(26, 50, 40)
const BARK: Array[Color] = [Color8(74, 50, 40), Color8(98, 68, 50), Color8(124, 88, 62),
	Color8(150, 110, 78)]
# The menu's petrified creature and pebbles.
const STONE: Array[Color] = [Color8(84, 88, 92), Color8(112, 114, 112), Color8(142, 142, 132),
	Color8(170, 168, 150), Color8(196, 192, 170)]
const STONE_OUTLINE := Color8(46, 50, 54)
const STONE_CRACK := Color8(66, 70, 72)
## Olive moss: yellower than the grass, so a mossy top still reads against it.
const MOSS: Array[Color] = [Color8(78, 108, 50), Color8(112, 140, 58), Color8(150, 172, 78)]
const MOSS_EDGE := Color8(40, 66, 40)
const WOOD_TOP: Array[Color] = [Color8(150, 110, 72), Color8(190, 150, 100), Color8(222, 186, 132)]
const WOOD_RING := Color8(132, 94, 62)
const SEED_HEAD: Array[Color] = [Color8(170, 150, 90), Color8(214, 196, 124)]
const CATTAIL: Array[Color] = [Color8(92, 58, 36), Color8(130, 86, 52)]
const RIPPLE := Color(0.82, 0.92, 0.95, 0.45)
const LILY_FLOWER: Array[Color] = [Color8(212, 150, 186), Color8(236, 196, 220), Color8(255, 240, 246)]


func paint(thing: NelvarEarthData.Thing) -> NelvarSpriteArt:
	var rng := RandomNumberGenerator.new()
	rng.seed = thing.appearance_seed
	match thing.kind:
		Kind.ROCK:
			return _rock(thing, rng)
		Kind.STATUE:
			return _statue(thing, rng)
	return null


# --- Stone ----------------------------------------------------------------------

## A boulder: the main body, sometimes a lower shoulder behind it and a smaller stone on top.
func _rock(thing: NelvarEarthData.Thing, rng: RandomNumberGenerator) -> NelvarSpriteArt:
	var r := thing.radius / STEP
	var canvas := NelvarSpriteCanvas.new(thing.position, Rect2(-r * 1.4 - 3.0, -r * 2.0 - 4.0,
		r * 2.8 + 6.0, r * 2.4 + 6.0))
	canvas.shadow(Vector2(-r * 0.12, r * 0.08), Vector2(r * 1.15, r * 0.5 + 0.5))
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	var tall := rng.randf_range(0.85, 1.1)
	var base := 0.5 - 0.72 * tall
	if r >= 5.0 and rng.randf() < 0.6:
		canvas.blob(NelvarSpriteCanvas.make_blob(rng, Vector2(-side * 0.42, 0.0) * r,
			Vector2(0.55, 0.55) * r, -0.12, 0.14, 0.7), STONE)
	canvas.blob(NelvarSpriteCanvas.make_blob(rng, Vector2(rng.randf_range(-0.06, 0.06), base) * r,
		Vector2(0.92, tall) * r, -0.06, 0.14, 0.72), STONE)
	if r >= 6.0 and rng.randf() < 0.45:
		canvas.blob(NelvarSpriteCanvas.make_blob(rng, Vector2(side * 0.28, base - tall * 0.8) * r,
			Vector2(0.46, 0.4) * r, 0.04, 0.12, 0.85), STONE)
	canvas.outline_silhouette(STONE_OUTLINE, 0.7)
	if r >= 5.0:
		_cracks(canvas, rng, rng.randi_range(1, 2))
	if thing.accent and r >= 5.0:
		_moss_cap(canvas, rng.randi() & 0xffff, 2.5)
	return NelvarSpriteArt.from_canvas(canvas)


func _cracks(canvas: NelvarSpriteCanvas, rng: RandomNumberGenerator, count: int) -> void:
	var inner := canvas.interior()
	if inner.is_empty():
		return
	for crack in count:
		var p := inner[rng.randi_range(0, inner.size() - 1)]
		for length in rng.randi_range(2, 5):
			if not canvas.is_body(p.x, p.y):
				break
			canvas.image.set_pixelv(p, STONE_CRACK)
			p += Vector2i(rng.randi_range(-1, 1), 1)


## Moss over the top of the stone, darker on the shaded left rim (the menu statue's cap).
func _moss_cap(canvas: NelvarSpriteCanvas, salt: int, depth: float) -> void:
	for x in canvas.size.x:
		var rows := 0
		for y in canvas.size.y:
			if not canvas.is_body(x, y):
				if rows > 0:
					break
				continue
			var cell := canvas.grid + Vector2i(x, y)
			if rows > int(NelvarPixelArt.value_noise(cell.x * 0.35, 0.5, salt) * depth + 0.5) + 1:
				break
			var open_left := not canvas.is_body(x - 1, y)
			var level := 0.7 - (0.3 if open_left else 0.0) + canvas.grain(x, y, 0.5, salt + 3) * 0.4
			# A dark rim along the top keeps the moss apart from the grass behind.
			canvas.image.set_pixel(x, y, MOSS_EDGE if rows == 0 else canvas.ramp(MOSS, level, x, y))
			rows += 1


## The menu's petrified creature: a boulder body with a shoulder, a head with a closed
## eye, cracks and a cap of moss. Facing right, or left when `accent`.
func _statue(thing: NelvarEarthData.Thing, rng: RandomNumberGenerator) -> NelvarSpriteArt:
	var r := thing.radius / STEP
	var s := r / 17.0
	var facing := -1.0 if thing.accent else 1.0
	var canvas := NelvarSpriteCanvas.new(thing.position, Rect2(-46.0 * s - 3.0, -50.0 * s - 4.0,
		92.0 * s + 6.0, 56.0 * s + 6.0))
	canvas.shadow(Vector2(-2.0 * s, 1.0), Vector2(36.0 * s, 7.0 * s))
	# Menu coordinates: body centre 15 px above the ground line.
	canvas.blob(NelvarSpriteCanvas.make_blob(rng, Vector2(-16.0 * facing, -20.0) * s, Vector2(13, 11) * s,
		-0.06, 0.14, 2.0, 0.12), STONE)
	canvas.blob(NelvarSpriteCanvas.make_blob(rng, Vector2(0.0, -15.0) * s, Vector2(29, 18) * s,
		0.0, 0.14, 0.85, 0.12), STONE)
	canvas.blob(NelvarSpriteCanvas.make_blob(rng, Vector2(18.0 * facing, -34.0) * s, Vector2(12, 10) * s,
		0.0, 0.12, 2.0, 0.12), STONE)
	canvas.outline_silhouette(STONE_OUTLINE, 0.62)
	_cracks(canvas, rng, 3)
	_moss_cap(canvas, rng.randi() & 0xffff, 3.5)
	# The closed eyelid with a few lashes.
	var eye := Vector2(20.0 * facing, -34.0) * s
	var half := maxi(2, roundi(4.0 * s))
	var center := canvas.pixel(eye)
	for dx in range(-half, half + 1):
		canvas.put(center.x + dx, center.y + (1 if absi(dx) == half else 0), STONE_OUTLINE, 0.0)
	for dx in [-half + 1, 0, half - 1]:
		canvas.image.set_pixel(center.x + dx, center.y + 1, STONE_OUTLINE.lerp(STONE[1], 0.5))
	var art := NelvarSpriteArt.from_canvas(canvas)
	art.eye = canvas.center_of(center.x, center.y) - Vector2(0.5, 0.5)
	return art


# --- Wood -----------------------------------------------------------------------

## A fallen trunk lying across the grass, its cut end towards the light.
func _log(thing: NelvarEarthData.Thing, rng: RandomNumberGenerator) -> NelvarSpriteArt:
	var half := thing.size.x / STEP * 0.5
	var r := thing.radius / STEP * 0.9
	var canvas := NelvarSpriteCanvas.new(thing.position, Rect2(-half - 4.0, -r * 2.0 - 4.0,
		half * 2.0 + 8.0, r * 2.0 + 7.0))
	canvas.shadow(Vector2(-1.0, 0.0), Vector2(half + 2.0, r * 0.7 + 0.5))
	var salt := rng.randi() & 0xffff
	var center_y := -r
	var from := canvas.pixel(Vector2(-half, -r * 2.0))
	var to := canvas.pixel(Vector2(half, 0.0))
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			var p := canvas.center_of(x, y)
			var v := (p.y - center_y) / r
			if absf(v) > 1.0:
				continue
			# The left end is rounded off; the right is the cut face.
			if p.x < -half + r * 0.4 * (1.0 - sqrt(maxf(0.0, 1.0 - v * v))) * 2.0:
				continue
			var level := 0.72 - (v + 1.0) * 0.32 + canvas.grain(x, y, 0.25, salt) * 0.35 \
				+ (NelvarPixelArt.value_noise(x * 0.15, y * 1.2, salt + 1) - 0.5) * 0.3
			var color := canvas.ramp(BARK, level, x, y)
			if v > 0.78 or p.x < -half + 1.0:
				color = OUTLINE
			canvas.put(x, y, color, level)
	var cut := Vector2(half - r * 0.25, center_y)
	var axes := Vector2(r * 0.5 + 0.5, r + 0.3)
	var cut_from := canvas.pixel(cut - axes)
	var cut_to := canvas.pixel(cut + axes)
	for y in range(cut_from.y, cut_to.y + 1):
		for x in range(cut_from.x, cut_to.x + 1):
			var d := ((canvas.center_of(x, y) - cut) / axes).length()
			if d > 1.0:
				continue
			var color := canvas.ramp(WOOD_TOP, 0.6 + canvas.grain(x, y, 0.6, salt + 2) * 0.3, x, y)
			if d > 0.8:
				color = BARK[1]
			elif absf(d - 0.45) < 0.14:
				color = WOOD_RING
			canvas.put(x, y, color, 0.6)
	if thing.accent:
		for i in rng.randi_range(3, 6):
			var x := canvas.pixel(Vector2(rng.randf_range(-half * 0.8, half * 0.5), 0)).x
			for y in canvas.size.y:
				if canvas.is_body(x, y):
					canvas.image.set_pixel(x, y, MOSS[rng.randi_range(1, 2)])
					if canvas.is_body(x + 1, y):
						canvas.image.set_pixel(x + 1, y, MOSS[0])
					break
	return NelvarSpriteArt.from_canvas(canvas)
