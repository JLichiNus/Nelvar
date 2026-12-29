class_name NelvarCrystalShards
extends Node2D
## The crystal the Wanderer was sealed in, flying to pieces (NelvarCaveExpulsion): splinters of
## ice, one side of each lit and one dark, turning as they fly; a few come close by the eye. In a
## view of its own, a unit an art pixel; its own middle is the Wanderer's feet.

const LIT: Array[Color] = [Color8(180, 220, 238), Color8(140, 190, 222), Color8(222, 242, 250)]
const DARK: Array[Color] = [Color8(78, 124, 174), Color8(48, 80, 122), Color8(106, 156, 200)]
const VOID := Color8(174, 118, 255)
const FALL := 210.0
## How soon the first rush is spent, 1/s.
const DRAG := 1.5


class Shard:
	var at := Vector2.ZERO
	var speed := Vector2.ZERO
	var turn := 0.0
	var spin := 0.0
	## Half its length and half its breadth, art pixels; how fast it comes nearer, 1/s.
	var reach := Vector2.ONE
	var nearing := 0.0
	var near := 1.0
	var life := 1.0
	## Where its ridge meets its sides, along it.
	var bend := Vector2.ZERO
	var lit := Color.WHITE
	var dark := Color.WHITE


var _shards: Array[Shard] = []


## `count` of them from `foot`, up `tall` along a crystal leaning `lean`, away from `heart`.
func burst(foot: Vector2, lean: float, tall: float, wide: float, heart: Vector2, count: int) -> void:
	var axis := Vector2(lean, -1.0).normalized()
	for i in count:
		var shard := Shard.new()
		shard.at = foot + axis * randf() * tall + axis.orthogonal() * randf_range(-1.0, 1.0) * wide * 0.8
		var way := (shard.at - heart).normalized().rotated(randf_range(-0.5, 0.5))
		shard.speed = way * randf_range(70.0, 330.0) + Vector2(0.0, -randf_range(10.0, 80.0))
		shard.turn = axis.angle() + randf_range(-0.6, 0.6)
		shard.spin = randf_range(-9.0, 9.0)
		var long := randf_range(0.18, 0.62) * minf(wide, 16.0) + 1.5
		shard.reach = Vector2(long, long * randf_range(0.3, 0.55))
		shard.nearing = randf_range(0.7, 1.5) if randf() < 0.14 else randf_range(-0.5, 0.2)
		shard.life = randf_range(0.7, 1.5)
		shard.bend = Vector2(randf_range(-0.5, 0.6), randf_range(-0.5, 0.6))
		var k := randi() % LIT.size()
		shard.lit = LIT[k]
		shard.dark = VOID if randf() < 0.2 else DARK[k]
		_shards.append(shard)


## `real` seconds on.
func advance(real: float) -> void:
	for i in range(_shards.size() - 1, -1, -1):
		var shard := _shards[i]
		shard.speed *= exp(-DRAG * real)
		shard.speed.y += FALL * real
		shard.at += shard.speed * shard.near * real
		shard.turn += shard.spin * real
		shard.near = maxf(shard.near + shard.nearing * real, 0.2)
		shard.life -= real
		if shard.life <= 0.0:
			_shards.remove_at(i)
	queue_redraw()


func _draw() -> void:
	for shard in _shards:
		# It ends as a splinter, not all at once.
		var left := shard.near * smoothstep(0.0, 0.35, shard.life)
		var along := Vector2.from_angle(shard.turn) * shard.reach.x * left
		var across := Vector2.from_angle(shard.turn + PI * 0.5) * shard.reach.y * left
		if along.length() < 1.4 or across.length() < 0.6:
			draw_rect(Rect2(shard.at.floor(), Vector2.ONE), shard.lit)
			continue
		var tip := shard.at + along
		var tail := shard.at - along * 0.8
		var side := shard.at + along * shard.bend.x + across
		draw_colored_polygon(PackedVector2Array([tip, side, tail]), shard.lit)
		draw_colored_polygon(PackedVector2Array([tip, tail, shard.at + along * shard.bend.y - across]), shard.dark)
		# A broken end, darker, and the light along the ridge.
		if along.length() > 5.0:
			draw_colored_polygon(PackedVector2Array([side, tail, tail.lerp(tip, 0.35)]), shard.dark.lerp(shard.lit, 0.5))
			draw_line(tail, tip, LIT[2], 1.0)
