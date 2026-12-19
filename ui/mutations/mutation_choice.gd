extends ColorRect
## Paused mutation chooser: the offered mutations as three full cards side by side —
## the tile, the title and stage, what it does and its exact numbers — so they are
## compared at a glance, without pointing at each in turn. The HUD must follow
## PauseMenu among scene siblings so this _input sees Escape first (input
## dispatch traverses in reverse order).

const MutationText := preload("res://ui/mutations/mutation_text.gd")
## The tile as in the inventory.
const TILE_SIDE := 63.0
const TILE_FONT_SIZE := 33
## A card's width and the room inside its frame.
const CARD_WIDTH := 312.0
const CARD_PADDING := 18.0
const SHORTCUTS := [KEY_1, KEY_2, KEY_3]
const KEYPAD_SHORTCUTS := [KEY_KP_1, KEY_KP_2, KEY_KP_3]
## The cards come up in the middle of the screen, where the Wanderer and the cursor are,
## and the fight's clicks (the left button is the attack) would land on them: a click in
## this long after the choice opens chooses nothing, nor does a button held down since
## before it opened, until it is let go. The cards fade in over the same time.
const CLICK_GUARD_MS := 500
const GUARDED_BUTTONS := [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]

var _director: NelvarMutationDirector
var _buttons: Array[Button] = []
## The card in focus (pointed at or moved to with the keys), -1 for none.
var _selected := -1
var _opened_ms := 0
## Mouse buttons held since before the choice opened, not let go yet.
var _held: Array[int] = []
var _fade: Tween

@onready var _cards: HBoxContainer = %Cards


func bind(director: NelvarMutationDirector) -> void:
	_director = director
	director.pending_changed.connect(_on_pending_changed)


func _input(event: InputEvent) -> void:
	if not is_instance_valid(_director):
		return

	var mutate := event.is_action_pressed("mutate")
	if visible:
		var click := event as InputEventMouseButton
		if click != null and _guarded(click):
			get_viewport().set_input_as_handled()
			return
		if mutate or event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			_close()
			return

		var key := event as InputEventKey
		if key == null or not key.pressed or key.echo:
			return
		var index := SHORTCUTS.find(key.keycode)
		if index == -1:
			index = KEYPAD_SHORTCUTS.find(key.keycode)
		if index >= 0 and index < _buttons.size():
			get_viewport().set_input_as_handled()
			_choose(index)
	elif mutate and not get_tree().paused and not _changing_scene() and _director.has_pending():
		get_viewport().set_input_as_handled()
		_open()


func _open() -> void:
	var offers := _director.pending_offers()
	if offers.is_empty():
		return
	for child in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_selected = -1
	for index in offers.size():
		_add_card(offers[index], index)

	get_tree().paused = true
	_opened_ms = Time.get_ticks_msec()
	_held.clear()
	for button: int in GUARDED_BUTTONS:
		if Input.is_mouse_button_pressed(button):
			_held.append(button)
	show()
	_fade_in()
	_buttons[0].grab_focus()
	_selected = 0


## Whether `click` is kept from the cards (CLICK_GUARD_MS).
func _guarded(click: InputEventMouseButton) -> bool:
	if _held.has(click.button_index):
		if not click.pressed:
			_held.erase(click.button_index)
		return true
	return click.pressed and Time.get_ticks_msec() - _opened_ms < CLICK_GUARD_MS


## The cards fade in while clicks are kept from them: until they are fully there, a click
## does nothing, and the look says so.
func _fade_in() -> void:
	if _fade != null:
		_fade.kill()
	_cards.modulate.a = 0.0
	_fade = create_tween().set_ignore_time_scale(true)
	_fade.tween_property(_cards, "modulate:a", 1.0, CLICK_GUARD_MS / 1000.0)


func _close() -> void:
	if visible:
		hide()
		get_tree().paused = false


func _on_pending_changed(pending: bool) -> void:
	if not pending:
		_close()


func _choose(index: int) -> void:
	if visible and _director.has_pending():
		_director.choose(index)
		_close()


## Index of the card in focus (-1: none).
func shown_card() -> int:
	return _selected


