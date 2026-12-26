extends "res://tests/support/nelvar_test.gd"
## The UI around the game: the pause menu (what Esc closes first, the "are you sure?" of
## leaving), the console's opening and closing (the pause it found is the pause it leaves),
## the boss bar following its boss, the autoloads GameMusic, GameSettings (F11) and
## DisplayOverlay, and the fx (the occlusion outline, the wind streaks).
## Run: godot --headless --path . --script tests/test_ui.gd

# Loaded at run time: these scripts use autoloads, which a preload here would compile
# before they exist.
const PAUSE_MENU := "res://ui/pause_menu/pause_menu.tscn"
const BOSS_HUD := "res://ui/location_ui/boss_hud.tscn"
const OUTLINE := "res://fx/occlusion_outline.gd"
const WIND := "res://fx/wind_particles.gd"

## Untyped: autoloads cannot be named at compile time.
var _console
var _music
var _settings
var _overlay
## A stand-in for the player: the console opens only during a run.
var _player: Node2D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_console = root.get_node("DevConsole")
	_music = root.get_node("GameMusic")
	_settings = root.get_node("GameSettings")
	_overlay = root.get_node("DisplayOverlay")
	_player = Node2D.new()
	_player.add_to_group(&"player")
	root.add_child(_player)

	var menu = (load(PAUSE_MENU) as PackedScene).instantiate()
	root.add_child(menu)
	await process_frame
	await _check_pause_menu(menu)
	await _check_console(menu)
	_check_leaving(menu)
	_player.queue_free()
	await _check_boss_hud()
	_check_music()
	_check_fullscreen()
	await _check_overlay()
	await _check_outline()
	await _check_wind()
	paused = false
	_finish("%d UI checks; Esc order, leaving, console pause, boss bar, music, F11, overlay, fx." % _checks)


# --- Input -------------------------------------------------------------------------------

## A key press and its release through the viewport, as from the keyboard.
func _key(keycode: Key, unicode := 0) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.unicode = unicode
		event.pressed = pressed
		root.push_input(event)


## Frames go by until `condition` holds (true) or `limit` real seconds pass (false): an
## animation's end, without betting on how fast headless frames run.
func _until(condition: Callable, limit := 5.0) -> bool:
	var started := Time.get_ticks_msec()
	while not condition.call():
		if Time.get_ticks_msec() - started > limit * 1000.0:
			return false
		await process_frame
	return true


func _muffled() -> bool:
	var bus := AudioServer.get_bus_index(&"Music")
	return AudioServer.is_bus_effect_enabled(bus, _music._muffle_index)


# --- Pause menu --------------------------------------------------------------------------

## Esc opens the pause, then closes what is on top first: the settings, the inventory, an
## "are you sure?", and only then the pause itself.
func _check_pause_menu(menu) -> void:
	_check(menu.settings_panel == null, "A map brings the settings with it before any pause")
	_key(KEY_ESCAPE)
	_check(menu._open and menu.visible and paused, "Esc did not open the pause")
	_check(not menu.inventory_button.visible, "The inventory is offered without a mutating player")
	var muffled := func() -> bool: return _muffled() and is_equal_approx(_music._muffle.cutoff_hz, _music.MUFFLED_CUTOFF)
	_check(await _until(muffled), "The pause did not muffle the music")
	_check(await _until(func() -> bool: return menu.settings_panel != null), "The pause did not make the settings")

	menu.settings_button.pressed.emit()
	await _until(func() -> bool: return menu._settings_morph.progress == 1.0)
	_key(KEY_ESCAPE)
	_check(menu._open and not menu._settings_morph.is_open(), "Esc in the settings did not close just them")
	var back := func() -> bool: return not menu.settings_panel.visible and menu.resume_button.focus_mode == Control.FOCUS_ALL
	_check(await _until(back), "The closed settings did not give the dialog back")

	# The button is hidden without a mutating player; the panel opens all the same, empty
	# (hidden first: a refresh() that breaks off would leave it so).
	menu.inventory_panel._empty.visible = false
	menu._open_inventory()
	_check(menu.inventory_panel.visible and menu.inventory_panel._empty.visible,
		"The inventory did not open empty without a mutating player")
	_key(KEY_ESCAPE)
	_check(menu._open and not menu.inventory_panel.visible and menu.dialog.visible,
		"Esc in the inventory did not close just it")

	menu.main_menu_button.pressed.emit()
	_key(KEY_ESCAPE)
	_check(menu._open and menu._confirming == null and menu.main_menu_button.text != menu.CONFIRM_TEXT,
		"Esc did not take the question back first")

	_key(KEY_ESCAPE)
	_check(not menu._open and not paused, "Esc did not resume the game")
	_check(await _until(func() -> bool: return not menu.visible), "The menu did not fade out")
	_check(await _until(func() -> bool: return not _muffled()), "The music stayed muffled after the pause")


