extends Node
## Autoload (FrameLog): a log of the frame times of every session played from a debug build
## (the editor's), to find afterwards where the game dropped frames or froze and on what.
## Read it with `python3 tools/frame_report.py`. Not kept by an exported release, headless
## runs, tests and benchmarks (GameSettings.persist off), unless they call begin().
##
## A file a session, user://perf/frames_<date>.jsonl, the newest KEPT stay. A JSON object a
## line, its kind in "k":
##   start   the machine, the screen, the commit
##   second  a second of the game (less where the map or the state changed): its frames, what they went on, what was on the map
##   hitch   one long frame in detail (at most HITCHES_A_SECOND, the longest)
##   event   a map entered, the pause, the curtain, the window's focus and the like
## All times are milliseconds, "t" is seconds from the start.
##
## A frame runs from one process_frame to the next, in phases:
##   wake     coroutines waiting for process_frame (a map made ahead is built there)
##   process  every _process()
##   late     after them: deferred calls, _draw(), timers, tweens, freed nodes
##   draw     the renderer, then the wait for the screen (VSync) or a busy GPU
##   out      outside of all this: input, area signals of the physics, the frame cap
##   physics  every _physics_process(); engine: the physics server and what was deferred
## The log must not drop frames itself: a frame is added to its second as it ends, and what is
## written then is done in small steps, one a frame (_jobs).
## `work` is the frame without its waits: what a slower machine would take longer over.
## Within process and physics the time is split between the map's nodes and the kinds of
## enemies by probes: a node standing last among another's children (an internal one, which
## get_children() does not show) takes the time since the probe before it.

const FOLDER := "user://perf"
const KEPT := 10
const HITCHES_A_SECOND := 5
## A hitch: a frame this many times longer than the screen (or the cap) asks, and no shorter
## than HITCH_WALL; or one with this much work in it, hidden by a fast machine.
const HITCH_BUDGETS := 1.5
const HITCH_WALL := 20.0
const HITCH_WORK := 10.0
## The renderer's own times come this many frames late (measured, Godot 4.8 on OpenGL).
const RENDER_LAG := 5
## The names kept in a line of the log, the longest first.
const TOP := 12
const FLUSH_SECONDS := 2
## Nodes of a map probed one by one, no more than this.
const MAP_PROBES := 60
const EARLIEST := -(1 << 30)
const LATEST := 1 << 30


## Takes the time since the probe before it for `label`.
class Probe:
	extends Node
	var label: StringName
	var log_node: Node

	func _process(_delta: float) -> void:
		log_node.mark(label)

	func _physics_process(_delta: float) -> void:
		log_node.mark(label)


## Before and after every other node.
class Edge:
	extends Node
	var log_node: Node
	var last := false

	func _process(_delta: float) -> void:
		log_node.on_edge(last)

	func _physics_process(_delta: float) -> void:
		log_node.on_physics_edge(last)


class Frame:
	var wall := 0
	var wake := 0
	var process := 0
	var late := 0
	var draw := 0
	var out := 0
	var physics := 0
	var engine := 0
	var steps := 0
	var log_time := 0
	## Of `draw`, the renderer's own work, and the GPU's time (milliseconds).
	var render := 0.0
	var gpu := 0.0
	var process_by := {}
	var physics_by := {}
	var spans := {}
	var notes: Array[String] = []
	var added := {}
	var added_count := 0
	var removed_count := 0
	var state := ""
	var map := ""
	var at := Vector2.ZERO
	var time := 0.0

	func waiting() -> float:
		return maxf(draw / 1000.0 - render, 0.0) + out / 1000.0

	func work() -> float:
		return maxf(wall / 1000.0 - waiting(), 0.0)


## The frames of a second so far, summed up.
class Second:
	var newest: Frame
	var walls := PackedFloat32Array()
	var works := PackedFloat32Array()
	var gpus := PackedFloat32Array()
	var totals := Frame.new()
	## The long ones.
	var slow: Array[Frame] = []

	func add(frame: Frame, budget: float) -> void:
		newest = frame
		var wall := frame.wall / 1000.0
		var work := frame.work()
		walls.append(wall)
		works.append(work)
		gpus.append(frame.gpu)
		if wall > maxf(budget * HITCH_BUDGETS, HITCH_WALL) or work > HITCH_WORK:
			slow.append(frame)
		totals.wake += frame.wake
		totals.process += frame.process
		totals.late += frame.late
		totals.draw += frame.draw
		totals.out += frame.out
		totals.physics += frame.physics
		totals.engine += frame.engine
		totals.steps += frame.steps
		totals.log_time += frame.log_time
		totals.render += frame.render
		totals.added_count += frame.added_count
		totals.removed_count += frame.removed_count
		_sum(totals.process_by, frame.process_by)
		_sum(totals.physics_by, frame.physics_by)
		_sum(totals.spans, frame.spans)

	## The frames the screen showed longer than it should: over HITCH_BUDGETS refreshes.
	func dropped(budget: float) -> int:
		var count := 0
		for wall in walls:
			if wall > budget * HITCH_BUDGETS:
				count += 1
		return count

	static func _sum(to: Dictionary, from: Dictionary) -> void:
		for key: Variant in from:
			to[key] = int(to.get(key, 0)) + int(from[key])


