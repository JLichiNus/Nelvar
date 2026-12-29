class_name NelvarCrownLeaves
extends Node2D
## Leaves torn off the crowns by the Wanderer flying up through them (NelvarThicketExpulsion),
## close to the eye: they rush down past, and a cloud of them bursts out over the treetops
## with the Wanderer and hangs there, turning. Whole art pixels; a unit of this node is one.

const MAX := 90
## A leaf's shapes as it turns: rows of its pixels, "#" the blade, "+" its rib.
const SHAPES: Array = [
	["  ## ", " ##+#", "##+##", "#+## ", " #   "],
	["     ", " ### ", "#+++#", " ### ", "     "],
	["     ", "     ", "#####", "     ", "     "],
	[" ##  ", "#+## ", "##+##", " ##+#", "   # "],
]
const COLORS: Array = [
	[Color8(76, 116, 46), Color8(48, 84, 38)],
	[Color8(116, 152, 56), Color8(76, 116, 46)],
	[Color8(168, 192, 78), Color8(116, 152, 56)],
	[Color8(198, 140, 62), Color8(150, 92, 38)],
	[Color(0.68, 0.46, 1.0), Color(0.38, 0.22, 0.72)],
]


class Leaf:
	var at := Vector2.ZERO
	var speed := Vector2.ZERO
	var turn := 0.0
	var spin := 0.0
	## How large a pixel of it is: the nearest ones are twice as large.
	var grain := 1.0
	var colors: Array = []


var _leaves: Array[Leaf] = []


## A leaf at `at` flying at `speed`, art pixels (a second); `void_share`: how likely it is one
## the Void has touched.
func add(at: Vector2, speed: Vector2, near: bool, void_share: float) -> void:
	if _leaves.size() >= MAX:
		_leaves.pop_front()
	var leaf := Leaf.new()
	leaf.at = at
	leaf.speed = speed
	leaf.turn = randf() * SHAPES.size()
	leaf.spin = randf_range(4.0, 13.0) * (1.0 if randf() < 0.5 else -1.0)
	leaf.grain = 2.0 if near else 1.0
	leaf.colors = COLORS[COLORS.size() - 1] if randf() < void_share else COLORS[randi_range(0, COLORS.size() - 2)]
	_leaves.append(leaf)


## `real` seconds on: the air slows them to `drift`; gone below `bottom`.
func advance(real: float, drift: Vector2, drag: float, bottom: float) -> void:
	for i in range(_leaves.size() - 1, -1, -1):
		var leaf := _leaves[i]
		leaf.speed = leaf.speed.lerp(drift, minf(drag * real, 1.0))
		leaf.at += leaf.speed * real
		leaf.turn += leaf.spin * real
		if leaf.at.y > bottom:
			_leaves.remove_at(i)
	queue_redraw()


func _draw() -> void:
	for leaf in _leaves:
		var shape: Array = SHAPES[posmod(int(floorf(leaf.turn)), SHAPES.size())]
		var corner := leaf.at.floor() - Vector2(2.0, 2.0) * leaf.grain
		for y in shape.size():
			var row: String = shape[y]
			for x in row.length():
				if row[x] != " ":
					draw_rect(Rect2(corner + Vector2(x, y) * leaf.grain, Vector2.ONE * leaf.grain),
						leaf.colors[0 if row[x] == "#" else 1])
