class_name NelvarSettingsPanel
extends NelvarMorphPanel
## Settings: categories on the left, the chosen category's rows on the right
## (one line each, scrolled when they do not fit). The hint of the row under
## the cursor or in focus (rows keep it in `metadata/hint`) is sent out with
## `hint_changed`; NelvarPanelMorph shows it in its own frame (NelvarHintBox).
## Q/E or the gamepad shoulders switch categories from anywhere in the panel.
##
## The last category, «Расширенные», sets a few settings exactly, past their rows' step
## (NelvarExactRow, GameSettings.set_exact_value()). A row whose setting is set exactly
## there is grey and shows the exact value; the first try to change it warns in the hint,
## the next one drops the exact value for the ordinary one (NelvarRowLock).
## For now the category is hidden (SHOW_ADVANCED): its rows are not built (nothing would
## show them), the grey rows still follow exact values left in settings.cfg.
##
## «Разработчик», the very last, is listed only while the run is modified (GameMode);
## Alt+F12 makes it so and, with the panel open, goes to the category.
##
## The same panel serves the main menu and the pause menu. Both grow it out
## of their «Настройки» button with NelvarPanelMorph, which shows the content
## through `set_reveal`.

const HINT_META := &"hint"
## Whether the «Расширенные» category is listed. Off for now: the code stays, the menu
## does not show it.
const SHOW_ADVANCED := false
## The hint of a row whose value is set exactly elsewhere; armed: after the first try.
const LOCKED_HINT := "Задано точнее в разделе «Расширенные»: %s. Изменишь здесь — точное значение сбросится"
const ARMED_HINT := "Точное значение сбросится, вместо него будет обычное. Нажми ещё раз, чтобы продолжить"

## Step ticks closer together than this are skipped: dragging a slider
## crosses many 1% steps a frame, held arrows repeat fast.
const STEP_SOUND_GAP_MS := 45

const Settings := preload("res://core/game_settings.gd")
## The «Расширенные» rows: [key, title, hint, kind, low, high, bar step, zero text, zero
## at the top of the bar].
const EXACT_ROWS := [
	[Settings.EXACT_BRIGHTNESS, "Яркость", "Яркость с точностью до десятой процента",
		NelvarExactRow.Kind.SHARE, Settings.BRIGHTNESS_MIN, Settings.BRIGHTNESS_MAX, 0.01],
	[Settings.EXACT_MAX_FPS, "Частота кадров",
		"Любое целое число кадров в секунду; пустое поле — без ограничения",
		NelvarExactRow.Kind.FPS, Settings.EXACT_MAX_FPS_MIN, Settings.EXACT_MAX_FPS_MAX + 1, 1.0,
		"без огр.", true],
	[Settings.EXACT_BACKGROUND_FPS, "Частота в фоне",
		"Любое целое число кадров, пока окно не активно; пустое поле — как обычно",
		NelvarExactRow.Kind.FPS, 0.0, Settings.EXACT_BACKGROUND_FPS_MAX, 1.0, "как обычно", false],
	[Settings.EXACT_VIGNETTE, "Виньетка урона", "Сила красного края экрана, до десятой процента",
		NelvarExactRow.Kind.SHARE, 0.0, 1.0, 0.01],
	[&"Master", "Общая громкость", "Громкость всей игры, до десятой процента",
		NelvarExactRow.Kind.SHARE, 0.0, 1.0, 0.01],
	[&"Music", "Музыка", "Громкость музыки, до десятой процента",
		NelvarExactRow.Kind.SHARE, 0.0, 1.0, 0.01],
	[&"SFX", "Звуки", "Громкость звуков, до десятой процента",
		NelvarExactRow.Kind.SHARE, 0.0, 1.0, 0.01],
]

## Next/previous category (physical keys, so they work in any layout).
const NEXT_KEY := KEY_E
const PREVIOUS_KEY := KEY_Q