var _file: FileAccess
var _began := 0
var _viewport: RID
## The frame going on and the times in it (microseconds); those over, waiting for their
## render times.
var _frame: Frame
var _frame_start := 0
var _phase_start := 0
var _mark := 0
var _by := {}
var _step_end := 0
var _drawn := false
var _over: Array[Frame] = []
var _second := Second.new()
var _second_start := 0
## What is left to write, a step a frame.
var _jobs: Array[Callable] = []
## The screen's refresh rate, asked once a second: asking the system takes time.
var _rate := 0.0
var _since_flush := 0
var _seen := {}
## Enemies to be given their probe.
var _newcomers: Array[NelvarEnemy] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.is_debug_build() and DisplayServer.get_name() != "headless" and GameSettings.persist:
		begin(_new_path())


func _exit_tree() -> void:
	end()


## Starts a log in the file at `path`.
func begin(path: String) -> void:
	if _file != null:
		return
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		push_warning("FrameLog: cannot write %s" % path)
		return
	_began = Time.get_ticks_usec()
	_second_start = _began
	_second = Second.new()
	_rate = DisplayServer.screen_get_refresh_rate()
	_viewport = get_tree().root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_viewport, true)
	NelvarFrameSpans.on = true
	_write(_machine())
	for last: bool in [false, true]:
		var edge := Edge.new()
		edge.log_node = self
		edge.last = last
		edge.process_priority = LATEST if last else EARLIEST
		edge.process_physics_priority = edge.process_priority
		add_child(edge)
	# A map made ahead stands under GameFlow, so it is counted here.
	_probe(self, &"autoloads and the next map")
	get_tree().process_frame.connect(_on_process_frame)
	get_tree().physics_frame.connect(_on_physics_frame)
	get_tree().node_added.connect(_on_node_added)
	get_tree().node_removed.connect(_on_node_removed)
	RenderingServer.frame_pre_draw.connect(_on_pre_draw)
	RenderingServer.frame_post_draw.connect(_on_post_draw)
	GameFlow.location_activated.connect(_on_location_activated)


## Writes what is left and closes the log.
func end() -> void:
	if _file == null:
		return
	get_tree().process_frame.disconnect(_on_process_frame)
	get_tree().physics_frame.disconnect(_on_physics_frame)
	get_tree().node_added.disconnect(_on_node_added)
	get_tree().node_removed.disconnect(_on_node_removed)
	RenderingServer.frame_pre_draw.disconnect(_on_pre_draw)
	RenderingServer.frame_post_draw.disconnect(_on_post_draw)
	GameFlow.location_activated.disconnect(_on_location_activated)
	NelvarFrameSpans.on = false
	NelvarFrameSpans.take()
	for frame in _over:
		_second.add(frame, _budget())
	_over.clear()
	_write_second()
	while not _jobs.is_empty():
		_jobs.pop_front().call()
	_file.close()
	_file = null
	_frame = null
	for child in get_children(true):
		child.queue_free()


# --- The frame ---------------------------------------------------------------------------

func _on_process_frame() -> void:
	var now := Time.get_ticks_usec()
	if _frame != null:
		_close(now)
		_work_off()
	_frame = Frame.new()
	_drawn = false
	_step_end = 0
	_look_round()
	_give_probes()
	_frame_start = now
	_phase_start = Time.get_ticks_usec()
	_frame.log_time = _phase_start - now
	_mark = _phase_start
	_by = _frame.process_by