# --- Console -----------------------------------------------------------------------------

## "/" opens the console during a run and stops the game; Esc and Enter close it and give
## back the pause it found; Esc in it never reaches the pause menu.
func _check_console(menu) -> void:
	_key(KEY_SLASH, 47)
	_check(_console.is_open() and paused, "/ did not open the console and stop the game")
	_check(_console._line.text == "/" and _console._line.has_focus(), "The opening / was typed twice or the line has no focus")
	_key(KEY_ESCAPE)
	_check(not _console.is_open() and not paused, "Esc did not close the console back into the running game")
	_check(not menu._open, "Esc in the console opened the pause")

	_console.open()
	_key(KEY_ENTER)
	_check(not _console.is_open() and not paused, "Enter on a bare / did not close the console")

	menu.open_pause()
	_key(KEY_SLASH, 47)
	_check(not _console.is_open(), "/ opened the console under the pause")
	# Opened on a paused game anyway: closing leaves it paused, the pause menu still open.
	_console.open()
	_key(KEY_ESCAPE)
	_check(not _console.is_open() and paused and menu._open, "Closing the console unpaused a paused game")
	menu._resume()
	await process_frame


# --- Leaving the run ---------------------------------------------------------------------

## «Выйти из игры» asks first; moving away takes the question back, the second press quits.
func _check_leaving(menu) -> void:
	menu.open_pause()
	var quit_button: Button = menu.quit_button
	var label := quit_button.text
	# Its quit is GameMusic.quit_game, which would end this test: swapped for a stand-in.
	var quits := [0]
	var asking := Callable()
	for connection in quit_button.pressed.get_connections():
		if (connection["callable"] as Callable).get_method() == &"_ask_or_do":
			asking = connection["callable"]
	var quit: Callable = asking.get_bound_arguments()[1] if asking.is_valid() else Callable()
	_check(quit.get_object() == _music and quit.get_method() == &"quit_game",
		"«Выйти из игры» does not end in GameMusic.quit_game")
	if not asking.is_valid():
		menu.free()
		return
	quit_button.pressed.disconnect(asking)
	quit_button.pressed.connect(Callable(menu, &"_ask_or_do").bind(quit_button, func() -> void: quits[0] += 1))

	quit_button.grab_focus()
	quit_button.pressed.emit()
	_check(quit_button.text == menu.CONFIRM_TEXT and quits[0] == 0, "The first press did not ask")
	menu.resume_button.grab_focus()
	_check(quit_button.text == label and menu._confirming == null, "Moving away did not take the question back")
	quit_button.grab_focus()
	quit_button.pressed.emit()
	quit_button.pressed.emit()
	_check(quits[0] == 1 and quit_button.text == label, "The second press did not quit")

	# Gone while open (back to the menu): nothing stays paused or muffled.
	menu.free()
	_check(not paused and not _muffled(), "A pause menu gone while open left the game paused or muffled")


# --- Boss bar ----------------------------------------------------------------------------

