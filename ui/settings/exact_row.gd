class_name NelvarExactRow
extends HBoxContainer
## One row of the settings' «Расширенные» category (NelvarSettingsPanel): a switch with
## the setting's name, a bar and a field for the number. The switch makes the setting exact
## (GameSettings.set_exact()); while it is on, the bar moves by a finer step than the
## ordinary row and the field takes any value in the exact range, typed (Enter on the bar
## goes to the field, Enter in the field takes the number and goes back). Off, the bar and
## the field show the ordinary value, greyed.
##
## Two kinds of value: a share shown as a percent (the vignette, brightness, volumes; to a
## tenth of a percent) and a frame cap in whole frames, where 0 means "no cap" / "as
## usual" (shown as `zero_text` and kept at one end of the bar).
##
## Its three controls carry the row's hint (metadata/hint) like any other settings row; it
## follows GameSettings by itself.

enum Kind { SHARE, FPS }

const Settings := preload("res://core/game_settings.gd")

const FONT_SIZE := NelvarUiStyle.SMALL
const TOGGLE_WIDTH := 282.0
const FIELD_WIDTH := 156.0
## The bar and the field while the switch is off.
const OFF_ALPHA := 0.45
const FIELD_TEXT := NelvarUiStyle.TEXT
const FIELD_BACK := NelvarUiStyle.BACK
const FIELD_FRAME := NelvarUiStyle.DIM
const FIELD_FOCUS := Color.WHITE

## GameSettings.EXACT_KEYS.
var key := StringName()
var kind := Kind.SHARE
## FPS: what 0 is called, and whether it sits at the top of the bar (the frame cap: "no
## cap" past the highest number) or at its bottom (the background cap: "as usual").
var zero_text := ""
var zero_at_top := false
var hint := ""

static var _number: RegEx

var toggle: NelvarToggle
var slider: NelvarSlider
var field: LineEdit


## `low`..`high`: the exact range (for FPS, without 0); `step`: the bar's.
func setup(setting: StringName, title: String, explanation: String, value_kind: Kind,
		low: float, high: float, step: float) -> void:
	key = setting
	kind = value_kind
	hint = explanation
	add_theme_constant_override("separation", 12)

	toggle = NelvarToggle.new()
	toggle.text = title
	toggle.custom_minimum_size.x = TOGGLE_WIDTH
	toggle.add_theme_font_size_override("font_size", FONT_SIZE)
	toggle.toggled.connect(func(on: bool) -> void: GameSettings.set_exact(key, on))
	add_child(toggle)

	slider = NelvarSlider.new()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_width = 0.0
	slider.percent = kind == Kind.SHARE
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value_changed.connect(_on_slider_changed)
	slider.gui_input.connect(_on_slider_input)
	add_child(slider)

	field = LineEdit.new()
	field.custom_minimum_size.x = FIELD_WIDTH
	field.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	field.context_menu_enabled = false
	field.add_theme_font_size_override("font_size", FONT_SIZE)
	field.add_theme_color_override("font_color", FIELD_TEXT)
	field.add_theme_color_override("font_uneditable_color", FIELD_TEXT)
	field.add_theme_color_override("font_placeholder_color", FIELD_TEXT)
	field.add_theme_color_override("caret_color", FIELD_FOCUS)
	field.add_theme_stylebox_override("normal", _box(FIELD_FRAME))
	field.add_theme_stylebox_override("read_only", _box(FIELD_FRAME))
	field.add_theme_stylebox_override("focus", _box(FIELD_FOCUS))
	field.text_submitted.connect(_on_submitted)
	field.focus_exited.connect(func() -> void: _take_text(field.text))
	add_child(field)

	for control in controls():
		control.set_meta(&"hint", explanation)
	GameSettings.exact_changed.connect(refresh.unbind(1))
	GameSettings.display_changed.connect(refresh)
	GameSettings.damage_vignette_changed.connect(refresh)
	GameSettings.volume_changed.connect(refresh.unbind(2))
	refresh()


