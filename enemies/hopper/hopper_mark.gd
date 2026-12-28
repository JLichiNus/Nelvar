class_name NelvarHopperMark
extends Node2D
## The mark on the ground where an elemental hopper is about to land (NelvarHopperLanding),
## as wide as what it leaves: a dashed ring of orange-yellow (resin), a pale spiral of dust
## (a gust), a star of frost (ice spikes). It grows in over `lead` seconds, the time until
## the landing, so it also tells when; fade_out() takes it away. Pixels on the world grid.

enum Style { RING, SPIRAL, FROST }

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const FADE_TIME := 0.1

var style := Style.RING
var radius := 36.0
var color := Color.WHITE
## Seconds until the landing: the mark is whole by then.
var lead := 0.75
## FROST: how many cracks and the turn of the first (they match NelvarIceSpikes' rays).
var rays := 8
var ray_turn := 0.2

var _age := 0.0
var _fading := false
var _fade := 1.0


## A mark of `style` at `point` in `parent`.
static func spawn(parent: Node, point: Vector2, mark_style: Style, mark_radius: float,
		mark_color: Color, mark_lead: float) -> NelvarHopperMark:
	var mark := NelvarHopperMark.new()
	mark.style = mark_style
	mark.radius = mark_radius
	mark.color = mark_color
	mark.lead = maxf(mark_lead, 0.05)
	mark.z_index = -1
	parent.add_child(mark)
	mark.place(point)
	return mark


## Moves it to `point` (kept on the world grid).
func place(point: Vector2) -> void:
	global_position = (point / TEXEL).round() * TEXEL


## Gone in FADE_TIME, then freed.
func fade_out() -> void:
	if not is_inside_tree():
		queue_free()
		return
	_fading = true


func _process(delta: float) -> void:
	_age += delta
	if _fading:
		_fade -= delta / FADE_TIME
		if _fade <= 0.0:
			queue_free()
			return
	if NelvarViewRect.sees(get_viewport(), global_position, radius + TEXEL):
		queue_redraw()


func _draw() -> void:
	var grow := clampf(_age / lead, 0.0, 1.0)
	var r := radius / TEXEL
	var alpha := color.a * _fade * (0.6 + 0.4 * grow)
	match style:
		Style.RING:
			_draw_ring(r, grow, alpha)
		Style.SPIRAL:
			_draw_spiral(r, grow, alpha)
		Style.FROST:
			_draw_frost(r, grow, alpha)


func _cell(x: float, y: float, tint: Color) -> void:
	draw_rect(Rect2(Vector2(floorf(x), floorf(y)) * TEXEL, Vector2.ONE * TEXEL), tint)


# Dashes round the edge (a dark one outside, the colour inside) that close up as it
# comes; a stain fills in from the middle.
func _draw_ring(r: float, grow: float, alpha: float) -> void:
	var size := ceili(r) + 1
	var fill := Color(color, alpha * 0.3 * grow)
	var line := Color(color, alpha)
	var edge := Color(color.darkened(0.7), alpha)
	var dash := 0.45 + 0.55 * grow
	for y in range(-size, size + 1):
		for x in range(-size, size + 1):
			var d := Vector2(x + 0.5, y + 0.5).length()
			if d > r:
				continue
			if d > r - 2.0:
				var a := fposmod(atan2(y + 0.5, x + 0.5) * r / 3.0 + _age * 2.0, 2.0)
				if a < dash * 2.0:
					_cell(x, y, edge if d > r - 1.0 else line)
			elif d < r * grow:
				_cell(x, y, fill)


# Three arms of dust winding in, turning; they reach the edge as it comes.
func _draw_spiral(r: float, grow: float, alpha: float) -> void:
	var size := ceili(r) + 1
	var reach := r * (0.5 + 0.5 * grow)
	var arm := Color(color, alpha)
	var faint := Color(color.darkened(0.65), alpha * 0.85)
	for y in range(-size, size + 1):
		for x in range(-size, size + 1):
			var p := Vector2(x + 0.5, y + 0.5)
			var d := p.length()
			if d > reach:
				continue
			var a := fposmod(atan2(p.y, p.x) + d / r * 4.5 - _age * 5.0, TAU / 3.0)
			if a < 0.42:
				_cell(x, y, arm)
			elif a < 0.62:
				_cell(x, y, faint)


# Cracks of frost (eight by default) run out from the middle and reach the edge as it comes.
func _draw_frost(r: float, grow: float, alpha: float) -> void:
	var line := Color(color, alpha)
	var tip := Color(color.lightened(0.5), alpha)
	var shade := Color(color.darkened(0.6), alpha * 0.8)
	var length := r * (0.3 + 0.7 * grow)
	for i in rays:
		var way := Vector2.from_angle(TAU * i / rays + ray_turn)
		var side := way.orthogonal()
		var steps := ceili(length)
		for s in steps:
			# A small zigzag, the same every frame.
			var jog := (float((i * 7 + s * 3) % 5) - 2.0) * 0.25
			var at := way * (s + 1.0) + side * jog
			# A dark pixel under each one, so the frost shows on pale ice too.
			_cell(at.x, at.y + 1.0, shade)
			_cell(at.x, at.y, line if s < steps - 1 else tip)
		# A short branch halfway.
		if grow > 0.5:
			var from := way * length * 0.55
			var branch := way.rotated(0.7 if i % 2 == 0 else -0.7)
			for s in 3:
				var at := from + branch * (s + 1.0)
				_cell(at.x, at.y, line)