## The frame is over at `now`.
func _close(now: int) -> void:
	_frame.wall = now - _frame_start
	if _frame.steps > 0:
		_frame.engine += now - _step_end
	else:
		_frame.out = now - _phase_start
	var told := NelvarFrameSpans.take()
	_frame.spans = told[0]
	_frame.notes = told[1]
	_over.append(_frame)
	if _over.size() > RENDER_LAG:
		var ready: Frame = _over.pop_front()
		ready.render = RenderingServer.viewport_get_measured_render_time_cpu(_viewport)
		ready.gpu = RenderingServer.viewport_get_measured_render_time_gpu(_viewport)
		# A line is of one map and one state: the curtain's frames are not the game's.
		var newest := _second.newest
		if newest != null and (newest.state != ready.state or newest.map != ready.map):
			_write_second()
			_second_start = now
		_second.add(ready, _budget())
	if now - _second_start >= 1000000:
		_write_second()
		_second_start = now


func on_edge(last: bool) -> void:
	if _frame == null:
		return
	var now := Time.get_ticks_usec()
	if last:
		mark(&"drawn last")
		_frame.process = now - _phase_start
	else:
		_frame.wake = now - _phase_start
		_mark = now
	_phase_start = now


func _on_pre_draw() -> void:
	if _frame == null:
		return
	var now := Time.get_ticks_usec()
	_frame.late = now - _phase_start
	_phase_start = now


func _on_post_draw() -> void:
	if _frame == null or _drawn:
		return
	_drawn = true
	var now := Time.get_ticks_usec()
	_frame.draw = now - _phase_start
	_phase_start = now


func _on_physics_frame() -> void:
	if _frame == null:
		return
	var now := Time.get_ticks_usec()
	if _frame.steps == 0:
		_frame.out = now - _phase_start
	else:
		_frame.engine += now - _step_end
	_frame.steps += 1
	_phase_start = now
	_mark = now
	_by = _frame.physics_by


func on_physics_edge(last: bool) -> void:
	if _frame == null:
		return
	if last:
		_step_end = Time.get_ticks_usec()
		_frame.physics += _step_end - _phase_start
	else:
		mark(&"wake")


func mark(label: StringName) -> void:
	var now := Time.get_ticks_usec()
	_by[label] = int(_by.get(label, 0)) + now - _mark
	_mark = now


# --- Who is there --------------------------------------------------------------------------

func _probe(parent: Node, label: StringName, first := false) -> void:
	var probe := Probe.new()
	probe.label = label
	probe.log_node = self
	parent.add_child(probe, false, Node.INTERNAL_MODE_FRONT if first else Node.INTERNAL_MODE_BACK)


func _on_node_added(node: Node) -> void:
	if _frame == null or node is Probe:
		return
	_frame.added_count += 1
	var enemy := node as NelvarEnemy
	if enemy != null:
		_newcomers.append(enemy)
	var what: Variant = node.get_script()
	if what == null:
		what = node.get_class()
	_frame.added[what] = int(_frame.added.get(what, 0)) + 1


func _on_node_removed(_node: Node) -> void:
	if _frame != null:
		_frame.removed_count += 1


## Every enemy gets a probe for its kind (once: a map made ahead enters the tree twice).
func _give_probes() -> void:
	for enemy: Variant in _newcomers:
		if is_instance_valid(enemy) and not enemy.has_meta(&"frame_probe"):
			enemy.set_meta(&"frame_probe", true)
			_probe(enemy, StringName("enemy " + _kind(enemy)))
	_newcomers.clear()


static func _kind(enemy: Node) -> String:
	if not enemy.scene_file_path.is_empty():
		return enemy.scene_file_path.get_file().get_basename()
	return _name_of(enemy)


static func _name_of(what: Variant) -> String:
	if what is String:
		return what
	var script := (what.get_script() if what is Node else what) as Script
	if script == null:
		return (what as Node).get_class()
	if not script.get_global_name().is_empty():
		return script.get_global_name()
	return script.resource_path.get_file() if not script.resource_path.is_empty() else "inner class"


func _on_location_activated(map: NelvarLocation) -> void:
	_event("map", {"map": _map_name(map), "seed": map.world_seed,
		"number": map.visit.number + 1 if map.visit != null else 0,
		"wanderer": String(map.visit.run.wanderer) if map.visit != null else ""})
	if map.has_meta(&"frame_probe"):
		return
	map.set_meta(&"frame_probe", true)
	_probe(map, &"map script", true)
	var count := 0
	for child in map.get_children():
		if count >= MAP_PROBES:
			break
		count += 1
		var label := String(child.name)
		_probe(child, StringName(_name_of(child) if label.begins_with("@") else label))
	_probe(map, &"map: added in play")
	_probe(map.player, &"player")
	if map.enemy_spawner != null:
		_probe(map.enemy_spawner, &"spawner", true)
		_probe(map.enemy_spawner, &"spawner: the rest")


