class_name NelvarVoidThreads
extends Node2D
## Faint threads of light across the gaps of the route, as if someone had walked
## here before: a trail of pixel motes from the edge of one piece to the next, with
## a pulse running along it towards the monolith. Their look tells what a crossing
## takes: violet dots for a step, longer blue dashes for a run-up. The widest gaps have a
## stream instead (NelvarVoidStream): three rows of white dots running across, brighter and
## faster while it carries the Wanderer. A drifting piece gets a thread at both ends of its way.

## Per NelvarVoidData.Gap: STEP, LEAP (a FLIGHT gap has a stream).
const SPACING: Array[float] = [10.0, 14.0]
const DASH: Array[int] = [1, 2]
const COLORS: Array[Color] = [Color(0.8, 0.58, 1.0), Color(0.55, 0.8, 1.0)]
## A stream's dots: how far apart, how far its outer rows are from the middle one and how
## bright they are, how fast the dots run, calm and carrying, and how fast it wakes (a second).
const STREAM_SPACING := 20.0
const STREAM_ROW := 16.0
const STREAM_SIDE := 0.5
const STREAM_CALM := 36.0
const STREAM_CARRYING := 260.0
const STREAM_WAKE := 5.0
## The thread reaches this far onto each piece.
const OVERLAP := 10.0

class Trail:
	var from: Vector2
	var to: Vector2
	var gap: NelvarVoidData.Gap
	## Over a FLIGHT gap: what it draws, how awake it is (0 calm, 1 carrying), how far its
	## dots have run.
	var stream: NelvarVoidStream
	var awake := 0.0
	var run := 0.0
	## Around it with its halos (local).
	var bounds: Rect2

var _threads: Array[Trail] = []
var _time := 0.0
## What is on screen (local); whether a thread was drawn last frame.
var _view := Rect2()
var _drawing := false


func setup(data: NelvarVoidData, streams: Array[NelvarVoidStream]) -> void:
	z_index = 2
	var glow := CanvasItemMaterial.new()
	glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = glow
	var next_stream := 0
	for i in data.route.size():
		var here := data.debris[data.route[i]]
		var far := here.period * 0.5 if here.motion == NelvarVoidData.Motion.FERRY else 0.0
		var from := here.position + here.offset_at(far)
		var there := data.monolith
		if i + 1 < data.route.size():
			there = data.debris[data.route[i + 1]]
		var points := NelvarVoidData.crossing_points(from, here.world_polygon(far), there.position,
			there.world_polygon(0.0))
		var thread := Trail.new()
		var direction := points[0].direction_to(points[1])
		thread.from = points[0] - direction * OVERLAP
		thread.to = points[1] + direction * OVERLAP
		thread.gap = here.gap
		if here.gap == NelvarVoidData.Gap.FLIGHT:
			thread.stream = streams[next_stream]
			next_stream += 1
		_threads.append(thread)
		thread.bounds = Rect2(thread.from, Vector2.ZERO).expand(thread.to).grow(12.0 + STREAM_ROW)


func _process(delta: float) -> void:
	_time += delta
	# Redrawn only while some thread is on screen (and once more as the last one leaves).
	_view = get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	var busy := false
	for thread in _threads:
		busy = busy or _view.intersects(thread.bounds)
		if thread.stream != null:
			var carrying := thread.stream.carrying
			thread.awake = move_toward(thread.awake, absf(carrying), STREAM_WAKE * delta)
			thread.run += (STREAM_CARRYING * carrying if carrying != 0.0 else STREAM_CALM) * delta
	if busy or _drawing:
		_drawing = busy
		queue_redraw()


func _draw() -> void:
	for thread in _threads:
		if not _view.intersects(thread.bounds):
			continue
		if thread.stream != null:
			_draw_stream(thread)
			continue
		var length := thread.from.distance_to(thread.to)
		var direction := thread.from.direction_to(thread.to)
		var spacing: float = SPACING[thread.gap]
		var color: Color = COLORS[thread.gap]
		var count := int(length / spacing)
		for i in count + 1:
			var along := float(i) * spacing
			# A pulse travels along the thread, towards the monolith.
			var pulse := pow(0.5 + 0.5 * sin(_time * 2.6 - along * 0.06), 6.0)
			var core := 0.45 + 0.55 * pulse
			var point := (thread.from + direction * along).snapped(Vector2(4.0, 4.0))
			for dash in DASH[thread.gap]:
				var spot: Vector2 = (point + direction * 4.0 * dash).snapped(Vector2(4.0, 4.0))
				_draw_mote(spot, color, core)


## Three rows of white dots, the outer ones between the middle one's, fading in at both ends.
func _draw_stream(thread: Trail) -> void:
	var length := thread.from.distance_to(thread.to)
	var direction := thread.from.direction_to(thread.to)
	var side := direction.orthogonal()
	for row: float in [-1.0, 0.0, 1.0]:
		var along := fposmod(thread.run + absf(row) * STREAM_SPACING * 0.5, STREAM_SPACING)
		while along < length:
			var pulse := pow(0.5 + 0.5 * sin(_time * 2.6 - along * 0.03), 4.0)
			var core := lerpf(0.6 + 0.4 * pulse, 1.0, thread.awake)
			if row != 0.0:
				core *= lerpf(STREAM_SIDE, 1.0, thread.awake)
			core *= clampf(minf(along, length - along) / STREAM_SPACING, 0.0, 1.0)
			var spot := (thread.from + direction * along + side * row * STREAM_ROW).snapped(Vector2(4.0, 4.0))
			_draw_mote(spot, Color.WHITE, core)
			along += STREAM_SPACING


## A soft square halo, then the bright mote itself.
func _draw_mote(spot: Vector2, color: Color, strength: float) -> void:
	color.a = strength * 0.16
	draw_rect(Rect2(spot - Vector2(6.0, 6.0), Vector2(12.0, 12.0)), color)
	color.a = strength
	draw_rect(Rect2(spot - Vector2(2.0, 2.0), Vector2(4.0, 4.0)), color)
