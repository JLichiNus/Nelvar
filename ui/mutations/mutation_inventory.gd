class_name NelvarMutationInventory
extends PanelContainer
## The pause menu's inventory: the received mutations' tiles on the left and, on the
## right, the full description of the tile pointed at or in focus — what the mutation
## is, its layer and stage, its exact gains and costs and who picked each stage. Under
## them: the chance that the next mutation is the player's own pick and, with
## Отвергнутое, what the cards passed over made of the enemies.
##
## Every description stays in the layout and only the shown one is opaque, so the panel
## keeps the tallest one's height and does not jump while moving over the tiles. They
## are drawn inside the panel rather than as Godot's tooltip: a tooltip waits before it
## appears and lives in its own popup window, where the pixel font looks blurry.

const MutationText := preload("res://ui/mutations/mutation_text.gd")
const COLUMNS := 6
## 21 art pixels; with the 3x font the letter's pixels match the art's.
const TILE_SIDE := 63.0
const TILE_FONT_SIZE := 33
const TILE_GAP := 12
## Room around a tile for the focus frame.
const SLOT_PADDING := 6.0
const DETAILS_WIDTH := 390.0
const LAYER_NAMES := ["Тело", "Способность", "Правило"]
const PLACEHOLDER := "Наведи на мутацию, чтобы увидеть, что она делает."

var back_button: Button
## The rule under the title: the accent of the reality the pause belongs to.
var accent := NelvarMutation.version_color(NelvarMutation.Version.AIR):
	set(value):
		accent = value
		if _rule != null:
			_rule.color = value

var _rule: ColorRect
var _grid: GridContainer
var _empty: Label
var _details: MarginContainer
var _placeholder: Label
## Отвергнутое: what the cards passed over made of the enemies.
var _enemies: Label
var _share: Label
var _hovered: Button
var _shown: Button


func _init() -> void:
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 12)
	add_child(rows)

	var header := Label.new()
	header.text = "Инвентарь"
	header.add_theme_font_size_override("font_size", 33)
	rows.add_child(header)
	_rule = ColorRect.new()
	_rule.custom_minimum_size = Vector2(0.0, 3.0)
	_rule.color = accent
	rows.add_child(_rule)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 24)
	rows.add_child(body)

	# A full row of tiles sets the left side's width, however few there are.
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = _grid_width(COLUMNS)
	body.add_child(left)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", TILE_GAP)
	_grid.add_theme_constant_override("v_separation", TILE_GAP)
	left.add_child(_grid)
	_empty = MutationText.line(
		"Мутаций пока нет. Шкала адаптации над уровнем копится от ран, убийств и времени.",
		MutationText.MUTED_COLOR)
	_empty.custom_minimum_size.x = _grid_width(COLUMNS)
	left.add_child(_empty)

	var divider := ColorRect.new()
	divider.custom_minimum_size.x = 3.0
	divider.color = Color(1.0, 1.0, 1.0, 0.15)
	body.add_child(divider)

	_details = MarginContainer.new()
	_details.custom_minimum_size.x = DETAILS_WIDTH
	_details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(_details)
	_placeholder = _wrapped(PLACEHOLDER, MutationText.MUTED_COLOR)
	_details.add_child(_placeholder)

	_share = MutationText.line("", MutationText.MUTED_COLOR)
	rows.add_child(_share)
	_enemies = MutationText.line("", MutationText.MUTED_COLOR)
	_enemies.visible = false
	rows.add_child(_enemies)

	# Small and in the lower left corner, like the settings' and the Wanderer choice's.
	back_button = Button.new()
	back_button.text = "Назад"
	back_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back_button.add_theme_font_size_override("font_size", 22)
	rows.add_child(back_button)

	visibility_changed.connect(func() -> void:
		if not visible:
			_hovered = null
			_show(null))


## Fills the panel from `director` (null: nothing to show).
func refresh(director: NelvarMutationDirector) -> void:
	_hovered = null
	_shown = null
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	for child in _details.get_children():
		if child != _placeholder:
			_details.remove_child(child)
			child.queue_free()
	var entries: Array[Dictionary] = []
	if director != null:
		entries = director.owned()
	_empty.visible = entries.is_empty()
	_grid.visible = not entries.is_empty()
	for entry in entries:
		var description := _describe(entry, director)
		description.modulate.a = 0.0
		_details.add_child(description)
		_grid.add_child(_slot(entry, description))
	_share.text = _share_text(director)
	_share.visible = director != null
	var enemies := ""
	if director != null:
		enemies = NelvarEnemyMutations.describe(director.enemy_factors())
	_enemies.text = "враги: %s" % enemies
	_enemies.visible = not enemies.is_empty()
	_show(null)


## The first tile, to put the keyboard focus on when the inventory opens; null if none.
func first_slot() -> Button:
	return _grid.get_child(0) as Button if _grid.get_child_count() > 0 else null


## The tile whose description is shown (null when none is).
func shown_slot() -> Button:
	return _shown


