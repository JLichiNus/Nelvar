extends SceneTree
## Every test of docs/DEVELOPMENT.md §Tests, several at once, each in its own Godot
## process (they all quit with their own exit code), and a summary at the end.
##
## Run: godot --headless --path . --script tests/run_all.gd
##      ... -- --only=void,cave     only these (names without "test_")
##      ... -- --logs=/some/dir     every test's full output saved there
##      ... -- --timeout=600        seconds a test may run before it is killed
##      ... -- --parallel=1         tests running at once (PARALLEL by default)
## Exit code 0 if every test passed.

## [test, its arguments, seconds it may run]: the defaults of §Tests. A test that runs
## longer is killed and fails (a parse error in a --script run hangs Godot forever).
## "void/walks1" is a part of test_void.gd run as a test of its own, so that a long test
## runs in several processes at once; --only=void takes all its parts.
const TESTS := [
	["world", ["--seeds=100"], 300],
	["terrain", [], 120],
	["forest", [], 120],
	["props", [], 120],
	["void", ["--seeds=50", "--walks=0"], 300],
	["void/walks1", ["--seeds=0", "--fights=0", "--first-walk=0", "--walks=2"], 300],
	["void/walks2", ["--seeds=0", "--fights=0", "--first-walk=2", "--walks=2"], 300],
	["void/walks3", ["--seeds=0", "--fights=0", "--first-walk=4", "--walks=2"], 300],
	["crater", ["--seeds=30"], 300],
	["cave", ["--seeds=6"], 300],
	["thicket", ["--seeds=6"], 300],
	["mutations", [], 120],
	["shed", ["--seeds=3"], 120],
	["version_mark", ["--seeds=3"], 120],
	["nest", ["--seeds=3"], 120],
	["cache", ["--seeds=4"], 180],
	["cache_volcano", ["--seeds=4"], 180],
	["cache_islands", ["--seeds=4"], 180],
	["cache_thicket", ["--seeds=4"], 180],
	["locations", [], 120],
	["console", [], 120],
	["flow", [], 120],
	["eruption", [], 120],
	["crevasse", [], 120],
	["agaric", [], 120],
	["collapse", [], 120],
	["whistler", [], 120],
	["runner", [], 120],
	["butterfly", [], 120],
	["mosquito", [], 120],
	["shark", [], 120],
	["pterodactyl", [], 120],
	["salamander", [], 120],
	["spider", [], 120],
	["mushroom", [], 120],
	["rhino_beetle", [], 120],
	["fire_giant", [], 120],
	["frozen_beast", [], 120],
	["sky_jelly", [], 120],
	["icicler", [], 120],
	["skater", [], 120],
	["cloud_ray", [], 120],
	["shield_bearer", [], 120],
	["snowballs", [], 120],
	["hopper", [], 120],
	["spawner", [], 60],
	["art_warmer", [], 60],
	["paint_queue", [], 60],
	["frame_log", [], 60],
	["ants", [], 120],
	["threat", [], 120],
	["devourer", [], 120],
	["sculptor", [], 120],
	["frostbound", [], 120],
	["settings", [], 120],
	["ui", [], 120],
]

## Tests running at once without --parallel.
const PARALLEL := 30
## Lines of a failed test's output shown in the summary.
const TAIL_LINES := 25
## Milliseconds between looks at the running tests when none of them printed anything.
const POLL_MS := 50
## A test whose script did not compile: Godot will not quit by itself, so it is killed at once.
const SCRIPT_FAILED := "Failed to load script \"res://tests/"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var only := PackedStringArray()
	var logs := ""
	var timeout := 0
	var parallel := PARALLEL
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			only = argument.trim_prefix("--only=").split(",", false)
		elif argument.begins_with("--logs="):
			logs = argument.trim_prefix("--logs=")
		elif argument.begins_with("--timeout="):
			timeout = argument.trim_prefix("--timeout=").to_int()
		elif argument.begins_with("--parallel="):
			parallel = maxi(1, argument.trim_prefix("--parallel=").to_int())
	if not logs.is_empty():
		DirAccess.make_dir_recursive_absolute(logs)
	var project := ProjectSettings.globalize_path("res://")
	var godot := _godot_command()
	var queue: Array[Array] = []
	for entry: Array in TESTS:
		if only.is_empty() or only.has(entry[0]) or only.has(_script(entry[0])):
			queue.append(entry)
	var rows: Array[String] = []
	var failed: Array[String] = []
	var running: Array[Dictionary] = []
	var started := Time.get_ticks_msec()
	while not queue.is_empty() or not running.is_empty():
		while running.size() < parallel and not queue.is_empty():
			var entry: Array = queue.pop_front()
			var arguments := godot.slice(1)
			arguments.append_array(["--headless", "--path", project,
				"--script", "res://tests/test_%s.gd" % _script(entry[0]), "--"])
			arguments.append_array(entry[1])
			running.append(_start(entry[0], godot[0], arguments,
				timeout if timeout > 0 else entry[2]))
		var read_any := false
		for job: Dictionary in running.duplicate():
			read_any = _poll(job) or read_any
			if not job.done:
				continue
			running.erase(job)
			var ok := _report(job, logs, rows)
			if not ok:
				failed.append(job.test)
		if not read_any:
			OS.delay_msec(POLL_MS)
	print("\n%d tests in %.0f s · %s" % [rows.size(), float(Time.get_ticks_msec() - started) / 1000.0,
		"all passed" if failed.is_empty() else "failed: " + ", ".join(failed)])
	quit(0 if failed.is_empty() and not rows.is_empty() else 1)


