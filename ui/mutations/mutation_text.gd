class_name NelvarMutationText
extends RefCounted
## Text styling shared by mutation cards and notices: the choice's cards, the pause's
## inventory, the run summary's card, the strip's hints and the toasts.

const GAIN_COLOR := Color(0.67, 0.91, 0.57)
const COST_COLOR := Color(1.0, 0.58, 0.56)
const MUTED_COLOR := Color(0.75, 0.79, 0.85)
## Widths of the full description's two columns.
const ABOUT_WIDTH := 378.0
const NUMBERS_WIDTH := 342.0


## A wrapped line of text; `width` > 0 holds it at least that wide (where it wraps).
static func line(value: String, color: Color, font_size: int = NelvarUiStyle.SMALL,
		width := 0.0) -> Label:
	var label := Label.new()
	label.custom_minimum_size.x = width
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	return label


## The mutation's exact numbers at `stage`: gains in green, then costs in red.
static func add_effects(rows: VBoxContainer, mutation: NelvarMutation, stage: int,
		width := 0.0) -> void:
	var description := mutation.describe(stage)
	for gain: String in description["gains"]:
		rows.add_child(line(gain, GAIN_COLOR, NelvarUiStyle.SMALL, width))
	for cost: String in description["costs"]:
		rows.add_child(line(cost, COST_COLOR, NelvarUiStyle.SMALL, width))


## The full description, wide and low: what the mutation is on the left
## (title, summary), its exact numbers on the right with
## `notes` under them.
static func describe(mutation: NelvarMutation, stage: int, title_color: Color,
		notes: Array[Label] = []) -> HBoxContainer:
	var columns := HBoxContainer.new()
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_theme_constant_override("separation", 30)

	var about := _column(ABOUT_WIDTH)
	columns.add_child(about)
	about.add_child(line(mutation.title, title_color, NelvarUiStyle.BIG))
	about.add_child(gap())
	about.add_child(line(mutation.summary, Color.WHITE))

	var numbers := _column(NUMBERS_WIDTH)
	columns.add_child(numbers)
	add_effects(numbers, mutation, stage)
	if not notes.is_empty():
		numbers.add_child(gap())
	for note in notes:
		numbers.add_child(note)
	return columns


static func _column(width: float) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = width
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 3)
	return column


## Empty room between groups of lines.
static func gap(height := 6.0) -> Control:
	var room := Control.new()
	room.custom_minimum_size.y = height
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return room


## A card's frame: flat `background`, a border of three screen pixels (one art pixel).
static func card_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(int(NelvarUiStyle.ART_PIXEL))
	return style
