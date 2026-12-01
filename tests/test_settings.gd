extends "res://tests/support/nelvar_test.gd"
## Player settings: every setting survives saving and loading, a missing file gives the
## defaults, old files (developer start flags, vignette levels) carry over, bad values are
## clamped or ignored, a file that does not parse is kept aside. The window's focus: the
## pause opens when it is lost, the background frame cap holds while it is away. The main
## menu's settings: a slider and a value row change their setting, Q/E switch categories.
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
## Longest wait for the settings panel to grow out of its button (it takes 0.45 s).
const OPEN_WAIT_MS := 2000

## What a settings file holds, as GameSettings keeps it.
const SAVED: Array[String] = [
	"show_info_panel", "dev_start", "damage_vignette", "damage_vignette_directional",
	"volumes", "mute_music_in_background", "pause_on_focus_loss", "max_fps", "vsync",
	"window_mode", "background_fps", "brightness", "show_fps",
]
## The settings without a file (window_mode 1: BORDERLESS).
const DEFAULTS := {
	"show_info_panel": false, "dev_start": &"", "damage_vignette": 0.7,
	"damage_vignette_directional": false,
	"volumes": {&"Master": 1.0, &"Music": 1.0, &"SFX": 1.0},
	"mute_music_in_background": false, "pause_on_focus_loss": true, "max_fps": 0,
	"vsync": true, "window_mode": 1, "background_fps": 30, "brightness": 1.0,
	"show_fps": false,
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
	await _check_menu()
	_check(FileAccess.get_md5(_script.PATH) == real_md5,
		"The player's settings file %s changed" % _script.PATH)
	_finish("%d settings checks; save/load, defaults, old and bad files, focus pause and frame cap, menu widgets." % _checks)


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
	settings.set_show_info_panel(true)
	settings.set_dev_start(&"fire_crater")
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
	_check(not saved.has_section_key("dev", "start_on_ice2")
		and not saved.has_section_key("hud", "damage_vignette_level"), "Saving kept the old keys")
	settings = _launch(FileAccess.get_file_as_string(_file))
	var loaded := _snapshot(settings)
	for key in SAVED:
		_check(_same(loaded[key], expected[key]), "%s was saved as %s, came back as %s"
			% [key, expected[key], loaded[key]])
	_quit(settings)


## Files from before the map catalog and the vignette strength.
func _check_legacy() -> void:
	var settings := _launch("[dev]\nstart_in_air=false\nstart_in_fire2=true\nstart_on_ice2=true\n"
		+ "[hud]\ndamage_vignette_level=1\n")
	_check(settings.dev_start == &"fire_crater", "The first old start flag that is on was not taken: %s"
		% settings.dev_start)
	_check(_same(settings.damage_vignette, 0.4), "An old vignette level did not carry over: %s"
		% settings.damage_vignette)
	_quit(settings)
	settings = _launch("[dev]\nstart_on_earth=true\nstart_on_ice2=true\n")
	_check(settings.dev_start.is_empty(), "The flag of a removed map started somewhere: %s"
		% settings.dev_start)
	_quit(settings)
	settings = _launch("[dev]\nstart=\"void\"\nstart_on_ice2=true\n")
	_check(settings.dev_start == &"void", "An old start flag won over the saved start")
	_quit(settings)


## Hand-edited values: out of range is clamped or snapped, a value of the wrong kind keeps
## the default.
func _check_bad_values() -> void:
	var settings := _launch("[hud]\nshow_info_panel=\"yes\"\ndamage_vignette=0.73\n"
		+ "[audio]\nmaster=1.7\nmusic=-0.5\nmute_music_in_background=1\n"
		+ "[game]\npause_on_focus_loss=0\n"
		+ "[display]\nmax_fps=1000\nvsync=\"off\"\nwindow_mode=7\nbackground_fps=20\n"
		+ "brightness=3.0\nshow_fps=2.5\n")
	var expected := {
		"show_info_panel": false, "damage_vignette": 0.7, "mute_music_in_background": true,
		"pause_on_focus_loss": false, "max_fps": 240, "vsync": true, "window_mode": 2,
		"background_fps": 30, "brightness": 1.5, "show_fps": true,
	}
	for key: String in expected:
		_check(_same(settings.get(key), expected[key]), "A bad %s was read as %s, not %s"
			% [key, settings.get(key), expected[key]])
	_check(_same(settings.volumes, {&"Master": 1.0, &"Music": 0.0, &"SFX": 1.0}),
		"Volumes out of 0..1 were not clamped: %s" % settings.volumes)
	_quit(settings)
	# Values of the wrong kind: the default, not 0 and not a stopped loading.
	settings = _launch("[dev]\nstart=5\nstart_in_void=\"yes\"\nstart_in_air=true\n"
		+ "[hud]\ndamage_vignette=[1]\n[audio]\nmaster=\"loud\"\nmusic=\"0.25\"\n"
		+ "[display]\nmax_fps={}\nwindow_mode=\"x\"\nbrightness=null\n")
	_check(settings.dev_start == &"air_islands", "A start of the wrong kind did not fall to the old flags: %s"
		% settings.dev_start)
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
	menu.queue_free()
	await process_frame


# --- Main menu ----------------------------------------------------------------------------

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

	_settings.set_brightness(1.0)
	_settings.set_max_fps(0)
	_settings.set_background_fps(0)
	menu.queue_free()
	current_scene = null
	await process_frame