@onready var window_mode: NelvarOptionRow = %WindowMode
@onready var background_fps: NelvarOptionRow = %BackgroundFps
@onready var brightness: NelvarSlider = %Brightness
@onready var show_fps_check: CheckButton = %ShowFps
@onready var show_coords_check: CheckButton = %ShowCoords
@onready var camera_shake: NelvarSlider = %CameraShake
@onready var reduce_flashes_check: CheckButton = %ReduceFlashes
@onready var mute_all_check: CheckButton = %MuteInBackground
@onready var run_mode: NelvarOptionRow = %RunMode
@onready var confirm_run_exit_check: CheckButton = %ConfirmRunExit
@onready var console_without_modified_check: CheckButton = %ConsoleWithoutModified
@onready var mute_music_check: CheckButton = %MuteMusicInBackground
@onready var pause_on_focus_loss_check: CheckButton = %PauseOnFocusLoss
@onready var vsync_check: CheckButton = %VSync
## The frame rate cap; its last step, past GameSettings.MAX_FPS_MAX, is "no cap".
@onready var fps_limit: NelvarSlider = %FpsLimit
@onready var info_panel_check: CheckButton = %InfoPanel
@onready var vignette_level: NelvarSlider = %VignetteLevel
@onready var vignette_direction_check: CheckButton = %VignetteDirection
@onready var always_developer_check: CheckButton = %AlwaysDeveloper
@onready var developer_tab: Button = %DeveloperTab
@onready var developer_page: VBoxContainer = %DeveloperPage
@onready var advanced_tab: Button = %AdvancedTab
@onready var advanced_page: VBoxContainer = %AdvancedPage
@onready var categories: VBoxContainer = %Categories
@onready var pages: VBoxContainer = %Pages
@onready var scroll: ScrollContainer = %Scroll
@onready var body: HBoxContainer = %Body
@onready var footer: HBoxContainer = %Footer
@onready var divider: ColorRect = %Body/Divider
## Ticks on every step of a slider or a value row (the menu's hover sound).
@onready var step_sound: AudioStreamPlayer = %StepSound

## The «Расширенные» rows (EXACT_ROWS).
var exact_rows: Array[NelvarExactRow] = []
var _tabs: Array[Button] = []
var _pages: Array[Control] = []
var _current := 0
var _focused_row: Control
var _hovered_row: Control
var _last_step_sound_ms := -STEP_SOUND_GAP_MS
## Rows that an exact setting can lock -> its key (GameSettings.EXACT_KEYS).
var _locks := {}


func _ready() -> void:
	super()
	if SHOW_ADVANCED:
		_build_exact_rows()
	advanced_tab.visible = SHOW_ADVANCED
	# Categories pair with pages by order; a hidden category is left out with its page.
	var all_pages := pages.get_children()
	var page_index := 0
	for child in categories.get_children():
		if child is Button:
			if (child as Button).visible:
				_tabs.append(child)
				_pages.append(all_pages[page_index])
			page_index += 1

	for i in _tabs.size():
		var tab := _tabs[i]
		tab.toggled.connect(_on_tab_toggled.bind(i))
		# Moving through the list with the keyboard opens each category.
		tab.focus_entered.connect(show_tab.bind(i))
		var page_rows := _rows(_pages[i])
		if not page_rows.is_empty():
			tab.focus_neighbor_right = tab.get_path_to(page_rows[0])
		for row in page_rows:
			if row is NelvarSlider:
				(row as NelvarSlider).value_changed.connect(_play_step.unbind(1))
			elif row is NelvarOptionRow:
				(row as NelvarOptionRow).index_changed.connect(_play_step.unbind(1))
			row.focus_neighbor_left = row.get_path_to(tab)
			row.focus_entered.connect(_set_focused_row.bind(row))
			row.focus_exited.connect(_set_focused_row.bind(null))
			row.mouse_entered.connect(_set_hovered_row.bind(row))
			row.mouse_exited.connect(_set_hovered_row.bind(null))

	window_mode.options = PackedStringArray(GameSettings.WINDOW_MODE_NAMES)
	window_mode.index_changed.connect(_on_window_mode_changed)
	background_fps.options = PackedStringArray(GameSettings.BACKGROUND_FPS_NAMES)
	background_fps.index_changed.connect(_on_background_fps_changed)
	brightness.min_value = GameSettings.BRIGHTNESS_MIN
	brightness.max_value = GameSettings.BRIGHTNESS_MAX
	brightness.step = GameSettings.BRIGHTNESS_STEP
	brightness.value_changed.connect(GameSettings.set_brightness)
	show_fps_check.toggled.connect(GameSettings.set_show_fps)
	show_coords_check.toggled.connect(GameSettings.set_show_coords)
	camera_shake.step = GameSettings.CAMERA_SHAKE_STEP
	camera_shake.value_changed.connect(GameSettings.set_camera_shake)
	reduce_flashes_check.toggled.connect(GameSettings.set_reduce_flashes)
	mute_music_check.toggled.connect(GameSettings.set_mute_music_in_background)
	mute_all_check.toggled.connect(GameSettings.set_mute_in_background)
	GameSettings.audio_changed.connect(_show_audio_settings)
	_show_audio_settings()
	pause_on_focus_loss_check.toggled.connect(GameSettings.set_pause_on_focus_loss)
	run_mode.options = PackedStringArray(GameSettings.RUN_MODE_NAMES)
	run_mode.index_changed.connect(_on_run_mode_changed)
	confirm_run_exit_check.toggled.connect(GameSettings.set_confirm_run_exit)
	console_without_modified_check.toggled.connect(GameSettings.set_console_without_modified)
	always_developer_check.toggled.connect(GameSettings.set_always_developer)
	GameSettings.game_changed.connect(_show_game_settings)
	_show_game_settings()
	vsync_check.toggled.connect(GameSettings.set_vsync)
	fps_limit.min_value = GameSettings.MAX_FPS_MIN
	fps_limit.max_value = GameSettings.MAX_FPS_MAX + GameSettings.MAX_FPS_STEP
	fps_limit.step = GameSettings.MAX_FPS_STEP
	fps_limit.value_changed.connect(_on_fps_limit_changed)
	GameSettings.display_changed.connect(_show_display_settings)
	_show_display_settings()
	info_panel_check.set_pressed_no_signal(GameSettings.show_info_panel)
	info_panel_check.toggled.connect(GameSettings.set_show_info_panel)
	GameSettings.info_panel_changed.connect(info_panel_check.set_pressed_no_signal)
	vignette_level.step = GameSettings.VIGNETTE_STEP
	vignette_level.value_changed.connect(GameSettings.set_damage_vignette)
	vignette_direction_check.toggled.connect(GameSettings.set_damage_vignette_directional)
	GameSettings.damage_vignette_changed.connect(_show_vignette_settings)
	_show_vignette_settings()
	_setup_locks()
	GameMode.modified_changed.connect(_list_developer)
	_list_developer(GameMode.modified)
	DevConsole.developer_requested.connect(_open_developer)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not _interactive:
		return
	var step := 0
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.physical_keycode == NEXT_KEY:
			step = 1
		elif key.physical_keycode == PREVIOUS_KEY:
			step = -1
	var pad := event as InputEventJoypadButton
	if pad != null and pad.pressed:
		if pad.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			step = 1
		elif pad.button_index == JOY_BUTTON_LEFT_SHOULDER:
			step = -1
	if step == 0:
		return
	get_viewport().set_input_as_handled()
	var next := posmod(_current + step, _tabs.size())
	show_tab(next)
	_tabs[next].grab_focus()


## Lists «Разработчик» or takes it off the list. It is the last category, so the others keep
## their places in `_tabs`.
func _list_developer(listed: bool) -> void:
	var index := _tabs.find(developer_tab)
	if listed == (index >= 0):
		return
	if listed:
		_tabs.append(developer_tab)
		_pages.append(developer_page)
	else:
		if _current == index:
			show_tab(0)
		_tabs.remove_at(index)
		_pages.remove_at(index)
	developer_tab.visible = listed


## Alt+F12 with the panel open: straight to «Разработчик». The console's answer would lie
## over it, and the category says enough.
func _open_developer() -> void:
	if is_visible_in_tree() and _interactive:
		developer_tab.grab_focus()
		DevConsole.hide_answers()


func first_focus() -> Control:
	return _tabs[_current]


## Back to the first category, scrolled to the top, nothing revealed yet.
func reset_view() -> void:
	show_tab(0)
	_focused_row = null
	_hovered_row = null
	_refresh_hint()
	set_reveal(0.0)


func show_tab(index: int) -> void:
	if not _tabs[index].button_pressed:
		_tabs[index].button_pressed = true  # toggled -> _on_tab_toggled
	else:
		_on_tab_toggled(true, index)


func _on_tab_toggled(pressed: bool, index: int) -> void:
	if not pressed:
		return
	var changed := index != _current
	_current = index
	for i in _pages.size():
		_pages[i].visible = i == index
	if changed:
		scroll.scroll_vertical = 0
	_refresh_hint()


## Shows the content as the panel opens: 0 = only the frame, 1 = all of it.
## The rule is drawn from its center, then the columns and the footer follow
## one after another. The header is NelvarPanelMorph's: the button's text
## flies there and becomes it.
func set_reveal(amount: float) -> void:
	super(amount)
	categories.modulate.a = NelvarUiStyle.phase(amount, 0.2, 0.65)
	divider.modulate.a = categories.modulate.a
	scroll.get_parent().modulate.a = NelvarUiStyle.phase(amount, 0.3, 0.8)
	footer.modulate.a = NelvarUiStyle.phase(amount, 0.45, 1.0)


func _play_step() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_step_sound_ms < STEP_SOUND_GAP_MS:
		return
	_last_step_sound_ms = now
	step_sound.play()


func _on_fps_limit_changed(value: float) -> void:
	GameSettings.set_max_fps(0 if value > GameSettings.MAX_FPS_MAX else roundi(value))


func _on_window_mode_changed(index: int) -> void:
	GameSettings.set_window_mode(index as GameSettings.WindowMode)


func _on_background_fps_changed(index: int) -> void:
	GameSettings.set_background_fps(GameSettings.BACKGROUND_FPS[index])


