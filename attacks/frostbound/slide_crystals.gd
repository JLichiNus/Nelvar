class_name NelvarSlideCrystals
extends Node2D
## Кристаллы Скольжения (Shift Застывшего, GDD §2.5.3): когда он докатился, вдоль пройденного
## пути и вокруг его конца из земли вырываются ледяные кристаллы. Всех в полосе пути
## (half_width по земле от отрезка «откуда — куда») они ранят и сразу замораживают — даже
## только что оттаявших; Единственного и мини-боссов держат на полном холоде. Пузыри Свистуна лопаются.
##
## Кристаллы только картинка: стоят STAND секунд, ничему не мешают, и осыпаются.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
## Через столько секунд после конца Скольжения кристаллы вырываются.
const DELAY := 0.06
const GROW := 0.08
const STAND := 0.45
const CRUMBLE := 0.25
## Шаг кристаллов вдоль пути, пиксели мира.
const STEP := 34.0
const SOUND := preload("res://assets/audio/sfx/frostbound_crystals.tres")
const LIGHT := Color8(214, 238, 255)
const MID := Color8(140, 192, 238)
const SHADE := Color8(70, 120, 196)
const DEEP := Color8(36, 66, 140)
const EDGE := Color8(14, 22, 52)
const GLINT := Color8(255, 255, 255)
const FROST := Color(0.85, 0.93, 1.0, 0.32)

var _frostbound: NelvarFrostbound
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _half_width := 60.0
var _damage := 0.0
var _freeze := 2.0
var _age := 0.0
var _done := false
## Кристаллы: точка на земле (от узла) и клетки силуэта (тексели от этой точки) с цветом.
var _crystals: Array[Dictionary] = []
var _frost: Array[Vector2i] = []


## Crystals along the slide from `from` to `to` (ground points) in `world`.
static func erupt(frostbound: NelvarFrostbound, world: Node, from: Vector2, to: Vector2, half_width: float,
		damage: float, freeze: float) -> NelvarSlideCrystals:
	var crystals := NelvarSlideCrystals.new()
	crystals._frostbound = frostbound
	crystals._from = from
	crystals._to = to
	crystals._half_width = half_width
	crystals._damage = damage
	crystals._freeze = freeze
	world.add_child(crystals)
	crystals.global_position = to
	crystals._place()
	return crystals


## Whether `point` (a ground point) is in the strip: no farther than half_width over the
## ground (depth counts double, as on every mark on the ground) from the slide's segment.
static func in_strip(point: Vector2, from: Vector2, to: Vector2, half_width: float) -> bool:
	var squash := Vector2(1.0, 2.0)
	var a := from * squash
	var b := to * squash
	var p := point * squash
	var nearest := Geometry2D.get_closest_point_to_segment(p, a, b)
	return p.distance_to(nearest) <= half_width


func _physics_process(delta: float) -> void:
	_age += delta
	if not _done and _age >= DELAY:
		_done = true
		_hit()
	queue_redraw()
	if _age >= DELAY + GROW + STAND + CRUMBLE:
		queue_free()


func _hit() -> void:
	var world := get_parent()
	if world != null:
		NelvarOneShotSound.play(world, SOUND, global_position, -4.0, randf_range(0.94, 1.06))
		for crystal in _crystals:
			var at: Vector2 = global_position + crystal.at
			NelvarFrostboundHits.chips(world, at + Vector2(0.0, -10.0), 4, Vector2(60.0, 180.0))
	if not is_instance_valid(_frostbound):
		return
	var space := get_world_2d()
	var middle := (_from + _to) * 0.5
	var reach := _from.distance_to(_to) * 0.5 + _half_width * 2.0
	var mask := _frostbound.sight_mask
	for target in NelvarDevourerHits.in_circle(space, middle, reach):
		if not is_instance_valid(target) or not target is Node2D:
			continue
		var point := (target as Node2D).global_position
		if not in_strip(point, _from, _to, _half_width):
			continue
		var nearest := Geometry2D.get_closest_point_to_segment(point, _from, _to)
		if not NelvarDevourerHits.seen(space, nearest, target, mask):
			continue
		if not NelvarDevourerHits.is_enemy(target):
			target.call("take_damage", 1.0)
			continue
		if NelvarFrostboundHits.strike(_frostbound, target, _damage, 0.0):
			continue
		var cold := NelvarChill.of(target)
		if cold != null:
			cold.freeze(_freeze, true)


