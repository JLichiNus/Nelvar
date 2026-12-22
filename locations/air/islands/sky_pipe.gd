class_name NelvarSkyPipe
extends Node2D
## The hub of the islands' Тайник (NelvarWorldData.Cache, GDD §3.9): «Остров-свирель». In its
## middle the plate (NelvarLiftPlate): the back of a creature asleep under the hub, its dead vent a
## blowhole breathing a little vapour. Round it three earth spouts (NelvarEarthSpout), each
## whistling in a tone of its own (the hub sings a chord, heard from the islands round): while
## any runs, the breath goes out through them. The plug stones come from islands of the map,
## carried over by the links' wind currents; each seated in a spout (NelvarPlugStone) stops its
## water and its tone, the plate sighs and breathes harder. All three stopped: the plate hums
## and shakes for HUM_TIME, then breaks loose and hangs over its socket to the end of the map;
## the map lifts it with the Wanderer standing on it (islands_main.gd).
##
## The spouts stand among the actors (`stage`, set before it enters the tree), the plate and its
## socket flat under them. The console's gate (NelvarCache.gate): is_dead() (the plate is loose),
## state_text(), details(), thaw() (loose at once), solve() (the stones into the spouts).

signal woke

enum State { SILENT, HUM, OPEN }

const HUM_TIME := 1.5
const WHISTLE := preload("res://assets/audio/sfx/pipe_whistle.wav")
const WAKE := preload("res://assets/audio/sfx/pipe_wake.wav")
const SIGH := preload("res://assets/audio/sfx/flight_land.tres")
## Each earth spout's tone (a chord), how loud and how far it carries.
const TONES: Array[float] = [1.0, 1.26, 1.5]
const WHISTLE_DB := -13.0
const WHISTLE_REACH := 1700.0

## The earth spouts (global) and which are stopped.
var sockets := PackedVector2Array()
var plugged: Array[bool] = []
## The plug stones (NelvarPlugStone).
var stones: Array = []
var state := State.SILENT
## A preview's (NelvarVisit.preview): silent and idle until release().
var held := false
## Where the earth spouts stand (the map's actors).
var stage: Node2D
## The plate (its socket stays on the hub) and the earth spouts.
var plate: NelvarLiftPlate
var spouts: Array[NelvarEarthSpout] = []

var _whistles: Array[AudioStreamPlayer2D] = []
var _timer := 0.0
var _seed := 0


func setup(socket_points: PackedVector2Array, appearance_seed: int) -> void:
	sockets = socket_points
	plugged.clear()
	for i in sockets.size():
		plugged.append(false)
	_seed = appearance_seed


func _ready() -> void:
	var on: Node2D = stage if stage != null else get_parent()
	plate = NelvarLiftPlate.new()
	plate.name = "Plate"
	plate.position = ((global_position / NelvarLiftPlate.STEP).round() * NelvarLiftPlate.STEP)
	plate.setup(_seed)
	# Flat under the actors, in the map's own space (the plate may go up to the upper level).
	var flat := get_parent()
	flat.add_child.call_deferred(plate.socket)
	flat.add_child.call_deferred(plate)
	for i in sockets.size():
		var spout := NelvarEarthSpout.new()
		spout.name = "Spout%d" % i
		spout.position = on.to_local((sockets[i] / NelvarEarthSpout.STEP).round() * NelvarEarthSpout.STEP)
		spout.setup(_seed + 53 * (i + 1))
		on.add_child(spout)
		spouts.append(spout)
	var loop := WHISTLE.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = loop.data.size() / 2
	for i in sockets.size():
		var whistle := AudioStreamPlayer2D.new()
		whistle.stream = loop
		whistle.bus = &"SFX"
		whistle.volume_db = WHISTLE_DB
		whistle.pitch_scale = TONES[i % TONES.size()]
		whistle.max_distance = WHISTLE_REACH
		whistle.attenuation = 1.3
		whistle.position = sockets[i] - global_position
		add_child(whistle)
		_whistles.append(whistle)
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


func socket_at(index: int) -> Vector2:
	return spouts[index].global_position if index < spouts.size() else sockets[index]


## The running earth spout whose middle is within `reach` of `point`, or -1.
func free_socket_near(point: Vector2, reach: float) -> int:
	for i in sockets.size():
		if not plugged[i] and socket_at(i).distance_to(point) < reach:
			return i
	return -1


func plugs() -> int:
	return plugged.count(true)


## Earth spout `index` stopped by a stone: its water and tone go, the plate sighs and breathes
## harder; the last one wakes it.
func plug(index: int) -> void:
	if plugged[index]:
		return
	plugged[index] = true
	_whistles[index].stop()
	spouts[index].stop()
	plate.wake = float(plugs()) / sockets.size()
	if is_inside_tree():
		NelvarOneShotSound.play(self, SIGH, global_position, -4.0 + plugs() * 2.0, 0.6, 0.05)
	if plugs() == sockets.size() and state == State.SILENT:
		state = State.HUM
		_timer = HUM_TIME
		if is_inside_tree():
			NelvarOneShotSound.play(self, WAKE, global_position, 0.0, 1.0, 0.1)


## The plate loose at once (the console's /cache open).
func thaw() -> void:
	for i in sockets.size():
		if not plugged[i]:
			plugged[i] = true
			_whistles[i].stop()
			spouts[i].stop(true)
	_open()


## Every stone into an earth spout (the console's /cache solve): the plate wakes as in play.
func solve() -> void:
	for i in mini(stones.size(), sockets.size()):
		var stone: NelvarPlugStone = stones[i]
		if stone.state != NelvarPlugStone.State.SEATED and not plugged[i]:
			stone.seat(i)
			plug(i)


func solved_text() -> String:
	return "Камни в земляных гейзерах: плита просыпается."


func state_text() -> String:
	if state == State.HUM:
		return "плита просыпается"
	return "плита спит, заткнуто %d из %d земляных гейзеров" % [plugs(), sockets.size()]


## The console's /cache: each earth spout and each stone.
func details() -> Array[String]:
	var lines: Array[String] = []
	for i in sockets.size():
		lines.append("Земляной гейзер %d: %s — %s." % [i + 1, NelvarCommandTree.point(socket_at(i)),
			"заткнут" if plugged[i] else "бьёт"])
	var names := ["лежит", "катится", "несёт ветер", "в земляном гейзере", "падает", "в облаках"]
	for stone: NelvarPlugStone in stones:
		lines.append("Камень %d: %s — %s (ямка %s)." % [stone.index + 1, NelvarCommandTree.point(stone.global_position),
			names[stone.state], NelvarCommandTree.point(stone.home)])
	return lines


func _open() -> void:
	if state == State.OPEN:
		return
	state = State.OPEN
	plate.shake = 0.0
	plate.wake = 1.0
	plate.loose = true
	woke.emit()


func _physics_process(delta: float) -> void:
	if held or state != State.HUM:
		return
	_timer -= delta
	plate.shake = 1.0 - _timer / HUM_TIME
	if _timer <= 0.0:
		_open()
