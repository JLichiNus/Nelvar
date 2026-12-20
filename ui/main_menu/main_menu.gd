extends Control
## Main menu: four buttons, four realities. Hovering or focusing a button sends a
## wave from that button across the landscape, turning it into the same place in
## that button's reality. «Играть» and «Настройки» grow into their panels (the Wanderer
## choice, the settings); while the Wanderer choice is open the menu is in the reality of
## the Wanderer chosen.

const TRANSITION_TIME := 0.3
## Speed-up for a wave that is interrupted by another hover.
const HURRY_SPEED := 2.5
const PARTICLE_FADE := 0.6
## The pixel logo is drawn at this integer scale.
const LOGO_SCALE := 4
const PARTICLE_AMOUNT := 90
const IDLE_TEXT := Color(0.78, 0.78, 0.78)
## Text inset from the button's left edge; the highlighted text slides one art
## pixel further (the theme's button frames are drawn at 3x).
const TEXT_INSET := 24.0
const TEXT_SLIDE := 3.0
## The menu music (looped on import) fades in on entering the menu and fades
## out when the game starts.
const MUSIC_FADE_IN := 2.5
const MUSIC_FADE_OUT := 1.5
## Opening a panel (progress of NelvarPanelMorph, 0..1): the other buttons fold
## away to the left one after another, nearest to the one opening first, then the
## logo rises to the top of the screen to make room.
const FOLD_SLIDE := 18.0
const FOLD_LENGTH := 0.2
const FOLD_STAGGER := 0.07
const LIFT_FROM := 0.1
const LIFT_TO := 0.5
## Between the risen logo and the panel, and between the logo and the hint frame
## right of it.
const PANEL_GAP := 24.0
const HINT_GAP := 48.0
## The Wanderer choice's hint frame has room for this many lines (NelvarHintBox.lines).
const WANDERER_HINT_LINES := 3
const ART_PIXEL := 3.0

@export var play_element: NelvarMenuElement
@export var settings_element: NelvarMenuElement
@export var about_element: NelvarMenuElement
@export var quit_element: NelvarMenuElement

var _material: ShaderMaterial
## Reality fully on screen.
var _shown: NelvarMenuElement
## Reality the running wave is revealing; null when no wave is running.
var _incoming: NelvarMenuElement
## Reality requested while a wave was running; starts right after it.
var _pending: NelvarMenuElement
var _pending_origin := Vector2.ZERO
var _transition: Tween
var _accent_tween: Tween
var _particle_tween: Tween
var _button_elements: Dictionary = {}
var _button_tweens: Dictionary = {}
## Button -> Label drawing its text (a separate node, so the text can slide one art
## pixel without moving the button frame).
var _button_labels: Dictionary = {}
## Per reality: highlighted and pressed button styles tinted with its accent.
var _highlight_styles: Dictionary = {}
var _pressed_styles: Dictionary = {}
var _idle_style: StyleBox
var _particles: Dictionary = {}
var _particle_textures: Dictionary = {}
var _texel := 1.0
var _wind := 0.0
var _open_panel: NelvarMenuPanel
var _panel_owner: Button
var _music_tween: Tween
var _settings_morph: NelvarPanelMorph
var _play_morph: NelvarPanelMorph
## The morph on screen: open, opening or closing; null when only the menu is.
var _morph: NelvarPanelMorph
var _button_sounds: NelvarButtonSounds
## Menu buttons top to bottom.
var _menu_buttons: Array[Button] = []
## Positions the menu column gave the logo and the buttons; they are moved
## from these while a panel is open.
var _homes: Dictionary = {}

@onready var background: TextureRect = $Background
@onready var particle_root: Node2D = $Particles
@onready var menu_column: VBoxContainer = $Margin/Layout/Menu
@onready var logo: TextureRect = %Logo
@onready var logo_glow: TextureRect = %LogoGlow
@onready var play_button: Button = %Play
@onready var settings_button: Button = %Settings
@onready var about_button: Button = %About
@onready var quit_button: Button = %Quit
@onready var settings_panel: NelvarSettingsPanel = %SettingsPanel
@onready var wanderer_panel: NelvarWandererPanel = %WandererPanel
@onready var about_panel: NelvarMenuPanel = %AboutPanel
@onready var about_back: Button = %AboutBack
@onready var margin: MarginContainer = $Margin
@onready var music: AudioStreamPlayer = $Music
@onready var hover_sound: AudioStreamPlayer = $HoverSound
@onready var click_sound: AudioStreamPlayer = $ClickSound


