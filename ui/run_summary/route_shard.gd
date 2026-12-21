class_name NelvarRouteShard
extends Control
## One stop of the run's route on its summary (NelvarRunSummary): a pixel-art gem of the
## reality's colour, drawn in whole art pixels. A map passed through glows; the map the
## run ended on cracks (`crack` 0..1 grows the crack from the top); a won run's last stop
## glows with a ring; a reality not reached is a dark grey gem and the Void not reached a
## dark violet one.

enum Look { PASSED, ENDED, WON, UNKNOWN, AHEAD }

const ART_PIXEL := NelvarUiStyle.ART_PIXEL
## Half the gem's width in art pixels (tip to centre).
const RADIUS := 9
## Room around the gem: its dark edge and a won gem's ring.
const MARGIN := 3
const EDGE := Color(0.02, 0.03, 0.05, 0.95)
const UNKNOWN_BORDER := Color(0.3, 0.31, 0.35)
const UNKNOWN_FILL := Color(0.07, 0.08, 0.1)
## The crack, top tip to bottom tip, in art pixels from the centre.
const CRACK: Array[Vector2i] = [
	Vector2i(0, -9), Vector2i(-1, -6), Vector2i(1, -3), Vector2i(-1, 0),
	Vector2i(2, 2), Vector2i(0, 5), Vector2i(1, 9)]
## The crack's branch, from a point of it.
const BRANCH: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(-4, 1), Vector2i(-5, 3)]

var look := Look.PASSED
var color := Color.WHITE
## How far the crack has grown, 0..1 (ENDED only).
var crack := 0.0:
	set(value):
		crack = value
		queue_redraw()
## Art pixels the gem is drawn above its place: it drops in as it appears.
var drop := 0.0:
	set(value):
		drop = value
		queue_redraw()


func _init() -> void:
	var side := (RADIUS + MARGIN) * 2 + 1
	custom_minimum_size = Vector2.ONE * side * ART_PIXEL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(shard_look: Look, shard_color: Color) -> void:
	look = shard_look
	color = shard_color
	queue_redraw()


func _draw() -> void:
	var r := RADIUS
	if look == Look.WON:
		_ring(r + 2, Color(color, 0.45))
	_ring(r + 1, EDGE)
	var border := _border()
	var fill := _fill()
	var facet := _facet()
	for y in range(-r, r + 1):
		var half := r - absi(y)
		for x in range(-half, half + 1):
			var d := absi(x) + absi(y)
			var pixel := fill
			if d == r:
				pixel = border
			elif x + y < -(r >> 1) and d < r - 1:
				# The upper left face catches the light.
				pixel = facet
			elif d <= 2 and look != Look.UNKNOWN and look != Look.AHEAD:
				pixel = _core()
			_pixel(x, y, pixel)
	if look == Look.ENDED and crack > 0.0:
		_draw_crack()


func _border() -> Color:
	match look:
		Look.UNKNOWN:
			return UNKNOWN_BORDER
		Look.AHEAD:
			return color.darkened(0.6)
		Look.ENDED:
			return color.darkened(0.15)
	return color


func _fill() -> Color:
	match look:
		Look.UNKNOWN:
			return UNKNOWN_FILL
		Look.AHEAD:
			return color.darkened(0.88)
		Look.ENDED:
			return color.darkened(0.82)
	return color.darkened(0.7)


func _facet() -> Color:
	match look:
		Look.UNKNOWN:
			return UNKNOWN_FILL.lightened(0.06)
		Look.AHEAD:
			return color.darkened(0.82)
		Look.ENDED:
			return color.darkened(0.7)
	return color.darkened(0.45)


func _core() -> Color:
	return color.darkened(0.45) if look == Look.ENDED else color.lightened(0.25)


func _ring(distance: int, ring_color: Color) -> void:
	for y in range(-distance, distance + 1):
		var x := distance - absi(y)
		_pixel(x, y, ring_color)
		if x != 0:
			_pixel(-x, y, ring_color)


## The crack runs down from the top tip as `crack` grows; the branch shows past its middle.
func _draw_crack() -> void:
	var pixels := _line_pixels(CRACK)
	var shown := ceili(pixels.size() * crack)
	for i in shown:
		var p: Vector2i = pixels[i]
		_pixel(p.x, p.y, EDGE)
		# A lit rim on the crack's right: the gem's light catches its broken edge.
		if absi(p.x + 1) + absi(p.y) < RADIUS:
			_pixel(p.x + 1, p.y, color.lightened(0.3))
	if crack > 0.5:
		var branch := _line_pixels(BRANCH)
		var branch_shown := ceili(branch.size() * (crack - 0.5) * 2.0)
		for i in branch_shown:
			var p: Vector2i = branch[i]
			_pixel(p.x, p.y, EDGE)


## Every art pixel along the polyline `points`, in order.
static func _line_pixels(points: Array[Vector2i]) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for i in points.size() - 1:
		var from := points[i]
		var to := points[i + 1]
		var steps := maxi(absi(to.x - from.x), absi(to.y - from.y))
		for s in steps:
			var t := float(s) / steps
			var p := Vector2i(roundi(lerpf(from.x, to.x, t)), roundi(lerpf(from.y, to.y, t)))
			if result.is_empty() or result[-1] != p:
				result.append(p)
	result.append(points[-1])
	return result


func _pixel(x: int, y: int, pixel_color: Color) -> void:
	var centre := float(RADIUS + MARGIN)
	var at := Vector2(centre + x, centre + y - roundf(drop)) * ART_PIXEL
	draw_rect(Rect2(at, Vector2.ONE * ART_PIXEL), pixel_color)


## The gem's centre, in the coordinates of `canvas` (a Control the path is drawn on).
func centre_in(canvas: Control) -> Vector2:
	var centre := (Vector2.ONE * (RADIUS + MARGIN) + Vector2(0.5, 0.5)) * ART_PIXEL
	return canvas.get_global_transform().affine_inverse() * (get_global_transform() * centre)


## The route's path behind the gems: dashes of art pixels from one gem's tip to the next
## one's, each segment drawn as far as its progress (0..1) from the left.
class Path:
	extends Control

	const DASH := 2
	const GAP := 1

	## [{from, to: NelvarRouteShard, color: Color, progress: float}]
	var segments: Array[Dictionary] = []

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func add(from: NelvarRouteShard, to: NelvarRouteShard, color: Color) -> void:
		segments.append({from = from, to = to, color = color, progress = 0.0})

	## `value` first: a tween's method binds the index after it.
	func set_progress(value: float, index: int) -> void:
		segments[index].progress = value
		queue_redraw()

	func _draw() -> void:
		var pixel := NelvarRouteShard.ART_PIXEL
		var reach := (NelvarRouteShard.RADIUS + 2) * pixel
		for segment in segments:
			var from: NelvarRouteShard = segment.from
			var to: NelvarRouteShard = segment.to
			var start := from.centre_in(self)
			var end := to.centre_in(self)
			var y := floorf(start.y / pixel) * pixel
			var left := floorf((start.x + reach) / pixel)
			var right := floorf((end.x - reach) / pixel)
			var count := int(right - left)
			var shown := floori(count * float(segment.progress))
			for i in shown:
				if i % (DASH + GAP) < DASH:
					draw_rect(Rect2(Vector2((left + i) * pixel, y), Vector2.ONE * pixel), segment.color)
