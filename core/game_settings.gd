extends Node
## Autoload: player settings that persist between launches (user://settings.cfg).
## F12 (input action "toggle_info_panel") shows or hides the in-game info panel
## from anywhere; the menu's settings panel edits the same value. F11 (input action
## "toggle_fullscreen") switches between a window and the last full-screen mode, also
## while paused.

signal info_panel_changed(shown: bool)
## The Wanderer the runs start as changed (wanderer).
signal wanderer_changed(id: StringName)
signal damage_vignette_changed()
signal volume_changed(bus: StringName, value: float)
signal display_changed()
signal audio_changed()
signal game_changed()
## A setting became exact («Расширенные», set_exact_value()) or ordinary again
## (set_exact(), or its ordinary row was used): is_exact(key).
signal exact_changed(key: StringName)
## The game window gained or lost focus (see is_window_focused()).
signal window_focus_changed(focused: bool)

## How long a slider's setting waits after its last step before it is written (ms).
const SAVE_DELAY_MS := 500
const PATH := "user://settings.cfg"
## Where the settings are read and written: PATH. Only tests/test_settings.gd points it
## elsewhere, at a file of its own, to run the real reading and writing without touching
## the player's settings.
static var path := PATH
## false: `path` is neither read nor written, the settings are the defaults, and the window's
## focus changes nothing (no pause, no background frame cap). Set by the tests
## (tests/support/nelvar_test.gd) before this autoload starts, so a test neither depends
## on the player's settings nor changes them.
static var persist := true

## Frame rate cap set by the game, frames per second; 0 is no cap. Separate
## from VSync: VSync holds frames to the monitor's refresh, the cap limits
## how many the game draws (the lower of the two wins). The defaults are
## Godot's: no cap, VSync on.
const MAX_FPS_MIN := 30
const MAX_FPS_MAX := 240
const MAX_FPS_STEP := 10
var max_fps := 0
var vsync := true

## How the game window takes the screen. BORDERLESS covers the screen with an
## ordinary window (quick to switch away from); EXCLUSIVE takes the monitor
## over (can lower latency a little). The game starts BORDERLESS, as
## display/window/size/mode in project.godot does.
enum WindowMode { WINDOWED, BORDERLESS, EXCLUSIVE }
const WINDOW_MODE_NAMES: Array[String] = ["Окно", "Без рамки", "Полный экран"]
const WINDOWED_SIZE := Vector2i(1280, 800)
var window_mode := WindowMode.BORDERLESS
## F11 from a window goes back to this one.
var _last_full_screen := WindowMode.BORDERLESS

## Frame rate cap while the game window is not focused (another window on
## top, or minimized); 0 keeps the usual one. Saves power and fan noise.
const BACKGROUND_FPS: Array[int] = [0, 30, 10]
const BACKGROUND_FPS_NAMES: Array[String] = ["Как обычно", "30 FPS", "10 FPS"]
var background_fps := 30
var _focused := true

## Exact settings (the settings' «Расширенные» category): a few settings may be set
## more finely than their ordinary rows allow, with no step. A setting set so is exact
## (is_exact()) until it is set the ordinary way again (its ordinary setter, or
## set_exact(key, false), which snaps it back to the ordinary step). Its value is kept in
## the same field as always; only its flag is kept apart, in the file's [exact] section.
## The keys: these, and the volume buses' names (VOLUME_BUSES).
const EXACT_VIGNETTE := &"damage_vignette"
const EXACT_BRIGHTNESS := &"brightness"
const EXACT_MAX_FPS := &"max_fps"
const EXACT_BACKGROUND_FPS := &"background_fps"
const EXACT_KEYS: Array[StringName] = [EXACT_BRIGHTNESS, EXACT_MAX_FPS, EXACT_BACKGROUND_FPS,
	EXACT_VIGNETTE, &"Master", &"Music", &"SFX"]
## An exact frame cap: any whole number in this range, or 0 (no cap).
const EXACT_MAX_FPS_MIN := 10
const EXACT_MAX_FPS_MAX := 500
## An exact background cap: any whole number up to this, or 0 (as usual).
const EXACT_BACKGROUND_FPS_MAX := 240
## Exact shares (the vignette, brightness, volumes) are kept to a thousandth: 0.1%.
const EXACT_SHARE_SCALE := 1000.0
## The keys set exactly (key -> true).
var _exact := {}

