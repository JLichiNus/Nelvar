class_name NelvarResinPuddle
extends Node2D
## A puddle of resin an earth hopper left (NelvarResinLanding): a flat glossy orange-yellow stain
## on the ground, under everyone; not a cloud, so it is not taken for spores. While fresh
## (life) it slows a player on foot in it to `slow`; then it turns dull and matte over
## dry_time, slowing no more, and is gone. Pixels on the world grid, painted once per look.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
## Ragged edges: this many shapes, picked at random.
const VARIANTS := 4
const APPEAR_TIME := 0.12

## Rim, body, a lighter pool inside, the gloss streak, its brightest pixel.
const WET := [Color("8a3f06"), Color("e0820f"), Color("f5a623"), Color("ffd45c"), Color("fff6cf")]
const DRY := [Color("5c3a12"), Color("94642a"), Color("a37235"), Color("a37235"), Color("a37235")]

var radius := 36.0
var slow := 0.55
var life := 4.0
var dry_time := 1.0

var _age := 0.0
var _wet: Sprite2D
var _dry: Sprite2D


func _ready() -> void:
	z_index = -1
	var variant := randi() % VARIANTS
	_wet = _sprite(_texture(variant, WET, true))
	_dry = _sprite(_texture(variant, DRY, false))
	_dry.modulate.a = 0.0
	scale = Vector2.ONE * 0.6
	create_tween().tween_property(self, "scale", Vector2.ONE, APPEAR_TIME) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Fresh: it slows whoever is on foot in it.
func is_fresh() -> bool:
	return _age < life


func _physics_process(delta: float) -> void:
	_age += delta
	if is_fresh():
		var player := NelvarHopperLanding.player_on_ground_near(self, global_position, radius)
		if player != null:
			player.slow_down(slow)
		return
	var drying := clampf((_age - life) / maxf(dry_time, 0.01), 0.0, 1.0)
	_wet.modulate.a = 1.0 - minf(drying * 2.0, 1.0)
	_dry.modulate.a = minf(drying * 2.0, 1.0) * (1.0 - maxf(drying - 0.5, 0.0) * 2.0)
	if drying >= 1.0:
		queue_free()


func _sprite(texture: Texture2D) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.scale = Vector2.ONE * TEXEL
	add_child(sprite)
	return sprite


func _texture(variant: int, palette: Array, glossy: bool) -> ImageTexture:
	var key := "resin|%s|%d|%s|%s" % [radius, variant, palette, glossy]
	return NelvarEnemyArt.texture(key, _paint.bind(variant, palette, glossy))


# A flat ragged disc: a dark rim, an even body with a lighter pool off its middle; a wet
# one has a streak of gloss and a couple of bubbles, a dry one fine cracks instead.
func _paint(variant: int, palette: Array, glossy: bool) -> Image:
	var r := radius / TEXEL
	var half := ceili(r) + 1
	var size := half * 2 + 1
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var light := Vector2(-0.45, -0.6).normalized()
	for y in size:
		for x in size:
			var p := Vector2(x - half, y - half)
			var d := p.length() / r + (_hash(x, y, variant) - 0.5) * 0.08 \
				+ sin(atan2(p.y, p.x) * 5.0 + variant * 1.7) * 0.035
			if d > 1.0:
				continue
			var color: Color = palette[0]
			if d < 0.84:
				color = palette[1]
				if (p / r - light * 0.12).length() < 0.42:
					color = palette[2]
				if not glossy and _hash(x * 3, y * 5, variant) < 0.06:
					color = palette[0]
			image.set_pixel(x, y, color)
	if glossy:
		var gloss: Color = palette[4]
		var at := Vector2i(half, half) + Vector2i((light * r * 0.5).round())
		for offset in [Vector2i(-2, 1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(2, 0)]:
			image.set_pixelv(at + offset, palette[3])
		image.set_pixelv(at, gloss)
		for bubble in [Vector2(0.35, 0.3), Vector2(-0.15, 0.5)]:
			image.set_pixelv(Vector2i(half, half) + Vector2i((bubble * r).round()), palette[3])
	return image


static func _hash(x: int, y: int, salt: int) -> float:
	var h := (x * 374761393 + y * 668265263 + salt * 2147483647) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h & 0xffff) / 65535.0