func _ready() -> void:
	_material = background.material as ShaderMaterial
	logo.custom_minimum_size = logo.texture.get_size() * LOGO_SCALE
	_button_elements = {
		play_button: play_element,
		settings_button: settings_element,
		about_button: about_element,
		quit_button: quit_element,
	}
	_menu_buttons = [play_button, settings_button, about_button, quit_button]
	_mutate_launch()
	# The theme's dark pixel frames; the highlight is tinted per reality.
	_idle_style = play_button.get_theme_stylebox("normal")
	var base_hover := play_button.get_theme_stylebox("hover") as StyleBoxTexture
	var base_pressed := play_button.get_theme_stylebox("pressed") as StyleBoxTexture
	for element: NelvarMenuElement in _button_elements.values():
		_particles[element] = _create_particles()
		var hover := base_hover.duplicate() as StyleBoxTexture
		hover.modulate_color = element.accent
		_highlight_styles[element] = hover
		var pressed := base_pressed.duplicate() as StyleBoxTexture
		pressed.modulate_color = element.accent.darkened(0.2)
		_pressed_styles[element] = pressed
	for button: Button in _button_elements:
		_button_labels[button] = _make_button_label(button, _button_elements[button])
		# The highlight below is drawn for mouse and keyboard alike.
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		_set_button_highlight(button, false)
		button.mouse_entered.connect(button.grab_focus)
		button.focus_entered.connect(_on_button_focus_entered.bind(button))
		button.focus_exited.connect(_on_button_focus_exited.bind(button))
	# Every button of the menu and its panels sounds on hover and press,
	# including ones added later. Hooked up before the buttons' own handlers so
	# the click is already playing when Play or Quit leaves the menu.
	_button_sounds = NelvarButtonSounds.new(hover_sound, click_sound)
	_button_sounds.watch(self)
	_play_morph = _make_morph(wanderer_panel, play_button, play_element)
	# Abilities are described in a few sentences: three lines beside the logo, not two.
	_play_morph.hint_box.lines = WANDERER_HINT_LINES
	_settings_morph = _make_morph(settings_panel, settings_button, settings_element)
	play_button.pressed.connect(_open_morph.bind(_play_morph))
	settings_button.pressed.connect(_open_morph.bind(_settings_morph))
	about_button.pressed.connect(_toggle.bind(about_panel, about_button, about_back))
	about_back.pressed.connect(_close_panel)
	quit_button.pressed.connect(_quit)
	# Closing the window goes through _quit too, so the sounds stop first.
	get_tree().auto_accept_quit = false
	settings_panel.back_button.pressed.connect(_close_morph)
	wanderer_panel.back_button.pressed.connect(_close_morph)
	wanderer_panel.wanderer_shown.connect(_on_wanderer_shown)
	wanderer_panel.start_requested.connect(_start_run)
	menu_column.sort_children.connect(_on_menu_sorted)
	about_panel.hide()
	settings_panel.accent = settings_element.accent
	about_panel.accent = about_element.accent

	resized.connect(_layout_particles)
	_layout_particles()
	# Every launch opens in a random reality until the player points at something.
	_show_instant(_button_elements.values().pick_random())
	_start_music()


func _exit_tree() -> void:
	NelvarLocationCursor.apply(null)
	get_tree().auto_accept_quit = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _morph != null and _morph.is_open():
		_close_morph()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and _open_panel != null:
		_close_panel()
		get_viewport().set_input_as_handled()
		return
	if _morph != null or get_viewport().gui_get_focus_owner() != null:
		return
	for action in ["ui_down", "ui_up", "ui_focus_next", "ui_focus_prev", "ui_accept"]:
		if event.is_action_pressed(action):
			play_button.grab_focus()
			get_viewport().set_input_as_handled()
			return