## Gamma over the whole picture: above 1 lifts the mid tones, below 1 darkens
## them; black and white stay. Drawn by DisplayOverlay.
const BRIGHTNESS_MIN := 0.5
const BRIGHTNESS_MAX := 1.5
const BRIGHTNESS_STEP := 0.05
var brightness := 1.0
## Frames per second in the top right corner (DisplayOverlay).
var show_fps := false
## The player's world position under the FPS counter (in its place without it), during a
## run (DisplayOverlay); what /tp takes.
var show_coords := false
## How strongly the camera shakes (a blow on the ground, a heavy step, the Rejection's
## tear): 0..1 in steps of CAMERA_SHAKE_STEP, 0 is still. Every shake's reach is
## multiplied by it (camera_shake_scale()).
const CAMERA_SHAKE_STEP := 0.1
var camera_shake := 1.0
## Bright flashes are dimmed: full-screen flashes and the picture tearing in the Void, the
## Rejection's flash, the mutation's flare at the screen's edges, the light bursting from
## the One. They keep FLASH_DIM of their strength (flash_scale()).
const FLASH_DIM := 0.3
var reduce_flashes := false

## In-game panel with the seed, world stats and controls. Hidden by default.
var show_info_panel := false
## Red vignette when the player is hurt: its strength 0..1 (0 is off), set
## in steps of VIGNETTE_STEP (or exactly: EXACT_VIGNETTE).
const VIGNETTE_STEP := 0.1
## Older settings files kept a level (index into these) instead.
const LEGACY_VIGNETTE_LEVELS: Array[float] = [0.0, 0.4, 0.7, 1.0]

var damage_vignette := 0.7
## Show only the side of the vignette facing whatever hurt the player.
var damage_vignette_directional := false
## The Wanderer chosen last on the main menu's «Играть» (NelvarWanderers): the next run
## starts as it, and the choice opens on it.
var wanderer := NelvarWanderers.AIR
## Volume per audio bus, 0..1 (default_bus_layout.tres): everything, music,
## sound effects.
const VOLUME_BUSES: Array[StringName] = [&"Master", &"Music", &"SFX"]
var volumes := {&"Master": 1.0, &"Music": 1.0, &"SFX": 1.0}
## Music fades out while the game window is not focused and back in when it is.
var mute_music_in_background := false
## All of the game's sound (the Master bus) does so.
var mute_in_background := false
## Seconds for a bus to fade out / back in.
const MUSIC_FADE_OUT := 0.4
const MUSIC_FADE_IN := 0.8
## A bus is played at its volume times its gain here (0..1): the background fades.
var _gains := {&"Master": 1.0, &"Music": 1.0}
var _gain_tweens := {}

## The window's focus is followed through the engine's notifications and, in
## case a window manager drops one (some Linux WMs do), also polled this often.
const FOCUS_POLL_INTERVAL := 0.25
var _focus_poll_wait := 0.0
## Set once the window has been focused at least once: a window manager can
## leave a new window unfocused at start, which is not the player leaving.
var _had_focus := false