func _on_run_mode_changed(index: int) -> void:
	GameSettings.set_run_mode(index as GameSettings.RunMode)


func _show_audio_settings() -> void:
	mute_music_check.set_pressed_no_signal(GameSettings.mute_music_in_background)
	mute_all_check.set_pressed_no_signal(GameSettings.mute_in_background)


func _show_game_settings() -> void:
	pause_on_focus_loss_check.set_pressed_no_signal(GameSettings.pause_on_focus_loss)
	run_mode.index = GameSettings.run_mode
	confirm_run_exit_check.set_pressed_no_signal(GameSettings.confirm_run_exit)
	console_without_modified_check.set_pressed_no_signal(GameSettings.console_without_modified)
	always_developer_check.set_pressed_no_signal(GameSettings.always_developer)


func _show_display_settings() -> void:
	window_mode.index = GameSettings.window_mode
	background_fps.index = GameSettings.BACKGROUND_FPS.find(GameSettings.background_fps)
	brightness.set_value_no_signal(GameSettings.brightness)
	show_fps_check.set_pressed_no_signal(GameSettings.show_fps)
	show_coords_check.set_pressed_no_signal(GameSettings.show_coords)
	camera_shake.set_value_no_signal(GameSettings.camera_shake)
	reduce_flashes_check.set_pressed_no_signal(GameSettings.reduce_flashes)
	vsync_check.set_pressed_no_signal(GameSettings.vsync)
	var fps := GameSettings.max_fps
	fps_limit.set_value_no_signal(fps_limit.max_value if fps == 0 else float(fps))


func _show_vignette_settings() -> void:
	vignette_level.set_value_no_signal(GameSettings.damage_vignette)
	vignette_direction_check.set_pressed_no_signal(GameSettings.damage_vignette_directional)


func _setup_locks() -> void:
	_locks = {
		brightness: GameSettings.EXACT_BRIGHTNESS,
		fps_limit: GameSettings.EXACT_MAX_FPS,
		background_fps: GameSettings.EXACT_BACKGROUND_FPS,
		vignette_level: GameSettings.EXACT_VIGNETTE,
	}
	for page in _pages:
		for row in _rows(page):
			if row is NelvarVolumeSlider:
				_locks[row] = (row as NelvarVolumeSlider).bus
	for row: Control in _locks:
		var lock: NelvarRowLock = row.get("lock")
		lock.armed_changed.connect(_refresh_hint)
		lock.confirmed.connect(GameSettings.set_exact.bind(_locks[row], false))
	GameSettings.exact_changed.connect(_show_locks.unbind(1))
	GameSettings.display_changed.connect(_show_locks)
	GameSettings.damage_vignette_changed.connect(_show_locks)
	GameSettings.volume_changed.connect(_show_locks.unbind(2))
	_show_locks()


func _show_locks() -> void:
	for row: Control in _locks:
		var key: StringName = _locks[row]
		var exact := GameSettings.is_exact(key)
		var lock: NelvarRowLock = row.get("lock")
		lock.set_locked(exact, NelvarExactRow.describe(key, GameSettings.exact_value(key))
			if exact else "")
	_refresh_hint()


## Built once, with the category listed (the tests build them while it is hidden).
func _build_exact_rows() -> void:
	if not exact_rows.is_empty():
		return
	for spec: Array in EXACT_ROWS:
		var row := NelvarExactRow.new()
		if spec.size() > 7:
			row.zero_text = spec[7]
			row.zero_at_top = spec[8]
		row.setup(spec[0], spec[1], spec[2], spec[3], spec[4], spec[5], spec[6])
		advanced_page.add_child(row)
		exact_rows.append(row)


## Focusable rows of a page (group headings and notes are skipped); a «Расширенные» row
## gives its three controls, even those switched off for now.
func _rows(page: Control) -> Array[Control]:
	var result: Array[Control] = []
	for child in page.get_children():
		if child is NelvarExactRow:
			result.append_array((child as NelvarExactRow).controls())
		elif child is Control and (child as Control).focus_mode != Control.FOCUS_NONE:
			result.append(child)
	return result


func _set_focused_row(row: Control) -> void:
	_focused_row = row
	_refresh_hint()


func _set_hovered_row(row: Control) -> void:
	_hovered_row = row
	_refresh_hint()


func _refresh_hint() -> void:
	hint_changed.emit(current_hint())


## Hint of the row under the cursor, else of the row in focus; "" if none.
func current_hint() -> String:
	var row := _hovered_row if _hovered_row != null else _focused_row
	if row != null and is_instance_valid(row) and row.is_visible_in_tree():
		var lock := row.get("lock") as NelvarRowLock
		if lock != null and lock.locked:
			return ARMED_HINT if lock.armed else LOCKED_HINT % lock.text
		return row.get_meta(HINT_META, "")
	return ""
