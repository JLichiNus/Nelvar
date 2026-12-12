extends Node2D
## The spit of a spider on a late map (NelvarSpider, State.SPIT): a pale ring under the
## player that follows them while the spider comes halfway down, then is fixed (lock()) as
## a ball of sticky thread flies from the spider to it (throw()); where it lands a small
## web (NelvarSpiderWeb, rootless, for `web_life` seconds) is laid. cancel() takes the ring
## away before the throw (the thread cut, a push, compression). Pixels on the world grid.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const FADE_TIME := 0.12
## The ball's arc over the straight line, world units.
const ARC := 50.0

var radius := 40.0
var web_life := 6.0
## Seconds until the ring is whole (the spider's descent and the flight).
var lead := 0.9
var color := Color(0.93, 0.95, 0.95, 0.9)
var dark := Color(0.05, 0.04, 0.03, 0.7)
var locked_color := Color(1.0, 0.62, 0.36, 0.95)

var _age := 0.0
var _locked := false
var _fade := 1.0
var _fading := false
var _from := Vector2.ZERO
var _flight := 0.0
var _flight_time := 0.0
var _thrown := false


func _ready() -> void:
	top_level = true
	z_index = -1


## Puts the ring at `point` (only before lock()).
func aim(point: Vector2) -> void:
	if not _locked:
		global_position = (point / TEXEL).round() * TEXEL


## The ring stops following: the web comes here.
func lock() -> void:
	_locked = true


func is_locked() -> bool:
	return _locked


## The ball flies from `from` (the spider's body) and lands in `time` seconds.
func throw(from: Vector2, time: float) -> void:
	lock()
	_from = from
	_flight = maxf(time, 0.01)
	_flight_time = 0.0
	_thrown = true


func is_thrown() -> bool:
	return _thrown


## Gone before the throw: nothing lands.
func cancel() -> void:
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
		queue_redraw()
		return
	if _thrown:
		_flight_time += delta
		if _flight_time >= _flight:
			_land()
			return
	queue_redraw()


func _land() -> void:
	var parent := get_parent()
	if parent != null:
		var web := NelvarSpiderWeb.new()
		web.rootless = true
		web.life = web_life
		var p := global_position
		var r := radius
		var hub := p + Vector2(0.0, -r)
		web.setup(PackedVector2Array([hub + Vector2(-r * 0.12, 0.0), p + Vector2(-r, r * 0.45),
			hub + Vector2(r * 0.12, 0.0), p + Vector2(r, r * 0.45)]), randi())
		parent.add_child(web)
		NelvarPixelBurst.spawn(parent, p, color, 8, Vector2(30.0, 80.0), 0.4, 60.0, 100.0)
	queue_free()


func _cell(at: Vector2, tint: Color) -> void:
	draw_rect(Rect2((at / TEXEL).floor() * TEXEL, Vector2.ONE * TEXEL), tint)


# The ring: dashes round the edge that close up as it comes, solid and warm once fixed;
# the ball of thread on its arc.
func _draw() -> void:
	var grow := clampf(_age / maxf(lead, 0.05), 0.0, 1.0)
	var alpha := _fade * (0.55 + 0.45 * grow)
	var r := radius / TEXEL
	var size := ceili(r) + 1
	var line := Color(locked_color if _locked else color, alpha * (locked_color.a if _locked else color.a))
	var edge := Color(dark, alpha * dark.a)
	var dash := 0.45 + 0.55 * grow
	for y in range(-size, size + 1):
		for x in range(-size, size + 1):
			var d := Vector2(x + 0.5, y + 0.5).length()
			if d > r or d <= r - 2.0:
				continue
			var a := fposmod(atan2(y + 0.5, x + 0.5) * r / 3.0 + _age * 2.0, 2.0)
			if _locked or a < dash * 2.0:
				draw_rect(Rect2(Vector2(x, y) * TEXEL, Vector2.ONE * TEXEL), edge if d > r - 1.0 else line)
	if _thrown and not _fading:
		var t := clampf(_flight_time / _flight, 0.0, 1.0)
		var at := _from.lerp(global_position, t) + Vector2(0.0, -ARC * sin(PI * t)) - global_position
		for offset: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
			_cell(at + offset * TEXEL, Color(color, _fade))
		_cell(at + Vector2(0.0, TEXEL * 2.0), Color(dark, _fade * 0.6))
