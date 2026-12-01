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
## The player's movement actions.
const MOVES: Array[String] = ["move_left", "move_right", "move_up", "move_down"]

var _failures: Array[String] = []
var _failed := 0
var _checks := 0
## What was deliberately not checked (a mechanic switched off), named on the PASS line.
var _skipped: Array[String] = []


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


## Something left unchecked on purpose, e.g. a mechanic switched off in its config. A check
## that merely found nothing to test is a failure instead: _check(false, ...).
func _skip(what: String) -> void:
	if not _skipped.has(what):
		_skipped.append(what)


## A test that checked nothing has not passed.
func _passed() -> bool:
	return _failed == 0 and _checks > 0


## The end of the test: "PASS: <summary>" and exit 0, or the failures and exit 1.
func _finish(summary: String) -> void:
	if _passed():
		print("PASS: " + summary + ("" if _skipped.is_empty() else " (skipped: %s)" % ", ".join(_skipped)))
	elif _checks == 0:
		print("FAIL: no checks ran")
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


## Waits `count` physics frames.
func _wait_frames(count: int) -> void:
	for i in count:
		await physics_frame


## Waits `seconds` of game time `speed` times faster (Engine.time_scale; the physics steps
## grow with it). Only for waits that let something run its course (a fall and the way
## back, a cooldown), never for a timing a check measures.
func _fast_wait(seconds: float, speed := 4.0) -> void:
	Engine.time_scale = speed
	await create_timer(seconds).timeout
	Engine.time_scale = 1.0


## Holds the movement actions toward `direction`, its components as their strengths (a
## stick); a component within `dead` of zero presses nothing.
func _press(direction: Vector2, dead := 0.0) -> void:
	for action in MOVES:
		Input.action_release(action)
	if direction.x > dead:
		Input.action_press("move_right", direction.x)
	elif direction.x < -dead:
		Input.action_press("move_left", -direction.x)
	if direction.y > dead:
		Input.action_press("move_down", direction.y)
	elif direction.y < -dead:
		Input.action_press("move_up", -direction.y)


## Lets go of the movement, running and the speed boost.
func _release() -> void:
	for action in MOVES + ["toggle_run", "speed_boost"]:
		Input.action_release(action)


## Puts the player at `point`, standing, and holds it there for a few physics frames.
func _place(player: NelvarPlayer, point: Vector2) -> void:
	_release()
	player.global_position = point
	player.velocity = Vector2.ZERO
	for i in 4:
		await physics_frame
		player.global_position = point
		player.velocity = Vector2.ZERO
	await physics_frame


## Moves the player toward `direction` at `strength` (running if `run`) for up to `frames`
## physics frames, stopping early once `done` returns true.
func _push(player: NelvarPlayer, direction: Vector2, strength: float, run: bool, frames: int, done: Callable) -> void:
	_press(direction.normalized() * strength, 0.001)
	for frame in frames:
		if run:
			player.set("_is_running", true)
		await physics_frame
		if done.call():
			break
	_release()
