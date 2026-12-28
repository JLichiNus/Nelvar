extends "res://tests/support/nelvar_test.gd"
## Player settings: every setting survives saving and loading, a missing file gives the
## defaults, old files (developer start flags, vignette levels) carry over, bad values are
## clamped or ignored, a file that does not parse is kept aside. The window's focus: the
## pause opens when it is lost, the background frame cap holds while it is away. The main
## menu's settings: a slider and a value row change their setting, Q/E switch categories,
## the mouse wheel changes a row over its right part (a switch too) and scrolls the page
## over its left part, the pixel scroll bar drags the page.
## Exact settings (the «Расширенные» category): kept past their step and between launches,
## given back to the ordinary step by the ordinary setter or set_exact(false); their
## ordinary row is locked and asks once before it takes the value back; the category's
## switches and fields set them. The newer settings act: the run key held (on the test
## arena's player), the camera shake's strength, the dimmed flashes, the pause menu's exit
## without its question, all the sound fading in the background.
##
## The saving and loading runs on GameSettings instances of this test pointed at a file in
## the system's temp folder (GameSettings.path); the player's user://settings.cfg is
## checked to be unchanged at the end. The focus and menu checks run on the autoload,
## which writes nothing in a test (tests/support/nelvar_test.gd). The ConfigFile parse
## errors and the warnings in the output are the unreadable file's, expected.
## Run: godot --headless --path . --script tests/test_settings.gd

# Loaded at run time: autoloads cannot be named in a --script at compile time.
const SETTINGS := "res://core/game_settings.gd"
const MAIN_MENU := "res://ui/main_menu/main_menu.tscn"
const PAUSE_MENU := "res://ui/pause_menu/pause_menu.tscn"
const ARENA := "res://tests/test_arena.tscn"
## Longest wait for the settings panel to grow out of its button (it takes 0.45 s).
const OPEN_WAIT_MS := 2000
## Longest wait for a bus to fade in the background (it takes up to 0.8 s).
const FADE_WAIT_MS := 2000

## What a settings file holds, as GameSettings keeps it.
const SAVED: Array[String] = [
	"show_info_panel", "damage_vignette", "damage_vignette_directional",
	"volumes", "mute_music_in_background", "pause_on_focus_loss", "max_fps", "vsync",
	"window_mode", "background_fps", "brightness", "show_fps", "show_coords", "camera_shake",
	"reduce_flashes", "mute_in_background", "run_mode", "confirm_run_exit",
	"console_without_modified", "always_developer",
]
## The settings without a file (window_mode 1: BORDERLESS).
const DEFAULTS := {
	"show_info_panel": false, "damage_vignette": 0.7,
	"damage_vignette_directional": false,
	"volumes": {&"Master": 1.0, &"Music": 1.0, &"SFX": 1.0},
	"mute_music_in_background": false, "pause_on_focus_loss": true, "max_fps": 0,
	"vsync": true, "window_mode": 1, "background_fps": 30, "brightness": 1.0,
	"show_fps": false, "show_coords": false, "camera_shake": 1.0, "reduce_flashes": false,
	"mute_in_background": false, "run_mode": 0, "confirm_run_exit": true,
	"console_without_modified": false, "always_developer": false,
}

var _script: GDScript
## The autoload.
var _settings: Node
## This test's settings file and the copy GameSettings keeps of one that does not parse.
var _file := ""
var _aside := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_script = load(SETTINGS)
	_settings = root.get_node("GameSettings")
	var real_md5 := FileAccess.get_md5(_script.PATH)
	var window_mode := root.mode
	var window_size := root.size
	_file = OS.get_temp_dir().path_join("nelvar_test_settings_%d.cfg" % OS.get_process_id())
	_aside = _file.get_basename() + ".broken.cfg"
	_remove_files()
	# The path first: with `persist` on, nothing may point at the player's file.
	_script.path = _file
	_script.persist = true
	_check_defaults()
	_check_round_trip()
	_check_legacy()
	_check_bad_values()
	_check_broken_file()
	_check_exact()
	_script.persist = false
	_script.path = _script.PATH
	_remove_files()
	# The test's instances set the window, the frame cap and the buses: back to the autoload's.
	root.mode = window_mode
	root.size = window_size
	_settings._applied_vsync = -1
	_settings._apply_display()
	for bus: StringName in _script.VOLUME_BUSES:
		_settings._apply_volume(bus)

	await _check_focus()
	await _check_effects()
	await _check_menu()
	await _check_about()
	_check(FileAccess.get_md5(_script.PATH) == real_md5,
		"The player's settings file %s changed" % _script.PATH)
	_finish("%d settings checks; save/load, defaults, old and bad files, exact values, focus pause and frame cap, background sound, run key, shake, flashes, exit question, menu widgets, «Расширенные», «Об игре»." % _checks)


