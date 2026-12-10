class_name NelvarCaveLair
extends Node2D
## The Frozen Beast's lair in the ice cave (NelvarCaveData.BeastLair): old cracks running
## out over the floor from its face, frost along their edges — with its heartbeat, how the
## player finds it; cracks running along the face each time it stirs (stir(), they heal
## over HEAL seconds); once it has burst out (breach()), a dark breach in the face with
## ragged rims and chunks of ice on the floor before it. Drawn on the floor's grid of art
## pixels, under everything standing; the breach only drawn, the walls stay as they are.

const STEP := NelvarIceData.PIXEL
const CRACK := Color(0.1, 0.16, 0.27)
const CRACK_LIGHT := Color(0.24, 0.34, 0.5)
const FROST := Color(0.8, 0.92, 1.0, 0.75)
const HOLE := Color(0.04, 0.06, 0.12)
const HOLE_RIM := Color(0.36, 0.5, 0.68)
const CHUNK := Color(0.66, 0.84, 0.96)
const CHUNK_DARK := Color(0.36, 0.52, 0.7)
const HEAL := 6.0

var lair: NelvarCaveData.BeastLair
var data: NelvarCaveData
## Floor cracks: [cell, colour], in the order drawn.
var _floor: Array[Array] = []
## Face cracks of the stirs: {cells, left}.
var _stirs: Array[Dictionary] = []
var _breach: Array[Array] = []
var _rng := RandomNumberGenerator.new()


func setup(the_lair: NelvarCaveData.BeastLair, the_data: NelvarCaveData) -> void:
	lair = the_lair
	data = the_data
	z_index = -1
	_rng.seed = lair.appearance_seed
	_floor.clear()
	var side := lair.face.orthogonal()
	var frost: Array[Vector2] = []
	var dark: Array[Vector2] = []
	for i in _rng.randi_range(6, 9):
		var at := lair.edge + side * _rng.randf_range(-90.0, 90.0) + lair.face * STEP
		var way := lair.face.rotated(_rng.randf_range(-1.1, 1.1))
		var length := _rng.randf_range(150.0, 320.0)
		var gone := 0.0
		while gone < length:
			if data.wall_depth(at) < -2.0:
				dark.append(_snap(at))
				# Frost on both sides, thinning out along it.
				if _rng.randf() < 0.7 * (1.0 - gone / length):
					frost.append(_snap(at + way.orthogonal() * STEP * (1.0 if _rng.randf() < 0.5 else -1.0)))
				# A short branch now and then.
				if _rng.randf() < 0.06:
					var branch := at
					var turn := way.rotated(_rng.randf_range(0.6, 1.2) * (1.0 if _rng.randf() < 0.5 else -1.0))
					for k in _rng.randi_range(3, 7):
						branch += turn * STEP
						if data.wall_depth(branch) < -2.0:
							dark.append(_snap(branch))
			way = way.rotated(_rng.randf_range(-0.35, 0.35))
			at += way * STEP
			gone += STEP
	for cell in frost:
		_floor.append([cell, FROST])
	for i in dark.size():
		_floor.append([dark[i], CRACK if i % 5 != 0 else CRACK_LIGHT])
	queue_redraw()


## It stirs in its wall: a crack runs along the face and heals over HEAL seconds.
func stir() -> void:
	var side := lair.face.orthogonal() * (1.0 if _rng.randf() < 0.5 else -1.0)
	var at := lair.edge - lair.face * STEP * 2.0 + side * _rng.randf_range(-70.0, 0.0)
	var cells := PackedVector2Array()
	var way := side
	for i in _rng.randi_range(18, 30):
		cells.append(_snap(at))
		if _rng.randf() < 0.3:
			cells.append(_snap(at - lair.face * STEP))
		way = (side + lair.face * _rng.randf_range(-0.6, 0.4)).normalized()
		at += way * STEP
	_stirs.append({cells = cells, left = HEAL})
	set_process(true)
	queue_redraw()


## It has burst out: the breach in the face, the chunks thrown on the floor.
func breach() -> void:
	_breach.clear()
	_stirs.clear()
	var side := lair.face.orthogonal()
	var center := lair.edge - lair.face * 26.0
	for pass_index in 2:
		var grow := float(STEP) if pass_index == 0 else 0.0
		var color: Color = HOLE_RIM if pass_index == 0 else HOLE
		var reach := Vector2(64.0, 40.0) + Vector2.ONE * grow
		var from := _snap(center - Vector2.ONE * (reach.x + STEP))
		var to := _snap(center + Vector2.ONE * (reach.x + STEP))
		var y := from.y
		while y <= to.y:
			var x := from.x
			while x <= to.x:
				var rel := Vector2(x, y) + Vector2.ONE * STEP * 0.5 - center
				var d := Vector2(rel.dot(side) / reach.x, rel.dot(lair.face) / reach.y).length_squared()
				if d <= 1.0 and (d < 0.75 or _rng.randf() < 0.55):
					_breach.append([Vector2(x, y), color])
				x += STEP
			y += STEP
	for i in _rng.randi_range(10, 16):
		var at := lair.rest + lair.face * _rng.randf_range(-40.0, 120.0) + side * _rng.randf_range(-130.0, 130.0)
		if data.wall_depth(at) > -4.0:
			continue
		var size := _rng.randi_range(1, 3)
		for dy in size:
			for dx in size:
				_breach.append([_snap(at) + Vector2(dx, dy) * STEP, CHUNK if dy < size - 1 or size == 1 else CHUNK_DARK])
	queue_redraw()


func _process(delta: float) -> void:
	for stir_entry in _stirs:
		stir_entry.left -= delta
	_stirs = _stirs.filter(func(entry: Dictionary) -> bool: return entry.left > 0.0)
	if _stirs.is_empty():
		set_process(false)
	queue_redraw()


func _snap(point: Vector2) -> Vector2:
	return (point / STEP).floor() * STEP


func _draw() -> void:
	for cell in _floor:
		draw_rect(Rect2(cell[0], Vector2(STEP, STEP)), cell[1])
	for stir_entry: Dictionary in _stirs:
		var alpha := clampf(stir_entry.left / (HEAL * 0.5), 0.0, 1.0)
		var shown := int(ceil((stir_entry.cells as PackedVector2Array).size() * minf((HEAL - stir_entry.left) / 0.4, 1.0)))
		var cells: PackedVector2Array = stir_entry.cells
		for i in shown:
			draw_rect(Rect2(cells[i], Vector2(STEP, STEP)), Color(CRACK, alpha))
	for cell in _breach:
		draw_rect(Rect2(cell[0], Vector2(STEP, STEP)), cell[1])
