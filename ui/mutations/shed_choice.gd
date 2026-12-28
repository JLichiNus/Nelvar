extends ColorRect
## Линька's choice (GDD §3.6), the game paused: a tile for each mutation the Wanderer has,
## on it in large what the stage becomes («II → I», «I → ×»), the pointed-at or focused one
## described under them with what will go — one stage, or the whole mutation. A tile taken
## sheds it (NelvarShed.take()); Esc closes with nothing paid.
## Built in code by NelvarMutationHud, after its own choice, so this _input sees Escape
## before the pause menu (input dispatch traverses in reverse order).

const MutationText := preload("res://ui/mutations/mutation_text.gd")
const TILE_SIDE := 63.0
const TILE_FONT_SIZE := 33
## A tile's card: the icon and, under it, what the stage becomes (change()).
const CARD_SIZE := Vector2(105.0, 135.0)
const CARD_INSET := 18.0
const CARD_GAP := 24
## The tiles stand in two rows at most while they can (a third would not fit the screen):
## more than twice ROW_CARDS widen the rows, up to MOST_ROW_CARDS.
const ROW_CARDS := 6
const MOST_ROW_CARDS := 10
const SHORTCUTS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9]
const KEYPAD_SHORTCUTS := [KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4, KEY_KP_5, KEY_KP_6,
	KEY_KP_7, KEY_KP_8, KEY_KP_9]
const SHED_COLOR := Color(0.93, 0.84, 0.58)

var _director: NelvarMutationDirector
var _shed: NelvarShed
var _player: NelvarPlayer
## The tiles' mutations, in order; a tile that cannot be shed is disabled.
var _ids: Array[StringName] = []
var _buttons: Array[Button] = []
var _descriptions: Array[Control] = []
var _cards: HFlowContainer
var _details: MarginContainer
var _price: Label


## What Линька makes of `stage`: «II → I», the last one «I → ×».
static func change(stage: int) -> String:
	return "%s → %s" % [NelvarMutation.stage_name(stage),
		NelvarMutation.stage_name(stage - 1) if stage > 1 else "×"]


func _init() -> void:
	name = "ShedChoice"
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	color = Color(0.02, 0.03, 0.05, 0.74)
	theme = preload("res://ui/theme/nelvar_theme.tres")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 18)
	panel.add_child(rows)
	rows.add_child(MutationText.line("Линька", SHED_COLOR, 33))
	_price = MutationText.line("", Color.WHITE)
	rows.add_child(_price)
	_cards = HFlowContainer.new()
	_cards.alignment = FlowContainer.ALIGNMENT_CENTER
	_cards.add_theme_constant_override("h_separation", CARD_GAP)
	_cards.add_theme_constant_override("v_separation", 12)
	rows.add_child(_cards)
	_details = MarginContainer.new()
	_details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(_details)
	rows.add_child(MutationText.line("Esc — уйти, ничего не отдав", MutationText.MUTED_COLOR))


func bind(director: NelvarMutationDirector) -> void:
	_director = director


## Opens for `shed` and `player`: false if there is nothing to show.
func open(shed: NelvarShed, player: NelvarPlayer) -> bool:
	if _director == null or visible or get_tree().paused:
		return false
	_shed = shed
	_player = player
	for container: Control in [_cards, _details]:
		for child in container.get_children():
			container.remove_child(child)
			child.queue_free()
	_ids.clear()
	_buttons.clear()
	_descriptions.clear()
	for entry in _director.owned():
		_add_card(entry)
	if _buttons.is_empty():
		return false
	var in_row := clampi(ceili(_buttons.size() / 2.0), ROW_CARDS, MOST_ROW_CARDS)
	_cards.custom_minimum_size.x = in_row * (CARD_SIZE.x + CARD_GAP) - CARD_GAP
	_price.text = "Сбрось одну стадию мутации. Цена — половина здоровья: %d" % roundi(NelvarShed.price(player))
	get_tree().paused = true
	show()
	var first := _buttons.filter(func(button: Button) -> bool: return not button.disabled)
	(first[0] if not first.is_empty() else _buttons[0]).grab_focus()
	return true


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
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


