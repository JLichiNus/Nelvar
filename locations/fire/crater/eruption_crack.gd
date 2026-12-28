class_name NelvarEruptionCrack
extends Sprite2D
## A crack in the volcano's rock with lava shining through it (NelvarCraterExpulsion): a few
## winding arms from one point, branching, that open from the middle out (`reach`). Only a
## sign: it hurts nobody. It stops where the rock does, and on a floe it floats with it.
##
## Its map is painted once, a texel per art pixel (eruption_crack.gdshader reads it): a few
## hundred pixels, a millisecond or two, so not many of them in one frame.

const SHADER := preload("res://locations/fire/crater/eruption_crack.gdshader")
const STEP := NelvarFireData.PIXEL
## What a pixel is (G of the map).
const CORE := 255
const RIM := 153
const HALO := 77
## A step's turn at most, radians, and the chance to branch.
const TURN := 0.42
const BRANCH := 0.07
## The ground is seen at a slant: lengths up and down the screen are shorter.
const SLANT := 0.72
## The pixels round a core one: the charred rim, then the warmed rock.
const RIM_ROUND: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const HALO_ROUND: Array[Vector2i] = [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
## The ground is asked about every this many art pixels of an arm.
const GROUND_EVERY := 4

## How far it has opened: 0 shut, 1 to the tips.
var reach := 0.0:
	set(value):
		reach = value
		_material.set_shader_parameter(&"reach", value * 1.02)
## 0..1: how hot it burns.
var heat := 0.5:
	set(value):
		heat = value
		_material.set_shader_parameter(&"heat", value)
var time := 0.0:
	set(value):
		time = value
		_material.set_shader_parameter(&"time", value)
## Its half-size, art pixels.
var length := 0.0

var _material := ShaderMaterial.new()
## The open core's pixels, world units from the middle, and how far along each lies.
var _core := PackedVector2Array()
var _along := PackedFloat32Array()
var _data: NelvarCraterData
var _floe: NelvarCraterData.Isle
var _rest := Vector2.ZERO


func _init() -> void:
	_material.shader = SHADER
	material = _material


## A crack at `at` with `arms` arms up to `size` art pixels long.
func setup(data: NelvarCraterData, at: Vector2, size: float, arms: int, rng: RandomNumberGenerator) -> void:
	_data = data
	length = size
	_rest = (at / STEP).floor() * STEP
	position = _rest
	_floe = data.carrier_at(at, data.now, 0.0)
	if _floe != null:
		_rest -= (_floe.position_at(data.now) / STEP).round() * STEP
	_paint(arms, rng)


## A point of the open part of it, in the world; INF while it is shut.
func mouth() -> Vector2:
	if _core.is_empty():
		return Vector2.INF
	for i in 4:
		var pick := randi() % _core.size()
		if _along[pick] < reach:
			return position + _core[pick]
	return Vector2.INF


## It floats with its floe.
func ride() -> void:
	if _floe != null:
		position = _rest + (_floe.position_at(_data.now) / STEP).round() * STEP


## Rock that cracks: the rim, the capes and the floes, a little in from the lava and the edge.
static func is_rock(data: NelvarCraterData, point: Vector2) -> bool:
	return data.lava_depth_at(point, data.now) < -STEP * 2.0 and data.rim_depth(point) > STEP * 3.0


func _paint(arms: int, rng: RandomNumberGenerator) -> void:
	var half := ceili(length) + 4
	var side := half * 2 + 1
	var bytes := PackedByteArray()
	bytes.resize(side * side * 4)
	var from := rng.randf() * TAU
	# [place, heading, how far along it starts, how long it may still grow, main arm]
	var growing: Array[Array] = []
	for i in arms:
		growing.append([Vector2.ZERO, from + (i + rng.randf_range(-0.3, 0.3)) * TAU / arms, 0.0,
			length * rng.randf_range(0.65, 1.0), true])
	var cells: Array[Vector2i] = []
	while not growing.is_empty():
		var arm: Array = growing.pop_back()
		var at: Vector2 = arm[0]
		var heading: float = arm[1]
		var home := heading
		var along: float = arm[2]
		var left: float = arm[3]
		var main: bool = arm[4]
		var walked := 0
		while left > 0.0:
			if walked % GROUND_EVERY == 0 and not is_rock(_data, position + at * STEP):
				break
			var cell := Vector2i(at.round())
			var share := along / length
			_core_pixel(bytes, side, half, cell, share, cells)
			# Two wide near the middle.
			if main and share < 0.45:
				_core_pixel(bytes, side, half, cell + (Vector2i.DOWN if absf(cos(heading)) > 0.6 else Vector2i.RIGHT),
					share, cells)
			heading = lerp_angle(heading + rng.randf_range(-TURN, TURN), home, 0.12)
			if rng.randf() < BRANCH and left > 5.0:
				growing.append([at, heading + (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(0.6, 1.1),
					along, left * rng.randf_range(0.35, 0.7), false])
			at += Vector2(cos(heading), sin(heading) * SLANT)
			along += 1.0
			left -= 1.0
			walked += 1
	var rim := PackedInt32Array()
	for way in RIM_ROUND:
		rim.append((way.y * side + way.x) * 4)
	var halo := PackedInt32Array()
	for way in HALO_ROUND:
		halo.append((way.y * side + way.x) * 4)
	# The map is wider than the arms are long: none of these falls off it.
	for cell in cells:
		var at := ((cell.y + half) * side + cell.x + half) * 4
		var share := bytes[at]
		for step in rim:
			if bytes[at + step + 1] < RIM:
				bytes[at + step] = share
				bytes[at + step + 1] = RIM
				bytes[at + step + 3] = 255
		for step in halo:
			if bytes[at + step + 1] < HALO:
				bytes[at + step] = share
				bytes[at + step + 1] = HALO
				bytes[at + step + 3] = 255
	texture = ImageTexture.create_from_image(Image.create_from_data(side, side, false, Image.FORMAT_RGBA8, bytes))
	scale = Vector2.ONE * STEP


func _core_pixel(bytes: PackedByteArray, side: int, half: int, cell: Vector2i, share: float,
		cells: Array[Vector2i]) -> void:
	if absi(cell.x) > half - 2 or absi(cell.y) > half - 2:
		return
	var i := ((cell.y + half) * side + cell.x + half) * 4
	if bytes[i + 1] == CORE:
		return
	bytes[i] = int(minf(share, 1.0) * 255.0)
	bytes[i + 1] = CORE
	bytes[i + 3] = 255
	cells.append(cell)
	_core.append(Vector2(cell) * STEP)
	_along.append(share)
