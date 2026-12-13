class_name NelvarCaveSeal
extends Node2D
## A wall of ice across a way out of the Frozen Beast's hall (NelvarCaveData.hall_seals()):
## NelvarCaveMain raises one in each passage once the fight has begun with the player and the
## beast in the hall, so the fight never runs into a passage too narrow for the beast. A row
## of ice pillars over the floor between the two walls, each its own y-sorted node; they push
## up out of the floor (RISE, chips at their feet), but the body is solid at once: on World
## and on Walls, so the player, the beast, the shots and sight all stop at it. shatter()
## bursts it into chips and frees it.

const STEP := NelvarIceData.PIXEL
const RISE := 0.35
const RISE_SPREAD := 0.25
const SPACING := 3
const OUTLINE := Color8(18, 28, 44)
const ICE := Color8(120, 186, 220)
const ICE_LIGHT := Color8(206, 236, 250)
const ICE_DARK := Color8(62, 112, 160)
const FROST := Color8(240, 248, 252)
const CHIP := Color8(186, 222, 242)


## One pillar: a shard of ice standing on its foot (the node's position), pushing up
## out of the floor while `shown` < 1.
class Pillar:
	extends Node2D

	var columns := PackedInt32Array()
	var streak := -1
	var delay := 0.0
	var shown := 0.0

	func setup(rng: RandomNumberGenerator) -> void:
		var width := rng.randi_range(3, 5)
		var height := rng.randi_range(9, 15)
		var slope := rng.randf_range(1.4, 2.4)
		columns.resize(width)
		for x in width:
			columns[x] = maxi(2, height - roundi(absf(x - (width - 1) * 0.5) * slope) - rng.randi_range(0, 1))
		streak = rng.randi_range(1, width - 2) if width > 2 else -1
		delay = rng.randf_range(0.0, RISE_SPREAD)

	func tallest() -> int:
		var best := 0
		for h in columns:
			best = maxi(best, h)
		return best

	func _draw() -> void:
		if shown <= 0.0:
			return
		var width := columns.size()
		var left := -float(width) * 0.5
		# Under the floor until it has risen: the rows from the top come out first.
		var sunk := roundi(tallest() * (1.0 - shown))
		for pass_index in 2:
			for x in width:
				var top := columns[x] - sunk
				if top <= 0:
					continue
				for row in top:
					var cell := Vector2((left + x) * STEP, -(row + 1) * STEP)
					if pass_index == 0:
						draw_rect(Rect2(cell - Vector2(STEP, STEP), Vector2(STEP * 3.0, STEP * 2.0)), OUTLINE)
						continue
					var color := ICE
					if row == top - 1:
						color = FROST
					elif x == 0 or x == streak and row % 4 != 1:
						color = ICE_LIGHT
					elif x == width - 1 or row == 0:
						color = ICE_DARK
					draw_rect(Rect2(cell, Vector2(STEP, STEP)), color)


var a := Vector2.ZERO
var b := Vector2.ZERO
var body: StaticBody2D
var pillars: Array[Pillar] = []
var _time := 0.0


## Across from `from` to `to` (both in the ice), `thick` through; the pillars on the floor
## between (`data` tells the floor), their looks from `appearance_seed`.
func setup(from: Vector2, to: Vector2, thick: float, data: NelvarCaveData, appearance_seed: int) -> void:
	a = from
	b = to
	y_sort_enabled = true
	body = StaticBody2D.new()
	body.name = "Body"
	body.collision_layer = NelvarObstacle.WORLD_LAYER | NelvarCaveData.WALL_SIGHT_LAYER
	body.collision_mask = 0
	body.position = (a + b) * 0.5
	body.rotation = (b - a).angle()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(a.distance_to(b), thick)
	var collider := CollisionShape2D.new()
	collider.shape = shape
	body.add_child(collider)
	add_child(body)
	var rng := RandomNumberGenerator.new()
	rng.seed = appearance_seed
	var across := (b - a).normalized()
	var length := a.distance_to(b)
	var gone := 0.0
	while gone <= length:
		var at := a + across * gone
		# Only over the floor (and a little into the foot of the wall).
		if data == null or data.wall_depth(at) < STEP:
			var pillar := Pillar.new()
			pillar.setup(rng)
			pillar.position = ((at + across.orthogonal() * rng.randf_range(-thick, thick) * 0.3) / STEP).round() * STEP
			pillars.append(pillar)
			add_child(pillar)
		gone += SPACING * STEP
	set_process(true)


func _process(delta: float) -> void:
	_time += delta
	var rising := false
	for pillar in pillars:
		var before := pillar.shown
		pillar.shown = clampf((_time - pillar.delay) / RISE, 0.0, 1.0)
		if pillar.shown != before:
			pillar.queue_redraw()
			if before == 0.0:
				NelvarPixelBurst.spawn(self, pillar.position, CHIP, 4, Vector2(40.0, 110.0), 0.45)
		rising = rising or pillar.shown < 1.0
	if not rising:
		set_process(false)


## It has done its work: chips fly off every pillar, the way is open at once.
func shatter() -> void:
	body.queue_free()
	for pillar in pillars:
		var middle := pillar.position + Vector2(0.0, -pillar.tallest() * STEP * 0.5)
		NelvarPixelBurst.spawn(get_parent(), middle, ICE_LIGHT if pillars.find(pillar) % 2 else ICE, 6,
			Vector2(60.0, 170.0), 0.6, 120.0)
	queue_free()