## Small per-launch differences: the menu mutates too.
func _mutate_launch() -> void:
	_material.set_shader_parameter("hue_shift", randf_range(-0.025, 0.025))
	_material.set_shader_parameter("tint", Color.WHITE.lerp(Color.from_hsv(randf(), 0.3, 1.0), 0.1))
	_material.set_shader_parameter("breath_phase",
		Vector4(randf() * TAU, randf() * TAU, randf() * TAU, randf() * TAU))
	_material.set_shader_parameter("breath_speed",
		Vector4(randf_range(0.5, 1.0), randf_range(0.5, 1.0), randf_range(0.5, 1.0), randf_range(0.5, 1.0)))
	_wind = randf_range(-8.0, 8.0)


# --- Reality transitions -----------------------------------------------------

func _show_instant(element: NelvarMenuElement) -> void:
	_shown = element
	_set_from(element)
	_set_to(element)
	_material.set_shader_parameter("progress", 0.0)
	logo_glow.modulate = element.accent
	_set_cursor(element)
	for other: NelvarMenuElement in _particles:
		_set_particle_alpha(1.0 if other == element else 0.0, _particles[other])


func _request_element(element: NelvarMenuElement, origin: Vector2) -> void:
	_show_labels_and_particles(element)
	if _incoming != null:
		if element == _incoming:
			_pending = null
			return
		# Let the running wave finish quickly, then send the next one.
		_pending = element
		_pending_origin = origin
		_transition.set_speed_scale(HURRY_SPEED)
		return
	if element != _shown:
		_start_wave(element, origin)


