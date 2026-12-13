class_name NelvarMosquitoSplash
extends Node2D
## What a sated Mosquito bursts into (NelvarMosquito): a red ring of drops flying out to
## `radius`, then a pale spot on the ground that fades (it does nothing). On its first
## physics frame every enemy within `radius` takes `damage` (no push); another sated
## Mosquito there bursts in turn `chain_delay` later, so a chain is seen. The player is
## never hurt by it.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const RING_TIME := 0.3
const SPOT_TIME := 2.0
const DROPS := 22

var radius := 70.0
var damage := 25.0
var chain_delay := 0.1
## The body's height over the ground when it burst: the drops start up there.
var height := 16.0
var color := Color("c8202c")
var dark := Color("7c0f1a")
var light := Color("ff8a8a")
var spot_color := Color(0.78, 0.35, 0.38, 0.28)
## Who burst (it is dead by now): not hurt again.
var source: Node

var _age := 0.0
var _done := false
## Each drop: [angle, reach share, size].
var _drops: Array[Vector3] = []


func setup(mosquito: NelvarMosquito) -> void:
	radius = mosquito.splash_radius
	damage = mosquito.splash_damage
	chain_delay = mosquito.chain_delay
	color = mosquito.blood_color
	dark = mosquito.blood_dark
	light = mosquito.blood_light
	source = mosquito


func _ready() -> void:
	z_index = -1
	for i in DROPS:
		_drops.append(Vector3(TAU * (i + randf_range(-0.3, 0.3)) / DROPS, randf_range(0.75, 1.0),
			1.0 if randf() < 0.7 else 2.0))


func _physics_process(delta: float) -> void:
	if not _done:
		_done = true
		_splash()
	_age += delta
	if _age >= RING_TIME + SPOT_TIME:
		queue_free()
	queue_redraw()


func _splash() -> void:
	var at := global_position
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as NelvarEnemy
		if enemy == null or enemy == source or enemy.is_dead() or enemy.is_hidden():
			continue
		if enemy.global_position.distance_to(at) > radius:
			continue
		var mosquito := enemy as NelvarMosquito
		if mosquito != null and mosquito.is_sated():
			mosquito.burst_after(chain_delay)
		else:
			enemy.take_damage(damage, at)


func _draw() -> void:
	var spot_alpha := clampf(1.0 - (_age - RING_TIME) / SPOT_TIME, 0.0, 1.0) if _age > RING_TIME * 0.5 else 0.0
	if spot_alpha > 0.0:
		var spot := Color(spot_color, spot_color.a * spot_alpha)
		for y in range(-3, 4):
			var half := roundi(sqrt(maxf(9.0 - y * y, 0.0)) * 2.0)
			for x in range(-half, half + 1):
				if (x * 7 + y * 13) % 5 != 0:
					_cell(Vector2(x, y) * TEXEL, spot)
	if _age >= RING_TIME:
		return
	var t := _age / RING_TIME
	var reach := radius * (1.0 - pow(1.0 - t, 2.0))
	var alpha := 1.0 - t * t
	for drop in _drops:
		var out := Vector2.from_angle(drop.x)
		# Seen from above and a little in front: the ring is flattened, the drops fall from height.
		var at := Vector2(out.x, out.y * 0.6) * reach * drop.y + Vector2(0.0, -height * (1.0 - t))
		var size := drop.z
		_cell(at + Vector2(0.0, TEXEL), Color(dark, alpha * 0.8), size)
		_cell(at, Color(color if drop.z < 2.0 else light, alpha), size)


func _cell(at: Vector2, tint: Color, size := 1.0) -> void:
	var world := global_position + at
	var cell := (world / TEXEL).floor() * TEXEL - global_position
	draw_rect(Rect2(cell, Vector2(TEXEL, TEXEL) * size), tint)