## The run pauses (the pause menu opens) when the window loses focus.
var pause_on_focus_loss := true
## How the run key (input action "toggle_run") works: TOGGLE — a press starts or stops
## running; HOLD — the player runs while it is held. Either way running needs movement,
## and an attack stops it until the key is pressed again (NelvarPlayer).
enum RunMode { TOGGLE, HOLD }
const RUN_MODE_NAMES: Array[String] = ["Переключать", "Удерживать"]
var run_mode := RunMode.TOGGLE
## The pause menu's «В главное меню» and «Выйти из игры» ask once more before the run is
## lost; off: they go at once.
var confirm_run_exit := true
## The console offers every command in a standard run too, without `/modified` first: the
## first command closed to a standard run makes it modified as it runs (NelvarCommandTree.
## auto_unlock), and the console says so. Off: such commands wait for `/modified`.
var console_without_modified := false
## Every run is modified from the start, without Alt+F12 or `/modified`, and the main menu
## does not make it standard again (GameMode.reset()).
var always_developer := false
## The VSync mode last set on the window (-1: none yet).
var _applied_vsync := -1
## When a slider's setting is to be written (Time.get_ticks_msec; -1: nothing waits).
var _save_at := -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not persist:
		pause_on_focus_loss = false
		background_fps = 0
	var config := ConfigFile.new()
	var loaded := config.load(path) if persist else ERR_SKIP
	if loaded != OK and loaded != ERR_FILE_NOT_FOUND and loaded != ERR_SKIP:
		push_warning("Настройки %s не прочитаны (%s): до первого сохранения — по умолчанию." % [
			path, error_string(loaded)])
	if loaded == OK:
		for key in EXACT_KEYS:
			if _flag(config, "exact", String(key).to_lower(), false):
				_exact[key] = true
		show_info_panel = _flag(config, "hud", "show_info_panel", show_info_panel)
		wanderer = _load_wanderer(config)
		if config.has_section_key("hud", "damage_vignette"):
			damage_vignette = _fit(EXACT_VIGNETTE,
				_number(config, "hud", "damage_vignette", damage_vignette), is_exact(EXACT_VIGNETTE))
		elif config.has_section_key("hud", "damage_vignette_level"):
			var level := _number(config, "hud", "damage_vignette_level", -1.0)
			if level >= 0.0:
				damage_vignette = LEGACY_VIGNETTE_LEVELS[clampi(int(level), 0,
					LEGACY_VIGNETTE_LEVELS.size() - 1)]
		damage_vignette_directional = _flag(config, "hud", "damage_vignette_directional",
			damage_vignette_directional)
		for bus in VOLUME_BUSES:
			volumes[bus] = _fit(bus, _number(config, "audio", String(bus).to_lower(), volumes[bus]),
				is_exact(bus))
		mute_music_in_background = _flag(config, "audio", "mute_music_in_background",
			mute_music_in_background)
		mute_in_background = _flag(config, "audio", "mute_in_background", mute_in_background)
		pause_on_focus_loss = _flag(config, "game", "pause_on_focus_loss", pause_on_focus_loss)
		run_mode = clampi(int(_number(config, "game", "run_mode", run_mode)),
			0, RunMode.size() - 1) as RunMode
		confirm_run_exit = _flag(config, "game", "confirm_run_exit", confirm_run_exit)
		console_without_modified = _flag(config, "game", "console_without_modified",
			console_without_modified)
		always_developer = _flag(config, "game", "always_developer", always_developer)
		max_fps = int(_fit(EXACT_MAX_FPS, _number(config, "display", "max_fps", max_fps),
			is_exact(EXACT_MAX_FPS)))
		vsync = _flag(config, "display", "vsync", vsync)
		window_mode = clampi(int(_number(config, "display", "window_mode", window_mode)),
			0, WindowMode.size() - 1) as WindowMode
		var background := int(_number(config, "display", "background_fps", background_fps))
		if is_exact(EXACT_BACKGROUND_FPS):
			background_fps = int(_fit(EXACT_BACKGROUND_FPS, background, true))
		elif background in BACKGROUND_FPS:
			background_fps = background
		brightness = _fit(EXACT_BRIGHTNESS, _number(config, "display", "brightness", brightness),
			is_exact(EXACT_BRIGHTNESS))
		show_fps = _flag(config, "display", "show_fps", show_fps)
		show_coords = _flag(config, "display", "show_coords", show_coords)
		camera_shake = _snap_shake(_number(config, "display", "camera_shake", camera_shake))
		reduce_flashes = _flag(config, "display", "reduce_flashes", reduce_flashes)
	if window_mode != WindowMode.WINDOWED:
		_last_full_screen = window_mode
	for bus in VOLUME_BUSES:
		_apply_volume(bus)
	_apply_window_mode()
	_apply_display()