func _ready() -> void:
	# The controls' own _ready (in the tree only now) set them up focusable: switched off
	# again here.
	refresh()


## The switch, the bar and the field, focusable or not (off, the bar and the field are not).
func controls() -> Array[Control]:
	return [toggle, slider, field]


## Shows GameSettings as it is now.
func refresh() -> void:
	var exact := GameSettings.is_exact(key)
	var value := GameSettings.exact_value(key)
	toggle.set_pressed_no_signal(exact)
	slider.set_value_no_signal(_to_bar(value))
	for control: Control in [slider, field]:
		control.modulate.a = 1.0 if exact else OFF_ALPHA
		control.focus_mode = Control.FOCUS_ALL if exact else Control.FOCUS_NONE
	slider.mouse_filter = Control.MOUSE_FILTER_STOP if exact else Control.MOUSE_FILTER_IGNORE
	field.editable = exact
	field.mouse_filter = slider.mouse_filter
	if not field.has_focus():
		_show_value(value)


## The value as the main settings show it when this row has taken it: "37.5%", "144 FPS".
static func describe(setting: StringName, value: float) -> String:
	match setting:
		Settings.EXACT_MAX_FPS:
			return "Без ограничения" if value <= 0.0 else "%d FPS" % roundi(value)
		Settings.EXACT_BACKGROUND_FPS:
			return "Как обычно" if value <= 0.0 else "%d FPS" % roundi(value)
		Settings.EXACT_VIGNETTE:
			if value <= 0.0:
				return "выкл."
	return NelvarSlider.format_percent(value, 1)


func _show_value(value: float) -> void:
	if kind == Kind.FPS:
		field.placeholder_text = zero_text
		field.text = "" if value <= 0.0 else "%d FPS" % roundi(value)
	else:
		field.text = NelvarSlider.format_percent(value, 1)


func _on_slider_changed(bar_value: float) -> void:
	GameSettings.set_exact_value(key, _from_bar(bar_value))


func _on_slider_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") and field.editable:
		slider.accept_event()
		field.grab_focus()
		field.edit()
		field.select_all()


func _on_submitted(text: String) -> void:
	_take_text(text)
	slider.grab_focus()


## A typed number, whatever follows it: a percent ("37.5", "37,5%") or whole frames
## ("144", "144 FPS"; no number at all: 0, `zero_text`). Anything else for a percent, or
## a switched-off row, puts the value back.
func _take_text(text: String) -> void:
	if GameSettings.is_exact(key):
		var found := _number_pattern().search(text.replace(",", "."))
		if found != null:
			var number := found.get_string().to_float()
			GameSettings.set_exact_value(key, number / 100.0 if kind == Kind.SHARE else number)
		elif kind == Kind.FPS:
			GameSettings.set_exact_value(key, 0.0)
	_show_value(GameSettings.exact_value(key))


static func _number_pattern() -> RegEx:
	if _number == null:
		_number = RegEx.create_from_string("-?\\d+(\\.\\d+)?")
	return _number


## A setting's value where the bar shows it: 0 frames at the bar's top or bottom end.
func _to_bar(value: float) -> float:
	if kind == Kind.FPS and value <= 0.0:
		return slider.max_value if zero_at_top else slider.min_value
	return value


func _from_bar(bar_value: float) -> float:
	if kind == Kind.FPS:
		if zero_at_top and bar_value >= slider.max_value:
			return 0.0
		if not zero_at_top and bar_value <= slider.min_value:
			return 0.0
	return bar_value


static func _box(frame: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = FIELD_BACK
	box.border_color = frame
	box.set_border_width_all(3)
	box.content_margin_left = 12.0
	box.content_margin_right = 12.0
	box.content_margin_top = 3.0
	box.content_margin_bottom = 3.0
	return box
