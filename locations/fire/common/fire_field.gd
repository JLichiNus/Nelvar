class_name NelvarFireField
extends RefCounted
## What a fire map's ground shader reads about its ground, one pixel per art pixel of the
## world grid (RGBA8, `data` from `origin`), and a coarse light map, one texel per
## GLOW_SCALE art pixels (`glow` from `glow_origin`; the glow and the heat haze filter
## it). The base fills the roads (G: distance from a road's centre line in its half
## widths × 64, 255 far away) and the sulfur round the vents (A: 1..100); a map's field
## builds the rest (NelvarCraterField). Built on the main thread before the painters
## start, its rows on all of them; the textures are made there too.

const STEP := NelvarFireData.PIXEL
## Ground kept round the map, so roads running off it are covered.
const MARGIN := 64
const GLOW_SCALE := 8
## World units over which the lava's light fades.
const GLOW_REACH := 260.0

var origin: Vector2i
var size: Vector2i
var data: PackedByteArray
## World art pixel of the light map's first texel corner, and its size.
var glow_origin: Vector2i
var glow_size: Vector2i
var glow: PackedByteArray

## The ground's rows are filled on the painters (_ground_row()), from flat copies of what
## they read: on many threads a GDScript call, or a read of another object's field, costs far
## more than the arithmetic (see NelvarPaintQueue).
## Road segments: start, direction, squared length (at least 0.0001), half width, and the
## box of pixels each covers (x0, y0, x1, y1).
var _seg_a := PackedVector2Array()
var _seg_along := PackedVector2Array()
var _seg_length := PackedFloat64Array()
var _seg_half := PackedFloat64Array()
var _seg_box := PackedInt32Array()
## Sulfur patches: centre, radius, strength at the centre, box of pixels (as above).
var _sulfur_at := PackedVector2Array()
var _sulfur_radius := PackedFloat64Array()
var _sulfur_top := PackedFloat64Array()
var _sulfur_box := PackedInt32Array()


func texture() -> ImageTexture:
	return ImageTexture.create_from_image(
		Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, data))


func glow_texture() -> ImageTexture:
	return ImageTexture.create_from_image(
		Image.create_from_data(glow_size.x, glow_size.y, false, Image.FORMAT_RGBA8, glow))


func _pixel(point: Vector2) -> Vector2i:
	return Vector2i((point / STEP).floor()) - origin


func _box(from_world: Vector2, to_world: Vector2) -> Rect2i:
	var from := _pixel(from_world).max(Vector2i.ZERO)
	var to := _pixel(to_world).min(size - Vector2i.ONE)
	return Rect2i(from, to - from)


func _add_box(boxes: PackedInt32Array, box: Rect2i) -> void:
	boxes.append_array([box.position.x, box.position.y, box.end.x, box.end.y])


## The roads, flat (_ground_row() draws them).
func _flows(fire: NelvarFireData) -> void:
	for flow in fire.flows:
		var reach := flow.half_width * 2.0
		for i in flow.points.size() - 1:
			var a := flow.points[i]
			var b := flow.points[i + 1]
			var along := b - a
			_seg_a.append(a)
			_seg_along.append(along)
			_seg_length.append(maxf(along.length_squared(), 0.0001))
			_seg_half.append(flow.half_width)
			_add_box(_seg_box, _box(a.min(b) - Vector2.ONE * reach, a.max(b) + Vector2.ONE * reach))


## Sulfur round a spot: `top` at its centre, down to 0 at `radius`.
func _sulfur(center: Vector2, radius: float, top: float) -> void:
	_sulfur_at.append(center)
	_sulfur_radius.append(radius)
	_sulfur_top.append(top)
	_add_box(_sulfur_box, _box(center - Vector2.ONE * radius, center + Vector2.ONE * radius))


## Sulfur round the vents.
func _deposits(fire: NelvarFireData) -> void:
	for thing in fire.things:
		if thing.kind == NelvarFireData.Kind.VENT:
			_sulfur(thing.position, thing.radius * (3.4 if thing.accent else 2.8), 100.0)


## Fills the roads and the sulfur on the painters, a row each; `data` must be its own buffer
## (no copy shared with an image), or the first writes race on the copy.
func _fill_ground() -> void:
	var group := WorkerThreadPool.add_group_task(_ground_row, size.y, NelvarPaintQueue.threads, true, "Fire ground")
	WorkerThreadPool.wait_for_group_task_completion(group)


## One row: G the distance to the nearest road (min), A the strongest sulfur (max); the
## order of the writes does not matter.
func _ground_row(y: int) -> void:
	var out := data
	var width := size.x
	var corner := Vector2(origin)
	var seg_a := _seg_a
	var seg_along := _seg_along
	var seg_length := _seg_length
	var seg_half := _seg_half
	var seg_box := _seg_box
	for s in seg_a.size():
		if y < seg_box[s * 4 + 1] or y > seg_box[s * 4 + 3]:
			continue
		var a := seg_a[s]
		var along := seg_along[s]
		var length_squared := seg_length[s]
		var half := seg_half[s]
		for x in range(seg_box[s * 4], seg_box[s * 4 + 2] + 1):
			var point := (corner + Vector2(x, y) + Vector2(0.5, 0.5)) * STEP
			var t := clampf((point - a).dot(along) / length_squared, 0.0, 1.0)
			var value := roundi(point.distance_to(a + along * t) / half * 64.0)
			if value > 254:
				continue
			var index := (y * width + x) * 4 + 1
			out[index] = mini(out[index], value)
	var sulfur_at := _sulfur_at
	var sulfur_radius := _sulfur_radius
	var sulfur_top := _sulfur_top
	var sulfur_box := _sulfur_box
	for s in sulfur_at.size():
		if y < sulfur_box[s * 4 + 1] or y > sulfur_box[s * 4 + 3]:
			continue
		var center := sulfur_at[s]
		var radius := sulfur_radius[s]
		var top := sulfur_top[s]
		for x in range(sulfur_box[s * 4], sulfur_box[s * 4 + 2] + 1):
			var d := ((corner + Vector2(x, y) + Vector2(0.5, 0.5)) * STEP - center).length() / radius
			if d >= 1.0:
				continue
			var index := (y * width + x) * 4 + 3
			if out[index] <= 100:
				out[index] = maxi(out[index], roundi((1.0 - d) * top))
