class_name NelvarSleepingGeyser
extends Node2D
## The volcano's Тайник puzzle (NelvarCraterData.Cache, GDD §3.9), drawn on the rock: the
## sleeping geyser, the two webs of glowing veins from the hot cracks at the rock's edge, the
## vents whistling steam out of them, and the islet's own geyser back.
##
## The geyser's pressure leaks out of the vents on its own web. Every one of them stopped by a
## slag plug (NelvarSlagPlug), the veins flare, the plugs lock and after WAKE_DELAY the geyser
## wakes (`woke`): from then on it and the islet's geyser erupt every `period` (warning as the
## rim's do) and each throws whoever stands in its mouth onto the other place (on the islet,
## on the rock), unhurt. A vent of the other web stopped changes nothing at the geyser.
## Feedback: each vent of the geyser's web stopped, its trunk glows brighter and pulses
## faster toward it, the rumble under the rock swells, it steams harder; a vein whose vent is
## stopped goes dark (no flow).
##
## For NelvarCache (`gate`, the console): is_dead() once awake, health_share() the share of
## the geyser's vents still open, thaw() wakes it at once, solve() puts plugs in its vents.

signal woke
signal solved_now

const STEP := NelvarFireData.PIXEL
## The rumble swells this long after the last vent that matters is stopped, then it wakes.
const WAKE_DELAY := 1.6
## The woken geysers: warning and eruption (as the rim's), the throw's time and height.
const WARN := 1.5
const BURST := 0.9
const THROW_TIME := 1.3
const THROW_HEIGHT := 96.0
## Seconds between puffs of an open vent.
const VENT_STEAM := 0.24
## Drawn and animated only while the player is this near.
const NEAR := 1300.0
## Pulses run along the veins this far apart.
const PULSE_GAP := 40.0
const VEIN_DARK := Color8(58, 26, 22)
const VEIN_WARM := Color8(176, 56, 30)
const VEIN_HOT := Color8(255, 170, 70)
const VEIN_WHITE := Color8(255, 236, 170)
const CRUST := Color8(36, 22, 22)
const SULFUR := Color8(214, 190, 70)
const SULFUR_DIM := Color8(150, 126, 60)
const HOLE := Color8(16, 10, 12)
const MOUTH := Color8(132, 118, 108)
const MOUTH_LIT := Color8(170, 156, 140)
const STEAM := Color(0.92, 0.9, 0.88, 0.8)
const WHISTLE := preload("res://assets/audio/sfx/vent_whistle.wav")
const RUMBLE := preload("res://assets/audio/sfx/giant_rumble.wav")
const WAKE_SOUND := preload("res://assets/audio/sfx/geyser_wake.wav")
const BURST_SOUND := preload("res://assets/audio/sfx/giant_steam.tres")

var spec: NelvarCraterData.Cache
## The map's columns of steam and sparks (null in a bare scene).
var geysers: NelvarGeysers
var embers: NelvarEmbers
var plugs: Array[NelvarSlagPlug] = []
## Seconds between the woken geysers' eruptions.
var period := 5.0
## A preview's (NelvarVisit.preview): silent and still until release().
var held := false
## Per vent: the plug in it (-1: open).
var stopped: Array[int] = []
var solved := false
var awake := false
## Eruptions of the woken geysers so far, throws (tests).
var eruptions := 0
var throws := 0

var _time := 0.0
var _wake_in := -1.0
var _clock := 0.0
var _flash := 0.0
var _stage := PackedInt32Array([0, 0])
var _steam := PackedFloat32Array()
var _whistles: Array[AudioStreamPlayer2D] = []
var _rumble: AudioStreamPlayer2D
## Per vein: its cells (world corners) in order from its source's side, how far along each is,
## the vein it branches off (-1: from a source).
var _cells: Array[PackedVector2Array] = []
var _along: Array[PackedFloat32Array] = []
var _parent := PackedInt32Array()
var _live_total := 0


func setup(cache: NelvarCraterData.Cache, slag: Array[NelvarSlagPlug]) -> void:
	spec = cache
	plugs = slag
	stopped.resize(spec.vents.size())
	stopped.fill(-1)
	_steam.resize(spec.vents.size())
	for i in _steam.size():
		_steam[i] = randf() * VENT_STEAM
	_live_total = spec.live.count(true)
	for i in plugs.size():
		var plug := plugs[i]
		plug.puzzle = self
		plug.seated.connect(_on_seated.bind(i))
		plug.unseated.connect(_on_unseated)
	_raster()