func _notification(what: int) -> void:
	match what:
		# The window's own notification comes first (the application's about
		# 0.25 s later); either one is enough.
		NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_set_focused(false)
		NOTIFICATION_WM_WINDOW_FOCUS_IN, NOTIFICATION_APPLICATION_FOCUS_IN:
			_set_focused(true)


func _process(delta: float) -> void:
	if _save_at >= 0 and Time.get_ticks_msec() >= _save_at:
		_save()
	# Headless runs (the tests) have no window to be focused.
	if DisplayServer.get_name() == "headless":
		return
	_focus_poll_wait -= delta
	if _focus_poll_wait > 0.0:
		return
	_focus_poll_wait = FOCUS_POLL_INTERVAL
	var window := get_window()
	_set_focused(DisplayServer.window_is_focused() and window.mode != Window.MODE_MINIMIZED)


## Whether the player is looking at the game: drives the background frame
## cap, the background music fade and the pause on focus loss.
func is_window_focused() -> bool:
	return _focused


## The window has been focused since the game started: losing focus now
## means the player went elsewhere.
func window_had_focus() -> bool:
	return _had_focus


func _set_focused(focused: bool) -> void:
	if focused:
		_had_focus = true
	if focused == _focused:
		return
	_focused = focused
	_apply_display()
	_fade_background()
	window_focus_changed.emit(focused)


func set_pause_on_focus_loss(enabled: bool) -> void:
	if enabled == pause_on_focus_loss:
		return
	pause_on_focus_loss = enabled
	_save()
	game_changed.emit()


func set_run_mode(mode: RunMode) -> void:
	if mode == run_mode:
		return
	run_mode = mode
	_save()
	game_changed.emit()


func set_confirm_run_exit(enabled: bool) -> void:
	if enabled == confirm_run_exit:
		return
	confirm_run_exit = enabled
	_save()
	game_changed.emit()


func set_console_without_modified(enabled: bool) -> void:
	if enabled == console_without_modified:
		return
	console_without_modified = enabled
	_save()
	game_changed.emit()


func set_always_developer(enabled: bool) -> void:
	if enabled == always_developer:
		return
	always_developer = enabled
	_save()
	game_changed.emit()


func set_mute_music_in_background(enabled: bool) -> void:
	if enabled == mute_music_in_background:
		return
	mute_music_in_background = enabled
	_fade_background()
	_save()
	audio_changed.emit()


func set_mute_in_background(enabled: bool) -> void:
	if enabled == mute_in_background:
		return
	mute_in_background = enabled
	_fade_background()
	_save()
	audio_changed.emit()


## Fades the music (mute_music_in_background) and all the sound (mute_in_background)
## out while the window is not focused, and back in when it is.
func _fade_background() -> void:
	_fade_bus(&"Music", mute_music_in_background)
	_fade_bus(&"Master", mute_in_background)


func _fade_bus(bus: StringName, mute_in_background_now: bool) -> void:
	var target := 0.0 if mute_in_background_now and not _focused else 1.0
	var tween: Tween = _gain_tweens.get(bus)
	if tween != null:
		tween.kill()
	var gain: float = _gains[bus]
	if is_equal_approx(target, gain):
		return
	var time := MUSIC_FADE_OUT if target < gain else MUSIC_FADE_IN
	tween = create_tween().set_ignore_time_scale(true)
	tween.tween_method(_set_gain.bind(bus), gain, target, time * absf(target - gain))
	_gain_tweens[bus] = tween


func _set_gain(gain: float, bus: StringName) -> void:
	_gains[bus] = gain
	_apply_volume(bus)


func _input(event: InputEvent) -> void:
	# Exactly F12: Alt+F12 is the developer mode (DevConsole).
	if event.is_action_pressed("toggle_info_panel", false, true):
		set_show_info_panel(not show_info_panel)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_fullscreen"):
		toggle_full_screen()
		get_viewport().set_input_as_handled()


func set_show_info_panel(shown: bool) -> void:
	if shown == show_info_panel:
		return
	show_info_panel = shown
	_save()
	info_panel_changed.emit(shown)