## The program that started this Godot and its arguments before Godot's own: [program,
## arguments...]. Usually just the executable, but Godot run through the dynamic loader
## (`ld-linux-x86-64.so.2 --library-path ... godot ...`, as steam-run setups on NixOS do)
## reports the loader as its executable, so the loader's part of /proc/self/cmdline is
## repeated: up to the first argument that is an existing file, Godot itself.
static func _godot_command() -> PackedStringArray:
	var executable := OS.get_executable_path()
	if not executable.get_file().begins_with("ld-"):
		return PackedStringArray([executable])
	var file := FileAccess.open("/proc/self/cmdline", FileAccess.READ)
	if file == null:
		return PackedStringArray([executable])
	# NUL-separated; get_string_from_utf8() would stop at the first NUL.
	var parts := PackedStringArray()
	var part := PackedByteArray()
	for byte in file.get_buffer(1 << 20):
		if byte == 0:
			parts.append(part.get_string_from_utf8())
			part.clear()
		else:
			part.append(byte)
	for i in range(1, parts.size()):
		if not parts[i].begins_with("-") and FileAccess.file_exists(parts[i]):
			return parts.slice(0, i + 1)
	return PackedStringArray([executable])


## Starts `program` with `arguments`, allowed `limit` seconds: the running test, for _poll().
static func _start(test: String, program: String, arguments: PackedStringArray,
		limit: int) -> Dictionary:
	var job := {test = test, pid = -1, streams = [], text = "", killed = "", code = -1,
		done = false, begun = Time.get_ticks_msec(), limit = limit}
	var pipes := OS.execute_with_pipe(program, arguments, false)
	if pipes.is_empty():
		job.killed = "FAIL: could not start Godot"
		job.done = true
		return job
	job.pid = pipes.pid
	job.streams = [pipes.stdio, pipes.stderr]
	return job


## Reads what the test printed and sees whether it ended (or must be killed: past its
## limit, or its script did not compile). True if it printed anything.
static func _poll(job: Dictionary) -> bool:
	if job.done:
		return false
	var running := OS.is_process_running(job.pid)
	var read := _drain(job.streams)
	job.text += read
	if not running:
		job.text += _drain(job.streams)
		job.code = OS.get_process_exit_code(job.pid)
	elif job.text.contains(SCRIPT_FAILED):
		job.killed = "FAIL: the script did not compile (killed)"
	elif Time.get_ticks_msec() > job.begun + job.limit * 1000:
		job.killed = "FAIL: still running after %d s (killed)" % job.limit
	else:
		return not read.is_empty()
	if not job.killed.is_empty():
		OS.kill(job.pid)
		job.text += _drain(job.streams)
	for stream: FileAccess in job.streams:
		stream.close()
	job.done = true
	return true


## Prints the finished test's row (and the end of its output if it failed), saves its log:
## true if it passed.
static func _report(job: Dictionary, logs: String, rows: Array[String]) -> bool:
	var text: String = job.text
	if not logs.is_empty():
		var file := FileAccess.open(logs.path_join("test_%s.log" % job.test.replace("/", "_")),
			FileAccess.WRITE)
		if file != null:
			file.store_string(text)
	var verdict: String = job.killed if not job.killed.is_empty() else _verdict(text)
	var ok: bool = job.code == 0 and verdict.begins_with("PASS")
	var seconds := float(Time.get_ticks_msec() - job.begun) / 1000.0
	var row := "%-4s %-12s %6.1f s  %s" % ["ok" if ok else "FAIL", job.test, seconds, verdict]
	print(row)
	rows.append(row)
	if not ok:
		var lines := text.strip_edges().split("\n")
		var tail := lines.slice(maxi(0, lines.size() - TAIL_LINES))
		print("     exit %d; the end of its output:\n       %s" % [job.code, "\n       ".join(tail)])
	return ok


## The test's script: "void" for "void/walks1".
static func _script(test: String) -> String:
	return test.get_slice("/", 0)


## What the streams have ready now (they do not block).
static func _drain(streams: Array) -> String:
	var text := ""
	for stream: FileAccess in streams:
		var chunk := stream.get_buffer(65536)
		while not chunk.is_empty():
			text += chunk.get_string_from_utf8()
			chunk = stream.get_buffer(65536)
	return text


## The test's own last PASS or FAIL line.
static func _verdict(text: String) -> String:
	var lines := text.split("\n")
	for i in range(lines.size() - 1, -1, -1):
		var line := lines[i].strip_edges()
		if line.begins_with("PASS") or line.begins_with("FAIL"):
			return line.left(140)
	return "(no PASS/FAIL line)"