## «Твой выбор — 54%»: the chance a ripening is the player's, the spontaneous ones counted.
func _share_text(director: NelvarMutationDirector) -> String:
	if director == null:
		return ""
	if director.forsaking():
		return "Все мутации выбираешь ты."
	var chance := (1.0 - director.spontaneous_chance) * director.player_share()
	return "Мутацию выбираешь ты с шансом %d%%, иначе — другая версия Странника или случай. Шанс падает с каждой мутацией." \
		% roundi(chance * 100.0)


func _grid_width(columns: int) -> float:
	return columns * (TILE_SIDE + SLOT_PADDING * 2.0) + (columns - 1) * TILE_GAP


# A flat button around the tile: it takes the mouse and the keyboard focus,
# and its focus frame marks the selected tile.
func _slot(entry: Dictionary, description: Control) -> Button:
	var slot := Button.new()
	slot.custom_minimum_size = Vector2.ONE * (TILE_SIDE + SLOT_PADDING * 2.0)
	for state in ["normal", "disabled"]:
		slot.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var lit := StyleBoxFlat.new()
	lit.bg_color = Color(1.0, 1.0, 1.0, 0.1)
	for state in ["hover", "pressed", "hover_pressed"]:
		slot.add_theme_stylebox_override(state, lit)
	slot.set_meta(&"entry", entry)
	slot.set_meta(&"description", description)

	var icon := NelvarMutationIcon.new()
	icon.hint = false
	icon.side = TILE_SIDE
	icon.font_size = TILE_FONT_SIZE
	icon.setup(entry["mutation"], entry["stage"], entry["owners"])
	icon.position = Vector2.ONE * SLOT_PADDING
	slot.add_child(icon)

	slot.mouse_entered.connect(func() -> void:
		_hovered = slot
		_update())
	slot.mouse_exited.connect(func() -> void:
		if _hovered == slot:
			_hovered = null
		_update())
	slot.focus_entered.connect(_update)
	slot.focus_exited.connect(_update.call_deferred)
	return slot


# The pointed-at tile wins; otherwise the focused one.
func _update() -> void:
	if not is_inside_tree():
		return
	var target := _hovered
	if target == null:
		var focused := get_viewport().gui_get_focus_owner()
		if focused != null and focused.get_parent() == _grid:
			target = focused
	_show(target)


func _show(slot: Button) -> void:
	_shown = slot
	var shown: Control = slot.get_meta(&"description") if slot != null else _placeholder
	for child: Control in _details.get_children():
		child.modulate.a = 1.0 if child == shown else 0.0


func _owner_color(entry: Dictionary) -> Color:
	var owners: Array = entry["owners"]
	return NelvarMutation.version_color(owners[-1]) if not owners.is_empty() else Color.WHITE


## Title in the colour of whoever picked the last stage, the layer and stage, what it
## does, its numbers, and who picked each stage.
func _describe(entry: Dictionary, director: NelvarMutationDirector) -> VBoxContainer:
	var mutation: NelvarMutation = entry["mutation"]
	var stage: int = entry["stage"]
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 3)
	rows.add_child(_wrapped(mutation.title, _owner_color(entry), 33))
	rows.add_child(_wrapped("%s · стадия %s" % [LAYER_NAMES[mutation.layer],
		NelvarMutation.stage_name(stage)], MutationText.MUTED_COLOR))
	rows.add_child(_gap())
	rows.add_child(_wrapped(mutation.summary, Color.WHITE))
	rows.add_child(_gap())
	var description := mutation.describe(stage)
	for gain: String in description["gains"]:
		rows.add_child(_wrapped(gain, MutationText.GAIN_COLOR))
	for cost: String in description["costs"]:
		rows.add_child(_wrapped(cost, MutationText.COST_COLOR))
	rows.add_child(_gap())
	# Who picked each stage: «выбор: I — ты · II — Земля», each in its version's colour.
	var owners: Array = entry["owners"]
	var picks := RichTextLabel.new()
	picks.bbcode_enabled = true
	picks.fit_content = true
	picks.scroll_active = false
	picks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picks.custom_minimum_size.x = DETAILS_WIDTH
	picks.add_theme_font_size_override("normal_font_size", 22)
	var parts: PackedStringArray = []
	for index in owners.size():
		var holder: int = owners[index]
		var who := "ты" if director != null and holder == director.player_version \
			else NelvarMutation.version_name(holder)
		parts.append("[color=#%s]%s — %s[/color]" % [NelvarMutation.version_color(holder).to_html(false),
			NelvarMutation.stage_name(index + 1), who])
	picks.text = "[color=#%s]выбор:[/color] %s" % [MutationText.MUTED_COLOR.to_html(false), " · ".join(parts)]
	rows.add_child(picks)
	return rows


func _wrapped(text: String, color: Color, font_size := 22) -> Label:
	var label := MutationText.line(text, color, font_size)
	label.custom_minimum_size.x = DETAILS_WIDTH
	return label


func _gap() -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.y = 6.0
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap
