class_name NelvarJellyTentacles
extends Node2D
## The Sky Jelly's tentacles (NelvarSkyJelly): ropes from the front of its rim down to the
## ground, drawn every frame in pixel segments, thick at the root and thin at the tip, a dark
## outline round them. The jelly says where each one's root and tip are (Rope); a rope hangs
## from its root and bends toward its tip, swaying, the last of it lying on the ground. One
## lifted to lash glows toward its end. World positions (top_level).

const TEXEL := NelvarPixelArt.FIGURE_TEXEL

## One tentacle: its root (at the rim), its tip's ground point and how high the tip is over
## it, where it bends toward (INF: it hangs), how much it glows, whether it is there at all.
class Rope:
	var root := Vector2.ZERO
	var tip := Vector2.ZERO
	var lift := 0.0
	var bend := Vector2.INF
	var glow := 0.0
	var shown := true
	var phase := 0.0
	var sway := 1.0


var ropes: Array[Rope] = []
var color := Color(0.92, 0.66, 0.78)
var tip_color := Color(1.0, 0.84, 0.91)
var outline := Color(0.43, 0.2, 0.34)
var glow_color := Color(1.0, 0.95, 0.75)
var time := 0.0


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO


func setup(count: int) -> void:
	ropes.clear()
	for i in count:
		var rope := Rope.new()
		rope.phase = i * 1.7
		ropes.append(rope)


## The points of rope `rope` from its root to its tip, about a texel apart.
func points_of(rope: Rope) -> PackedVector2Array:
	var points := PackedVector2Array()
	var end := rope.tip - Vector2(0.0, rope.lift)
	var bend := rope.bend
	if not bend.is_finite():
		# It hangs: down from the root, then toward the tip along the ground.
		bend = Vector2(lerpf(rope.root.x, end.x, 0.35), lerpf(rope.root.y, end.y, 0.85))
	var length := rope.root.distance_to(bend) + bend.distance_to(end)
	var steps := clampi(int(length / TEXEL), 4, 160)
	var across := (end - rope.root).orthogonal().normalized()
	for i in steps + 1:
		var t := float(i) / steps
		var a := rope.root.lerp(bend, t)
		var b := bend.lerp(end, t)
		var at := a.lerp(b, t)
		at += across * sin(time * 2.2 + rope.phase + t * 6.0) * 5.0 * rope.sway * t * (1.0 - t) * 4.0
		points.append(at)
	return points


func _process(delta: float) -> void:
	time += delta
	queue_redraw()


func _draw() -> void:
	for rope in ropes:
		if not rope.shown:
			continue
		var points := points_of(rope)
		var n := points.size()
		if n < 2:
			continue
		# The outline first, then the body: a band 3 texels wide at the root, 1 at the tip.
		for pass_ in 2:
			for i in n:
				var t := float(i) / (n - 1)
				var thick := 3 if t < 0.3 else (2 if t < 0.7 else 1)
				if pass_ == 0:
					thick += 2
				var cell := (points[i] / TEXEL).floor() * TEXEL - Vector2.ONE * floorf(thick * 0.5) * TEXEL
				var c := outline
				if pass_ == 1:
					c = color.lerp(tip_color, t)
					if rope.glow > 0.0:
						c = c.lerp(glow_color, rope.glow * t * t)
				draw_rect(Rect2(cell, Vector2.ONE * TEXEL * thick), c)