func _ready() -> void:
	z_index = -1
	for i in spec.vents.size():
		var whistle := AudioStreamPlayer2D.new()
		var loop := WHISTLE.duplicate() as AudioStreamWAV
		loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loop.loop_end = loop.data.size() / 2
		whistle.stream = loop
		whistle.bus = &"SFX"
		whistle.volume_db = -14.0
		whistle.max_distance = 520.0
		whistle.attenuation = 1.8
		whistle.pitch_scale = 0.9 + 0.05 * i
		whistle.position = spec.vents[i]
		add_child(whistle)
		_whistles.append(whistle)
	_rumble = AudioStreamPlayer2D.new()
	var rumble := RUMBLE.duplicate() as AudioStreamWAV
	rumble.loop_mode = AudioStreamWAV.LOOP_FORWARD
	rumble.loop_end = rumble.data.size() / 2
	_rumble.stream = rumble
	_rumble.bus = &"SFX"
	_rumble.max_distance = 900.0
	_rumble.position = spec.geyser
	add_child(_rumble)
	_sounds()


## The preview became the map played: it is heard and its plugs roll.
func release() -> void:
	if not held:
		return
	held = false
	for plug in plugs:
		plug.release()
	_sounds()


## The pixels of each vein, in order along it, and which vein each one branches off.
func _raster() -> void:
	_cells.clear()
	_along.clear()
	_parent.resize(spec.veins.size())
	for k in spec.veins.size():
		var line := spec.veins[k]
		var cells := PackedVector2Array()
		var along := PackedFloat32Array()
		var seen := {}
		var walked := 0.0
		for i in line.size() - 1:
			var a := line[i]
			var b := line[i + 1]
			var steps := maxi(1, ceili(a.distance_to(b) / (STEP * 0.5)))
			for s in steps:
				var p := a.lerp(b, float(s) / steps)
				var cell := Vector2i((p / STEP).floor())
				if not seen.has(cell):
					seen[cell] = true
					cells.append(Vector2(cell) * STEP)
					along.append(walked + a.distance_to(p))
			walked += a.distance_to(b)
		_cells.append(cells)
		_along.append(along)
		_parent[k] = -1
		for j in k:
			if spec.vein_live[j] != spec.vein_live[k]:
				continue
			for p in spec.veins[j]:
				if p.distance_to(line[0]) < 1.0:
					_parent[k] = j
					break
			if _parent[k] >= 0:
				break


func _sounds() -> void:
	if held or not is_inside_tree():
		return
	for i in _whistles.size():
		var open := stopped[i] < 0
		if open and not _whistles[i].playing:
			_whistles[i].play()
		elif not open and _whistles[i].playing:
			_whistles[i].stop()
	if awake:
		_rumble.stop()
		return
	_rumble.volume_db = -30.0 + 18.0 * _share_stopped()
	if not _rumble.playing:
		_rumble.play()


## The share of the geyser's vents stopped.
func _share_stopped() -> float:
	return 1.0 - health_share()


# --- What the plugs and the console ask ------------------------------------------------

func on_rock(point: Vector2) -> bool:
	return point.distance_to(spec.rock) < spec.rock_radius - 6.0


func vent_at(index: int) -> Vector2:
	return spec.vents[index]


## The nearest open vent within `reach` of the point, or -1.
func free_vent_near(point: Vector2, reach: float) -> int:
	var best := -1
	var best_gap := reach
	for i in spec.vents.size():
		var gap := point.distance_to(spec.vents[i])
		if stopped[i] < 0 and gap < best_gap:
			best = i
			best_gap = gap
	return best


func is_dead() -> bool:
	return awake


## The share of the geyser's own vents still open (1 untouched, 0 all stopped).
func health_share() -> float:
	if _live_total == 0:
		return 0.0
	var open := 0
	for i in spec.vents.size():
		if spec.live[i] and stopped[i] < 0:
			open += 1
	return float(open) / _live_total


## The console's /cache: what still keeps the way closed.
func state_text() -> String:
	var open := roundi(health_share() * _live_total)
	if solved:
		return "отдушины заткнуты, гейзер вот-вот проснётся"
	return "гейзер спит, открыто отдушин его жил: %d из %d" % [open, _live_total]


## The console's /cache solve: what it did.
func solved_text() -> String:
	return "Глыбы в отдушинах гейзера: он сейчас проснётся."


