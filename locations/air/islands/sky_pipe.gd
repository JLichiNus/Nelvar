class_name NelvarSkyPipe
extends Node2D
## The hub of the islands' Тайник (NelvarWorldData.Cache, GDD §3.9): «Остров-свирель». In its
## middle the vent, a big geyser (NelvarGeyser) asleep: a wide basin in a ring of boulders,
## dry, breathing a little vapour; on its edge three holes, geysers each throwing the
## Wanderer who steps in (on foot), or a stone rolled in, onto its stone island. Round the vent
## three earth spouts (NelvarEarthSpout), each whistling in a tone of its own (the hub sings a
## chord, heard from the islands round). While any spout runs the pressure goes out of it
## and the vent is dry; each plug stone (NelvarPlugStone) seated in one stops its water and
## its tone, the vent sighs and its basin fills a little. All three stopped:
## the vent hums and shakes for HUM_TIME, then its column of water stands to the end of the
## map; the Wanderer stepping into it (on foot) is taken up (`lifted`: the map carries them
## to the upper island).
##
## The geysers stand among the actors (`stage`, set before it enters the tree). The console's
## gate (NelvarCache.gate): is_dead() (the column stands), state_text(), details(), thaw()
## (the column at once), solve() (the stones into the spouts).

signal woke
signal lifted

enum State { SILENT, HUM, OPEN }

const HUM_TIME := 1.5
## The Wanderer this near the vent's middle is in the column.
const COLUMN := 60.0
const WHISTLE := preload("res://assets/audio/sfx/pipe_whistle.wav")
const WAKE := preload("res://assets/audio/sfx/pipe_wake.wav")
const SIGH := preload("res://assets/audio/sfx/flight_land.tres")
## Each earth spout's tone (a chord), how loud and how far it carries.
const TONES: Array[float] = [1.0, 1.26, 1.5]
const WHISTLE_DB := -13.0
const WHISTLE_REACH := 1700.0
## How full the vent's basin is with every spout running, and how much each stopped one adds.
const FILL_DRY := 0.0
const FILL_STEP := 0.3

## The holes (global) and where each throws (on its stone island); the earth spouts (global)
## and which are stopped.
var holes := PackedVector2Array()
var landings := PackedVector2Array()
var sockets := PackedVector2Array()
var plugged: Array[bool] = []
## The plug stones (NelvarPlugStone), hole i's stone island's first.
var stones: Array = []
var state := State.SILENT
## A preview's (NelvarVisit.preview): silent and idle until release().
var held := false
## Where the geysers stand (the map's actors).
var stage: Node2D
## The vent's geyser, the holes' and the earth spouts.
var vent: NelvarGeyser
var geysers: Array[NelvarGeyser] = []
var spouts: Array[NelvarEarthSpout] = []
## Throws of the Wanderer so far (tests).
var thrown: int:
	get:
		var count := 0
		for geyser in geysers:
			count += geyser.thrown_player
		return count

var _whistles: Array[AudioStreamPlayer2D] = []
var _timer := 0.0
var _seed := 0


func setup(hole_points: PackedVector2Array, hole_landings: PackedVector2Array,
		socket_points: PackedVector2Array, appearance_seed: int) -> void:
	holes = hole_points
	landings = hole_landings
	sockets = socket_points
	plugged.clear()
	for i in sockets.size():
		plugged.append(false)
	_seed = appearance_seed


func _ready() -> void:
	var on: Node2D = stage if stage != null else get_parent()
	vent = _geyser(on, global_position, Vector2.INF, _seed, true)
	vent.name = "Vent"
	vent.flowing = false
	vent.fill = FILL_DRY
	for i in holes.size():
		var geyser := _geyser(on, holes[i], landings[i], _seed + 31 * (i + 1), false)
		geyser.name = "Hole%d" % i
		geysers.append(geyser)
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