## The bar follows its boss: health moves the fill, the pale chip catches up later; a new
## phase lights its diamond, empties the bar and fills it again in the phase's colour.
func _check_boss_hud() -> void:
	var hud = (load(BOSS_HUD) as PackedScene).instantiate()
	hud.phase_colors = [Color.RED, Color.GREEN, Color.BLUE] as Array[Color]
	root.add_child(hud)
	var boss := Node.new()
	boss.add_user_signal("health_changed", [{"name": "current"}, {"name": "maximum"}])
	boss.add_user_signal("phase_changed", [{"name": "phase"}])
	root.add_child(boss)
	await process_frame
	hud.track(boss, "Босс", 4, 0.0)
	_check(hud.bar.visible and hud.name_label.text == "Босс" and hud.pips.count == 4 and hud.pips.current == 0,
		"track() did not show the boss's name and phases")
	_check(hud.fill.color == Color.RED, "The bar does not start in the first phase's colour")
	await process_frame
	boss.emit_signal("health_changed", 1000.0, 1000.0)
	await _until(func() -> bool: return hud.chip.offset_right == hud.fill.offset_right)

	var full: float = hud.chip.offset_right
	boss.emit_signal("health_changed", 600.0, 1000.0)
	_check(is_equal_approx(hud.fill.offset_right, hud._bar_right(0.6)) and hud.fill.offset_right < full,
		"health_changed did not move the fill")
	_check(is_equal_approx(hud.chip.offset_right, full), "The chip did not wait")
	_check(hud.edge.border_color != hud._edge_color, "A hit did not flash the frame")
	var caught := func() -> bool: return is_equal_approx(hud.chip.offset_right, hud.fill.offset_right)
	_check(await _until(caught), "The chip did not catch up")

	boss.emit_signal("phase_changed", 1)
	_check(hud.pips.current == 1 and hud.fill.color == Color.GREEN, "phase_changed did not move the diamond or the colour")
	_check(is_equal_approx(hud.fill.offset_right, hud._bar_right(0.0)), "A new phase did not empty the bar")
	boss.emit_signal("health_changed", 990.0, 1000.0)
	_check(is_equal_approx(hud.fill.offset_right, hud._bar_right(0.0)),
		"Health took the bar over while it was filling for the phase")
	var refilled := func() -> bool: return is_equal_approx(hud.fill.offset_right, hud._bar_right(1.0)) and not hud.glint.visible
	_check(await _until(refilled), "The bar did not fill up again for the phase")
	boss.emit_signal("phase_changed", 7)
	_check(hud.fill.color == Color.BLUE, "A phase past the colours does not keep the last one")
	var scene_edge: Color = hud.edge.border_color
	var style = load("res://locations/earth/common/boss_hud_style.tres")
	hud.set_style(style)
	var styled: bool = hud.edge.border_color == style.edge_color and hud.pips.burn == style.pip_burn \
		and hud.title_label.get_theme_color(&"font_color") == style.title_color
	hud.set_style(null)
	_check(styled and hud.edge.border_color == scene_edge, "set_style() did not recolour the bar or bring the scene's back")
	boss.free()
	hud.free()


# --- Autoloads ---------------------------------------------------------------------------

## Headless runs have no music; the pause's muffle can also jump (the scene going away).
func _check_music() -> void:
	_music.start(&"air")
	_check(not _music.is_playing_track(), "A headless run plays music")
	_music.set_muffled(true, true)
	_check(_muffled() and is_equal_approx(_music._muffle.cutoff_hz, _music.MUFFLED_CUTOFF),
		"An instant muffle did not muffle")
	_music.set_muffled(false, true)
	_check(not _muffled() and is_equal_approx(_music._muffle.cutoff_hz, _music.OPEN_CUTOFF),
		"An instant unmuffle left the filter on")


