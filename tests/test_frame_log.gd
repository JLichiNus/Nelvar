extends "res://tests/support/nelvar_test.gd"
## The frame log (FrameLog): kept by no test by itself; begun by hand, it puts a frozen frame
## down as a hitch with the node that froze it, the time told by NelvarFrameSpans and the
## nodes that came, writes the seconds, and leaves nothing behind once it is over.
## Run: godot --headless --path . --script tests/test_frame_log.gd

const FREEZE_MS := 60


class Freezer:
	extends Node
	var left := 0

	func _process(_delta: float) -> void:
		if left <= 0:
			return
		left -= 1
		var since := Time.get_ticks_usec()
		OS.delay_msec(FREEZE_MS)
		NelvarFrameSpans.spent(&"test freeze", since)
		NelvarFrameSpans.note("frozen")
		for _i in 7:
			add_child(Timer.new())


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var frame_log := root.get_node(^"FrameLog")
	_check(not NelvarFrameSpans.on, "A test keeps a frame log by itself")
	var children := frame_log.get_child_count(true)
	var path := OS.get_temp_dir().path_join("nelvar_frame_log_%d.jsonl" % OS.get_process_id())
	frame_log.begin(path)
	var freezer := Freezer.new()
	root.add_child(freezer)
	# Below the autoloads' probe, like a map's own nodes.
	frame_log.call("_probe", freezer, &"freezer")
	await create_timer(0.3).timeout
	freezer.left = 1
	await create_timer(1.2).timeout
	frame_log.end()
	await process_frame

	var kinds := {}
	var frozen: Dictionary = {}
	var drops := 0
	for text in FileAccess.get_file_as_string(path).split("\n", false):
		var line: Dictionary = JSON.parse_string(text)
		kinds[line["k"]] = int(kinds.get(line["k"], 0)) + 1
		drops += int(line.get("drops", 0))
		if line["k"] == "hitch" and line["notes"].has("frozen"):
			frozen = line
	DirAccess.remove_absolute(path)
	_check(kinds.get("start") == 1 and kinds.get("second", 0) >= 2, "Lines missing: %s" % kinds)
	_check(drops >= 1, "The frozen frame is not counted as dropped")
	_check(not frozen.is_empty(), "The frozen frame is no hitch: %s" % kinds)
	if not frozen.is_empty():
		_check(frozen["wall"] >= FREEZE_MS and frozen["work"] >= FREEZE_MS and frozen["phases"]["process"] >= FREEZE_MS,
			"The freeze is not in the frame's process: %s" % frozen)
		_check(frozen["by"].get("process: freezer", 0.0) >= FREEZE_MS, "Not the frozen node's: %s" % frozen["by"])
		_check(frozen["spans"].get("test freeze", 0.0) >= FREEZE_MS, "The time told is lost: %s" % frozen["spans"])
		_check(frozen["added_what"].get("Timer") == 7.0, "The nodes that came are lost: %s" % frozen["added_what"])
	_check(not NelvarFrameSpans.on and frame_log.get_child_count(true) == children, "The log left something behind")
	_finish("%d frame log checks." % _checks)