static func _map_name(map: NelvarLocation) -> String:
	return String(map.definition.id) if map.definition != null else String(map.name)


## Where the game is, for this frame's line; what changed since the last one is an event.
func _look_round() -> void:
	var map := GameFlow.location
	if is_instance_valid(map) and is_instance_valid(map.player):
		_frame.map = _map_name(map)
		_frame.at = map.player.global_position
	var state := "menu"
	if GameFlow.busy:
		state = "curtain"
	elif get_tree().paused:
		state = "paused"
	elif not _frame.map.is_empty():
		state = "play"
	_frame.state = state
	_frame.time = (Time.get_ticks_usec() - _began) / 1000000.0
	_tell(&"state", state)
	_tell(&"focused", GameSettings.is_window_focused())
	_tell(&"next map", "being made" if GameFlow.is_foreseeing() \
		else "ready" if GameFlow.has_preview() else "none")


func _tell(what: StringName, value: Variant) -> void:
	if _seen.get(what) == value:
		return
	_seen[what] = value
	_event(what, {"value": value})


# --- The file ------------------------------------------------------------------------------

func _event(what: StringName, more: Dictionary) -> void:
	var line := {"k": "event", "t": snappedf((Time.get_ticks_usec() - _began) / 1000000.0, 0.01),
		"what": String(what)}
	line.merge(more)
	_write(line)


func _write(line: Dictionary) -> void:
	_file.store_line(JSON.stringify(line, "", false))


## The steps of the writing: one a frame, more only when frames are so few that they pile up.
func _work_off() -> void:
	for _i in mini(1 + _jobs.size() / 16, _jobs.size()):
		_jobs.pop_front().call()


## The second is over: a step for its line's numbers, one for what is on the map, one for
## writing it, then one for each long frame.
func _write_second() -> void:
	var second := _second
	if second.newest == null:
		return
	_second = Second.new()
	var budget := _budget()
	var line := {}
	_jobs.append(func() -> void: line.merge(_summary(second, budget)))
	_jobs.append(func() -> void: line.merge(_census(second.newest)))
	_jobs.append(_write.bind(line))
	if not second.slow.is_empty():
		_jobs.append(func() -> void:
			second.slow.sort_custom(func(a: Frame, b: Frame) -> bool: return a.wall > b.wall))
		for i in mini(second.slow.size(), HITCHES_A_SECOND):
			_jobs.append(func() -> void: _write_hitch(second.slow[i], budget))
	_jobs.append(func() -> void: _rate = DisplayServer.screen_get_refresh_rate())
	_since_flush += 1
	if _since_flush >= FLUSH_SECONDS:
		_since_flush = 0
		_jobs.append(_flush)


func _flush() -> void:
	_file.flush()


func _summary(second: Second, budget: float) -> Dictionary:
	var count := second.walls.size()
	var newest := second.newest
	var totals := second.totals
	return {"k": "second", "t": snappedf(newest.time, 0.01), "map": newest.map,
		"state": newest.state, "frames": count, "budget": snappedf(budget, 0.1),
		"drops": second.dropped(budget),
		"wall": _spread(second.walls), "work": _spread(second.works), "gpu": _spread(second.gpus),
		"phases": _phases(totals, count), "by": _top_by(totals, count),
		"spans": _top(totals.spans, count), "hitches": second.slow.size(),
		"added": totals.added_count, "removed": totals.removed_count}


func _write_hitch(frame: Frame, budget: float) -> void:
	var added := {}
	for what: Variant in frame.added:
		var label := _name_of(what)
		added[label] = int(added.get(label, 0)) + int(frame.added[what]) * 1000
	_write({"k": "hitch", "t": snappedf(frame.time, 0.001), "map": frame.map, "state": frame.state,
		"wall": snappedf(frame.wall / 1000.0, 0.01), "work": snappedf(frame.work(), 0.01),
		"gpu": snappedf(frame.gpu, 0.01), "budget": snappedf(budget, 0.1), "phases": _phases(frame, 1), "steps": frame.steps,
		"by": _top_by(frame, 1), "spans": _top(frame.spans, 1), "notes": frame.notes,
		"added": frame.added_count, "removed": frame.removed_count, "added_what": _top(added, 1),
		"at": [roundi(frame.at.x), roundi(frame.at.y)]})


