class_name NelvarCrevasseShards
extends Node2D
## The ice that was under the Wanderer, falling down the crevasse with them
## (NelvarCaveExpulsion): blocks with a pale top and a dark side, turning, the ones ahead of
## them shrinking into the dark, the ones behind coming close to the eye. In the crevasse's
## view, a unit an art pixel; its own middle is the Wanderer's.

const COUNT := 22
const TOPS: Array[Color] = [Color8(180, 220, 238), Color8(140, 190, 222), Color8(222, 242, 250)]
const SIDE := Color8(48, 80, 122)
const DARK := Color8(8, 12, 30)
## How far below them a block is lost in the dark, and how near over them it is dropped.
const LOST := 330.0
const NEAREST := -55.0


class Shard:
	## From the Wanderer: over the plan (art pixels) and below them.
	var at := Vector2.ZERO
	var below := 0.0
	var drift := Vector2.ZERO
	var sink := 0.0
	var turn := 0.0
	var spin := 0.0
	var points := PackedVector2Array()
	var top := Color.WHITE


var _shards: Array[Shard] = []


## The ice breaks: blocks along the crevasse (`axis`), `gap` its half-width.
func burst(axis: Vector2, gap: float) -> void:
	for i in COUNT:
		var shard := Shard.new()
		# Not over the Wanderer: a near one would hide them.
		var along := randf_range(0.28, 1.0) * (1.0 if randf() < 0.5 else -1.0)
		shard.at = axis * along * 95.0 + axis.orthogonal() * randf_range(-0.7, 0.7) * gap
		shard.drift = Vector2.from_angle(randf() * TAU) * randf_range(2.0, 12.0)
		shard.below = randf_range(-6.0, 12.0)
		shard.sink = randf_range(-34.0, 150.0)
		shard.turn = randf() * TAU
		shard.spin = randf_range(-5.0, 5.0)
		shard.top = TOPS.pick_random()
		var sides := randi_range(4, 6)
		var reach := randf_range(2.5, 9.0)
		for k in sides:
			shard.points.append(Vector2.from_angle(TAU * (k + randf_range(-0.3, 0.3)) / sides) * reach * randf_range(0.7, 1.1))
		_shards.append(shard)


## `real` seconds on.
func advance(real: float) -> void:
	for i in range(_shards.size() - 1, -1, -1):
		var shard := _shards[i]
		shard.at += shard.drift * real
		shard.below += shard.sink * real
		shard.turn += shard.spin * real
		if shard.below > LOST or shard.below < NEAREST:
			_shards.remove_at(i)
	_shards.sort_custom(func(a: Shard, b: Shard) -> bool: return a.below > b.below)
	queue_redraw()


func _draw() -> void:
	const HEIGHT := NelvarCaveExpulsion.HEIGHT
	for shard in _shards:
		var near := HEIGHT / (HEIGHT + shard.below)
		var dim := clampf(shard.below / LOST, 0.0, 1.0)
		var points := PackedVector2Array()
		var low := PackedVector2Array()
		for point in shard.points:
			var at := (shard.at + point.rotated(shard.turn)) * near
			points.append(at)
			low.append(at + Vector2(0.0, 2.0 * near))
		# Too small to have an area it is no polygon.
		if near * shard.points[0].length() < 1.2:
			draw_rect(Rect2(points[0].floor(), Vector2.ONE), shard.top.lerp(DARK, dim))
			continue
		draw_colored_polygon(low, SIDE.lerp(DARK, dim))
		draw_colored_polygon(points, shard.top.lerp(DARK, dim))
