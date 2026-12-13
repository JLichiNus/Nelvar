extends Node2D
## A small icicle the Icicler's fall shakes off the ceiling (NelvarIcicler, late maps): not
## an enemy and not the spawner's, only a blow from above. From the moment it is shaken
## loose a little shadow grows on the floor under a few flakes of snow, the Icicler's own
## warning made small; at `delay` it drops (the last DROP_TIME of it seen falling) and
## hurts the player standing on the ground within `radius`; a player in flight is not hit.
## Then it breaks into bits and goes. Drawn in texels of the figures' grid, z -1 under
## everything that stands (the falling icicle with it: it is seen only for a moment).

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
## The last part of the wait it is seen falling, and from how high.
const DROP_TIME := 0.12
const DROP_HEIGHT := 160.0
## The shadow grows from x to y texels.
const SHADOW_RADIUS := Vector2(1.5, 5.0)
const FLAKES := 4

## Seconds from being shaken loose to the blow.
var delay := 0.5
var radius := 18.0
var damage := 8.0
var shadow_color := Color(0.03, 0.05, 0.1, 0.6)
var snow_color := Color("eef6ff")
var body_color := Color("dff4ff")
var outline_color := Color("3c5f7e")
var light_color := Color("f6fdff")

var _age := 0.0
var _fell := false


## Takes its colours from `icicler`.
func setup(icicler: NelvarIcicler, at: Vector2, wait: float, reach: float, hurt: float) -> void:
	shadow_color = icicler.shadow_color
	snow_color = icicler.snow_color
	body_color = icicler.body_color
	outline_color = icicler.outline_color
	light_color = icicler.light_color
	delay = maxf(wait, DROP_TIME)
	radius = reach
	damage = hurt
	global_position = (at / TEXEL).round() * TEXEL


func _ready() -> void:
	z_index = -1


## It has come down (tests).
func has_fallen() -> bool:
	return _fell


func _process(delta: float) -> void:
	_age += delta
	if not _fell and _age >= delay:
		_fall()
	if _age >= delay + 0.2:
		queue_free()
		return
	queue_redraw()


func _fall() -> void:
	_fell = true
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if player != null and player.global_position.distance_to(global_position) <= radius:
		var on_ground := true
		if player.has_method("is_airborne") and player.call("is_airborne"):
			on_ground = false
		if player.has_method("is_falling") and player.call("is_falling"):
			on_ground = false
		var alive: bool = not (player.has_method("is_dead") and player.call("is_dead"))
		if on_ground and alive:
			player.call("take_damage", damage, global_position)
	var parent := get_parent()
	if parent != null:
		NelvarPixelBurst.spawn(parent, global_position + Vector2(0.0, -3.0), light_color, 6,
			Vector2(40.0, 110.0), 0.4, 80.0, 380.0)


func _draw() -> void:
	if _fell:
		return
	var grow := clampf(_age / delay, 0.0, 1.0)
	# The shadow, darker as it comes.
	var r := lerpf(SHADOW_RADIUS.x, SHADOW_RADIUS.y, grow)
	var shade := Color(shadow_color, shadow_color.a * lerpf(0.4, 1.0, grow))
	var size := ceili(r)
	for y in range(-size, size + 1):
		for x in range(-size, size + 1):
			if Vector2(x, y * 2.0).length() <= r:
				_cell(Vector2(x, y), shade)
	# A few flakes falling over it.
	for i in FLAKES:
		var fall := fposmod(_age * 1.6 + i / float(FLAKES), 1.0)
		var at := Vector2((i - FLAKES * 0.5 + 0.5) * 2.0, -(1.0 - fall) * 24.0 - 2.0)
		_cell(at, Color(snow_color, 0.8))
	# The icicle itself in the last moment, point down.
	var left := delay - _age
	if left <= DROP_TIME:
		var height := DROP_HEIGHT * (left / DROP_TIME) / TEXEL
		var tip := Vector2(0.0, -height)
		for k in 5:
			var width := 1 if k < 2 else 2
			for w in range(-width + 1, width):
				_cell(tip + Vector2(w, -k), outline_color if absi(w) == width - 1 and width > 1 else body_color)
		_cell(tip + Vector2(0.0, -2.0), light_color)


func _cell(at: Vector2, tint: Color) -> void:
	draw_rect(Rect2(at.floor() * TEXEL, Vector2.ONE * TEXEL), tint)