# --- Saving and loading -------------------------------------------------------------------

## A GameSettings reading `text` as its file (no file when empty), as at a launch.
func _launch(text: String) -> Node:
	if text.is_empty():
		DirAccess.remove_absolute(_file)
	else:
		var file := FileAccess.open(_file, FileAccess.WRITE)
		file.store_string(text)
		file.close()
	var settings: Node = _script.new()
	root.add_child(settings)
	return settings


## The game quits: a setting still waiting to be written is written now.
func _quit(settings: Node) -> void:
	root.remove_child(settings)
	settings.free()


func _snapshot(settings: Node) -> Dictionary:
	var values := {}
	for key in SAVED:
		var value: Variant = settings.get(key)
		values[key] = value.duplicate() if value is Dictionary else value
	return values


func _same(a: Variant, b: Variant) -> bool:
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return false
		for key: Variant in a:
			if not b.has(key) or not _same(a[key], b[key]):
				return false
		return true
	if (a is float or a is int) and (b is float or b is int):
		return is_equal_approx(float(a), float(b))
	if a is StringName or b is StringName:
		return (a is String or a is StringName) and (b is String or b is StringName) \
			and String(a) == String(b)
	return typeof(a) == typeof(b) and a == b


func _saved_file() -> ConfigFile:
	var config := ConfigFile.new()
	config.load(_file)
	return config


## No file: the defaults, and nothing is written just by reading.
func _check_defaults() -> void:
	var settings := _launch("")
	_check(_same(_snapshot(settings), DEFAULTS), "Without a file the settings are not the defaults: %s"
		% _snapshot(settings))
	_check(not FileAccess.file_exists(_file), "Reading the settings wrote a file")
	_quit(settings)


## Every setting changed through its setter comes back at the next launch; the file keeps
## sections it does not know and drops the old keys it has replaced.
func _check_round_trip() -> void:
	var settings := _launch("[dev]\nstart_on_ice2=true\n[hud]\ndamage_vignette_level=2\n[mods]\nkeep=5\n")
	settings.set_camera_shake(0.4)
	settings.set_reduce_flashes(true)
	settings.set_mute_in_background(true)
	settings.set_run_mode(_script.RunMode.HOLD)
	settings.set_confirm_run_exit(false)
	settings.set_console_without_modified(true)
	settings.set_always_developer(true)
	settings.set_show_info_panel(true)
	settings.set_damage_vignette(0.3)
	settings.set_damage_vignette_directional(true)
	settings.set_volume(&"Master", 0.5)
	settings.set_volume(&"Music", 0.25)
	settings.set_volume(&"SFX", 0.97)
	settings.set_mute_music_in_background(true)
	settings.set_pause_on_focus_loss(false)
	settings.set_max_fps(120)
	settings.set_vsync(false)
	settings.set_window_mode(_script.WindowMode.WINDOWED)
	settings.set_background_fps(10)
	settings.set_show_fps(true)
	settings.set_brightness(1.15)
	var expected := _snapshot(settings)
	_check(_same(_saved_file().get_value("display", "brightness"), 1.0),
		"A slider's step was written at once, not after SAVE_DELAY_MS")
	_quit(settings)
	var saved := _saved_file()
	_check(saved.get_value("mods", "keep", 0) == 5, "Saving dropped a section it does not know")
	_check(not saved.has_section("dev") and not saved.has_section_key("hud", "damage_vignette_level"),
		"Saving kept the old keys or the gone developer menu")
	settings = _launch(FileAccess.get_file_as_string(_file))
	var loaded := _snapshot(settings)
	for key in SAVED:
		_check(_same(loaded[key], expected[key]), "%s was saved as %s, came back as %s"
			% [key, expected[key], loaded[key]])
	_quit(settings)


## Files from before the vignette strength, and with the gone developer menu's section.
func _check_legacy() -> void:
	var settings := _launch("[dev]\nstart_in_air=false\nstart_in_fire2=true\nstart=\"void\"\n"
		+ "[hud]\ndamage_vignette_level=1\n")
	_check(_same(settings.damage_vignette, 0.4), "An old vignette level did not carry over: %s"
		% settings.damage_vignette)
	_check(settings.get("dev_start") == null, "The developer start is still a setting")
	_quit(settings)


## Hand-edited values: out of range is clamped or snapped, a value of the wrong kind keeps
## the default.
func _check_bad_values() -> void:
	var settings := _launch("[hud]\nshow_info_panel=\"yes\"\ndamage_vignette=0.73\n"
		+ "[audio]\nmaster=1.7\nmusic=-0.5\nmute_music_in_background=1\n"
		+ "[game]\npause_on_focus_loss=0\n"
		+ "[display]\nmax_fps=1000\nvsync=\"off\"\nwindow_mode=7\nbackground_fps=20\n"
		+ "brightness=3.0\nshow_fps=2.5\ncamera_shake=1.73\n[game]\nrun_mode=9\n")
	var expected := {
		"show_info_panel": false, "damage_vignette": 0.7, "mute_music_in_background": true,
		"pause_on_focus_loss": false, "max_fps": 240, "vsync": true, "window_mode": 2,
		"background_fps": 30, "brightness": 1.5, "show_fps": true, "camera_shake": 1.0,
		"run_mode": 1,
	}
	for key: String in expected:
		_check(_same(settings.get(key), expected[key]), "A bad %s was read as %s, not %s"
			% [key, settings.get(key), expected[key]])
	_check(_same(settings.volumes, {&"Master": 1.0, &"Music": 0.0, &"SFX": 1.0}),
		"Volumes out of 0..1 were not clamped: %s" % settings.volumes)
	_quit(settings)
	# Values of the wrong kind: the default, not 0 and not a stopped loading.
	settings = _launch("[hud]\ndamage_vignette=[1]\n[audio]\nmaster=\"loud\"\nmusic=\"0.25\"\n"
		+ "[display]\nmax_fps={}\nwindow_mode=\"x\"\nbrightness=null\n")
	_check(_same(settings.volumes, {&"Master": 1.0, &"Music": 0.25, &"SFX": 1.0}),
		"Volumes as words were not the default (or a number in a string not read): %s" % settings.volumes)
	_check(_same(settings.damage_vignette, DEFAULTS["damage_vignette"]) and settings.max_fps == 0
		and settings.window_mode == 1 and _same(settings.brightness, DEFAULTS["brightness"]),
		"Values of the wrong kind did not keep the defaults")
	_quit(settings)
	settings = _launch("[display]\nmax_fps=17\nbrightness=1.13\n")
	_check(settings.max_fps == 30 and _same(settings.brightness, 1.15),
		"Low frame cap / odd brightness not snapped: %d, %s" % [settings.max_fps, settings.brightness])
	_quit(settings)


## A file that does not parse: the defaults, and the next save keeps the old file aside.
func _check_broken_file() -> void:
	const BROKEN := "[display\nmax_fps=\n"
	var probe := ConfigFile.new()
	var settings := _launch(BROKEN)
	_check(probe.load(_file) != OK and _same(_snapshot(settings), DEFAULTS),
		"A file that does not parse did not leave the defaults")
	settings.set_show_fps(true)
	_check(FileAccess.get_file_as_string(_aside) == BROKEN, "The unreadable file was not kept aside")
	_check(_saved_file().get_value("display", "show_fps", false) == true,
		"The unreadable file was not replaced with the settings")
	_quit(settings)


func _remove_files() -> void:
	for file in [_file, _aside]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)


# --- Window focus -------------------------------------------------------------------------

func _focus(focused: bool) -> void:
	_settings.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN if focused
		else Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)


## The pause opens when the window loses focus (when the player wants it and the run is
## running), and the background frame cap holds while it is away.
func _check_focus() -> void:
	var menu: Node = load(PAUSE_MENU).instantiate()
	root.add_child(menu)
	await process_frame
	_settings.set_pause_on_focus_loss(true)
	_settings.set_background_fps(30)
	if not _settings.window_had_focus():
		_focus(false)
		_check(not paused, "Losing focus before the window ever had it paused the run")
	else:
		_skip("focus lost before the window had it")
	_focus(true)
	_check(_settings.is_window_focused() and Engine.max_fps == 0, "Focused: the frame cap is not the player's")
	_focus(false)
	_check(not _settings.is_window_focused(), "The lost focus was not noticed")
	_check(paused and menu._open, "Losing focus did not open the pause")
	_check(Engine.max_fps == 30, "In the background the frame cap is %d, not 30" % Engine.max_fps)
	_focus(true)
	_check(Engine.max_fps == 0, "Back in focus the frame cap stayed %d" % Engine.max_fps)
	_check(paused and menu._open, "Coming back resumed the run without the player")
	menu._resume()

	_settings.set_pause_on_focus_loss(false)
	_settings.set_max_fps(60)
	_settings.set_background_fps(10)
	_focus(false)
	_check(not paused, "Losing focus paused the run with the setting off")
	_check(Engine.max_fps == 10, "The lower background cap did not win: %d" % Engine.max_fps)
	_focus(true)
	_settings.set_background_fps(0)
	_focus(false)
	_check(Engine.max_fps == 60, "«Как обычно» in the background changed the cap: %d" % Engine.max_fps)
	_focus(true)

	_settings.set_pause_on_focus_loss(true)
	paused = true
	_focus(false)
	_check(not menu._open, "Losing focus opened the pause over a game paused by something else")
	_focus(true)
	paused = false
	_settings.set_pause_on_focus_loss(false)
	_settings.set_max_fps(0)

	# All the sound fades away in the background and comes back.
	_settings.set_mute_in_background(true)
	_focus(false)
	await _wait_gain(0.0)
	_check(is_zero_approx(_settings._gains[&"Master"]) and AudioServer.is_bus_mute(0),
		"All the sound did not fade out in the background: %s" % _settings._gains[&"Master"])
	_focus(true)
	await _wait_gain(1.0)
	_check(is_equal_approx(_settings._gains[&"Master"], 1.0) and not AudioServer.is_bus_mute(0),
		"The sound did not come back with the focus: %s" % _settings._gains[&"Master"])
	_settings.set_mute_in_background(false)
	menu.queue_free()
	await process_frame


