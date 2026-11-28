class_name NelvarFireField
extends RefCounted
## What a fire map's ground shader reads about its ground, one pixel per art pixel of the
## world grid (RGBA8, `data` from `origin`), and a coarse light map, one texel per
## GLOW_SCALE art pixels (`glow` from `glow_origin`; the glow and the heat haze filter
## it). The base fills the roads (G: distance from a road's centre line in its half
## widths × 64, 255 far away) and the sulfur round the vents (A: 1..100); a map's field
## builds the rest (NelvarCraterField). Built on a worker thread; the textures are made
## on the main thread.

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


func texture() -> ImageTexture:
	return ImageTexture.create_from_image(
		Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, data))


func glow_texture() -> ImageTexture:
	return ImageTexture.create_from_image(
		Image.create_from_data(glow_size.x, glow_size.y, false, Image.FORMAT_RGBA8, glow))


func _pixel(point: Vector2) -> Vector2i:
	return Vector2i((point / STEP).floor()) - origin


func _world(x: int, y: int) -> Vector2:
	return (Vector2(origin + Vector2i(x, y)) + Vector2(0.5, 0.5)) * STEP


func _box(from_world: Vector2, to_world: Vector2) -> Rect2i:
	var from := _pixel(from_world).max(Vector2i.ZERO)
	var to := _pixel(to_world).min(size - Vector2i.ONE)
	return Rect2i(from, to - from)


func _flows(fire: NelvarFireData) -> void:
	for flow in fire.flows:
		var reach := flow.half_width * 2.0
		for i in flow.points.size() - 1:
			var a := flow.points[i]
			var b := flow.points[i + 1]
			var box := _box(a.min(b) - Vector2.ONE * reach, a.max(b) + Vector2.ONE * reach)
			var along := b - a
			var length_squared := maxf(along.length_squared(), 0.0001)
			for y in range(box.position.y, box.end.y + 1):
				for x in range(box.position.x, box.end.x + 1):
					var point := _world(x, y)
					var t := clampf((point - a).dot(along) / length_squared, 0.0, 1.0)
					var value := roundi(point.distance_to(a + along * t) / flow.half_width * 64.0)
					if value > 254:
						continue
					var index := (y * size.x + x) * 4 + 1
					data[index] = mini(data[index], value)


## Sulfur round the vents.
func _deposits(fire: NelvarFireData) -> void:
	for thing in fire.things:
		if thing.kind != NelvarFireData.Kind.VENT:
			continue
		var radius := thing.radius * (3.4 if thing.accent else 2.8)
		var box := _box(thing.position - Vector2.ONE * radius, thing.position + Vector2.ONE * radius)
		for y in range(box.position.y, box.end.y + 1):
			for x in range(box.position.x, box.end.x + 1):
				var d := (_world(x, y) - thing.position).length() / radius
				if d >= 1.0:
					continue
				var index := (y * size.x + x) * 4 + 3
				if data[index] <= 100:
					data[index] = maxi(data[index], roundi((1.0 - d) * 100.0))