## Wakes it now, whatever its vents (the console's /cache open).
func thaw() -> void:
	if awake:
		return
	_solve_now()
	_wake()


## Plugs into every vent of the geyser's web (the console's /cache solve): it then wakes by
## itself.
func solve() -> void:
	if solved:
		return
	for i in spec.vents.size():
		if not spec.live[i] or stopped[i] >= 0:
			continue
		var free: NelvarSlagPlug = null
		for plug in plugs:
			if plug.vent < 0 or not spec.live[plug.vent]:
				free = plug
				if plug.vent < 0:
					break
		if free != null:
			free.state = NelvarSlagPlug.State.REST
			free.visible = true
			free.modulate.a = 1.0
			free.seat(i)


func _on_seated(vent: int, plug: int) -> void:
	stopped[vent] = plug
	_sounds()
	if solved or health_share() > 0.0:
		return
	_solve_now()
	_wake_in = WAKE_DELAY
	_rumble.volume_db = -6.0


func _on_unseated(vent: int) -> void:
	if vent >= 0 and vent < stopped.size():
		stopped[vent] = -1
	_sounds()


func _solve_now() -> void:
	solved = true
	_flash = 1.0
	for plug in plugs:
		plug.locked = true
	solved_now.emit()


func _wake() -> void:
	_wake_in = -1.0
	awake = true
	_time = 0.0
	_flash = 1.0
	if is_inside_tree():
		NelvarOneShotSound.play(get_parent(), WAKE_SOUND, spec.geyser, 2.0, 1.0, 0.0)
	if geysers != null:
		geysers.erupt_at(spec.geyser)
		geysers.erupt_at(spec.geyser + Vector2(0.0, -6.0))
	if embers != null:
		embers.burst(spec.geyser, 24, 1.8)
	_sounds()
	woke.emit()


# --- Every frame -------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if held:
		return
	if _wake_in >= 0.0:
		_wake_in -= delta
		if _wake_in < 0.0:
			_wake()
	if not awake:
		return
	_time += delta
	var player := get_tree().get_first_node_in_group(&"player") as NelvarPlayer
	for g in 2:
		var at := spec.geyser if g == 0 else spec.back
		var stage := stage_of(g)
		if stage == 2 and _stage[g] != 2:
			eruptions += 1
			if geysers != null:
				geysers.erupt_at(at)
			if embers != null:
				embers.burst(at, 12, 1.4)
			NelvarOneShotSound.play(get_parent(), BURST_SOUND, at, -6.0, 0.9, 0.1)
		if stage == 2 and player != null and not player.is_airborne() and not player.is_falling() \
				and player.global_position.distance_to(at) < spec.geyser_radius + NelvarPlayer.BODY_RADIUS:
			var target := spec.landing if g == 0 else spec.return_landing
			player.launch((target - player.global_position) / THROW_TIME, THROW_HEIGHT, THROW_TIME)
			throws += 1
		_stage[g] = stage


## The woken geyser `g` (0 the rock's, 1 the islet's): 0 at rest, 1 warning, 2 erupting.
func stage_of(g: int) -> int:
	if not awake:
		return 0
	var c := fposmod(_time + (0.0 if g == 0 else period * 0.5), period)
	if c >= period - BURST:
		return 2
	if c >= period - BURST - WARN:
		return 1
	return 0


func _progress_of(g: int) -> float:
	var c := fposmod(_time + (0.0 if g == 0 else period * 0.5), period)
	match stage_of(g):
		2:
			return (c - (period - BURST)) / BURST
		1:
			return (c - (period - BURST - WARN)) / WARN
	return 0.0


func _process(delta: float) -> void:
	_flash = maxf(_flash - delta * 0.6, 0.0)
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if held or player == null or player.global_position.distance_to(spec.rock) > NEAR \
			and player.global_position.distance_to(spec.islet) > NEAR:
		return
	_clock += delta
	for i in spec.vents.size():
		if stopped[i] >= 0:
			continue
		_steam[i] -= delta
		if _steam[i] <= 0.0:
			_steam[i] = VENT_STEAM * randf_range(0.7, 1.3)
			NelvarPixelBurst.spawn(get_parent(), spec.vents[i] + Vector2.UP * 4.0, STEAM, 2,
				Vector2(30.0, 70.0), 0.7, 24.0, -90.0)
	if awake:
		if geysers != null:
			geysers.pour(spec.geyser, stage_of(0), _progress_of(0), delta)
			geysers.pour(spec.back, stage_of(1), _progress_of(1), delta)
	elif randf() < delta * (0.6 + 4.0 * _share_stopped()):
		# Asleep, it breathes a little steam, harder the more of its vents are stopped.
		NelvarPixelBurst.spawn(get_parent(), spec.geyser + Vector2.UP * 4.0, STEAM,
			1 + roundi(3.0 * _share_stopped()), Vector2(30.0, 60.0 + 90.0 * _share_stopped()), 0.9, 20.0, -80.0)
	queue_redraw()


