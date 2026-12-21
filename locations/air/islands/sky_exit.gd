class_name NelvarSkyExit
extends Node2D
## The way down from the islands' upper island (NelvarWorldData.Cache.exit, GDD §3.9): a hole
## torn in a wisp of cloud lying on the grass by the shore, vapour turning round it and
## pouring down into it; through it, far below, the clouds of the map. The Wanderer stepping
## into it (on foot) goes down (`entered`: the map sets them by the hub's vent). Flat on the
## ground, under the actors.

signal entered

const STEP := NelvarPixelArt.PIXEL
const REACH := 34.0
const HOLE := Vector2(9.0, 5.0)
const CLOUD := Color(0.96, 0.98, 1.0, 0.85)
const MIST := Color(0.86, 0.91, 1.0, 0.6)
const BELOW: Array[Color] = [Color("8ea8d6"), Color("b0c8ec"), Color("d4e4f8")]

var held := false
var _time := 0.0
var _armed := true


func _ready() -> void:
	z_index = -1


func release() -> void:
	held = false


func _physics_process(delta: float) -> void:
	_time += delta
	queue_redraw()
	if held:
		return
	var player := get_tree().get_first_node_in_group(&"player") as NelvarPlayer
	if player == null:
		return
	var inside := player.global_position.distance_to(global_position) < REACH
	if not inside:
		_armed = true
		return
	if _armed and not player.is_dead() and not player.is_falling() and not player.is_airborne():
		_armed = false
		entered.emit()


func _px(at: Vector2, color: Color) -> void:
	draw_rect(Rect2(at.round() * STEP - Vector2.ONE * STEP * 0.5, Vector2(STEP, STEP)), color)


func _draw() -> void:
	# The wisp the hole is torn in.
	for y in range(-9, 10):
		for x in range(-16, 17):
			var at := Vector2(x, y)
			var out := (at / Vector2(16.0, 9.0)).length()
			var hole := (at / HOLE).length()
			if out > 1.0 or hole < 1.0:
				continue
			var fade := clampf((1.0 - out) * 3.0, 0.0, 1.0)
			_px(at, Color(MIST, MIST.a * fade) if out > 0.7 else Color(CLOUD, CLOUD.a * fade))
	# Far below through the hole: the clouds of the map, drifting.
	for y in range(-ceili(HOLE.y), ceili(HOLE.y) + 1):
		for x in range(-ceili(HOLE.x), ceili(HOLE.x) + 1):
			var at := Vector2(x, y)
			var hole := (at / HOLE).length()
			if hole >= 1.0:
				continue
			var level := 0.3 + 0.5 * NelvarPixelArt.value_noise(x * 0.4 + _time * 0.5, y * 0.6, 7)
			_px(at, NelvarPixelArt.ramp(BELOW, level * (1.0 - hole * 0.5), Vector2i(x, y)))
	# Vapour turning round the hole and pouring into it.
	for k in 14:
		var turn := _time * 1.4 + k * TAU / 14.0
		var inward := fmod(_time * 0.5 + k / 14.0, 1.0)
		var axes := HOLE * (1.6 - inward * 0.6)
		_px(Vector2(cos(turn) * axes.x, sin(turn) * axes.y), Color(CLOUD, 0.9 * (1.0 - inward * 0.7)))
