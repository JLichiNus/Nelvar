class_name NelvarSkyPipe
extends Node2D
## The hub of the islands' Тайник (NelvarWorldData.Cache, GDD §3.9): «Остров-свирель». In its
## middle the dead vent, a wide cold ring of stone breathing a little vapour; on its edge
## three side holes, round with rims of lavender stone, wind blowing out of each toward its
## stone island and whistling, each in a tone of its own (the hub sings a chord, heard from
## the islands round). A hole is a geyser: the Wanderer standing in it (on foot) is thrown
## WAIT later onto its stone island. While any hole is open the pressure goes out of it and
## the vent is silent; each plug stone (NelvarPlugStone) seated in one stops its wind and its
## tone, and the vent sighs harder. All three stopped: the vent hums and shakes for HUM_TIME,
## then a column of wind stands over it to the end of the map; the Wanderer stepping into
## it (on foot) is taken up (`lifted`: the map carries them to the upper island).
##
## The console's gate (NelvarCache.gate): is_dead() (the column stands), state_text(),
## details(), thaw() (the column at once), solve() (the stones into the holes).

signal woke
signal lifted

enum State { SILENT, HUM, OPEN }

const STEP := NelvarPixelArt.PIXEL
const TRIGGER := 24.0
const WAIT := 1.0
const HUM_TIME := 1.5
## The Wanderer this near the vent's middle is in the column.
const COLUMN := 60.0
## The vent's ring and the holes' rims (art px, half axes; flat on the ground).
const VENT := Vector2(24.0, 14.0)
const VENT_MOUTH := Vector2(15.0, 8.5)
const RIM := Vector2(9.0, 5.4)
const MOUTH := Vector2(5.0, 3.0)
const STONE := NelvarPropPainter.STONE
const OUTLINE := NelvarPropPainter.STONE_OUTLINE
const DEEP: Array[Color] = [Color("1c2034"), Color("2c3048"), Color("40465e")]
const VAPOUR := Color(0.93, 0.96, 1.0, 0.55)
const GUST := Color(0.97, 0.99, 1.0, 0.75)
## Leaves in the wind over the hub: pale and yellowed, so they read against the grass.
const LEAF: Array[Color] = [Color("f0dc8c"), Color("e8f4d8"), Color("d8b070"), Color("c4e4a8")]
const LEAF_EDGE := Color("5e7050")
const WHISTLE := preload("res://assets/audio/sfx/pipe_whistle.wav")
const WAKE := preload("res://assets/audio/sfx/pipe_wake.wav")
const SIGH := preload("res://assets/audio/sfx/flight_land.tres")
const THROW_SOUND := preload("res://assets/audio/sfx/flight_lift.tres")
## Each hole's tone (a chord), how loud and how far it carries.
const TONES: Array[float] = [1.0, 1.26, 1.5]
const WHISTLE_DB := -13.0
const WHISTLE_REACH := 1700.0

## The holes (global), where each throws (on its stone island), which are stopped.
var holes := PackedVector2Array()
var landings := PackedVector2Array()
var plugged: Array[bool] = []
## The plug stones (NelvarPlugStone), hole i's stone island's first.
var stones: Array = []
var state := State.SILENT
## A preview's (NelvarVisit.preview): silent and idle until release().
var held := false
## Throws of the Wanderer so far (tests).
var thrown := 0

var _whistles: Array[AudioStreamPlayer2D] = []
var _stand: Array[float] = []
var _timer := 0.0
var _time := 0.0
var _air: Node2D
var _shake := 0.0
var _rim_cells: Array[Array] = []


