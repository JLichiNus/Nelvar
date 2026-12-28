class_name NelvarVersionMarkLook
extends Node2D
## A Version Mark's light (NelvarVersionMark.look): a thin column of the version's colour
## standing up from the circle, the version's sign hanging in it, motes of its element about
## it — seen from afar by its colour, its sign outlined dark so it reads on a bright clearing
## as on dark floor. The map puts it among its actors
## at the mark (its origin the circle's middle, so it sorts there); it draws upward.
##
## Dim (the mark cannot start now): faint and grey. Active (the trial): brighter and wider.
## Spent: the column gone, the sign lying faint on the ground.

const STEP := NelvarPixelArt.PIXEL
## The column, in art pixels.
const HEIGHT := 34
const SIGN_AT := 24
## The versions' signs, 7×7 (Air, Earth, Fire, Ice): x lit, . nothing.
const SIGNS := [
	[  # Air: a swirl
		"..xxx..",
		".x...x.",
		"x..xx.x",
		"x.x.x.x",
		"x.x...x",
		".x...x.",
		"..xxx..",
	],
	[  # Earth: a fir, two sharp tiers on a trunk
		"...x...",
		"..xxx..",
		".xxxxx.",
		"..xxx..",
		".xxxxx.",
		"xxxxxxx",
		"...x...",
	],
	[  # Fire: a flame
		"...x...",
		"..xx...",
		"..xxx..",
		".xx.xx.",
		".x...x.",
		"xx.x.xx",
		".xxxxx.",
	],
	[  # Ice: a crystal
		"...x...",
		".x.x.x.",
		"..xxx..",
		"xxx.xxx",
		"..xxx..",
		".x.x.x.",
		"...x...",
	],
]
const DIM := Color(0.55, 0.56, 0.6)
const MOTES := 9

var version := 0
var _dim := false
var _active := false
var _spent := false
var _time := 0.0
var _seed := 0.0


func setup(mark_version: int, appearance_seed: int) -> void:
	version = clampi(mark_version, 0, SIGNS.size() - 1)
	_seed = float(appearance_seed % 1000)


func set_dim(dim: bool) -> void:
	_dim = dim
	queue_redraw()


func set_active(on: bool) -> void:
	_active = on
	queue_redraw()


func set_spent() -> void:
	_spent = true
	_active = false
	queue_redraw()


func _process(delta: float) -> void:
	if _spent:
		return
	_time += delta
	# Texel by texel, dear to draw: only where it may be seen.
	if NelvarViewRect.sees(get_viewport(), global_position, (HEIGHT + 8) * STEP):
		queue_redraw()


func _draw() -> void:
	var tint := NelvarMutation.version_color(version)
	if _spent:
		_draw_sign(Vector2(0.0, -2.0 * STEP), Color(DIM, 0.35))
		return
	if _dim:
		tint = DIM
	var power := 0.45 if _dim else (1.0 if _active else 0.85)
	var cell := Vector2.ONE * STEP
	var half := 3 if _active else 2
	# The column: brightest at its foot and middle, thinning to nothing at the top, a slow
	# ripple running up it.
	for y in HEIGHT:
		var up := float(y) / HEIGHT
		var ripple := 0.75 + 0.25 * sin(_time * 3.0 - y * 0.45 + _seed)
		var fade := (1.0 - up) * (0.55 + 0.45 * sin(up * PI)) * ripple
		for x in range(-half, half + 1):
			var edge := 1.0 - absf(x) / (half + 1.0)
			# A pale core down the middle, the version's colour at the sides.
			var shade := tint.lerp(Color.WHITE, 0.55) if x == 0 else tint
			draw_rect(Rect2(Vector2(x * STEP - STEP * 0.5, -(y + 1) * STEP), cell),
				Color(shade, 0.9 * power * fade * edge))
	var bob := roundf(sin(_time * 1.6 + _seed) * 1.0) * STEP
	_draw_sign(Vector2(0.0, -SIGN_AT * STEP + bob), Color(tint.lerp(Color.WHITE, 0.25), 0.95 * power), true)
	for i in MOTES:
		_draw_mote(i, tint, power)


func _draw_sign(center: Vector2, color: Color, outlined := false) -> void:
	var rows: Array = SIGNS[version]
	if outlined:
		var dark := Color(0.06, 0.07, 0.1, color.a * 0.8)
		for y in rows.size():
			var row: String = rows[y]
			for x in row.length():
				if row[x] == "x":
					for offset: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
						var at := center + (Vector2(x - 3, y - 3) + offset) * STEP - Vector2.ONE * STEP * 0.5
						draw_rect(Rect2(at, Vector2.ONE * STEP), dark)
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] == "x":
				var at := center + Vector2(x - 3, y - 3) * STEP - Vector2.ONE * STEP * 0.5
				draw_rect(Rect2(at, Vector2.ONE * STEP), color)


## One mote of the element about the column, moved from the time alone (no particles):
## air circles round it, earth rises slowly in heavy bits, fire flickers up fast, ice falls.
func _draw_mote(i: int, tint: Color, power: float) -> void:
	var phase := fposmod(_time * _mote_speed() + i * 0.618 + _seed * 0.01, 1.0)
	var spread := (3.0 if _active else 2.0) * STEP
	var side := sin(i * 2.4 + _seed) * spread
	var at := Vector2.ZERO
	match version:
		NelvarMutation.Version.AIR:
			var angle := phase * TAU + i
			at = Vector2(cos(angle) * spread * 2.0, -(6.0 + 20.0 * fposmod(i * 0.37, 1.0)) * STEP + sin(angle) * STEP * 2.0)
		NelvarMutation.Version.ICE:
			at = Vector2(side + sin(phase * TAU * 2.0 + i) * STEP, -(1.0 - phase) * HEIGHT * STEP)
		_:
			at = Vector2(side, -phase * HEIGHT * STEP)
	var fade := sin(phase * PI)
	var size := STEP * (2.0 if version == NelvarMutation.Version.EARTH else 1.0)
	at = (at / STEP).round() * STEP
	draw_rect(Rect2(at - Vector2.ONE * size * 0.5, Vector2.ONE * size), Color(tint.lerp(Color.WHITE, 0.3), 0.85 * power * fade))


func _mote_speed() -> float:
	match version:
		NelvarMutation.Version.FIRE:
			return 0.7
		NelvarMutation.Version.EARTH:
			return 0.18
		NelvarMutation.Version.ICE:
			return 0.25
	return 0.3