## Waits frames (up to FADE_WAIT_MS) until the Master bus's background gain reaches `gain`.
func _wait_gain(gain: float) -> void:
	var until := Time.get_ticks_msec() + FADE_WAIT_MS
	while not is_equal_approx(_settings._gains[&"Master"], gain) and Time.get_ticks_msec() < until:
		await process_frame


## The newer settings act where they are meant to: the run key held, the camera shake,
## the dimmed flashes, the pause menu's exit without a question.
func _check_effects() -> void:
	var arena := (load(ARENA) as PackedScene).instantiate()
	root.add_child(arena)
	current_scene = arena
	await process_frame
	await process_frame
	var player := get_first_node_in_group(&"player") as NelvarPlayer
	_check(player != null, "No player on the arena")
	if player != null:
		_check_run_hold(player)
		_check_shake(player)
	arena.queue_free()
	await process_frame

	var screen := NelvarVoidScreen.new()
	root.add_child(screen)
	screen.flash(Color.WHITE, 1.0, 1.0)
	_check(is_equal_approx(screen._flash, 1.0), "A flash is %s at full strength" % screen._flash)
	_settings.set_reduce_flashes(true)
	screen.flash(Color.WHITE, 1.0, 1.0)
	_check(is_equal_approx(screen._flash, _script.FLASH_DIM),
		"«Приглушать вспышки» left a flash at %s" % screen._flash)
	_settings.set_reduce_flashes(false)
	screen.free()

	var menu: Node = load(PAUSE_MENU).instantiate()
	root.add_child(menu)
	await process_frame
	var went := [0]
	var go := func() -> void: went[0] += 1
	menu._ask_or_do(menu.main_menu_button, go)
	_check(went[0] == 0 and menu._confirming == menu.main_menu_button,
		"The exit did not ask first")
	menu._take_back_question()
	_settings.set_confirm_run_exit(false)
	menu._ask_or_do(menu.main_menu_button, go)
	_check(went[0] == 1 and menu._confirming == null,
		"With the question off the exit did not go at once")
	_settings.set_confirm_run_exit(true)
	menu.queue_free()
	await process_frame


## Hold: running while the key is held and the player moves; an attack cuts it until the
## key is pressed again.
func _check_run_hold(player: NelvarPlayer) -> void:
	_settings.set_run_mode(_script.RunMode.HOLD)
	Input.action_press("move_right")
	Input.action_press("toggle_run")
	player._update_run_key()
	_check(player._is_running, "Holding the run key while moving did not run")
	player.on_attack(&"attack_primary")
	player._update_run_key()
	_check(not player._is_running, "Still holding after an attack ran again")
	Input.action_release("toggle_run")
	player._update_run_key()
	Input.action_press("toggle_run")
	player._update_run_key()
	_check(player._is_running, "Pressed again after an attack, the run key did not run")
	Input.action_release("toggle_run")
	player._update_run_key()
	_check(not player._is_running, "Letting go of the run key did not stop running")
	_release()
	_settings.set_run_mode(_script.RunMode.TOGGLE)


## The shake's reach follows camera_shake: off, the camera stays still.
func _check_shake(player: NelvarPlayer) -> void:
	_settings.set_camera_shake(0.0)
	player.shake_camera(12.0, 1.0)
	player._update_quake(0.01)
	_check(player.camera.offset == Vector2.ZERO, "With the shake off the camera moved: %s"
		% player.camera.offset)
	_settings.set_camera_shake(1.0)
	var moved := false
	for i in 5:
		player._update_quake(0.01)
		moved = moved or player.camera.offset != Vector2.ZERO
	_check(moved, "At full shake the camera stayed still")
	player._quake_left = 0.0
	player.camera.offset = Vector2.ZERO


