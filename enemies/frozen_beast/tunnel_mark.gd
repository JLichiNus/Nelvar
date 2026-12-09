class_name NelvarTunnelMark
extends NelvarRhinoMark
## The Frozen Beast under the floor (NelvarFrozenBeast): a bump of cracks running over the
## floor where it digs (the cracks shift as it goes, crumbs of snow or ice jump), and once it
## stops, the ring it will burst out of: growing, then locked, with the rays its shards of ice
## will fly along. Nothing shows over the ice of a wall (`ground` answers wall_depth).

var mound_radius := 40.0
var ring_radius := 100.0
var rays := 10
var ray_length := 140.0
## The map's ground (wall_depth hides the bump in the walls), or null.
var ground: Object
var crumb_color := Color(0.92, 0.96, 1.0)
var crack_color := Color(0.16, 0.24, 0.36, 0.85)

var _at := Vector2.ZERO
var _mound := false
## The ring: 0 none, else its share grown (0..1); locked once grown; with rays or not.
var _ring := 0.0
var _ring_rays := true
var _age := 0.0


## The bump at `at`.
func mound(at: Vector2) -> void:
	_shown = true
	_mound = true
	_ring = 0.0
	_at = at
	set_process(true)
	queue_redraw()


## The ring round `at`, grown to `grown` (0..1), locked once grown; `with_rays`: the shards'.
func ring(at: Vector2, grown: float, with_rays: bool) -> void:
	_shown = true
	_mound = true
	_at = at
	_ring = maxf(grown, 0.01)
	_locked = grown >= 1.0
	_progress = grown
	_ring_rays = with_rays
	set_process(true)
	queue_redraw()


func clear() -> void:
	_mound = false
	_ring = 0.0
	super()


func _process(delta: float) -> void:
	_age += delta
	if _striking > 0.0:
		_striking -= delta
		if _striking <= 0.0:
			clear()
			return
	queue_redraw()


func _in_wall(point: Vector2) -> bool:
	return ground != null and ground.has_method(&"wall_depth") and float(ground.call(&"wall_depth", point)) > 0.0


func _draw() -> void:
	if not _shown:
		return
	if _mound and not _in_wall(_at):
		_draw_mound()
	if _ring > 0.0:
		var tint := _tint()
		var cells: Array[Vector2] = []
		var r := ring_radius * _ring
		var count := maxi(16, ceili(TAU * r / TEXEL))
		var solid := _locked or _striking > 0.0
		for i in count:
			if solid or fmod(TAU * r * i / count, DASH_PERIOD) < DASH_ON:
				cells.append(_at + Vector2.from_angle(TAU * i / count) * r)
		if _ring_rays:
			for i in rays:
				var way := Vector2.from_angle(TAU * i / rays + 0.2)
				var d := r
				while d <= r + ray_length * _ring:
					if solid or fmod(d, DASH_PERIOD * 1.6) < DASH_ON:
						cells.append(_at + way * d)
					d += TEXEL
		var fill := PackedVector2Array()
		for i in 32:
			fill.append(_at + Vector2.from_angle(TAU * i / 32.0) * r)
		draw_colored_polygon(fill, Color(tint, FILL_ALPHA * lerpf(0.5, 1.0, _progress)))
		_draw_cells(cells, tint)


## Cracks out from the middle, shifting with time; crumbs on top.
func _draw_mound() -> void:
	var beat := int(_age * 8.0)
	var r := mound_radius
	for i in 7:
		var way := Vector2.from_angle(TAU * i / 7.0 + float((beat + i * 3) % 5) * 0.12)
		var length := r * (0.6 + 0.4 * float((beat * 7 + i * 5) % 4) / 3.0)
		var d := 6.0
		while d < length:
			var jog := way.orthogonal() * (float((i * 13 + int(d)) % 3) - 1.0) * 2.0
			var at := ((_at + way * d + jog) / TEXEL).floor() * TEXEL
			draw_rect(Rect2(at, Vector2.ONE * TEXEL), crack_color)
			d += TEXEL
	for i in 6:
		var a := TAU * i / 6.0 + _age * 3.0 + float(i)
		var hop := absf(sin(_age * 9.0 + i)) * 10.0
		var at := ((_at + Vector2(cos(a), sin(a) * 0.6) * r * 0.5 - Vector2(0.0, hop)) / TEXEL).floor() * TEXEL
		draw_rect(Rect2(at + Vector2(0, TEXEL), Vector2.ONE * TEXEL), Color(dark, 0.5))
		draw_rect(Rect2(at, Vector2.ONE * TEXEL), crumb_color)
