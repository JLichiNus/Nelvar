class_name NelvarSpriteCanvas
extends RefCounted
## Pixels of one baked sprite on the world pixel grid, with the drawing primitives of
## the menu art (tools/gen_menu_backgrounds.py): blobs lit like spheres from the upper
## right and Bayer-dithered, soft ground shadows, outlines on shaded edges.
##
## Coordinates are art pixels relative to the sprite's ground origin (x right, y
## down). Dithering and grain follow the world grid, so neighbouring sprites match.
## Pure pixel work: safe to use from a worker thread.

const STEP := NelvarPixelArt.PIXEL
## Ground shadow on the grass; translucent, so the player's outline ignores it.
const SHADOW := Color(0.07, 0.17, 0.1, 0.3)
const WOBBLE_BINS := 48


## A wobbly ellipse lit like a sphere. `flat`: cut off below this unit height.
class Blob:
	var center := Vector2.ZERO
	var axes := Vector2.ONE
	var flat := 2.0
	var wobble := 0.12
	var texture := 0.15
	## Added to the light level: positive is brighter.
	var bias := 0.0
	var salt := 0
	var phase := Vector2.ZERO
	## Shaded rim of this blob (where it meets what is behind it); none when alpha is 0.
	var rim := Color(0, 0, 0, 0)
	var rim_level := 0.6


var image: Image
var size: Vector2i
## World texel of the image's top-left pixel.
var grid: Vector2i
## Position of the image's top-left corner, art pixels from the origin.
var offset: Vector2
## 1 where opaque art is painted (shadows excluded) and the light level there.
var body: PackedByteArray
var levels: PackedFloat32Array


## `bounds`: the area to paint, art pixels around the origin.
func _init(origin: Vector2, bounds: Rect2) -> void:
	var world_from := ((origin + bounds.position * STEP) / STEP).floor() * STEP
	size = Vector2i(((origin + bounds.end * STEP - world_from) / STEP).ceil()).max(Vector2i.ONE)
	grid = Vector2i((world_from / STEP).round())
	offset = (world_from - origin) / STEP
	image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	body.resize(size.x * size.y)
	levels.resize(size.x * size.y)


func local_rect() -> Rect2:
	return Rect2(offset * STEP, Vector2(size) * STEP)


## Pixel under a point in art pixels around the origin.
func pixel(point: Vector2) -> Vector2i:
	return Vector2i((point - offset).floor())


func center_of(x: int, y: int) -> Vector2:
	return offset + Vector2(x + 0.5, y + 0.5)


