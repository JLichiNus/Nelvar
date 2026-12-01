extends SceneTree
## What every test shares: checks, the report and the exit code. A test extends this file
## (`extends "res://tests/support/nelvar_test.gd"`), runs its checks with _check() and ends
## with _finish(): PASS with its own line, or FAIL with the first failures.
##
## tests/run_all.gd runs every test and reads their exit codes.

## Failures kept to print; all of them are counted.
const FAILURES_SHOWN := 40
## Seconds of real time for the audio server to let the last sounds go (_silence()).
const SILENCE_TIME := 0.5

var _failures: Array[String] = []
var _failed := 0
var _checks := 0


## Before the autoloads start: GameSettings keeps its defaults and writes nothing, so the
## player's user://settings.cfg neither steers a test nor is changed by one. (By name, not
## as the autoload: autoloads cannot be named in a --script at compile time.)
func _init() -> void:
	load("res://core/game_settings.gd").persist = false


## One check: `message` says what went wrong.
func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failed += 1
	if _failures.size() < FAILURES_SHOWN:
		_failures.append(message)


func _passed() -> bool:
	return _failed == 0


## The end of the test: "PASS: <summary>" and exit 0, or the failures and exit 1.
func _finish(summary: String) -> void:
	if _passed():
		print("PASS: " + summary)
	else:
		for failure in _failures:
			push_error(failure)
		print("FAIL: %d failures / %d checks" % [_failed, _checks])
	await _silence()
	quit(0 if _passed() else 1)


## Sounds still playing at exit are leaked by the audio server: stop them and give its
## thread a moment to let them go (freed players' sounds too).
func _silence() -> void:
	for node in root.find_children("*", "", true, false):
		if node is AudioStreamPlayer or node is AudioStreamPlayer2D or node is AudioStreamPlayer3D:
			node.stop()
	await create_timer(SILENCE_TIME, true, false, true).timeout


## `--name=N` after `--` on the command line; `fallback` without it.
static func arg_int(name: String, fallback: int) -> int:
	var prefix := "--%s=" % name
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(prefix) and argument.trim_prefix(prefix).is_valid_int():
			return argument.trim_prefix(prefix).to_int()
	return fallback