func _add_card(mutation: NelvarMutation, index: int) -> void:
	var stage := _director.next_stage(mutation)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 6)
	_cards.add_child(column)

	# A real button provides mouse and keyboard focus; the card's text sits on it.
	var button := Button.new()
	button.custom_minimum_size.x = CARD_WIDTH
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.pressed.connect(_choose.bind(index))
	# Dim until selected: the selected card is the one Enter takes.
	button.add_theme_stylebox_override("normal", _card_style(
		Color(0.075, 0.09, 0.12), Color(0.4, 0.44, 0.5)))
	button.add_theme_stylebox_override("hover", _card_style(
		Color(0.12, 0.17, 0.21), Color(0.64, 0.9, 1.0)))
	button.add_theme_stylebox_override("pressed", _card_style(
		Color(0.15, 0.22, 0.27), Color.WHITE))
	var selected := _card_style(Color(0.12, 0.17, 0.21), Color(0.64, 0.9, 1.0))
	selected.draw_center = false
	button.add_theme_stylebox_override("focus", selected)
	# Pointing at a card selects it, so the mouse and the keys show the same.
	button.mouse_entered.connect(button.grab_focus)
	button.focus_entered.connect(func() -> void: _selected = index)
	column.add_child(button)
	_buttons.append(button)

	var content := _card_content(mutation, stage)
	button.add_child(content)
	content.position = Vector2.ONE * CARD_PADDING
	# The button is no container: it takes the height of its text by hand.
	var fit := func() -> void:
		button.custom_minimum_size.y = content.get_combined_minimum_size().y + CARD_PADDING * 2.0
	content.minimum_size_changed.connect(fit)
	fit.call()

	# Its key under it: the only hint that 1 / 2 / 3 choose.
	var key := MutationText.line(str(index + 1), MutationText.MUTED_COLOR)
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(key)


## The tile with the title and the stage beside it, what the mutation does, its exact
## numbers and, unless it is colorless, the version it suits best.
func _card_content(mutation: NelvarMutation, stage: int) -> VBoxContainer:
	var width := CARD_WIDTH - CARD_PADDING * 2.0
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 3)
	rows.custom_minimum_size.x = width
	rows.size.x = width

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 15)
	rows.add_child(top)
	var icon := NelvarMutationIcon.new()
	icon.hint = false
	icon.side = TILE_SIDE
	icon.font_size = TILE_FONT_SIZE
	icon.setup(mutation, stage, [])
	top.add_child(icon)
	var names := VBoxContainer.new()
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	names.add_theme_constant_override("separation", 0)
	top.add_child(names)
	names.add_child(_wrapped(mutation.title, Color.WHITE, width - TILE_SIDE - 15.0))
	names.add_child(_wrapped("стадия %s" % NelvarMutation.stage_name(stage),
		MutationText.MUTED_COLOR, width - TILE_SIDE - 15.0))

	rows.add_child(_gap(9.0))
	rows.add_child(_wrapped(mutation.summary, Color.WHITE, width))
	rows.add_child(_gap(9.0))
	var description := mutation.describe(stage)
	for gain: String in description["gains"]:
		rows.add_child(_wrapped(gain, MutationText.GAIN_COLOR, width))
	for cost: String in description["costs"]:
		rows.add_child(_wrapped(cost, MutationText.COST_COLOR, width))
	# A colorless card suits no element: it names no version.
	if not mutation.colorless:
		var favored := mutation.favored_version(stage)
		rows.add_child(_gap(9.0))
		rows.add_child(_wrapped("больше всех нравится", MutationText.MUTED_COLOR, width))
		rows.add_child(_wrapped(NelvarMutation.version_name(favored),
			NelvarMutation.version_color(favored), width))
	return rows


func _wrapped(text: String, color: Color, width: float) -> Label:
	var label := MutationText.line(text, color)
	label.custom_minimum_size.x = width
	return label


func _gap(height: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


func _card_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(3)
	return style


func _exit_tree() -> void:
	_close()


## GameFlow is changing scenes (the Rejection's tear): no choice opens. Looked up, not
## named: the tests compile this before the autoloads exist.
func _changing_scene() -> bool:
	var flow := get_tree().root.get_node_or_null(^"GameFlow")
	return flow != null and flow.get(&"busy")
