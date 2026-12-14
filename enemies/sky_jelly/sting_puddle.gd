class_name NelvarStingPuddle
extends Node2D
## A puddle of the Sky Jelly's stinging slime where a drop landed (NelvarSkyJelly): a flat pink
## stain with bubbles in it, under everyone. While it lives (life) it burns whoever stands in it
## on the ground — the player and the enemies on foot, not the jelly's own torn tentacles —
## `burn` every `tick` (no invulnerability after it: a puddle does not shield the player from
## the jelly's hits); then it shrinks from its edges and is gone. At most MAX_AT_ONCE lie at
## once: a new one sends the oldest away. Pixels on the figure grid, painted once a look.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const GROUP := &"jelly_puddles"
const MAX_AT_ONCE := 14
const VARIANTS := 4
const APPEAR_TIME := 0.12
const FADE_TIME := 0.6

## Rim, body, a lighter pool, a bubble's light.
const COLORS := [Color(0.62, 0.22, 0.42, 0.9), Color(0.94, 0.55, 0.74, 0.78), Color(1.0, 0.72, 0.86, 0.8),
	Color(1.0, 0.93, 0.97, 0.95)]

var radius := 34.0
var life := 4.0
var burn := 6.0
var tick := 0.5

var _age := 0.0
var _burn_left := 0.0
var _going := false
var _sprite: Sprite2D


## A new puddle at `at` under `parent` (the oldest goes past MAX_AT_ONCE).
static func spawn(parent: Node, at: Vector2, puddle_radius: float, puddle_life: float, puddle_burn: float,
		puddle_tick: float) -> NelvarStingPuddle:
	var lying := parent.get_tree().get_nodes_in_group(GROUP)
	var alive: Array[NelvarStingPuddle] = []
	for node in lying:
		var other := node as NelvarStingPuddle
		if other != null and not other._going:
			alive.append(other)
	while alive.size() >= MAX_AT_ONCE:
		alive.pop_front().go()
	var puddle := NelvarStingPuddle.new()
	puddle.radius = puddle_radius
	puddle.life = puddle_life
	puddle.burn = puddle_burn
	puddle.tick = puddle_tick
	puddle.add_to_group(GROUP)
	parent.add_child(puddle)
	puddle.global_position = (at / TEXEL).round() * TEXEL
	return puddle


func _ready() -> void:
	z_index = -1
	_sprite = Sprite2D.new()
	var variant := randi() % VARIANTS
	_sprite.texture = NelvarEnemyArt.texture("sting_puddle|%s|%d" % [radius, variant], _paint.bind(variant))
	_sprite.scale = Vector2.ONE * TEXEL
	add_child(_sprite)
	scale = Vector2.ONE * 0.5
	create_tween().tween_property(self, "scale", Vector2.ONE, APPEAR_TIME) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## It still burns.
func is_fresh() -> bool:
	return not _going and _age < life


## Shrinks from its edges and is gone.
func go() -> void:
	if _going:
		return
	_going = true
	remove_from_group(GROUP)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "scale", Vector2.ONE * 0.3, FADE_TIME)
	tween.tween_property(self, "modulate:a", 0.0, FADE_TIME)
	tween.chain().tween_callback(queue_free)


func _physics_process(delta: float) -> void:
	if _going:
		return
	_age += delta
	if _age >= life:
		go()
		return
	_burn_left -= delta
	if _burn_left > 0.0:
		return
	_burn_left = tick
	var player := NelvarHopperLanding.player_on_ground_near(self, global_position, radius + NelvarPlayer.BODY_RADIUS * 0.5)
	if player != null:
		player.take_damage(burn, global_position, false, true)
	for enemy in NelvarEnemy.on_ground(get_tree()):
		if enemy is NelvarJellyTentacle:
			continue
		if enemy.global_position.distance_squared_to(global_position) <= radius * radius:
			enemy.take_damage(burn, global_position)


# A flat ragged pink disc: a dark rim, a lighter pool, a few bubbles.
func _paint(variant: int) -> Image:
	var r := radius / TEXEL
	var half := ceili(r) + 1
	var size := half * 2 + 1
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var p := Vector2(x - half, (y - half) / 0.7)
			var d := p.length() / r + sin(atan2(p.y, p.x) * 5.0 + variant * 1.9) * 0.05
			if d > 1.0:
				continue
			var color: Color = COLORS[0]
			if d < 0.82:
				color = COLORS[1]
				if (p / r - Vector2(-0.2, -0.25)).length() < 0.4:
					color = COLORS[2]
			image.set_pixel(x, y, color)
	var rng := RandomNumberGenerator.new()
	rng.seed = 911 + variant
	for i in 4:
		var at := Vector2(rng.randf_range(-0.55, 0.55), rng.randf_range(-0.4, 0.4)) * r
		var cell := Vector2i(half, half) + Vector2i(at.round())
		image.set_pixelv(cell, COLORS[3])
		image.set_pixelv(cell + Vector2i(0, 1), COLORS[0])
	return image