## Exact values: no step, their own ranges, the flags saved and read; the ordinary setter
## and set_exact(false) give the value back to the ordinary step.
func _check_exact() -> void:
	var settings := _launch("")
	settings.set_exact_value(&"damage_vignette", 0.375)
	settings.set_exact_value(&"brightness", 1.234)
	settings.set_exact_value(&"max_fps", 144)
	settings.set_exact_value(&"background_fps", 45)
	settings.set_exact_value(&"Music", 0.3754)
	var exact := {"damage_vignette": 0.375, "brightness": 1.234, "max_fps": 144,
		"background_fps": 45}
	for key: String in exact:
		_check(settings.is_exact(StringName(key)) and _same(settings.get(key), exact[key]),
			"Exact %s gave %s" % [key, settings.get(key)])
	_check(settings.is_exact(&"Music") and _same(settings.volume(&"Music"), 0.375),
		"An exact volume is not kept to 0.1%%: %s" % settings.volume(&"Music"))
	_check(not settings.is_exact(&"Master"), "A volume not touched became exact")
	_quit(settings)
	settings = _launch(FileAccess.get_file_as_string(_file))
	for key: String in exact:
		_check(settings.is_exact(StringName(key)) and _same(settings.get(key), exact[key]),
			"Exact %s came back as %s (exact: %s)" % [key, settings.get(key),
			settings.is_exact(StringName(key))])
	_check(settings.is_exact(&"Music") and _same(settings.volume(&"Music"), 0.375),
		"The exact volume did not come back")

	settings.set_damage_vignette(0.4)
	_check(not settings.is_exact(&"damage_vignette") and _same(settings.damage_vignette, 0.4),
		"The ordinary vignette setter did not take the value back")
	var snapped := {"brightness": 1.25, "max_fps": 140, "background_fps": 30}
	for key: String in snapped:
		settings.set_exact(StringName(key), false)
		_check(not settings.is_exact(StringName(key)) and _same(settings.get(key), snapped[key]),
			"Turned ordinary, %s gave %s, not %s" % [key, settings.get(key), snapped[key]])
	settings.set_exact(&"Music", false)
	_check(_same(settings.volume(&"Music"), 0.38), "Turned ordinary, the music volume gave %s"
		% settings.volume(&"Music"))

	var ranges := [[&"max_fps", 3, 10], [&"max_fps", 9999, 500], [&"max_fps", 0, 0],
		[&"background_fps", -5, 0], [&"background_fps", 1000, 240], [&"damage_vignette", 2.0, 1.0],
		[&"brightness", 0.1, 0.5]]
	for case: Array in ranges:
		settings.set_exact_value(case[0], case[1])
		_check(_same(settings.exact_value(case[0]), case[2]), "Exact %s %s gave %s, not %s"
			% [case[0], case[1], settings.exact_value(case[0]), case[2]])
	settings.set_exact(&"max_fps", false)
	_check(settings.max_fps == 0 and not settings.is_exact(&"max_fps"),
		"An exact «no cap» turned ordinary is not «no cap»")
	_quit(settings)

	# By hand: an exact flag keeps an odd value, without it the value snaps.
	settings = _launch("[exact]
brightness=true
[display]
brightness=1.234
max_fps=17
")
	_check(settings.is_exact(&"brightness") and _same(settings.brightness, 1.234)
		and settings.max_fps == 30 and not settings.is_exact(&"max_fps"),
		"A hand-edited exact flag was not read: %s, %d" % [settings.brightness, settings.max_fps])
	settings.set_exact(&"brightness", false)
	_quit(settings)
	_check(not _saved_file().has_section("exact"), "No exact setting left, the [exact] section stayed")


# --- Main menu ----------------------------------------------------------------------------

## «Расширенные», the last category: its switch makes a setting exact, a typed number lands,
## the switch turned off snaps the value back. While SHOW_ADVANCED is off the category is
## not listed (nor reached by Q/E), and its rows are checked without the menu.
func _check_advanced_page(panel: Node) -> void:
	var shown: bool = panel.SHOW_ADVANCED
	var listed := false
	for tab: Button in panel._tabs:
		listed = listed or tab.text == "Расширенные"
	_check(listed == shown and panel.advanced_tab.visible == shown
		and panel._tabs.size() == panel._pages.size(),
		"«Расширенные» listed: %s, should be: %s" % [listed, shown])
	if shown:
		var last: int = panel._tabs.size() - 1
		panel.show_tab(last)
		_check(panel._tabs[last].text == "Расширенные" and panel._pages[last].visible,
			"The last category is not «Расширенные»")
	else:
		_check(not panel.advanced_page.is_visible_in_tree(), "The hidden «Расширенные» page shows")
	# Hidden, the category builds no rows: built here to check them anyway.
	_check(shown or panel.exact_rows.is_empty(), "The hidden «Расширенные» built its rows")
	panel._build_exact_rows()
	# Untyped: the rows' script names the autoloads, which this --script compiles before.
	var row: Node = null
	var fps_row: Node = null
	for candidate: Node in panel.exact_rows:
		if candidate.key == &"damage_vignette":
			row = candidate
		elif candidate.key == &"max_fps":
			fps_row = candidate
	_check(row != null and fps_row != null and panel.exact_rows.size() == 7,
		"«Расширенные» lacks its rows")
	if row == null or fps_row == null:
		return
	_check(not row.slider.focus_mode and not row.field.editable, "A switched-off row can be edited")
	row.toggle.button_pressed = true
	_check(_settings.is_exact(&"damage_vignette") and row.field.editable,
		"The switch did not make the vignette exact")
	_check(panel.vignette_level.lock.locked, "The exact vignette did not lock its ordinary row")
	row._take_text("42,5%")
	_check(_same(_settings.damage_vignette, 0.425), "Typed 42,5%% gave %s" % _settings.damage_vignette)
	row._take_text("abc")
	_check(_same(_settings.damage_vignette, 0.425), "A word changed the vignette")
	if shown:
		row._take_text("42")
		row.slider.grab_focus()
		_key(KEY_RIGHT)
		_check(_same(_settings.damage_vignette, 0.43), "A step of the fine bar gave %s"
			% _settings.damage_vignette)
		_check(panel.current_hint() == row.hint,
			"The row's hint is not shown: %s" % panel.current_hint())
	fps_row.toggle.button_pressed = true
	fps_row._take_text("144 FPS")
	_check(_settings.max_fps == 144, "Typed 144 FPS gave %d" % _settings.max_fps)
	fps_row._take_text("")
	_check(_settings.max_fps == 0, "An empty frame cap field is not «no cap»: %d" % _settings.max_fps)
	fps_row.toggle.button_pressed = false
	row.toggle.button_pressed = false
	_check(not _settings.is_exact(&"damage_vignette") and _same(_settings.damage_vignette, 0.4)
		and not panel.vignette_level.lock.locked,
		"The switch turned off did not snap the vignette back: %s" % _settings.damage_vignette)
	_settings.set_damage_vignette(0.7)
	if shown:
		panel.show_tab(0)


func _key(keycode: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		root.push_input(event)


## «Настройки» grows the panel; Q/E go through the categories (round); a slider and a value
## row in focus change their setting with the arrows, and a setting changed elsewhere shows.
func _check_menu() -> void:
	var menu: Node = load(MAIN_MENU).instantiate()
	root.add_child(menu)
	current_scene = menu
	await process_frame
	menu.settings_button.pressed.emit()
	var start := Time.get_ticks_msec()
	while menu._settings_morph.progress < 1.0 and Time.get_ticks_msec() - start < OPEN_WAIT_MS:
		await process_frame
	await process_frame
	var panel: Node = menu.settings_panel
	_check(menu._settings_morph.progress >= 1.0 and panel.is_visible_in_tree() and panel._interactive,
		"«Настройки» did not open the settings panel")
	var last: int = panel._tabs.size() - 1
	_key(KEY_E)
	_check(panel._current == 1 and panel._pages[1].visible, "E did not open the next category")
	_key(KEY_Q)
	_key(KEY_Q)
	_check(panel._current == last and panel._pages[last].visible,
		"Q from the first category did not go round to the last")
	_key(KEY_E)
	_check(panel._current == 0 and panel._pages[0].visible, "E from the last category did not go round")

	panel.brightness.grab_focus()
	_key(KEY_RIGHT)
	_check(_same(_settings.brightness, 1.05), "The brightness slider gave %s, not 1.05" % _settings.brightness)
	panel.fps_limit.grab_focus()
	_key(KEY_LEFT)
	_check(_settings.max_fps == 240, "A step down from «no cap» gave %d, not 240" % _settings.max_fps)
	panel.background_fps.grab_focus()
	_key(KEY_RIGHT)
	_check(_settings.background_fps == 30, "The background frame row gave %d, not 30" % _settings.background_fps)
	_settings.set_background_fps(10)
	_check(panel.background_fps.index == 2, "The row did not follow a change made elsewhere")

	# An exact setting locks its row: the first press warns, the second takes it back.
	_settings.set_brightness(1.0)
	_settings.set_exact_value(&"brightness", 1.234)
	var lock: NelvarRowLock = panel.brightness.lock
	_check(lock.locked and lock.text == "123.4%", "The exact brightness did not lock its row: %s %s"
		% [lock.locked, lock.text])
	panel.brightness.grab_focus()
	_key(KEY_RIGHT)
	_check(_settings.is_exact(&"brightness") and _same(_settings.brightness, 1.234) and lock.armed,
		"The first press on a locked row changed it (or did not warn)")
	_check(panel.current_hint() == panel.ARMED_HINT, "The warning is not in the hint: %s"
		% panel.current_hint())
	_key(KEY_RIGHT)
	_check(not _settings.is_exact(&"brightness") and not lock.locked
		and _same(_settings.brightness, 1.3),
		"The second press did not take the value back and step: %s" % _settings.brightness)
	_settings.set_exact_value(&"background_fps", 45)
	_check(panel.background_fps.lock.locked and panel.background_fps.lock.text == "45 FPS",
		"The exact background cap did not lock its row")
	_settings.set_exact(&"background_fps", false)
	_check(not panel.background_fps.lock.locked and _settings.background_fps == 30,
		"Turned ordinary, the background row stayed locked")

	# A switch at the top of its page: one below the fold shows its change at once.
	await _check_toggle_slides(panel.vsync_check)
	await _check_option_slides(panel.background_fps)
	await _check_slider_glides(panel.brightness)
	await _check_wheel(panel)
	_check_advanced_page(panel)
	_check_developer(panel)

	_settings.set_vsync(true)
	_settings.set_brightness(1.0)
	_settings.set_max_fps(0)
	_settings.set_background_fps(0)
	menu.queue_free()
	current_scene = null
	await process_frame


## Alt+F12: the run is modified, «Разработчик» is listed and opened, F12's panel stays as it
## was. The main menu takes both back, unless the player is always a developer.
func _check_developer(panel: Node) -> void:
	var mode: Node = root.get_node("GameMode")
	var tabs: int = panel._tabs.size()
	var info: bool = _settings.show_info_panel
	_check(not mode.modified and not panel.developer_tab.visible,
		"«Разработчик» is listed in a standard run")
	var event := InputEventKey.new()
	event.keycode = KEY_F12
	event.physical_keycode = KEY_F12
	event.alt_pressed = true
	event.pressed = true
	root.push_input(event)
	_check(mode.modified, "Alt+F12 did not make the run modified")
	_check(_settings.show_info_panel == info, "Alt+F12 switched the info panel too")
	_check(panel._tabs.size() == tabs + 1 and panel.developer_page.visible
		and panel.developer_tab.has_focus(), "Alt+F12 did not open «Разработчик»")
	panel.always_developer_check.button_pressed = true
	mode.reset()
	_check(mode.modified, "«Всегда разработчик» did not keep the mode in the main menu")
	panel.always_developer_check.button_pressed = false
	mode.reset()
	_check(not mode.modified and panel._tabs.size() == tabs and panel._current == 0
		and not panel.developer_page.visible, "A standard run kept «Разработчик» open")


## A turn of the mouse wheel at `local` in `row`, pressed then released.
func _wheel(row: Control, local: Vector2, up: bool) -> void:
	await process_frame
	var at := root.get_final_transform() * (row.get_global_transform() * local)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
		event.pressed = pressed
		event.factor = 1.0
		event.position = at
		event.global_position = at
		root.push_input(event)
	await process_frame


## The wheel over a row's right part changes it (a switch: up on, down off), over its name
## it scrolls the page; the scroll bar's thumb dragged to the bottom shows the page's end.
func _check_wheel(panel: Node) -> void:
	# A headless window is 64 px: the game's size instead, and a filler that makes the «Экран»
	# page taller than the view.
	var window_size := root.size
	root.size = root.content_scale_size
	panel.show_tab(0)
	var scroll: ScrollContainer = panel.scroll
	var bar: NelvarScrollBar = panel.get_node("%ScrollBar")
	var filler := Control.new()
	filler.custom_minimum_size.y = 400.0
	panel._pages[0].add_child(filler)
	_settings.set_brightness(1.0)
	await process_frame
	_check(bar.is_needed(), "The «Экран» page fits: the wheel and the scroll bar cannot be checked")
	scroll.scroll_vertical = 0
	var row: NelvarSlider = panel.brightness
	await _wheel(row, Vector2(10.0, row.size.y / 2.0), false)
	_check(_same(_settings.brightness, 1.0) and scroll.scroll_vertical > 0,
		"The wheel over a slider's name did not scroll the page (brightness %s, scroll %d)"
		% [_settings.brightness, scroll.scroll_vertical])
	await _wheel(row, Vector2(row._bar_rect().position.x + 6.0, row.size.y / 2.0), true)
	_check(_same(_settings.brightness, 1.05),
		"The wheel over the slider's bar gave %s, not 1.05" % _settings.brightness)

	var check: NelvarToggle = panel.reduce_flashes_check
	_settings.set_reduce_flashes(false)
	scroll.ensure_control_visible(check)
	var right := Vector2(check.size.x - 20.0, check.size.y / 2.0)
	var top := scroll.scroll_vertical
	await _wheel(check, right, true)
	_check(_settings.reduce_flashes and scroll.scroll_vertical == top,
		"The wheel up over a switch's right half did not turn it on")
	await _wheel(check, right, true)
	_check(_settings.reduce_flashes, "A second turn up turned the switch off")
	await _wheel(check, right, false)
	_check(not _settings.reduce_flashes, "The wheel down over the switch did not turn it off")
	await _wheel(check, Vector2(10.0, check.size.y / 2.0), true)
	_check(not _settings.reduce_flashes, "The wheel over a switch's name changed it")

	var option: NelvarOptionRow = panel.window_mode
	scroll.ensure_control_visible(option)
	var mode: int = _settings.window_mode
	await _wheel(option, Vector2(option.size.x - 10.0, option.size.y / 2.0), mode == 0)
	_check(_settings.window_mode != mode, "The wheel over a value row's arrows changed nothing")
	_settings.set_window_mode(mode)

	scroll.scroll_vertical = 0
	await process_frame
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = Vector2(bar.size.x / 2.0, bar.size.y - 2.0)
		bar._gui_input(click)
	var end := scroll.get_v_scroll_bar()
	_check(is_equal_approx(scroll.scroll_vertical, end.max_value - end.page),
		"A click at the bottom of the scroll bar did not show the page's end: %d of %s"
		% [scroll.scroll_vertical, end.max_value - end.page])
	_settings.set_brightness(1.0)
	_settings.set_reduce_flashes(false)
	scroll.scroll_vertical = 0
	filler.free()
	root.size = window_size


## A switch's knob slides to its new side over a few frames instead of jumping there.
func _check_toggle_slides(check: NelvarToggle) -> void:
	var was := check.button_pressed
	var target := 0.0 if was else 1.0
	check.button_pressed = not was
	_check(check.shown == 1.0 - target, "The switch's knob jumped before its first frame")
	var between := false
	var start := Time.get_ticks_msec()
	while check.shown != target and Time.get_ticks_msec() - start < OPEN_WAIT_MS:
		await process_frame
		between = between or (check.shown > 0.0 and check.shown < 1.0)
	_check(check.shown == target and not check.is_sliding(),
		"The switch's knob did not reach its side: %s" % check.shown)
	_check(between, "The switch's knob jumped across instead of sliding")
	check.button_pressed = was
	await process_frame


## A value row's new value slides in over a few frames, the old one sliding out.
func _check_option_slides(row: NelvarOptionRow) -> void:
	await process_frame
	var was := row.index
	row.index = 0 if was != 0 else 1
	_check(row.is_sliding(), "The value row's change did not start sliding")
	var frames := 0
	var start := Time.get_ticks_msec()
	while row.is_sliding() and Time.get_ticks_msec() - start < OPEN_WAIT_MS:
		await process_frame
		frames += 1
	_check(not row.is_sliding() and frames > 1,
		"The value row did not slide over a few frames (%d)" % frames)
	row.index = was
	await process_frame


## A coarse slider's fill glides to the new value; a 1% one jumps there.
func _check_slider_glides(row: NelvarSlider) -> void:
	await process_frame
	var was := row.value()
	var share := func() -> float: return (row.value() - row.min_value) / (row.max_value - row.min_value)
	row.set_value_no_signal(row.max_value if was < row.max_value else row.min_value)
	_check(row.is_gliding(), "A %s-step slider's fill did not start gliding" % row.step)
	var between := false
	var start := Time.get_ticks_msec()
	while row.is_gliding() and Time.get_ticks_msec() - start < OPEN_WAIT_MS:
		await process_frame
		between = between or not is_equal_approx(row._shown, share.call())
	_check(not row.is_gliding() and is_equal_approx(row._shown, share.call()),
		"The slider's fill did not reach its value: %s" % row._shown)
	_check(between, "The slider's fill jumped instead of gliding")
	var coarse := row.step
	row.step = 0.01
	row.set_value_no_signal(was)
	_check(not row.is_gliding() and is_equal_approx(row._shown, share.call()),
		"A 1%-step slider's fill glided instead of following at once")
	row.step = coarse
	await process_frame


## «Об игре» opens its panel; «Назад» closes it, and so does a second press on «Об игре».
func _check_about() -> void:
	var menu: Node = load(MAIN_MENU).instantiate()
	root.add_child(menu)
	current_scene = menu
	await process_frame
	var panel: Node = menu.about_panel
	menu.about_button.pressed.emit()
	await process_frame
	_check(menu._open_panel == panel and panel.visible, "«Об игре» did not open its panel")
	menu.about_back.pressed.emit()
	_check(menu._open_panel == null, "«Назад» did not close «Об игре»")
	_check(await _until_hidden(panel), "«Об игре» stayed on screen after «Назад»")
	menu.about_button.pressed.emit()
	await process_frame
	_check(menu._open_panel == panel and panel.visible, "«Об игре» did not open a second time")
	menu.about_button.pressed.emit()
	_check(menu._open_panel == null, "A second press on «Об игре» did not close it")
	_check(await _until_hidden(panel), "«Об игре» stayed on screen after a second press")
	menu.queue_free()
	current_scene = null
	await process_frame


func _until_hidden(panel: Control) -> bool:
	var start := Time.get_ticks_msec()
	while panel.visible and Time.get_ticks_msec() - start < OPEN_WAIT_MS:
		await process_frame
	return not panel.visible