func inside(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < size.x and y < size.y


func is_body(x: int, y: int) -> bool:
	return inside(x, y) and body[y * size.x + x] == 1


func put(x: int, y: int, color: Color, level: float = 1.0) -> void:
	if not inside(x, y):
		return
	image.set_pixel(x, y, color)
	body[y * size.x + x] = 1
	levels[y * size.x + x] = level


func put_at(point: Vector2, color: Color, level: float = 1.0) -> void:
	var p := pixel(point)
	put(p.x, p.y, color, level)


func ramp(colors: Array[Color], level: float, x: int, y: int) -> Color:
	return NelvarPixelArt.ramp(colors, level, grid + Vector2i(x, y))


func grain(x: int, y: int, scale: float, salt: int) -> float:
	return NelvarPixelArt.value_noise((grid.x + x) * scale, (grid.y + y) * scale, salt) - 0.5


## Soft ground shadow: a dithered ellipse that only darkens empty pixels (each map has its
## own `color`). NelvarPixelArt.shadow_at() is written out: no calls in the loop.
func shadow(center: Vector2, reach: Vector2, color: Color = SHADOW) -> void:
	var from := pixel(center - reach)
	var to := pixel(center + reach)
	var w := size.x
	var data := image.get_data()
	var mark := bytes_of([color])
	var bayer := NelvarPixelArt.BAYER
	var body_now := body
	var gx := grid.x
	var gy := grid.y
	var top_left := offset
	var changed := false
	# Vector2 math as in center_of() and shadow_at(): it is float32, doubles round otherwise.
	for y in range(maxi(0, from.y), mini(size.y, to.y + 1)):
		for x in range(maxi(0, from.x), mini(size.x, to.x + 1)):
			var index := y * w + x
			if body_now[index] == 1 or data[index * 4 + 3] > 0:
				continue
			var d := ((top_left + Vector2(x + 0.5, y + 0.5) - center) / reach).length_squared()
			if d > 1.0:
				continue
			if d > 0.55 and (1.0 - (d - 0.55) / 0.45) * 16.0 <= bayer[((gy + y) & 3) * 4 + ((gx + x) & 3)] + 0.5:
				continue
			data[index * 4] = mark[0]
			data[index * 4 + 1] = mark[1]
			data[index * 4 + 2] = mark[2]
			data[index * 4 + 3] = mark[3]
			changed = true
	if changed:
		image.set_data(size.x, size.y, false, Image.FORMAT_RGBA8, data)


## Wobbly ellipse lit like a sphere, dithered with `colors` (dark to light). Written out with
## no calls per pixel (ramp, grain and put inline): painters run it on many threads at once.
func blob(b: Blob, colors: Array[Color]) -> void:
	var reach := b.axes * (1.0 + b.wobble)
	var from := pixel(b.center - reach)
	var to := pixel(b.center + reach)
	from = from.max(Vector2i.ZERO)
	to = to.min(size - Vector2i.ONE)
	if to.x < from.x or to.y < from.y:
		return
	var wobble := b.wobble
	var table := PackedFloat32Array()
	table.resize(WOBBLE_BINS + 1)
	for i in WOBBLE_BINS + 1:
		var angle := TAU * float(i) / WOBBLE_BINS
		table[i] = NelvarPixelArt.value_noise(cos(angle) * 1.7 + b.phase.x,
			sin(angle) * 1.7 + b.phase.y, 7) * 2.0 - 1.0
	var w := to.x - from.x + 1
	var h := to.y - from.y + 1
	var mask := PackedByteArray()
	mask.resize(w * h)
	var units := PackedVector2Array()
	units.resize(w * h)
	var flat := b.flat
	var axes := b.axes
	var center := b.center
	var top_left := offset
	for y in h:
		for x in w:
			# Vector2 math as in center_of(): it is float32, doubles would round otherwise.
			var local := (top_left + Vector2(from.x + x + 0.5, from.y + y + 0.5) - center) / axes
			if local.y > flat:
				continue
			var distance := local.length()
			var edge := 1.0
			if distance > 0.0:
				var f := fposmod(atan2(local.y, local.x) / TAU, 1.0) * WOBBLE_BINS
				var i := int(f)
				edge += wobble * lerpf(table[i], table[i + 1], f - i)
			if distance <= edge:
				mask[y * w + x] = 1
				units[y * w + x] = local / edge
	var light := NelvarPixelArt.LIGHT
	var bayer := NelvarPixelArt.BAYER
	var palette := bytes_of(colors)
	var steps := colors.size() - 1
	var rim := b.rim.a > 0.0
	var rim_bytes := bytes_of([b.rim])
	var rim_level := b.rim_level
	var bias := b.bias
	var texture := b.texture
	var salt := b.salt + 5
	var data := image.get_data()
	var body_now := body
	var levels_now := levels
	var stride := size.x
	var gx := grid.x
	var gy := grid.y
	for y in h:
		for x in w:
			if mask[y * w + x] == 0:
				continue
			var u := units[y * w + x]
			var nz := sqrt(maxf(0.0, 1.0 - u.length_squared()))
			var lit := u.x * light.x + u.y * light.y + nz * light.z
			var px := from.x + x
			var py := from.y + y
			# grain(px, py, 0.45, salt): NelvarPixelArt.value_noise written out.
			var nx := (gx + px) * 0.45
			var ny := (gy + py) * 0.45
			var ix := floori(nx)
			var iy := floori(ny)
			var fx := nx - ix
			var fy := ny - iy
			var sx := fx * fx * (3.0 - 2.0 * fx)
			var sy := fy * fy * (3.0 - 2.0 * fy)
			var corner := ix * 374761393 + iy * 668265263 + salt * 2246822519
			var hh := corner & 0xffffffff
			hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
			var na := float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
			hh = (corner + 374761393) & 0xffffffff
			hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
			var nb := float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
			hh = (corner + 668265263) & 0xffffffff
			hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
			var nc := float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
			hh = (corner + 374761393 + 668265263) & 0xffffffff
			hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
			var nd := float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
			var grain_now := na + (nb - na) * sx + (nc - na) * sy + (na - nb - nc + nd) * sx * sy - 0.5
			var level := 0.35 + 0.5 * lit + bias + grain_now * texture * 2.0
			var at := (py * stride + px) * 4
			if rim and level < rim_level and (x == 0 or y == 0 or x == w - 1 or y == h - 1
					or mask[y * w + x - 1] == 0 or mask[y * w + x + 1] == 0
					or mask[(y - 1) * w + x] == 0 or mask[(y + 1) * w + x] == 0):
				data[at] = rim_bytes[0]
				data[at + 1] = rim_bytes[1]
				data[at + 2] = rim_bytes[2]
				data[at + 3] = rim_bytes[3]
			else:
				# ramp(colors, level, px, py) written out.
				var t := clampf(level, 0.0, 0.9999) * steps
				var index := int(t)
				if (t - index) * 16.0 > bayer[((gy + py) & 3) * 4 + ((gx + px) & 3)] + 0.5:
					index += 1
				data[at] = palette[index * 4]
				data[at + 1] = palette[index * 4 + 1]
				data[at + 2] = palette[index * 4 + 2]
				data[at + 3] = palette[index * 4 + 3]
			body_now[py * stride + px] = 1
			levels_now[py * stride + px] = level
	image.set_data(size.x, size.y, false, Image.FORMAT_RGBA8, data)


## A blob from the usual parameters; `rng` varies its edge and grain.
static func make_blob(rng: RandomNumberGenerator, center: Vector2, axes: Vector2, bias: float = 0.0,
		texture: float = 0.15, flat: float = 2.0, wobble: float = 0.12) -> Blob:
	var b := Blob.new()
	b.center = center
	b.axes = axes
	b.bias = bias
	b.texture = texture
	b.flat = flat
	b.wobble = wobble
	b.salt = rng.randi() & 0xffff
	b.phase = Vector2(rng.randf_range(0.0, 64.0), rng.randf_range(0.0, 64.0))
	return b


## Shaded pixels on the outer edge of everything painted get the dark outline; the
## brightly lit upper-right edge stays open, as in the menu art.
func outline_silhouette(color: Color, level_limit: float) -> void:
	outline_body(image, body, levels, color, level_limit)


## outline_silhouette() for an image painted without a canvas (`target`; `mask` 1 where painted,
## `light` the light there; the Air's props).
static func outline_body(target: Image, mask: PackedByteArray, light: PackedFloat32Array, color: Color,
		level_limit: float) -> void:
	var data := target.get_data()
	var mark := bytes_of([color])
	var body_now := mask
	var levels_now := light
	var w := target.get_width()
	var h := target.get_height()
	for y in h:
		for x in w:
			var index := y * w + x
			if body_now[index] == 0 or levels_now[index] >= level_limit:
				continue
			if x == 0 or x == w - 1 or y == 0 or y == h - 1 or body_now[index - 1] == 0 \
					or body_now[index + 1] == 0 or body_now[index - w] == 0 or body_now[index + w] == 0:
				data[index * 4] = mark[0]
				data[index * 4 + 1] = mark[1]
				data[index * 4 + 2] = mark[2]
				data[index * 4 + 3] = mark[3]
	target.set_data(w, h, false, Image.FORMAT_RGBA8, data)


## Body pixels whose four neighbours are body pixels too (for speckles on top).
func interior() -> Array[Vector2i]:
	return interior_of(body, size)


## interior() of a body `mask` of `mask_size` painted without a canvas (the Air's props).
static func interior_of(mask: PackedByteArray, mask_size: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var body_now := mask
	var w := mask_size.x
	for y in range(1, mask_size.y - 1):
		for x in range(1, w - 1):
			var index := y * w + x
			if body_now[index] == 1 and body_now[index - 1] == 1 and body_now[index + 1] == 1 \
					and body_now[index - w] == 1 and body_now[index + w] == 1:
				result.append(Vector2i(x, y))
	return result


## Vertical trunk like the menu's: outline on the shaded left edge, lit to the right,
## a root flare at the foot. `top` is negative (above the origin).
func trunk(x0: float, top: float, bottom: float, half_width: float, colors: Array[Color],
		outline: Color, salt: int, flare: bool = true, lean: float = 0.0) -> void:
	var data := image.get_data()
	var palette := bytes_of(colors)
	var edge := bytes_of([outline])
	var steps := colors.size() - 1
	var bayer := NelvarPixelArt.BAYER
	var body_now := body
	var levels_now := levels
	var w := size.x
	var gx := grid.x
	var gy := grid.y
	for y in range(pixel(Vector2(0, top)).y, pixel(Vector2(0, bottom)).y + 1):
		if y < 0 or y >= size.y:
			continue
		var at := center_of(0, y).y
		var progress := clampf((bottom - at) / maxf(1.0, bottom - top), 0.0, 1.0)
		var cx := x0 + lean * progress * progress
		var extra := 0.0
		if flare and at > bottom - 3.0:
			extra += 1.0
		if flare and at > bottom - 1.0:
			extra += 1.0
		var left := pixel(Vector2(cx - half_width - extra, at)).x
		var right := pixel(Vector2(cx + half_width + extra, at)).x
		for x in range(maxi(left, 0), mini(right + 1, w)):
			var u := float(x - left) / maxf(1.0, right - left)
			# grain(x, y, 0.3, salt): NelvarPixelArt.value_noise written out.
			var nx := (gx + x) * 0.3
			var ny := (gy + y) * 0.3
			var ix := floori(nx)
			var iy := floori(ny)
			var fx := nx - ix
			var fy := ny - iy
			var sx := fx * fx * (3.0 - 2.0 * fx)
			var sy := fy * fy * (3.0 - 2.0 * fy)
			var corner := ix * 374761393 + iy * 668265263 + salt * 2246822519
			var hh := corner & 0xffffffff
			hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
			var na := float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
			hh = (corner + 374761393) & 0xffffffff
			hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
			var nb := float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
			hh = (corner + 668265263) & 0xffffffff
			hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
			var nc := float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
			hh = (corner + 374761393 + 668265263) & 0xffffffff
			hh = ((hh ^ (hh >> 13)) * 1274126177) & 0xffffffff
			var nd := float((hh ^ (hh >> 16)) & 0xffff) / 65535.0
			var grain_now := na + (nb - na) * sx + (nc - na) * sy + (na - nb - nc + nd) * sx * sy - 0.5
			var level := 0.15 + u * 0.75 + grain_now * 0.5
			var index := y * w + x
			if x == left:
				data[index * 4] = edge[0]
				data[index * 4 + 1] = edge[1]
				data[index * 4 + 2] = edge[2]
				data[index * 4 + 3] = edge[3]
			else:
				var t := clampf(level, 0.0, 0.9999) * steps
				var shade := int(t)
				if (t - shade) * 16.0 > bayer[((gy + y) & 3) * 4 + ((gx + x) & 3)] + 0.5:
					shade += 1
				data[index * 4] = palette[shade * 4]
				data[index * 4 + 1] = palette[shade * 4 + 1]
				data[index * 4 + 2] = palette[shade * 4 + 2]
				data[index * 4 + 3] = palette[shade * 4 + 3]
			body_now[index] = 1
			levels_now[index] = level
	image.set_data(size.x, size.y, false, Image.FORMAT_RGBA8, data)


## RGBA8 bytes of `colors`, four a colour, exactly as Image.set_pixel() writes them.
static func bytes_of(colors: Array) -> PackedByteArray:
	var strip := Image.create(colors.size(), 1, false, Image.FORMAT_RGBA8)
	for i in colors.size():
		strip.set_pixel(i, 0, colors[i])
	return strip.get_data()
