class_name NelvarIceFissure
extends Sprite2D
## A crack running over the cave's floor toward the Wanderer while the reality tears
## (NelvarCaveExpulsion): one winding line with short branches, broad where it starts (the foot
## of a wall, mostly) and thin at its tip, the Void's violet light in it. Only a sign: it hurts
## nobody and nothing falls in.
##
## Its map is painted once, a texel per art pixel (ice_fissure.gdshader reads it): a few hundred
## pixels, a millisecond or two, so not many of them in one frame. The light it throws
## (`light`, ice_fissure_light.gdshader) is a sprite apart: it goes over the cave's dusk, which
## would swallow it.

const SHADER := preload("res://locations/ice/cave/ice_fissure.gdshader")
const LIGHT_SHADER := preload("res://locations/ice/cave/ice_fissure_light.gdshader")
const STEP := NelvarIceData.PIXEL
## What a pixel is (G of the map): the open crack, the lit lip under it, the shade over it.
const CORE := 255
const LIP := 153
const SHADE := 77
## A step's turn at most, radians, how strongly it turns back to its goal, the chance to branch.
const TURN := 0.5
const HOMING := 0.18
## Nearer than this to its goal, art pixels, it turns to it all the harder: no circling round it.
const NEAR_GOAL := 14.0
const BRANCH := 0.09
## Of its length: this much from the start is three wide, this much two wide.
const BROAD := Vector2(0.22, 0.6)
## Empty pixels round it, and the light's coarser grid (a power of two).
const MARGIN := 8
const LIGHT_GRID := 4

## How far it has run: 0 not at all, 1 to its tip.
var reach := 0.0:
	set(value):
		reach = value
		_material.set_shader_parameter(&"reach", value * 1.02)
		_light_material.set_shader_parameter(&"reach", value)
## 0..1: how bright the Void shines in it.
var glow := 0.4:
	set(value):
		glow = value
		_material.set_shader_parameter(&"glow", value)
		_light_material.set_shader_parameter(&"glow", value)
var time := 0.0:
	set(value):
		time = value
		_material.set_shader_parameter(&"time", value)
## Where it starts and where it runs to, in the world.
var from := Vector2.ZERO
var to := Vector2.ZERO
## Its light, for a layer over the dusk lying on the world. Not a child: whoever made this
## places it.
var light: Sprite2D

var _material := ShaderMaterial.new()
var _light_material := ShaderMaterial.new()
## The main line's points in the world, from its start on.
var _line := PackedVector2Array()


func _init() -> void:
	_material.shader = SHADER
	material = _material
	_light_material.shader = LIGHT_SHADER


## A crack from `start` to `goal` (world).
func setup(start: Vector2, goal: Vector2, rng: RandomNumberGenerator) -> void:
	from = (start / STEP).floor() * STEP
	to = goal
	_paint(rng)


## Where it has run to by now, in the world.
func tip() -> Vector2:
	return _line[clampi(int(reach * _line.size()), 0, _line.size() - 1)]


## Some point of the open part of it, in the world.
func mouth() -> Vector2:
	return _line[randi() % maxi(int(reach * _line.size()), 1)]


func _paint(rng: RandomNumberGenerator) -> void:
	var goal := (to - from) / STEP
	var most := goal.length() * 1.5
	# The main line first: the shares of the branches are of its length.
	var line := PackedVector2Array()
	var at := Vector2.ZERO
	var heading := goal.angle()
	while line.size() < most and at.distance_to(goal) > 1.5:
		line.append(at)
		_line.append(from + at.round() * STEP)
		var homing := maxf(HOMING, 1.0 - at.distance_to(goal) / NEAR_GOAL)
		heading = lerp_angle(heading + rng.randf_range(-TURN, TURN), (goal - at).angle(), homing)
		at += Vector2.from_angle(heading)
	# Cell -> how far along it lies, 0..1.
	var cells := {}
	for i in line.size():
		var share := float(i) / line.size()
		var cell := Vector2i(line[i].round())
		_put(cells, cell, share)
		var side := Vector2i.DOWN if absf(goal.x) > absf(goal.y) else Vector2i.RIGHT
		if share < BROAD.y:
			_put(cells, cell + side, share)
		if share < BROAD.x:
			_put(cells, cell - side, share)
		if rng.randf() < BRANCH:
			var turn := (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(0.6, 1.2)
			_branch(cells, line[i], goal.angle() + turn, share, rng.randi_range(4, 15), 1.0 / line.size(), rng)
	_bake(cells)


func _branch(cells: Dictionary, at: Vector2, heading: float, share: float, steps: int, pace: float,
		rng: RandomNumberGenerator) -> void:
	for i in steps:
		at += Vector2.from_angle(heading)
		heading += rng.randf_range(-TURN, TURN) * 0.7
		share += pace
		_put(cells, Vector2i(at.round()), share)


func _put(cells: Dictionary, cell: Vector2i, share: float) -> void:
	if not cells.has(cell):
		cells[cell] = minf(share, 1.0)


func _bake(cells: Dictionary) -> void:
	var box := Rect2i(Vector2i.ZERO, Vector2i.ONE)
	for cell: Vector2i in cells:
		box = box.expand(cell)
	box = box.grow(MARGIN)
	var size := (Vector2(box.size) / LIGHT_GRID).ceil() * LIGHT_GRID
	var wide := int(size.x)
	var high := int(size.y)
	var bytes := PackedByteArray()
	bytes.resize(wide * high * 4)
	var mask := PackedByteArray()
	mask.resize(wide * high)
	for cell: Vector2i in cells:
		var i := (cell.y - box.position.y) * wide + cell.x - box.position.x
		var share := int(float(cells[cell]) * 255.0)
		mask[i] = 255
		bytes[i * 4] = share
		bytes[i * 4 + 1] = CORE
		bytes[i * 4 + 3] = 255
		for edge: int in [wide, -wide]:
			var beside := (i + edge) * 4
			if bytes[beside + 1] != CORE:
				bytes[beside] = share
				bytes[beside + 1] = LIP if edge > 0 else SHADE
				bytes[beside + 3] = 255
	centered = false
	texture = ImageTexture.create_from_image(Image.create_from_data(wide, high, false, Image.FORMAT_RGBA8, bytes))
	scale = Vector2.ONE * STEP
	position = from + Vector2(box.position) * STEP

	var soft := Image.create_from_data(wide, high, false, Image.FORMAT_L8, mask)
	var grid := LIGHT_GRID
	while grid > 1:
		soft.shrink_x2()
		grid /= 2
	light = Sprite2D.new()
	light.centered = false
	light.texture = ImageTexture.create_from_image(soft)
	light.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	light.material = _light_material
	light.scale = Vector2.ONE * STEP * LIGHT_GRID
	light.position = position
	_light_material.set_shader_parameter(&"size", size)
	_light_material.set_shader_parameter(&"start", Vector2(-box.position))
	_light_material.set_shader_parameter(&"way", (to - from) / STEP)