## F11 switches a window and the full-screen mode used last, also under the pause.
func _check_fullscreen() -> void:
	var modes = _settings.WindowMode
	_settings.set_window_mode(modes.BORDERLESS)
	_key(KEY_F11)
	_check(_settings.window_mode == modes.WINDOWED, "F11 did not leave full screen")
	_key(KEY_F11)
	_check(_settings.window_mode == modes.BORDERLESS, "F11 did not go back to borderless")
	_settings.set_window_mode(modes.EXCLUSIVE)
	paused = true
	_key(KEY_F11)
	_key(KEY_F11)
	paused = false
	_check(_settings.window_mode == modes.EXCLUSIVE, "F11 under the pause did not come back to exclusive full screen")
	_settings.set_window_mode(modes.BORDERLESS)


## Brightness is drawn only off 100%, with the setting's gamma; the counter follows show_fps.
func _check_overlay() -> void:
	_check(not _overlay._brightness.visible and not _overlay._counter.visible,
		"The overlay draws something with the default settings")
	_settings.set_brightness(1.25)
	var gamma = (_overlay._brightness.material as ShaderMaterial).get_shader_parameter("gamma")
	_check(_overlay._brightness.visible and is_equal_approx(gamma, 1.25), "Brightness is not drawn with its gamma")
	_settings.set_show_fps(true)
	var counting := func() -> bool: return _overlay._counter.visible and _overlay._counter.text.ends_with("FPS")
	_check(await _until(counting), "show_fps did not show the counter")
	_settings.set_brightness(1.0)
	_settings.set_show_fps(false)
	_check(not _overlay._brightness.visible and not _overlay._counter.visible,
		"Back to the defaults, the overlay still draws")


# --- fx ----------------------------------------------------------------------------------

## The outline shows only over an occluder standing in front of its character (lower base),
## goes when the occluder is removed or freed, and with its sprite hidden.
func _check_outline() -> void:
	var script: GDScript = load(OUTLINE)
	var actor := Node2D.new()
	actor.position = Vector2(400, 300)
	var sprite := Sprite2D.new()
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	sprite.texture = ImageTexture.create_from_image(image)
	actor.add_child(sprite)
	var outline = script.new()
	outline.sources = [sprite] as Array[Node2D]
	actor.add_child(outline)
	root.add_child(actor)
	var crown := Sprite2D.new()
	crown.texture = sprite.texture
	root.add_child(crown)
	var cover := Rect2(370, 270, 60, 60)

	crown.position = Vector2(400, 250)
	script.add_occluder(crown, crown.texture, cover)
	await process_frame
	_check(not outline.visible, "An occluder behind the character outlined it")
	crown.position = Vector2(400, 350)
	await process_frame
	_check(outline.visible, "An occluder in front of the character did not outline it")
	sprite.hide()
	await process_frame
	_check(not outline.visible, "A hidden sprite is still outlined")
	sprite.show()
	script.remove_occluder(crown)
	await process_frame
	_check(not outline.visible and not script.get("_occluders").has(crown), "A removed occluder still outlines")
	script.add_occluder(crown, crown.texture, cover)
	crown.free()
	await process_frame
	_check(not outline.visible, "A freed occluder still outlines")
	actor.free()


## The streaks are emitted over the camera's view and keep their density when it zooms.
func _check_wind() -> void:
	var camera := Camera2D.new()
	camera.position = Vector2(2000, 1000)
	root.add_child(camera)
	camera.make_current()
	var wind = (load(WIND) as GDScript).new()
	root.add_child(wind)
	await process_frame
	await process_frame
	var view: Vector2 = root.get_visible_rect().size
	_check(wind.global_position.distance_to(camera.position) < 1.0
		and wind.emission_rect_extents.x >= view.x * 0.5 and wind.emission_rect_extents.y >= view.y * 0.5,
		"The wind is not emitted over the camera's view")
	var amount: int = wind.amount
	camera.zoom = Vector2(0.5, 0.5)
	await process_frame
	await process_frame
	_check(wind.amount > amount * 3, "The wind did not thicken over a wider view")
	wind.free()
	camera.free()
