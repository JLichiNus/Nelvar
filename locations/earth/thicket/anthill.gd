class_name NelvarAnthill
extends Node2D
## The ants' nest in the giant forest (NelvarNest.look): a heaped cone of dark earth,
## needles and bits of twig and leaf, about three ants high, its sides pocked with black
## holes. Now and then a rust-red head comes up in a hole, feelers twitching, and goes down
## again. Its origin is the hill's middle on the floor; it is drawn up from it. Wounded
## (set_wound()), the hill caves in and opens up; broken (set_broken()), it is a low ring of
## spilled earth round a scooped-out pit.

const STEP := NelvarEarthData.PIXEL
## The hill's half width, its height and how far its foot comes toward the viewer (art px).
const HALF := 27
const HEIGHT := 30
const FOOT := 8
## Earth from shade to light.
const SOIL := [Color(0.17, 0.11, 0.07), Color(0.26, 0.17, 0.1), Color(0.36, 0.24, 0.14), Color(0.47, 0.33, 0.19),
	Color(0.58, 0.42, 0.25)]
const NEEDLE := Color(0.7, 0.55, 0.3)
const TWIG := Color(0.42, 0.27, 0.13)
const LEAF := Color(0.5, 0.42, 0.16)
const HOLE := Color(0.04, 0.02, 0.02)
const OUTLINE := Color(0.1, 0.07, 0.04)
## A head in a hole: the ant's own colours (NelvarAnt).
const HEAD := Color("b8451d")
const HEAD_LIGHT := Color("ea8040")
const HEAD_DARK := Color("1c0b07")

var _seed := 0
var _lost := 0.0
var _broken := false
## [cell position, colour].
var _cells: Array[Array] = []
## The holes' middles (art px), for the heads.
var _holes: Array[Vector2i] = []
var _heads: Node2D
var _time := 0.0
var _head_left := 0.0


## What it covers on screen, from its origin (world units): the nest is hit there.
static func drawn() -> Rect2:
	return Rect2(-HALF * STEP, -HEIGHT * STEP, (HALF * 2 + 1) * STEP, (HEIGHT + FOOT + 1) * STEP)


func setup(appearance_seed: int) -> void:
	_seed = appearance_seed
	_build()


func _ready() -> void:
	_heads = Node2D.new()
	_heads.draw.connect(_draw_heads)
	add_child(_heads)


func set_wound(lost: float) -> void:
	# Redrawn only as it caves in by steps, not at every hit.
	var stepped := floorf(lost * 6.0) / 6.0
	if stepped != _lost:
		_lost = stepped
		_build()


func set_broken() -> void:
	_broken = true
	_lost = 1.0
	_build()


## The height of the hill's top above the floor `across` its width (-1..1), art px.
func _top(across: float, height: float) -> float:
	var side := pow(absf(across), 1.5)
	return height * pow(maxf(1.0 - side, 0.0), 0.85)


func _build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	_cells.clear()
	_holes.clear()
	var height := HEIGHT * (0.18 if _broken else 1.0 - 0.4 * _lost)
	var tops := {}
	for x in range(-HALF, HALF + 1):
		var across := float(x) / (HALF + 0.5)
		var curve := sqrt(maxf(1.0 - across * across, 0.0))
		var top := -roundi(_top(across, height) + rng.randf_range(-0.7, 0.7))
		var foot := roundi(FOOT * curve)
		tops[x] = top
		for y in range(top, foot + 1):
			# Light from the upper left: by the slope's side and how high up.
			var up := float(-y) / maxf(height, 1.0)
			var light := clampi(roundi(2.0 - across * 1.6 + up * 1.2 - float(y) / FOOT * 0.6 + rng.randf_range(-0.6, 0.6)), 0, 4)
			var color: Color = SOIL[light]
			if y == top or absi(x) == HALF or y == foot:
				color = OUTLINE
			elif _broken and absi(x) < HALF * 0.55 and y < foot - 2:
				# The pit where the middle was.
				color = HOLE.lerp(SOIL[0], rng.randf() * 0.6)
			elif not _broken and _lost > 0.0 and rng.randf() < _lost * 0.08:
				color = HOLE
			if _broken:
				color = color.darkened(0.15)
			_cells.append([Vector2(x, y), color])
	if not _broken:
		_litter(rng, tops, height)
		for i in 5 + int(_lost * 4.0):
			var x := rng.randi_range(-HALF + 6, HALF - 6)
			var top: int = tops[x]
			var y := rng.randi_range(top + 3, maxi(top + 3, mini(top + int(height * 0.75), FOOT - 3)))
			if _holes.any(func(other: Vector2i) -> bool: return absi(other.x - x) < 5 and absi(other.y - y) < 4):
				continue
			_holes.append(Vector2i(x, y))
			for dx in range(-1, 2):
				_cells.append([Vector2(x + dx, y), HOLE])
				_cells.append([Vector2(x + dx, y - 1), HOLE if dx == 0 else OUTLINE])
			# A lip of dug earth below it.
			_cells.append([Vector2(x - 1, y + 1), SOIL[4]])
			_cells.append([Vector2(x + 1, y + 1), SOIL[3]])
	# Loose earth round the foot (more of it spilled when broken).
	for i in (24 if not _broken else 60):
		var angle := rng.randf() * TAU
		var spread := rng.randf_range(1.0, 1.25 if not _broken else 1.6)
		var at := Vector2(cos(angle) * (HALF + 1) * spread, sin(angle) * (FOOT + 2) * spread).round()
		_cells.append([at, SOIL[rng.randi_range(0, 3)]])
	queue_redraw()


