extends SceneTree
## Every test of docs/DEVELOPMENT.md §Tests, one after another, each in its own Godot
## process (they all quit with their own exit code), and a summary at the end.
##
## Run: godot --headless --path . --script tests/run_all.gd
##      ... -- --only=void,cave     only these (names without "test_")
##      ... -- --logs=/some/dir     every test's full output saved there
##      ... -- --timeout=600        seconds a test may run before it is killed
## Exit code 0 if every test passed.

## [test, its arguments, seconds it may run]: the defaults of §Tests. A test that runs
## longer is killed and fails (a parse error in a --script run hangs Godot forever).
const TESTS := [
	["world", ["--seeds=100"], 300],
	["terrain", [], 120],
	["forest", [], 120],
	["props", [], 120],
	["void", ["--seeds=50", "--walks=6"], 600],
	["crater", ["--seeds=30"], 300],
	["cave", ["--seeds=6"], 300],
	["thicket", ["--seeds=6"], 300],
	["mutations", [], 120],
	["locations", [], 120],
	["console", [], 120],
	["flow", [], 120],
	["whistler", [], 120],
	["runner", [], 120],
	["hopper", [], 120],
	["settings", [], 120],
	["ui", [], 120],
]

## Lines of a failed test's output shown in the summary.
const TAIL_LINES := 25
## Milliseconds between looks at a running test.
const POLL_MS := 50
## A test whose script did not compile: Godot will not quit by itself, so it is killed at once.
const SCRIPT_FAILED := "Failed to load script \"res://tests/"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var only := PackedStringArray()
	var logs := ""
	var timeout := 0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			only = argument.trim_prefix("--only=").split(",", false)
		elif argument.begins_with("--logs="):
			logs = argument.trim_prefix("--logs=")
		elif argument.begins_with("--timeout="):
			timeout = argument.trim_prefix("--timeout=").to_int()
	if not logs.is_empty():
		DirAccess.make_dir_recursive_absolute(logs)
	var project := ProjectSettings.globalize_path("res://")
	var rows: Array[String] = []
	var failed: Array[String] = []
	var started := Time.get_ticks_msec()
	for entry: Array in TESTS:
		var test: String = entry[0]
		if not only.is_empty() and not only.has(test):
			continue
		var arguments := PackedStringArray(["--headless", "--path", project,
			"--script", "res://tests/test_%s.gd" % test, "--"])
		arguments.append_array(entry[1])
		var limit: int = timeout if timeout > 0 else entry[2]
		var begun := Time.get_ticks_msec()
		var result := _execute(arguments, limit)
		var seconds := float(Time.get_ticks_msec() - begun) / 1000.0
		var code: int = result[0]
		var text: String = result[1]
		if not logs.is_empty():
			var file := FileAccess.open(logs.path_join("test_%s.log" % test), FileAccess.WRITE)
			if file != null:
				file.store_string(text)
		var verdict: String = result[2] if not result[2].is_empty() else _verdict(text)
		var ok := code == 0 and verdict.begins_with("PASS")
		var row := "%-4s %-10s %6.1f s  %s" % ["ok" if ok else "FAIL", test, seconds, verdict]
		print(row)
		rows.append(row)
		if not ok:
			failed.append(test)
			var lines := text.strip_edges().split("\n")
			var tail := lines.slice(maxi(0, lines.size() - TAIL_LINES))
			print("     exit %d; the end of its output:\n       %s" % [code, "\n       ".join(tail)])
	print("\n%d tests in %.0f s · %s" % [rows.size(), float(Time.get_ticks_msec() - started) / 1000.0,
		"all passed" if failed.is_empty() else "failed: " + ", ".join(failed)])
	quit(0 if failed.is_empty() and not rows.is_empty() else 1)


## Runs Godot with `arguments` for at most `limit` seconds: [exit code, stdout and stderr
## as they came, "" or why it was killed].
static func _execute(arguments: PackedStringArray, limit: int) -> Array:
	var pipes := OS.execute_with_pipe(OS.get_executable_path(), arguments, false)
	if pipes.is_empty():
		return [-1, "", "FAIL: could not start Godot"]
	var pid: int = pipes.pid
	var streams: Array[FileAccess] = [pipes.stdio, pipes.stderr]
	var text := ""
	var killed := ""
	var deadline := Time.get_ticks_msec() + limit * 1000
	while killed.is_empty():
		var running := OS.is_process_running(pid)
		var read := _drain(streams)
		text += read
		if not running:
			text += _drain(streams)
			break
		if text.contains(SCRIPT_FAILED):
			killed = "FAIL: the script did not compile (killed)"
		elif Time.get_ticks_msec() > deadline:
			killed = "FAIL: still running after %d s (killed)" % limit
		elif read.is_empty():
			OS.delay_msec(POLL_MS)
	if not killed.is_empty():
		OS.kill(pid)
		text += _drain(streams)
	for stream in streams:
		stream.close()
	return [OS.get_process_exit_code(pid) if killed.is_empty() else -1, text, killed]


## What the streams have ready now (they do not block).
static func _drain(streams: Array[FileAccess]) -> String:
	var text := ""
	for stream in streams:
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