## `fps` 0 is no cap; anything else is kept within MAX_FPS_MIN..MAX_FPS_MAX.
func set_max_fps(fps: int) -> void:
	fps = _snap_max_fps(fps)
	var dropped := _exact.erase(EXACT_MAX_FPS)
	if fps == max_fps and not dropped:
		return
	max_fps = fps
	_apply_display()
	_save_soon()
	_emit_dropped(EXACT_MAX_FPS, dropped)
	display_changed.emit()


func set_vsync(enabled: bool) -> void:
	if enabled == vsync:
		return
	vsync = enabled
	_apply_display()
	_save()
	display_changed.emit()


func _snap_max_fps(fps: int) -> int:
	if fps <= 0:
		return 0
	fps = roundi(float(fps) / MAX_FPS_STEP) * MAX_FPS_STEP
	return clampi(fps, MAX_FPS_MIN, MAX_FPS_MAX)


func set_window_mode(mode: WindowMode) -> void:
	if mode == window_mode:
		return
	window_mode = mode
	if mode != WindowMode.WINDOWED:
		_last_full_screen = mode
	_apply_window_mode()
	_save()
	display_changed.emit()


## F11: a window <-> the full-screen mode used last.
func toggle_full_screen() -> void:
	set_window_mode(_last_full_screen if window_mode == WindowMode.WINDOWED
		else WindowMode.WINDOWED)


func set_background_fps(fps: int) -> void:
	if fps not in BACKGROUND_FPS:
		return
	var dropped := _exact.erase(EXACT_BACKGROUND_FPS)
	if fps == background_fps and not dropped:
		return
	background_fps = fps
	_apply_display()
	_save()
	_emit_dropped(EXACT_BACKGROUND_FPS, dropped)
	display_changed.emit()


func set_brightness(value: float) -> void:
	value = _snap_brightness(value)
	var dropped := _exact.erase(EXACT_BRIGHTNESS)
	if is_equal_approx(value, brightness) and not dropped:
		return
	brightness = value
	_save_soon()
	_emit_dropped(EXACT_BRIGHTNESS, dropped)
	display_changed.emit()


func set_show_fps(shown: bool) -> void:
	if shown == show_fps:
		return
	show_fps = shown
	_save()
	display_changed.emit()


func set_show_coords(shown: bool) -> void:
	if shown == show_coords:
		return
	show_coords = shown
	_save()
	display_changed.emit()


func set_camera_shake(strength: float) -> void:
	strength = _snap_shake(strength)
	if is_equal_approx(strength, camera_shake):
		return
	camera_shake = strength
	_save_soon()
	display_changed.emit()


## The autoload, looked up; null before it exists. Scripts the tests compile before the
## autoloads exist (the player, the effects) cannot name GameSettings: they preload this
## script and use the static functions below.
static func instance() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(^"GameSettings") if tree != null else null


## What a camera shake's reach is multiplied by: camera_shake (1 without the autoload).
static func camera_shake_scale() -> float:
	var settings := instance()
	return settings.camera_shake if settings != null else 1.0


## Whole steps, divided rather than multiplied back so 0.7 is saved as 0.7.
static func _snap_shake(strength: float) -> float:
	return clampf(roundf(strength / CAMERA_SHAKE_STEP) / roundf(1.0 / CAMERA_SHAKE_STEP), 0.0, 1.0)


func set_reduce_flashes(enabled: bool) -> void:
	if enabled == reduce_flashes:
		return
	reduce_flashes = enabled
	_save()
	display_changed.emit()


## What a bright flash's strength is multiplied by: FLASH_DIM with reduce_flashes, else 1.
static func flash_scale() -> float:
	var settings := instance()
	return FLASH_DIM if settings != null and settings.reduce_flashes else 1.0


## The run key is held to run (run_mode HOLD), not pressed to switch.
static func is_run_held() -> bool:
	var settings := instance()
	return settings != null and settings.run_mode == RunMode.HOLD


## Whole steps, divided rather than multiplied back so 1.15 is saved as 1.15.
func _snap_brightness(value: float) -> float:
	var steps := roundf((value - BRIGHTNESS_MIN) / BRIGHTNESS_STEP)
	return clampf(BRIGHTNESS_MIN + steps / roundf(1.0 / BRIGHTNESS_STEP),
		BRIGHTNESS_MIN, BRIGHTNESS_MAX)