func _choose(index: int) -> void:
	if not visible or _buttons[index].disabled:
		return
	if is_instance_valid(_shed) and is_instance_valid(_player):
		_shed.take(_player, _ids[index])
	_close()


func _close() -> void:
	if not visible:
		return
	hide()
	get_tree().paused = false
	if is_instance_valid(_shed):
		_shed.disarm()
	_shed = null
	_player = null


func _add_card(entry: Dictionary) -> void:
	var mutation: NelvarMutation = entry["mutation"]
	var stage: int = entry["stage"]
	var index := _buttons.size()
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 6)
	_cards.add_child(column)

	var button := Button.new()
	button.custom_minimum_size = CARD_SIZE
	button.disabled = not _director.can_shed(mutation.id)
	button.pressed.connect(_choose.bind(index))
	button.add_theme_stylebox_override("normal", _card_style(Color(0.075, 0.09, 0.12), Color(0.4, 0.44, 0.5)))
	button.add_theme_stylebox_override("disabled", _card_style(Color(0.05, 0.05, 0.06), Color(0.22, 0.23, 0.25)))
	button.add_theme_stylebox_override("hover", _card_style(Color(0.16, 0.14, 0.1), SHED_COLOR))
	button.add_theme_stylebox_override("pressed", _card_style(Color(0.22, 0.19, 0.13), Color.WHITE))
	var selected := _card_style(Color.TRANSPARENT, SHED_COLOR)
	selected.draw_center = false
	button.add_theme_stylebox_override("focus", selected)
	button.mouse_entered.connect(func() -> void:
		if button.disabled:
			_show_description(index)
		else:
			button.grab_focus())
	button.focus_entered.connect(_show_description.bind(index))
	column.add_child(button)
	_buttons.append(button)
	_ids.append(mutation.id)

	var icon := NelvarMutationIcon.new()
	icon.hint = false
	icon.side = TILE_SIDE
	icon.font_size = TILE_FONT_SIZE
	icon.setup(mutation, stage, entry["owners"])
	icon.position = Vector2((CARD_SIZE.x - TILE_SIDE) / 2.0, CARD_INSET)
	if button.disabled:
		icon.modulate = Color(1.0, 1.0, 1.0, 0.35)
	button.add_child(icon)

	if not button.disabled:
		var becomes := MutationText.line(change(stage),
			SHED_COLOR if stage > 1 else MutationText.COST_COLOR, NelvarUiStyle.BIG)
		becomes.name = "Change"
		becomes.autowrap_mode = TextServer.AUTOWRAP_OFF
		becomes.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		becomes.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		becomes.position = Vector2(0.0, CARD_INSET + TILE_SIDE)
		becomes.size = Vector2(CARD_SIZE.x, CARD_SIZE.y - becomes.position.y)
		button.add_child(becomes)

	var key := MutationText.line(str(index + 1) if index < SHORTCUTS.size() else "", MutationText.MUTED_COLOR)
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(key)

	# What goes: the description now, and under the numbers what is left of it.
	var notes: Array[Label] = []
	if button.disabled:
		notes.append(MutationText.line("Не сбрасывается", MutationText.MUTED_COLOR))
	elif stage > 1:
		notes.append(MutationText.line("Уйдёт стадия %s, останется %s" % [
			NelvarMutation.stage_name(stage), NelvarMutation.stage_name(stage - 1)], MutationText.COST_COLOR))
	else:
		notes.append(MutationText.line("Исчезнет целиком — и сила, и недостаток", MutationText.COST_COLOR))
	var description := MutationText.describe(mutation, stage, Color.WHITE, notes)
	description.modulate.a = 0.0
	_details.add_child(description)
	_descriptions.append(description)


func _show_description(index: int) -> void:
	for i in _descriptions.size():
		_descriptions[i].modulate.a = 1.0 if i == index else 0.0


func _card_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(3)
	return style


func _exit_tree() -> void:
	if visible:
		hide()
		if is_inside_tree():
			get_tree().paused = false