func _start_wave(element: NelvarMenuElement, origin: Vector2) -> void:
	_incoming = element
	_set_to(element)
	_material.set_shader_parameter("origin", origin)
	_material.set_shader_parameter("progress", 0.0)
	_transition = create_tween()
	_transition.tween_method(_set_progress, 0.0, 1.0, TRANSITION_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_transition.tween_callback(_finish_wave)


func _finish_wave() -> void:
	_shown = _incoming
	_incoming = null
	_set_from(_shown)
	_material.set_shader_parameter("progress", 0.0)
	var next := _pending
	_pending = null
	if next != null and next != _shown:
		_start_wave(next, _pending_origin)


func _set_progress(value: float) -> void:
	_material.set_shader_parameter("progress", value)


func _set_from(element: NelvarMenuElement) -> void:
	background.texture = element.background
	_material.set_shader_parameter("from_tex", element.background)
	_material.set_shader_parameter("from_fx", element.fx_mask)
	_material.set_shader_parameter("from_glow", element.glow_color)


func _set_to(element: NelvarMenuElement) -> void:
	_material.set_shader_parameter("to_tex", element.background)
	_material.set_shader_parameter("to_fx", element.fx_mask)
	_material.set_shader_parameter("to_glow", element.glow_color)
	_material.set_shader_parameter("edge_color", element.accent)
	_material.set_shader_parameter("breath_points", element.breath_points)


func _show_labels_and_particles(element: NelvarMenuElement) -> void:
	_set_cursor(element)
	if _accent_tween != null:
		_accent_tween.kill()
	_accent_tween = create_tween()
	_accent_tween.tween_property(logo_glow, "modulate", element.accent, TRANSITION_TIME * 0.6)
	if _particle_tween != null:
		_particle_tween.kill()
	_particle_tween = create_tween().set_parallel()
	for other: NelvarMenuElement in _particles:
		var target := 1.0 if other == element else 0.0
		var particles: CPUParticles2D = _particles[other]
		_particle_tween.tween_method(_set_particle_alpha.bind(particles), particles.modulate.a, target, PARTICLE_FADE)


## The cursor changes together with the reality behind the menu.
func _set_cursor(element: NelvarMenuElement) -> void:
	NelvarLocationCursor.apply(element.cursor)


## Converts a point on screen to background texture UV (the background is drawn "cover").
func _screen_to_uv(point: Vector2) -> Vector2:
	var texture_size := background.texture.get_size()
	var scale_factor := maxf(background.size.x / texture_size.x, background.size.y / texture_size.y)
	var drawn := texture_size * scale_factor
	var offset := (drawn - background.size) / 2.0
	return (point - background.global_position + offset) / drawn


# --- Buttons -----------------------------------------------------------------

func _on_button_focus_entered(button: Button) -> void:
	var element: NelvarMenuElement = _button_elements[button]
	_request_element(element, _screen_to_uv(button.get_global_rect().get_center()))
	_set_button_highlight(button, true)
	_animate_button(button, element.id)


func _on_button_focus_exited(button: Button) -> void:
	_kill_button_tween(button)
	_set_button_highlight(button, false)
	var tween := create_tween()
	tween.tween_property(button, "modulate", Color.WHITE, 0.15)
	_button_tweens[button] = tween


## Buttons are the theme's dark pixel frames; the focused one is tinted with its
## reality's accent and its text slides one art pixel right. Only the focused
## button is highlighted (hovering grabs focus), so two buttons never light up.
func _set_button_highlight(button: Button, highlighted: bool) -> void:
	var element: NelvarMenuElement = _button_elements[button]
	var look: StyleBox = _highlight_styles[element] if highlighted else _idle_style
	button.add_theme_stylebox_override("normal", look)
	button.add_theme_stylebox_override("hover", look)
	button.add_theme_stylebox_override("pressed", _pressed_styles[element])
	button.add_theme_stylebox_override("hover_pressed", _pressed_styles[element])
	var label: Label = _button_labels[button]
	label.add_theme_color_override("font_color", Color.WHITE if highlighted else IDLE_TEXT)
	label.offset_left = TEXT_INSET + (TEXT_SLIDE if highlighted else 0.0)


## Moves the button's text into a Label of its own, so the highlighted text can slide
## without moving the frame. In the reality's stylized font if it has one
## (NelvarMenuElement.font), else in the theme's plain pixel font.
func _make_button_label(button: Button, element: NelvarMenuElement) -> Label:
	var label := Label.new()
	label.text = button.text
	if element.font != null:
		label.add_theme_font_override("font", element.font)
	label.add_theme_font_size_override("font_size", button.get_theme_font_size("font_size"))
	# Like the theme's buttons: no shadow under the text.
	label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.offset_left = TEXT_INSET
	button.text = ""
	button.add_child(label)
	# Keep the button as tall as a line of the theme's font plus the frame's vertical
	# padding, whatever font its text is in: all the buttons are the same height.
	var padding := button.get_theme_stylebox("normal").get_minimum_size().y
	var line := button.get_theme_font("font").get_height(label.get_theme_font_size("font_size"))
	button.custom_minimum_size.y = ceilf(line) + padding
	return label


## Each reality lights its button in its own way. Only colors change: moving or
## scaling pixel art by fractions of a pixel would smear it.
func _animate_button(button: Button, id: StringName) -> void:
	_kill_button_tween(button)
	var tween := create_tween()
	_button_tweens[button] = tween
	match id:
		&"air":
			# A gust: two quick cool flickers.
			tween.tween_property(button, "modulate", Color(1.3, 1.45, 1.5), 0.05)
			tween.tween_property(button, "modulate", Color.WHITE, 0.12)
			tween.tween_property(button, "modulate", Color(1.2, 1.3, 1.35), 0.05)
			tween.tween_property(button, "modulate", Color.WHITE, 0.2)
		&"ice":
			# Frost: a bright flash that slowly settles.
			tween.tween_property(button, "modulate", Color(1.6, 1.6, 1.65), 0.05)
			tween.tween_property(button, "modulate", Color.WHITE, 0.45) \
				.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		&"earth":
			# A heavy thud: darken, then a warm glow.
			tween.tween_property(button, "modulate", Color(0.65, 0.65, 0.6), 0.06)
			tween.tween_property(button, "modulate", Color(1.15, 1.12, 1.0), 0.12)
			tween.tween_property(button, "modulate", Color.WHITE, 0.25)
		&"fire":
			# Fire never settles: flicker while highlighted.
			tween.set_loops()
			tween.tween_property(button, "modulate", Color(1.3, 1.1, 0.92), 0.09)
			tween.tween_property(button, "modulate", Color(1.05, 0.98, 0.95), 0.13)
			tween.tween_property(button, "modulate", Color(1.35, 1.12, 0.95), 0.07)
			tween.tween_property(button, "modulate", Color.WHITE, 0.16)
		_:
			tween.tween_property(button, "modulate", Color.WHITE, 0.1)


func _kill_button_tween(button: Button) -> void:
	var tween: Tween = _button_tweens.get(button)
	if tween != null:
		tween.kill()
	_button_tweens.erase(button)


# --- Particles ---------------------------------------------------------------
# One system per reality; switching realities cross-fades them. A faded-out one stands
# still and hidden (its particles wait where they were) until it fades in again.

func _create_particles() -> CPUParticles2D:
	var particles := CPUParticles2D.new()
	particles.amount = PARTICLE_AMOUNT
	particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	particles.particle_flag_align_y = true
	particles.lifetime = 7.0
	particles.preprocess = 7.0
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.15, 0.8, 1.0])
	ramp.colors = PackedColorArray([
		Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	particles.color_ramp = ramp
	_set_particle_alpha(0.0, particles)
	particle_root.add_child(particles)
	return particles


func _set_particle_alpha(alpha: float, particles: CPUParticles2D) -> void:
	particles.modulate.a = alpha
	particles.visible = alpha > 0.0
	particles.process_mode = Node.PROCESS_MODE_INHERIT if alpha > 0.0 else Node.PROCESS_MODE_DISABLED


func _layout_particles() -> void:
	var texture_size := play_element.background.get_size()
	# Background is drawn "cover": one background texel is this many UI units.
	_texel = maxf(size.x / texture_size.x, size.y / texture_size.y)
	for element: NelvarMenuElement in _particles:
		_configure_particles(_particles[element], element)


## Particle settings are in background texels so they match the art's pixel grid.
func _configure_particles(particles: CPUParticles2D, element: NelvarMenuElement) -> void:
	particles.position = size / 2.0
	particles.emission_rect_extents = size / 2.0 + Vector2(40.0, 40.0)
	particles.scale_amount_min = _texel
	particles.scale_amount_max = _texel
	particles.texture = _particle_texture(element.particle_size)
	particles.color = element.particle_color
	particles.direction = element.particle_direction
	particles.spread = element.particle_spread
	particles.initial_velocity_min = element.particle_velocity.x * _texel
	particles.initial_velocity_max = element.particle_velocity.y * _texel
	particles.gravity = (element.particle_gravity + Vector2(_wind, 0.0)) * _texel


func _particle_texture(texture_size: Vector2i) -> Texture2D:
	if not _particle_textures.has(texture_size):
		var image := Image.create(maxi(1, texture_size.x), maxi(1, texture_size.y), false, Image.FORMAT_RGBA8)
		image.fill(Color.WHITE)
		_particle_textures[texture_size] = ImageTexture.create_from_image(image)
	return _particle_textures[texture_size]


# --- Panels ------------------------------------------------------------------

## The button of an open panel closes it again.
func _toggle(panel: NelvarMenuPanel, owner_button: Button, first_focus: Control) -> void:
	if _open_panel == panel:
		_close_panel()
	else:
		_open(panel, owner_button, first_focus)


func _open(panel: NelvarMenuPanel, owner_button: Button, first_focus: Control) -> void:
	if _open_panel != null and _open_panel != panel:
		_open_panel.close_now()
	_open_panel = panel
	_panel_owner = owner_button
	panel.play_open()
	first_focus.grab_focus.call_deferred()


func _close_panel() -> void:
	if _open_panel == null:
		return
	_open_panel.play_close()
	_open_panel = null
	if _panel_owner != null:
		_panel_owner.grab_focus()


# --- Panels that grow out of their button --------------------------------------
# «Играть» and «Настройки» do not open a panel next to the menu: the other buttons
# fold away, the logo rises, and the button itself grows into its panel
# (NelvarPanelMorph). Esc or «Назад» plays it all backwards.

func _make_morph(panel: NelvarMorphPanel, button: Button, element: NelvarMenuElement) -> NelvarPanelMorph:
	var morph := NelvarPanelMorph.new()
	# Drawn above the panels: added after them.
	add_child(morph)
	morph.setup(panel, button, _highlight_styles[element], _button_labels[button])
	morph.target_rect = _panel_rect
	morph.hint_rect = _hint_rect.bind(morph)
	morph.progress_changed.connect(_fold_menu.bind(morph))
	morph.opened.connect(_on_morph_opened.bind(morph))
	morph.closed.connect(_on_morph_closed.bind(morph))
	return morph


func _open_morph(morph: NelvarPanelMorph) -> void:
	# Another panel is still on screen; the same one closing turns around.
	if _morph != null and _morph != morph:
		return
	if _open_panel != null:
		_open_panel.close_now()
		_open_panel = null
	for button in _menu_buttons:
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# The opening button keeps focus (and its highlight) until it is
		# hidden: losing it now would flash the plain frame.
		if button != morph.button:
			button.focus_mode = Control.FOCUS_NONE
	_morph = morph
	if morph == _play_morph:
		# Opens on the Wanderer looked at last (saved, so after a restart too), in its reality.
		wanderer_panel.choose(GameSettings.wanderer)
	morph.open()


func _close_morph() -> void:
	if _morph == null or not _morph.is_open():
		return
	if _morph == _play_morph:
		wanderer_panel.remove_from_group(DevConsole.MENU_GROUP)
		# Out of the Wanderer choice, back to the menu: the mode chosen there is over.
		GameMode.reset()
		GameFlow.chosen_seed = -1
		GameFlow.chosen_start = StringName()
	_morph.close()
	_morph.button.focus_mode = Control.FOCUS_ALL
	# Back on the button: the menu returns to the button's reality. Closed while still
	# opening, the button has kept its focus, and grabbing it again would say nothing.
	if _morph.button.has_focus():
		_on_button_focus_entered(_morph.button)
	else:
		_morph.button.grab_focus()


func _on_morph_opened(morph: NelvarPanelMorph) -> void:
	morph.panel.first_focus().grab_focus()
	# The console opens on the Wanderer choice: /modified, and where the run starts.
	if morph == _play_morph:
		wanderer_panel.add_to_group(DevConsole.MENU_GROUP)
	# Hidden under the panel: arrows must not find it.
	morph.button.focus_mode = Control.FOCUS_NONE


func _on_morph_closed(morph: NelvarPanelMorph) -> void:
	if _morph == morph:
		_morph = null
	for button in _menu_buttons:
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		button.focus_mode = Control.FOCUS_ALL


## A Wanderer is chosen: the menu turns into its reality, the wave starting at its slot.
## It is remembered at once, «Начать» or not: the choice and the next launch open on it.
func _on_wanderer_shown(id: StringName, reality: NelvarMenuElement, origin: Vector2) -> void:
	GameSettings.set_wanderer(id)
	_request_element(reality, _screen_to_uv(origin))


## The panel fills the screen under the risen logo.
func _panel_rect() -> Rect2:
	var area := margin.get_global_rect()
	var left := area.position.x + margin.get_theme_constant("margin_left")
	var right := area.end.x - margin.get_theme_constant("margin_right")
	var top := _logo_top() + logo.size.y + PANEL_GAP
	var bottom := area.end.y - margin.get_theme_constant("margin_bottom")
	return Rect2(left, top, right - left, bottom - top)


## The hint frame: right of the risen logo up to the screen margin, level
## with the logo's middle.
func _hint_rect(morph: NelvarPanelMorph) -> Rect2:
	var area := margin.get_global_rect()
	var left := menu_column.global_position.x + logo.position.x + logo.size.x + HINT_GAP
	var right := area.end.x - margin.get_theme_constant("margin_right")
	var height := morph.hint_box.frame_height()
	var top := _logo_top() + (logo.size.y - height) / 2.0
	return Rect2(left, top, maxf(right - left, 0.0), height)


## Where the risen logo's top edge is: the top margin of the screen.
func _logo_top() -> float:
	return margin.global_position.y + margin.get_theme_constant("margin_top")


## The menu's part of a panel's animation (see the constants above).
func _fold_menu(progress: float, morph: NelvarPanelMorph) -> void:
	if _homes.is_empty():
		_remember_homes()
	var opening_index := _menu_buttons.find(morph.button)
	for i in _menu_buttons.size():
		var button := _menu_buttons[i]
		if button == morph.button:
			continue
		var start := (absi(i - opening_index) - 1) * FOLD_STAGGER
		var fold := _ease_out(_phase(progress, start, start + FOLD_LENGTH))
		button.self_modulate.a = 1.0 - fold
		(_button_labels[button] as Label).modulate.a = 1.0 - fold
		button.position.x = _homes[button].x - snappedf(FOLD_SLIDE * fold, ART_PIXEL)
	var home: Vector2 = _homes[logo]
	var lift := maxf(0.0, menu_column.global_position.y + home.y - _logo_top())
	var rise := _ease_out(_phase(progress, LIFT_FROM, LIFT_TO))
	logo.position.y = home.y - snappedf(lift * rise, ART_PIXEL)
	if progress == 0.0:
		_homes.clear()


func _remember_homes() -> void:
	_homes[logo] = logo.position
	for button in _menu_buttons:
		_homes[button] = button.position


## The column laid its children out again (window resized): they are at
## their new homes now; move them back to where the animation has them.
func _on_menu_sorted() -> void:
	_homes.clear()
	if _morph != null and _morph.progress > 0.0:
		_morph.refresh.call_deferred()


static func _phase(value: float, from: float, to: float) -> float:
	return clampf((value - from) / (to - from), 0.0, 1.0)


static func _ease_out(x: float) -> float:
	return 1.0 - pow(1.0 - x, 3.0)


## «Начать» on the Wanderer choice: a run as Wanderer `id` (already remembered on choosing).
func _start_run(id: StringName) -> void:
	GameSettings.set_wanderer(id)
	for button: Button in _button_elements:
		button.disabled = true
	wanderer_panel.set_interactive(false)
	# GameFlow picks the map (the developer start or the run's seed) and changes to it.
	if not GameFlow.start_run():
		_enable_buttons()
		wanderer_panel.set_interactive(true)
		wanderer_panel.first_focus().grab_focus()
		return
	# The menu's sounds are handed over below: if the change fails, a fresh menu.
	GameFlow.change_failed.connect(_on_change_failed, CONNECT_ONE_SHOT)
	_fade_out_music()
	_keep_click_sound()


func _on_change_failed() -> void:
	GameFlow.to_menu()


func _enable_buttons() -> void:
	for button: Button in _button_elements:
		button.disabled = false


## Quitting with sounds still held by the audio server leaks them at exit:
## stop the players, let the click finish, then quit as everywhere (GameMusic).
func _quit() -> void:
	for button: Button in _button_elements:
		button.disabled = true
	music.stop()
	hover_sound.stop()
	if click_sound.playing:
		await click_sound.finished
	GameMusic.quit_game()


# --- Sounds ------------------------------------------------------------------

## The game scene replaces the menu: the click moves to the tree root so it is
## not cut off, and frees itself once it has played.
func _keep_click_sound() -> void:
	var player := click_sound
	player.reparent(get_tree().root)
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(player.stream.get_length() + 0.1, true) \
		.timeout.connect(player.queue_free)


# --- Music -------------------------------------------------------------------

func _start_music() -> void:
	music.volume_linear = 0.0
	music.play()
	_music_tween = music.create_tween()
	_music_tween.tween_property(music, "volume_linear", 1.0, MUSIC_FADE_IN) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## The player moves to the tree root so the fade outlives the menu and plays
## over the game's first moments, then frees itself.
func _fade_out_music() -> void:
	if _music_tween != null:
		_music_tween.kill()
	var player := music
	player.reparent(get_tree().root)
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	var tween := player.create_tween()
	tween.tween_property(player, "volume_linear", 0.0, MUSIC_FADE_OUT) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(player.queue_free)