## The frame cap now: the player's, or the background one if it is lower and
## the window is not focused.
func _frame_cap() -> int:
	if _focused or background_fps == 0:
		return max_fps
	return background_fps if max_fps == 0 else mini(max_fps, background_fps)


func _apply_display() -> void:
	Engine.max_fps = _frame_cap()
	# Only on a change: on some drivers setting it recreates the swapchain, and this runs
	# on every focus change (Alt-Tab would stutter).
	var mode := DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
	if mode != _applied_vsync:
		_applied_vsync = mode
		DisplayServer.window_set_vsync_mode(mode)


## A saved on/off value: a bool or a number; anything else (a hand-edited string, nothing
## saved) keeps `fallback` (bool() of a string is a script error that would stop _ready).
## A number saved at `section`/`key` (a numeric string too); `fallback` when it is missing
## or not a number, so a hand-edited value neither stops the loading nor reads as 0.
static func _number(config: ConfigFile, section: String, key: String, fallback: float) -> float:
	var value: Variant = config.get_value(section, key, fallback)
	if value is int or value is float:
		return value
	if (value is String or value is StringName) and String(value).is_valid_float():
		return String(value).to_float()
	return fallback


static func _flag(config: ConfigFile, section: String, key: String, fallback: bool) -> bool:
	var value: Variant = config.get_value(section, key, fallback)
	if value is bool:
		return value
	if value is int or value is float:
		return value != 0
	return fallback


func _apply_window_mode() -> void:
	var window := get_window()
	match window_mode:
		WindowMode.BORDERLESS:
			window.mode = Window.MODE_FULLSCREEN
		WindowMode.EXCLUSIVE:
			window.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		_:
			if window.mode == Window.MODE_WINDOWED:
				return
			window.mode = Window.MODE_WINDOWED
			# Starting full screen leaves no previous windowed size to
			# restore, so set it and center the window on its screen.
			window.size = WINDOWED_SIZE
			window.move_to_center()


## The next run starts as Wanderer `id` (NelvarWanderers); an unknown one is ignored.
func set_wanderer(id: StringName) -> void:
	if id == wanderer or not NelvarWanderers.has(id):
		return
	wanderer = id
	# Walking the Wanderer slots chooses each one: written once the choice rests.
	_save_soon()
	wanderer_changed.emit(id)


## The saved Wanderer. Settings saved before the Wanderer choice kept the developer menu's
## one under [dev]; it is taken over. Unknown or missing: Air.
static func _load_wanderer(config: ConfigFile) -> StringName:
	var saved: Variant = config.get_value("game", "wanderer", config.get_value("dev", "wanderer", ""))
	var id := StringName(saved) if saved is String or saved is StringName else &""
	return id if NelvarWanderers.has(id) else NelvarWanderers.AIR


func set_damage_vignette(strength: float) -> void:
	strength = _snap_vignette(strength)
	var dropped := _exact.erase(EXACT_VIGNETTE)
	if is_equal_approx(strength, damage_vignette) and not dropped:
		return
	damage_vignette = strength
	_save_soon()
	_emit_dropped(EXACT_VIGNETTE, dropped)
	damage_vignette_changed.emit()


## Whole steps, divided rather than multiplied back so 0.7 is saved as 0.7.
func _snap_vignette(strength: float) -> float:
	return clampf(roundf(strength / VIGNETTE_STEP) / roundf(1.0 / VIGNETTE_STEP), 0.0, 1.0)


func set_damage_vignette_directional(enabled: bool) -> void:
	if enabled == damage_vignette_directional:
		return
	damage_vignette_directional = enabled
	_save()
	damage_vignette_changed.emit()


func volume(bus: StringName) -> float:
	return volumes.get(bus, 1.0)


## `value` 0..1 as on the slider (whole percents).
func set_volume(bus: StringName, value: float) -> void:
	if not volumes.has(bus):
		return
	value = _fit(bus, value, false)
	var dropped := _exact.erase(bus)
	if is_equal_approx(value, volumes[bus]) and not dropped:
		return
	volumes[bus] = value
	_apply_volume(bus)
	_save_soon()
	_emit_dropped(bus, dropped)
	volume_changed.emit(bus, value)