# Кристаллы — по обе стороны пути через STEP и кольцом вокруг его конца; силуэт каждого —
# клетки многоугольника: светлая грань слева от ребра, тёмная справа, кромка, блик.
func _place() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = hash(Vector2i(_to))
	var path := _to - _from
	var length := path.length()
	var along := path / length if length > 1.0 else Vector2.RIGHT
	var across := Vector2(-along.y, along.x)
	var spots: Array[Vector2] = []
	var steps := maxi(1, floori(length / STEP))
	for i in steps + 1:
		var base := _from + path * (float(i) / steps)
		for side: float in [-1.0, 1.0]:
			var offset := across * side * _half_width * random.randf_range(0.6, 0.85)
			spots.append(base + Vector2(offset.x, offset.y * 0.5) + along * random.randf_range(-6.0, 6.0))
	for k in 5:
		var angle := TAU * k / 5.0 + random.randf() * 0.6
		var offset := Vector2.from_angle(angle) * _half_width * random.randf_range(0.55, 0.8)
		spots.append(_to + Vector2(offset.x, offset.y * 0.5))
	for spot in spots:
		var height := random.randf_range(26.0, 44.0)
		var half := random.randf_range(6.0, 10.0)
		var lean := random.randf_range(-8.0, 8.0)
		_crystals.append({"at": spot - global_position, "cells": _crystal_cells(height, half, lean),
			"delay": random.randf_range(0.0, 0.05)})
	# Иней на земле под полосой.
	var squash := Vector2(1.0, 2.0)
	var reach := ceili((length * 0.5 + _half_width) / TEXEL) + 1
	var middle := (_from + _to) * 0.5 - global_position
	for cy in range(-reach, reach + 1):
		for cx in range(-reach, reach + 1):
			var local := middle + (Vector2(cx, cy) + Vector2.ONE * 0.5) * TEXEL
			if in_strip(global_position + local, _from, _to, _half_width * 0.9) and random.randf() < 0.55:
				_frost.append(Vector2i((local / TEXEL).floor()))


func _crystal_cells(height: float, half: float, lean: float) -> Dictionary:
	var outline := PackedVector2Array([
		Vector2(-half, 2.0), Vector2(-half * 1.05, -height * 0.45), Vector2(lean, -height),
		Vector2(half * 0.95, -height * 0.5), Vector2(half, 2.0)])
	var inside := {}
	var x0 := floori((-half * 1.2 + minf(lean, 0.0)) / TEXEL)
	var x1 := ceili((half * 1.2 + maxf(lean, 0.0)) / TEXEL)
	var y0 := floori(-height * 1.05 / TEXEL)
	for cy in range(y0, 2):
		for cx in range(x0, x1 + 1):
			if Geometry2D.is_point_in_polygon((Vector2(cx, cy) + Vector2.ONE * 0.5) * TEXEL, outline):
				inside[Vector2i(cx, cy)] = true
	var cells := {}
	for cell: Vector2i in inside:
		var at := (Vector2(cell) + Vector2.ONE * 0.5) * TEXEL
		# Ребро — от вершины к середине основания.
		var ridge_x := lean * clampf(-at.y / height, 0.0, 1.0)
		var color := MID if at.x < ridge_x else SHADE
		if at.x < ridge_x and at.x > ridge_x - 5.0:
			color = LIGHT
		if at.y > -6.0:
			color = SHADE if at.x < ridge_x else DEEP
		var rim := not (inside.has(cell + Vector2i.LEFT) and inside.has(cell + Vector2i.RIGHT)
			and inside.has(cell + Vector2i.UP) and inside.has(cell + Vector2i.DOWN))
		cells[cell] = EDGE if rim else color
	var top := Vector2i(floori(lean * 0.6 / TEXEL) - 1, floori(-height * 0.7 / TEXEL))
	if cells.has(top) and cells[top] != EDGE:
		cells[top] = GLINT
	return cells


func _draw() -> void:
	var t := _age - DELAY
	if t < 0.0:
		return
	var fade := 1.0 - clampf((t - GROW - STAND) / CRUMBLE, 0.0, 1.0)
	for cell in _frost:
		draw_rect(Rect2(Vector2(cell) * TEXEL, Vector2.ONE * TEXEL), Color(FROST, FROST.a * fade))
	for crystal in _crystals:
		var grow := clampf((t - float(crystal.delay)) / GROW, 0.0, 1.0)
		if grow <= 0.0:
			continue
		var base: Vector2 = (crystal.at / TEXEL).floor() * TEXEL
		# Растёт из земли (вытягивается вверх), осыпаясь — оседает в неё.
		var sink := roundi((1.0 - fade) * 5.0)
		for cell: Vector2i in crystal.cells:
			var row := roundi(cell.y * grow) + sink
			if row > 0:
				continue
			var color: Color = crystal.cells[cell]
			draw_rect(Rect2(base + Vector2(cell.x, row) * TEXEL, Vector2.ONE * TEXEL), Color(color, color.a * fade))