## Needles, twigs and bits of leaf heaped on the hill.
func _litter(rng: RandomNumberGenerator, tops: Dictionary, height: float) -> void:
	for i in 70:
		var x := rng.randi_range(-HALF + 2, HALF - 2)
		var top: int = tops[x]
		var y := rng.randi_range(top + 1, maxi(top + 1, FOOT - 2))
		var shade := clampf(0.35 + float(x) / HALF * 0.25, 0.0, 0.6)
		var roll := rng.randf()
		if roll < 0.6:
			# A needle: two cells, slanting.
			var lean := 1 if rng.randf() < 0.5 else -1
			_cells.append([Vector2(x, y), NEEDLE.darkened(shade)])
			_cells.append([Vector2(x + lean, y - 1), NEEDLE.darkened(shade + 0.1)])
		elif roll < 0.8:
			var length := rng.randi_range(3, 5)
			for k in length:
				_cells.append([Vector2(x + k, y - k / 2), TWIG.darkened(shade * 0.5)])
		else:
			_cells.append([Vector2(x, y), LEAF.darkened(shade)])
			_cells.append([Vector2(x + 1, y), LEAF.darkened(shade + 0.1)])
	# A twig stuck in the top.
	var peak := -roundi(height)
	for k in 5:
		_cells.append([Vector2(1 + k / 2, peak - k), TWIG])


func _process(delta: float) -> void:
	_time += delta
	if _heads == null or _broken or _holes.is_empty():
		return
	_head_left -= delta
	if _head_left <= 0.0:
		_head_left = 0.15
		_heads.queue_redraw()


func _draw() -> void:
	for cell in _cells:
		draw_rect(Rect2((cell[0] as Vector2) * STEP - Vector2(STEP * 0.5, 0.0), Vector2(STEP, STEP)), cell[1])


## A head up in some of the holes at a time, each for a while, its feelers twitching.
func _draw_heads() -> void:
	if _broken:
		return
	for i in _holes.size():
		var wave := sin(_time * 0.55 + i * 2.3)
		if wave < 0.55:
			continue
		var hole := _holes[i]
		var rise := 1 if wave < 0.75 else 2
		var twitch := 1 if int(_time * 5.0 + i) % 2 == 0 else 0
		var top := hole.y - rise
		for dx in range(-1, 2):
			_cell_head(Vector2(hole.x + dx, top), HEAD if dx >= 0 else HEAD_LIGHT)
		_cell_head(Vector2(hole.x, top - 1), HEAD_LIGHT)
		_cell_head(Vector2(hole.x - 1, top - 1), HEAD_DARK)
		# Feelers: two elbowed lines up and out.
		_cell_head(Vector2(hole.x - 2, top - 2 - twitch), HEAD_DARK)
		_cell_head(Vector2(hole.x - 3, top - 3), HEAD_DARK)
		_cell_head(Vector2(hole.x + 2, top - 2), HEAD_DARK)
		_cell_head(Vector2(hole.x + 3, top - 3 + twitch), HEAD_DARK)


func _cell_head(at: Vector2, color: Color) -> void:
	_heads.draw_rect(Rect2(at * STEP - Vector2(STEP * 0.5, 0.0), Vector2(STEP, STEP)), color)