# --- Exact settings ------------------------------------------------------------

## Whether setting `key` (EXACT_KEYS) is set exactly, past its ordinary step.
func is_exact(key: StringName) -> bool:
	return _exact.has(key)


## The value of setting `key` (EXACT_KEYS) now, exact or not: a share for the vignette,
## brightness and volumes, frames per second for the caps (0: no cap / as usual).
func exact_value(key: StringName) -> float:
	match key:
		EXACT_VIGNETTE:
			return damage_vignette
		EXACT_BRIGHTNESS:
			return brightness
		EXACT_MAX_FPS:
			return max_fps
		EXACT_BACKGROUND_FPS:
			return background_fps
	return volume(key)


## Sets setting `key` exactly: no step, only its exact range (_fit()). It stays exact
## until it is set the ordinary way again.
func set_exact_value(key: StringName, value: float) -> void:
	if key not in EXACT_KEYS:
		return
	var was_exact := is_exact(key)
	_exact[key] = true
	value = _fit(key, value, true)
	var same := is_equal_approx(value, exact_value(key))
	if same and was_exact:
		return
	if not same:
		_store(key, value)
	_save_soon()
	if not was_exact:
		exact_changed.emit(key)
	if not same:
		_emit_value_changed(key)


## Turns setting `key` exact (keeping its value) or ordinary: then its value snaps to the
## ordinary row's nearest step.
func set_exact(key: StringName, exact: bool) -> void:
	if key not in EXACT_KEYS or exact == is_exact(key):
		return
	if exact:
		_exact[key] = true
		_save()
		exact_changed.emit(key)
		return
	_exact.erase(key)
	var value := _fit(key, exact_value(key), false)
	var same := is_equal_approx(value, exact_value(key))
	if not same:
		_store(key, value)
	_save()
	exact_changed.emit(key)
	if not same:
		_emit_value_changed(key)


## `value` made fit for setting `key`: exact — only kept in its exact range (shares to
## a thousandth, frame caps to whole frames); ordinary — snapped to its ordinary step.
func _fit(key: StringName, value: float, exact: bool) -> float:
	match key:
		EXACT_VIGNETTE:
			return _exact_share(value, 0.0, 1.0) if exact else _snap_vignette(value)
		EXACT_BRIGHTNESS:
			return _exact_share(value, BRIGHTNESS_MIN, BRIGHTNESS_MAX) if exact \
				else _snap_brightness(value)
		EXACT_MAX_FPS:
			var fps := roundi(value)
			if not exact:
				return _snap_max_fps(fps)
			return 0 if fps <= 0 else clampi(fps, EXACT_MAX_FPS_MIN, EXACT_MAX_FPS_MAX)
		EXACT_BACKGROUND_FPS:
			var fps := roundi(value)
			return clampi(fps, 0, EXACT_BACKGROUND_FPS_MAX) if exact else _nearest_background_fps(fps)
	# A volume: the ordinary slider's step is 1%.
	if exact:
		return _exact_share(value, 0.0, 1.0)
	return clampf(roundf(value * 100.0) / 100.0, 0.0, 1.0)


## Divided rather than multiplied back, so 0.375 is saved as 0.375.
static func _exact_share(value: float, low: float, high: float) -> float:
	return clampf(roundf(value * EXACT_SHARE_SCALE) / EXACT_SHARE_SCALE, low, high)


## The ordinary choice nearest to an exact background cap; 0 (as usual) stays.
static func _nearest_background_fps(fps: int) -> int:
	if fps <= 0:
		return 0
	var nearest := 0
	for choice in BACKGROUND_FPS:
		if choice > 0 and (nearest == 0 or absi(choice - fps) < absi(nearest - fps)):
			nearest = choice
	return nearest