func setup(hole_points: PackedVector2Array, hole_landings: PackedVector2Array, appearance_seed: int) -> void:
	holes = hole_points
	landings = hole_landings
	plugged.clear()
	_stand.clear()
	for i in holes.size():
		plugged.append(false)
		_stand.append(0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = appearance_seed
	_rim_cells.clear()
	for k in 10:
		_rim_cells.append([(Vector2.from_angle(rng.randf() * TAU) * Vector2(VENT.x + 1.5, VENT.y + 1.0)).round(), rng.randf()])


func _ready() -> void:
	z_index = -1
	var loop := WHISTLE.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = loop.data.size() / 2
	for i in holes.size():
		var whistle := AudioStreamPlayer2D.new()
		whistle.stream = loop
		whistle.bus = &"SFX"
		whistle.volume_db = WHISTLE_DB
		whistle.pitch_scale = TONES[i % TONES.size()]
		whistle.max_distance = WHISTLE_REACH
		whistle.attenuation = 1.3
		whistle.position = holes[i] - global_position
		add_child(whistle)
		_whistles.append(whistle)
	_air = Node2D.new()
	_air.name = "Air"
	_air.z_index = 4
	_air.draw.connect(_draw_air)
	add_child(_air)
	if not held:
		_sound_on()


func release() -> void:
	if not held:
		return
	held = false
	if is_inside_tree():
		_sound_on()


func _sound_on() -> void:
	for i in _whistles.size():
		if not plugged[i]:
			_whistles[i].play(randf() * 3.0)


func is_dead() -> bool:
	return state == State.OPEN


func hole_at(index: int) -> Vector2:
	return holes[index]


## The open hole whose middle is within `reach` of `point`, or -1.
func free_hole_near(point: Vector2, reach: float) -> int:
	for i in holes.size():
		if not plugged[i] and holes[i].distance_to(point) < reach:
			return i
	return -1


func plugs() -> int:
	return plugged.count(true)


## Hole `index` stopped by a stone: its wind and tone go, the vent sighs; the last one wakes
## the vent.
func plug(index: int) -> void:
	if plugged[index]:
		return
	plugged[index] = true
	_whistles[index].stop()
	_stand[index] = 0.0
	if is_inside_tree():
		NelvarOneShotSound.play(self, SIGH, global_position, -4.0 + plugs() * 2.0, 0.6, 0.05)
	if plugs() == holes.size() and state == State.SILENT:
		state = State.HUM
		_timer = HUM_TIME
		if is_inside_tree():
			NelvarOneShotSound.play(self, WAKE, global_position, 0.0, 1.0, 0.1)


## The column at once (the console's /cache open).
func thaw() -> void:
	for i in holes.size():
		if not plugged[i]:
			plugged[i] = true
			_whistles[i].stop()
	_open()


## Every stone into its hole (the console's /cache solve): the vent wakes as in play.
func solve() -> void:
	for i in mini(stones.size(), holes.size()):
		var stone: NelvarPlugStone = stones[i]
		if stone.state != NelvarPlugStone.State.SEATED and not plugged[i]:
			stone.seat(i)
			plug(i)


func solved_text() -> String:
	return "Камни в отверстиях: жерло просыпается."


func state_text() -> String:
	if state == State.HUM:
		return "жерло просыпается"
	return "жерло молчит, заткнуто %d из %d отверстий" % [plugs(), holes.size()]


## The console's /cache: each hole, each stone and each slit.
func details() -> Array[String]:
	var lines: Array[String] = []
	for i in holes.size():
		lines.append("Отверстие %d: %s — %s, бросает на %s." % [i + 1, NelvarCommandTree.point(holes[i]),
			"заткнуто" if plugged[i] else "открыто", NelvarCommandTree.point(landings[i])])
	var names := ["лежит", "катится", "в щели", "летит", "в отверстии", "падает", "в облаках"]
	for stone: NelvarPlugStone in stones:
		lines.append("Камень %d: %s — %s (ямка %s)." % [stone.index + 1, NelvarCommandTree.point(stone.global_position),
			names[stone.state], NelvarCommandTree.point(stone.home)])
	for slit in get_tree().get_nodes_in_group(&"wind_slits"):
		lines.append("Щель %s: бросает на %s (остров %d)." % [NelvarCommandTree.point(slit.global_position),
			NelvarCommandTree.point(slit.landing), slit.target])
	return lines


func _open() -> void:
	if state == State.OPEN:
		return
	state = State.OPEN
	_shake = 0.0
	woke.emit()


func _physics_process(delta: float) -> void:
	_time += delta
	queue_redraw()
	_air.queue_redraw()
	if held:
		return
	if state == State.HUM:
		_timer -= delta
		_shake = 1.0 - _timer / HUM_TIME
		if _timer <= 0.0:
			_open()
	var player := get_tree().get_first_node_in_group(&"player") as NelvarPlayer
	if player == null:
		return
	var standing := not player.is_dead() and not player.is_falling() and not player.is_airborne()
	for i in holes.size():
		if plugged[i] or not standing or player.global_position.distance_to(holes[i]) > TRIGGER:
			_stand[i] = 0.0
			continue
		_stand[i] += delta
		if _stand[i] >= WAIT:
			_stand[i] = 0.0
			_throw(player, i)
	if state == State.OPEN and standing and player.global_position.distance_to(global_position) < COLUMN:
		lifted.emit()


func _throw(player: NelvarPlayer, index: int) -> void:
	thrown += 1
	var length := player.global_position.distance_to(landings[index])
	var time := clampf(length / 640.0, 0.9, 1.9)
	player.launch((landings[index] - player.global_position) / time, 90.0 + length * 0.1, time)
	NelvarOneShotSound.play(self, THROW_SOUND, holes[index], -2.0, 0.8, 0.1)
	NelvarPixelBurst.spawn(get_parent(), holes[index], Color(GUST, 0.9), 8, Vector2(60.0, 140.0), 0.6, 40.0, -60.0)


func _px(at: Vector2, color: Color, on: CanvasItem = self) -> void:
	on.draw_rect(Rect2(at.round() * STEP - Vector2.ONE * STEP * 0.5, Vector2(STEP, STEP)), color)


## A flat ring of stone (`outer` half axes, `inner` the dark mouth) at `middle` (art px).
func _ring(middle: Vector2, outer: Vector2, inner: Vector2, wake: float) -> void:
	for y in range(-ceili(outer.y), ceili(outer.y) + 1):
		for x in range(-ceili(outer.x), ceili(outer.x) + 1):
			var at := Vector2(x, y)
			var out := (at / outer).length()
			if out > 1.0:
				continue
			var mouth := (at / inner).length()
			var color: Color
			if mouth <= 1.0:
				# Deeper toward the middle; the far (upper) wall of the mouth in shade.
				var depth := 1.0 - mouth
				color = NelvarPixelArt.ramp(DEEP, 0.75 - depth * 0.8 + (0.15 if y > 0 else 0.0) + wake * 0.2,
					Vector2i(x, y))
			elif out > 0.88:
				color = OUTLINE
			else:
				var level := 0.5 + 0.25 * (x / outer.x) - 0.3 * (y / outer.y)
				color = NelvarPixelArt.ramp(STONE, level, Vector2i(x, y))
			_px(middle + at, color)


## The vent, the holes (and the wind out of the open ones) flat on the ground.
func _draw() -> void:
	var shake := Vector2(roundf(randf_range(-1.0, 1.0) * _shake), 0.0) if state == State.HUM else Vector2.ZERO
	_ring(shake, VENT, VENT_MOUTH, 1.0 if state == State.OPEN else 0.0)
	for cell in _rim_cells:
		_px(cell[0], NelvarPixelArt.ramp(STONE, 0.3 + cell[1] * 0.3, Vector2i(cell[0])))
	for i in holes.size():
		var middle := (holes[i] - global_position) / STEP
		_ring(middle, RIM, MOUTH, 0.0)
		if plugged[i]:
			continue
		var way := (holes[i] - global_position).normalized()
		var flat := Vector2(way.x, way.y * 0.6).normalized()
		var power := 1.0 + 1.5 * clampf(_stand[i] / WAIT, 0.0, 1.0)
		for k in 9:
			var phase := fmod(_time * 1.6 + k / 9.0, 1.0)
			var side := flat.orthogonal() * (float(k % 3) - 1.0) * 2.0
			var at := middle + flat * (RIM.x * 0.6 + phase * 22.0 * power) + side
			var alpha := GUST.a * (1.0 - phase)
			for tail in 3:
				_px(at - flat * tail, Color(GUST, alpha * (1.0 - tail * 0.3)))


## Over the hub, above the actors: leaves circling high in the wind; the vapour of the vent
## (more as the holes are stopped); the column once it stands.
func _draw_air() -> void:
	for k in 9:
		var turn := _time * (0.5 + k * 0.06) + k * TAU / 9.0
		var at := Vector2(cos(turn) * (22.0 + k * 3.0), -34.0 - k * 2.5 + sin(turn) * (7.0 + k))
		var flip := int(_time * 6.0 + k) % 2 == 0
		var color: Color = LEAF[k % LEAF.size()]
		var tip := Vector2(1.0, 0.0) if flip else Vector2(0.0, -1.0)
		_px(at + Vector2(0.0, 1.0), LEAF_EDGE, _air)
		_px(at, color, _air)
		_px(at + tip, color.darkened(0.12), _air)
	var wisps := 3 + plugs() * 3 + (8 if state != State.SILENT else 0)
	for k in wisps:
		var phase := fmod(_time * (0.35 + 0.05 * (k % 3)) + k / float(wisps), 1.0)
		var at := Vector2(sin(_time * 1.3 + k * 1.7) * VENT_MOUTH.x * 0.6, -phase * (12.0 + plugs() * 6.0))
		_px(at, Color(VAPOUR, VAPOUR.a * (1.0 - phase)), _air)
	if state != State.OPEN:
		return
	# The column: bands of wind spiralling up and streaming, thinning away high over the vent.
	for band in 7:
		for k in 30:
			var rise := fmod(_time * 1.4 + k / 30.0 + band * 0.11, 1.0)
			var turn := rise * TAU * 1.5 + band * TAU / 7.0 + _time * 2.4
			var width := VENT_MOUTH.x * (0.75 + rise * 0.5)
			var at := Vector2(cos(turn) * width, sin(turn) * width * 0.3 - rise * 70.0)
			var alpha := 0.85 * (1.0 - rise * rise) * (0.45 if sin(turn) < 0.0 else 1.0)
			_px(at, Color(GUST, alpha), _air)
			_px(at + Vector2(0.0, 1.0), Color(GUST, alpha * 0.5), _air)
	# A haze over the mouth where the wind leaves it.
	for k in 20:
		var at := Vector2(sin(_time * 3.0 + k) * VENT_MOUTH.x * 0.8, -fmod(_time * 30.0 + k * 9.0, 50.0))
		_px(at, Color(VAPOUR, 0.4), _air)
