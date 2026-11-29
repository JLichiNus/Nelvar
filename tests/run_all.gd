extends SceneTree
## Every test of docs/DEVELOPMENT.md §Tests, one after another, each in its own Godot
## process (they all quit with their own exit code), and a summary at the end.
##
## Run: godot --headless --path . --script tests/run_all.gd
##      ... -- --only=void,cave     only these (names without "test_")
##      ... -- --logs=/some/dir     every test's full output saved there
## Exit code 0 if every test passed.

## [test, its arguments]: the defaults of §Tests.
const TESTS := [
	["world", ["--seeds=100"]],
	["terrain", []],
	["forest", ["--seed=20261120"]],
	["props", []],
	["void", ["--seeds=50", "--walks=6"]],
	["crater", ["--seeds=30"]],
	["cave", ["--seeds=6"]],
	["thicket", ["--seeds=6"]],
	["mutations", []],
	["locations", []],
	["console", []],
	["flow", []],
	["whistler", []],
	["runner", []],
]

## Lines of a failed test's output shown in the summary.
const TAIL_LINES := 25


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var only := PackedStringArray()
	var logs := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			only = argument.trim_prefix("--only=").split(",", false)
		elif argument.begins_with("--logs="):
			logs = argument.trim_prefix("--logs=")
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
		var output := []
		var begun := Time.get_ticks_msec()
		var code := OS.execute(OS.get_executable_path(), arguments, output, true)
		var seconds := float(Time.get_ticks_msec() - begun) / 1000.0
		var text := "".join(output)
		if not logs.is_empty():
			var file := FileAccess.open(logs.path_join("test_%s.log" % test), FileAccess.WRITE)
			if file != null:
				file.store_string(text)
		var verdict := _verdict(text)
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


## The test's own last PASS or FAIL line.
static func _verdict(text: String) -> String:
	var lines := text.split("\n")
	for i in range(lines.size() - 1, -1, -1):
		var line := lines[i].strip_edges()
		if line.begins_with("PASS") or line.begins_with("FAIL"):
			return line.left(140)
	return "(no PASS/FAIL line)"