## What is on the map and in the engine now.
func _census(frame: Frame) -> Dictionary:
	var enemies := {}
	for enemy in get_tree().get_nodes_in_group(&"enemies"):
		var kind := _kind(enemy)
		enemies[kind] = int(enemies.get(kind, 0)) + 1
	var census := {"enemies": enemies, "at": [roundi(frame.at.x), roundi(frame.at.y)],
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"bodies": int(Performance.get_monitor(Performance.PHYSICS_2D_ACTIVE_OBJECTS)),
		"pairs": int(Performance.get_monitor(Performance.PHYSICS_2D_COLLISION_PAIRS)),
		"memory_mb": roundi(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0),
		"video_mb": roundi(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)}
	var map := GameFlow.location
	if is_instance_valid(map) and is_instance_valid(map.player):
		census["zoom"] = snappedf(map.player.camera.zoom.x, 0.01)
		census["painting"] = map.is_painting()
	return census


## Milliseconds a frame, over `count` frames.
static func _phases(frame: Frame, count: int) -> Dictionary:
	var scale := 1000.0 * count
	return {"wake": snappedf(frame.wake / scale, 0.01), "process": snappedf(frame.process / scale, 0.01),
		"late": snappedf(frame.late / scale, 0.01), "draw": snappedf(frame.draw / scale, 0.01),
		"render": snappedf(frame.render / count, 0.01), "out": snappedf(frame.out / scale, 0.01),
		"physics": snappedf(frame.physics / scale, 0.01), "engine": snappedf(frame.engine / scale, 0.01),
		"log": snappedf(frame.log_time / scale, 0.01)}


## The nodes that took the most, process and physics apart.
static func _top_by(frame: Frame, count: int) -> Dictionary:
	var all := {}
	for label: StringName in frame.process_by:
		all["process: " + label] = frame.process_by[label]
	for label: StringName in frame.physics_by:
		all["physics: " + label] = frame.physics_by[label]
	return _top(all, count)


static func _top(usec: Dictionary, count: int) -> Dictionary:
	var keys := usec.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return usec[a] > usec[b])
	var top := {}
	for key: Variant in keys.slice(0, TOP):
		var time := snappedf(usec[key] / 1000.0 / count, 0.01)
		if time <= 0.0:
			break
		top[String(key)] = time
	return top


static func _spread(values: PackedFloat32Array) -> Dictionary:
	var sorted := values.duplicate()
	sorted.sort()
	var total := 0.0
	for value in values:
		total += value
	return {"avg": snappedf(total / values.size(), 0.01),
		"p95": snappedf(sorted[int(values.size() * 0.95)], 0.01),
		"max": snappedf(sorted[values.size() - 1], 0.01)}


## Milliseconds a frame may take: the screen's refresh, or the frame cap when that is longer.
func _budget() -> float:
	var budget := 1000.0 / _rate if _rate > 0.0 else 1000.0 / 60.0
	return maxf(budget, 1000.0 / Engine.max_fps) if Engine.max_fps > 0 else budget


static func _machine() -> Dictionary:
	var output := []
	OS.execute("git", ["-C", ProjectSettings.globalize_path("res://"), "describe", "--always", "--dirty"], output)
	var window := DisplayServer.window_get_size()
	return {"k": "start", "date": Time.get_datetime_string_from_system(),
		"commit": String(output[0]).strip_edges() if not output.is_empty() else "",
		"engine": Engine.get_version_info()["string"], "cpu": OS.get_processor_name(),
		"cores": OS.get_processor_count(), "gpu": RenderingServer.get_video_adapter_name(),
		"painters": NelvarPaintQueue.threads, "window": [window.x, window.y],
		"refresh": DisplayServer.screen_get_refresh_rate(), "vsync": GameSettings.vsync,
		"max_fps": GameSettings.max_fps, "debugger": EngineDebugger.is_active(), "physics_rate": Engine.physics_ticks_per_second}


## A new session's file; the oldest past KEPT go.
static func _new_path() -> String:
	var old := Array(DirAccess.get_files_at(FOLDER)).filter(func(file: String) -> bool:
		return file.begins_with("frames_") and file.ends_with(".jsonl")) \
		if DirAccess.dir_exists_absolute(FOLDER) else []
	old.sort()
	while old.size() >= KEPT:
		DirAccess.remove_absolute(FOLDER.path_join(old.pop_front()))
	return FOLDER.path_join("frames_%s.jsonl" % Time.get_datetime_string_from_system().replace(":", "."))