func _store(key: StringName, value: float) -> void:
	match key:
		EXACT_VIGNETTE:
			damage_vignette = value
		EXACT_BRIGHTNESS:
			brightness = value
		EXACT_MAX_FPS:
			max_fps = int(value)
			_apply_display()
		EXACT_BACKGROUND_FPS:
			background_fps = int(value)
			_apply_display()
		_:
			volumes[key] = value
			_apply_volume(key)


func _emit_value_changed(key: StringName) -> void:
	match key:
		EXACT_VIGNETTE:
			damage_vignette_changed.emit()
		EXACT_BRIGHTNESS, EXACT_MAX_FPS, EXACT_BACKGROUND_FPS:
			display_changed.emit()
		_:
			volume_changed.emit(key, volumes[key])


## An ordinary setter took setting `key` back from the exact one.
func _emit_dropped(key: StringName, dropped: bool) -> void:
	if dropped:
		exact_changed.emit(key)


# The slider is squared on the way to loudness, so its middle sounds like
# the middle (half is -12 dB) rather than barely quieter than full. Zero mutes.
func _apply_volume(bus: StringName) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index < 0:
		push_warning("Нет аудиошины %s." % bus)
		return
	var value: float = volumes[bus] * _gains.get(bus, 1.0)
	AudioServer.set_bus_mute(index, value <= 0.0)
	AudioServer.set_bus_volume_db(index, linear_to_db(value * value) if value > 0.0 else -80.0)


## A slider moves in many small steps: its setting is written once it rests for
## SAVE_DELAY_MS (or when the game quits), not on every step.
func _save_soon() -> void:
	_save_at = Time.get_ticks_msec() + SAVE_DELAY_MS


func _exit_tree() -> void:
	if _save_at >= 0:
		_save()


func _save() -> void:
	_save_at = -1
	if not persist:
		return
	var config := ConfigFile.new()
	# Keep any other sections already saved. A file that does not parse is kept aside
	# rather than lost: it is overwritten with these settings alone.
	var loaded := config.load(path)
	if loaded != OK and loaded != ERR_FILE_NOT_FOUND:
		var aside := path.get_basename() + ".broken.cfg"
		DirAccess.copy_absolute(path, aside)
		push_warning("Настройки %s не прочитаны (%s): старый файл сохранён как %s." % [
			path, error_string(loaded), aside])
		config = ConfigFile.new()
	config.set_value("hud", "show_info_panel", show_info_panel)
	config.set_value("game", "wanderer", String(wanderer))
	# The developer menu is gone (its start is the console's /start, for one run): its
	# section, the old Wanderer kept there included, goes.
	if config.has_section("dev"):
		config.erase_section("dev")
	config.set_value("hud", "damage_vignette", damage_vignette)
	if config.has_section_key("hud", "damage_vignette_level"):
		config.erase_section_key("hud", "damage_vignette_level")
	config.set_value("hud", "damage_vignette_directional", damage_vignette_directional)
	for bus in VOLUME_BUSES:
		config.set_value("audio", String(bus).to_lower(), volumes[bus])
	config.set_value("audio", "mute_music_in_background", mute_music_in_background)
	config.set_value("audio", "mute_in_background", mute_in_background)
	config.set_value("game", "pause_on_focus_loss", pause_on_focus_loss)
	config.set_value("game", "run_mode", run_mode)
	config.set_value("game", "confirm_run_exit", confirm_run_exit)
	config.set_value("game", "console_without_modified", console_without_modified)
	config.set_value("game", "always_developer", always_developer)
	config.set_value("display", "max_fps", max_fps)
	config.set_value("display", "vsync", vsync)
	config.set_value("display", "window_mode", window_mode)
	config.set_value("display", "background_fps", background_fps)
	config.set_value("display", "brightness", brightness)
	config.set_value("display", "show_fps", show_fps)
	config.set_value("display", "show_coords", show_coords)
	config.set_value("display", "camera_shake", camera_shake)
	config.set_value("display", "reduce_flashes", reduce_flashes)
	if config.has_section("exact"):
		config.erase_section("exact")
	for key in EXACT_KEYS:
		if is_exact(key):
			config.set_value("exact", String(key).to_lower(), true)
	var error := config.save(path)
	if error != OK:
		push_warning("Не удалось сохранить настройки: %s" % error_string(error))