## A geyser at `at` (global, onto the pixel grid) among the actors.
func _geyser(on: Node2D, at: Vector2, landing: Vector2, appearance_seed: int, big: bool) -> NelvarGeyser:
	var geyser := NelvarGeyser.new()
	geyser.position = on.to_local((at / NelvarGeyser.STEP).round() * NelvarGeyser.STEP)
	geyser.setup(landing, -1, appearance_seed, big)
	geyser.held = held
	on.add_child(geyser)
	return geyser


func release() -> void:
	if not held:
		return
	held = false
	vent.release()
	for geyser in geysers:
		geyser.release()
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


## Earth spout `index` stopped by a stone: its water and tone go, the vent sighs; the last one
## wakes the vent.
func plug(index: int) -> void:
	if plugged[index]:
		return
	plugged[index] = true
	_whistles[index].stop()
	spouts[index].stop()
	vent.fill = FILL_DRY + FILL_STEP * plugs()
	if is_inside_tree():
		NelvarOneShotSound.play(self, SIGH, global_position, -4.0 + plugs() * 2.0, 0.6, 0.05)
	if plugs() == sockets.size() and state == State.SILENT:
		state = State.HUM
		_timer = HUM_TIME
		if is_inside_tree():
			NelvarOneShotSound.play(self, WAKE, global_position, 0.0, 1.0, 0.1)


## The column at once (the console's /cache open).
func thaw() -> void:
	for i in sockets.size():
		if not plugged[i]:
			plugged[i] = true
			_whistles[i].stop()
			spouts[i].stop(true)
	_open()


## Every stone into an earth spout (the console's /cache solve): the vent wakes as in play.
func solve() -> void:
	for i in mini(stones.size(), sockets.size()):
		var stone: NelvarPlugStone = stones[i]
		if stone.state != NelvarPlugStone.State.SEATED and not plugged[i]:
			stone.seat(i)
			plug(i)


func solved_text() -> String:
	return "Камни в земляных гейзерах: жерло просыпается."


func state_text() -> String:
	if state == State.HUM:
		return "жерло просыпается"
	return "жерло молчит, заткнуто %d из %d земляных гейзеров" % [plugs(), sockets.size()]


## The console's /cache: each hole, each earth spout, each stone and each slit.
func details() -> Array[String]:
	var lines: Array[String] = []
	for i in holes.size():
		lines.append("Отверстие %d: %s — бросает на %s." % [i + 1, NelvarCommandTree.point(holes[i]),
			NelvarCommandTree.point(landings[i])])
	for i in sockets.size():
		lines.append("Земляной гейзер %d: %s — %s." % [i + 1, NelvarCommandTree.point(socket_at(i)),
			"заткнут" if plugged[i] else "бьёт"])
	var names := ["лежит", "катится", "в щели", "летит", "в земляном гейзере", "падает", "в облаках"]
	for stone: NelvarPlugStone in stones:
		lines.append("Камень %d: %s — %s (ямка %s)." % [stone.index + 1, NelvarCommandTree.point(stone.global_position),
			names[stone.state], NelvarCommandTree.point(stone.home)])
	for slit in get_tree().get_nodes_in_group(&"cache_slits"):
		lines.append("Щель %s: бросает на %s (остров %d)." % [NelvarCommandTree.point(slit.global_position),
			NelvarCommandTree.point(slit.landing), slit.target])
	return lines


func _open() -> void:
	if state == State.OPEN:
		return
	state = State.OPEN
	vent.shake = 0.0
	vent.fill = 1.0
	vent.flowing = true
	vent.surge()
	woke.emit()


func _physics_process(delta: float) -> void:
	if held:
		return
	if state == State.HUM:
		_timer -= delta
		vent.shake = 1.0 - _timer / HUM_TIME
		vent.fill = lerpf(FILL_DRY + FILL_STEP * sockets.size(), 1.0, vent.shake)
		if _timer <= 0.0:
			_open()
	var player := get_tree().get_first_node_in_group(&"player") as NelvarPlayer
	if player == null or state != State.OPEN:
		return
	if not player.is_dead() and not player.is_falling() and not player.is_airborne() \
			and player.global_position.distance_to(global_position) < COLUMN:
		lifted.emit()