# --- Drawing -------------------------------------------------------------------------

func _cell(at: Vector2, color: Color) -> void:
	draw_rect(Rect2(at, Vector2(STEP, STEP)), color)


func _px(center: Vector2, x: int, y: int, color: Color) -> void:
	var corner := (center / STEP).floor() * STEP
	draw_rect(Rect2(corner + Vector2(x, y) * STEP, Vector2(STEP, STEP)), color)


## Whether vein `k` carries flow: to an open vent, or on to a branch that does.
func _flows(k: int) -> bool:
	var vent := spec.vein_vent[k]
	if vent >= 0 and stopped[vent] < 0:
		return true
	for j in _parent.size():
		if _parent[j] == k and _flows(j):
			return true
	return false


func _draw() -> void:
	var share := _share_stopped()
	# The hot cracks at the rock's edge the veins come from.
	for source in spec.sources:
		for x in range(-2, 3):
			for y in range(-1, 2):
				if absi(x) + absi(y) > 2:
					continue
				var hot := 0.6 + 0.4 * sin(_clock * 4.0 + x * 1.7 + y)
				_px(source, x, y, VEIN_WARM.lerp(VEIN_HOT, hot) if absi(x) + absi(y) < 2 else CRUST)
	for k in _cells.size():
		var trunk := spec.vein_live[k] and spec.vein_vent[k] < 0
		var flowing := trunk or _flows(k)
		var heat := (0.3 + 0.7 * share) if trunk else (0.62 if flowing else 0.1)
		heat = minf(heat + _flash, 1.0)
		var speed := (30.0 + 80.0 * share) if trunk else 55.0
		var cells := _cells[k]
		var along := _along[k]
		for i in cells.size():
			var color := VEIN_DARK.lerp(VEIN_WARM, clampf(heat * 1.4, 0.0, 1.0))
			if heat > 0.6:
				color = color.lerp(VEIN_HOT, (heat - 0.6) / 0.4)
			if flowing and fposmod(along[i] - _clock * speed, PULSE_GAP) < STEP * 1.5:
				color = color.lerp(VEIN_WHITE, 0.45 + 0.4 * heat)
			_cell(cells[i] + Vector2(0.0, STEP), CRUST)
			_cell(cells[i], color)
	for i in spec.vents.size():
		var vent := spec.vents[i]
		var open := stopped[i] < 0
		for x in range(-3, 4):
			for y in range(-2, 3):
				var d := Vector2(x, y * 1.4).length()
				if d > 3.4:
					continue
				if d < 1.9:
					_px(vent, x, y, HOLE if open else CRUST)
				else:
					_px(vent, x, y, SULFUR if open else SULFUR_DIM)
	_mouth(spec.geyser, 5, 0 if not awake else 1 + stage_of(0), share)
	_mouth(spec.back, 4, 0 if not awake else 1 + stage_of(1), 0.0)


## A geyser's mouth `size` art pixels across: asleep a dry cracked ring round a dark throat
## (warming as `share` of its vents are stopped); awake its throat glows, brighter warning
## and erupting.
func _mouth(at: Vector2, size: int, stage: int, share: float) -> void:
	for x in range(-size, size + 1):
		for y in range(-size, size + 1):
			var d := Vector2(x, y * 1.3).length()
			if d > size + 0.4:
				continue
			if d > size - 1.6:
				_px(at, x, y, MOUTH_LIT if y < 0 else MOUTH)
			elif stage == 0:
				var warm := share * (1.0 - d / size) * (0.7 + 0.3 * sin(_clock * 3.0))
				_px(at, x, y, HOLE.lerp(VEIN_WARM, warm))
			else:
				var glow := 0.5 if stage == 1 else (0.75 if stage == 2 else 1.0)
				_px(at, x, y, VEIN_WARM.lerp(VEIN_HOT, glow * (1.0 - d / (size + 1.0))))
