class_name NelvarWindSlit
extends Node2D
## A slit of the islands' Тайник (NelvarWorldData.Cache.Slit, GDD §3.9): a crack in a patch of
## bare lavender rock on a stone island, wind breathing out of it. Steam and leaves blown
## out of it go the way it throws: where it throws can be read from afar. A plug stone
## (NelvarPlugStone) rolled into it stops there and WAIT later is thrown along an arc to its
## landing; so is the Wanderer standing in it (on foot). Enemies are not thrown. It lies flat
## on the ground, under the actors.

## The Wanderer this near its middle stands in it.
const TRIGGER := 24.0
const WAIT := 1.0
const STEP := NelvarPixelArt.PIXEL
const STONE := NelvarPropPainter.STONE
const OUTLINE := NelvarPropPainter.STONE_OUTLINE
const DARK := Color("2c3048")
const STEAM := Color(0.95, 0.97, 1.0, 0.7)
const LEAF: Array[Color] = [Color("6aa676"), Color("a8d8a0"), Color("c8a86a")]
const THROW_SOUND := preload("res://assets/audio/sfx/flight_lift.tres")

## Where it throws (global) and the island there.
var landing := Vector2.ZERO
var target := -1
## A preview's (NelvarVisit.preview): it throws nothing until release().
var held := false
## Throws so far: of the Wanderer, of stones (tests).
var thrown_player := 0
var thrown_stones := 0

var _stone: Node
var _stand := 0.0
var _time := 0.0
var _way := Vector2.RIGHT
var _cells: Array[Array] = []


func setup(at_landing: Vector2, target_island: int, appearance_seed: int) -> void:
	landing = at_landing
	target = target_island
	_way = (landing - position).normalized()
	var rng := RandomNumberGenerator.new()
	rng.seed = appearance_seed
	_cells.clear()
	# A patch of bare rock, longer across the throw; the crack across it.
	var across := _way.orthogonal()
	for y in range(-6, 7):
		for x in range(-11, 12):
			var at := Vector2(x, y)
			var local := Vector2(at.dot(across) / 10.0, at.dot(_way) / 6.0)
			local.y *= 1.0 + 0.4 * absf(_way.y)
			if local.length() > 1.0 + rng.randf_range(-0.08, 0.08) or absf(y) > 5.5:
				continue
			var level := 0.45 + 0.25 * (x / 11.0) - 0.2 * (y / 6.0)
			var color := NelvarPixelArt.ramp(STONE, level, Vector2i(x, y))
			if local.length() > 0.86:
				color = OUTLINE
			_cells.append([at, color])
	for k in range(-8, 9):
		var at := (across * k * 0.95).round() + Vector2(0.0, roundf(rng.randf_range(-0.4, 0.4)))
		_cells.append([at, DARK])
		if absi(k) < 7:
			_cells.append([at + _way.round(), DARK])
		if absi(k) < 4:
			_cells.append([at - _way.round(), Color(DARK, 0.8)])
	queue_redraw()


func _ready() -> void:
	z_index = -1


func release() -> void:
	held = false


## How long one is in the air and how high, for a throw of this length.
func throw_time() -> float:
	return clampf(global_position.distance_to(landing) / 640.0, 0.9, 1.9)


func throw_height() -> float:
	return 90.0 + global_position.distance_to(landing) * 0.1


## True when a stone rolling at `point` drops into it (none in it already).
func catches(point: Vector2) -> bool:
	return not held and not is_instance_valid(_stone) and point.distance_to(global_position) < NelvarPlugStone.CATCH


## A stone stopped in it: the wait before it is thrown.
func take_stone(stone: Node) -> float:
	_stone = stone
	return WAIT


## Throws the stone in it to the landing.
func throw_stone(stone: Node) -> void:
	if stone != _stone:
		return
	_stone = null
	thrown_stones += 1
	stone.call(&"fly", landing, throw_time(), throw_height() + 40.0)
	_puff()


func _physics_process(delta: float) -> void:
	_time += delta
	queue_redraw()
	if held:
		return
	var player := get_tree().get_first_node_in_group(&"player") as NelvarPlayer
	if player == null or player.is_dead() or player.is_falling() or player.is_airborne() \
			or player.global_position.distance_to(global_position) > TRIGGER:
		_stand = 0.0
		return
	_stand += delta
	if _stand < WAIT:
		return
	_stand = 0.0
	thrown_player += 1
	var time := throw_time()
	player.launch((landing - player.global_position) / time, throw_height(), time)
	_puff()


func _puff() -> void:
	NelvarOneShotSound.play(get_parent(), THROW_SOUND, global_position, -2.0, 0.8, 0.1)
	NelvarPixelBurst.spawn(get_parent(), global_position, Color(STEAM, 0.9), 8, Vector2(60.0, 140.0), 0.6, 40.0, -60.0)


func _px(at: Vector2, color: Color) -> void:
	draw_rect(Rect2(at.round() * STEP - Vector2.ONE * STEP * 0.5, Vector2(STEP, STEP)), color)


## The rock and its crack; steam breathing out along the throw (stronger while one stands
## in it), and leaves carried off the way it throws.
func _draw() -> void:
	for cell in _cells:
		_px(cell[0], cell[1])
	var strength := 1.0 + 2.0 * clampf(_stand / WAIT, 0.0, 1.0)
	var flat := Vector2(_way.x, _way.y * 0.6)
	for k in 10:
		var phase := fmod(_time * 0.9 + k / 10.0, 1.0)
		var at := flat * (2.0 + phase * 18.0 * strength) + flat.orthogonal() * (float(k % 5) - 2.0) * 1.6 \
			+ Vector2(sin(_time * 3.0 + k) * 1.2, -phase * 8.0)
		var alpha := STEAM.a * (1.0 - phase)
		_px(at, Color(STEAM, alpha))
		if phase < 0.6:
			_px(at + Vector2(1.0, 0.0), Color(STEAM, alpha * 0.8))
			_px(at + Vector2(0.0, -1.0), Color(STEAM, alpha * 0.6))
	for k in 3:
		var phase := fmod(_time * 0.45 + k / 3.0, 1.0)
		var at := flat * (3.0 + phase * 30.0) + Vector2(sin(_time * 5.0 + k * 2.0) * 2.0, -4.0 - sin(phase * PI) * 6.0)
		var color: Color = LEAF[k % LEAF.size()]
		_px(at, Color(color, 1.0 - phase * phase))
