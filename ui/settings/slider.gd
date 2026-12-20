class_name NelvarSlider
extends Control
## One settings row with a number: its name on the left, a pixel bar and the
## value on the right, drawn like the HUD bars (whole art pixels, white
## frame). The value runs from `min_value` to `max_value` (0..1 shown as a
## percent by default; `percent` off shows the number with `suffix`). Click
## or drag on the bar, turn the mouse wheel over its right part (NelvarRowWheel), or press
## left/right while it is focused; every way moves by whole `step`s. Emits
## `value_changed` only for the player's changes; `set_value_no_signal` shows
## a value set elsewhere. While `lock` is locked (the value is set more exactly in the
## «Расширенные» category) the row is grey and asks before it changes (NelvarRowLock).
## With a coarse `step` (at least ANIMATED_STEP of the range: 5%, 10%, 10 FPS) the fill
## glides to a new value (GLIDE_DURATION, easing out, whole art pixels) instead of
## jumping a step's width; fine 1% bars follow at once. A change made out of sight or
## before the first frame shows at once too.

signal value_changed(value: float)

const ART_PIXEL := NelvarUiStyle.ART_PIXEL
const FONT_SIZE := NelvarUiStyle.SMALL
## Between the bar and its value.
const VALUE_GAP := 15.0
const BAR_HEIGHT := 18.0
## Widest the bar gets; narrower rows give it 45% of their width.
const BAR_WIDTH := 330.0
## Same height as a CheckButton row (theme: 6 above and below the text).
const PADDING := 6.0
## Steps of at least this share of the range glide; finer ones (1%) jump.
const ANIMATED_STEP := 0.02
const GLIDE_DURATION := 0.15

@export var title := ""
@export var min_value := 0.0
@export var max_value := 1.0
## One click of the wheel or one arrow press; the value always stays
## `min_value` plus a whole number of steps.
@export var step := 0.01
## On: 0..1 reads "0%".."100%". Off: the number itself, with `suffix`.
@export var percent := true
@export var suffix := ""
## Shown instead of the number at the ends of the range when set (e.g.
## "выкл." at 0, "Без ограничения" at the top).
@export var min_text := ""
@export var max_text := ""
## Column right of the bar for the value, the same for every slider so the
## bars line up; wide enough for the longest text ("Без ограничения"). 0: no value
## column (the «Расширенные» rows type the value in a field of their own).
@export var value_width := 201.0
## Decimals of a percent shown (0: whole percents).
@export var decimals := 0
@export var text_color := NelvarUiStyle.TEXT
@export var frame_color := NelvarUiStyle.TEXT
@export var focus_color := Color.WHITE
@export var back_color := NelvarUiStyle.BACK
@export var fill_color := Color(0.64, 0.9, 1.0)

var lock := NelvarRowLock.new(self)
var _value := 1.0
var _dragging := false
var _hovered := false
## The share of the bar the fill shows; trails `_share()` while it glides.
var _shown := 1.0
var _glide_from := 1.0
var _elapsed := GLIDE_DURATION
var _started := false


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(_set_hovered.bind(true))
	mouse_exited.connect(_set_hovered.bind(false))
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	_shown = _share()


func _process(delta: float) -> void:
	# The first frame takes the range and value the panel set up, whatever they were.
	var first := not _started
	_started = true
	if first or _elapsed >= GLIDE_DURATION or not is_visible_in_tree():
		_snap()
		set_process(false)
		return
	_elapsed = minf(_elapsed + delta, GLIDE_DURATION)
	var t := _elapsed / GLIDE_DURATION
	# Ease out (cubic), like the switches.
	_shown = lerpf(_glide_from, _share(), 1.0 - pow(1.0 - t, 3.0))
	queue_redraw()


## True while the fill is on its way to the value.
func is_gliding() -> bool:
	return _elapsed < GLIDE_DURATION


## Whether a change of the value glides there (coarse steps, on screen, after the first
## frame) or shows at once.
func _glides() -> bool:
	return _started and is_visible_in_tree() \
		and step / maxf(max_value - min_value, 0.0001) >= ANIMATED_STEP - 0.0001


## Starts the fill from where it is towards the new value, or puts it there.
func _move_fill() -> void:
	if _glides():
		_glide_from = _shown
		_elapsed = 0.0
		set_process(true)
	else:
		_snap()


func _snap() -> void:
	_elapsed = GLIDE_DURATION
	_shown = _share()
	queue_redraw()


func _get_minimum_size() -> Vector2:
	var font := get_theme_font("font", "Label")
	return Vector2(0.0, maxf(font.get_height(FONT_SIZE), BAR_HEIGHT) + PADDING * 2.0)


func value() -> float:
	return _value


func set_value_no_signal(new_value: float) -> void:
	var old := _value
	_value = clampf(new_value, min_value, max_value)
	if not is_equal_approx(old, _value):
		_move_fill()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	# The wheel left of the bar scrolls the page, even over a locked row.
	if NelvarRowWheel.passes(self, event, _bar_rect().position.x):
		return
	if lock.intercept(event, false):
		return
	var button := event as InputEventMouseButton
	var wheel := NelvarRowWheel.direction(event)
	if wheel != 0:
		_set_value(_value + step * wheel)
		accept_event()
	elif button != null and button.button_index == MOUSE_BUTTON_LEFT:
		_dragging = button.pressed
		if button.pressed:
			grab_focus()
			_set_from_x(button.position.x)
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_set_from_x((event as InputEventMouseMotion).position.x)
		accept_event()
	elif event.is_action_pressed("ui_left", true):
		_set_value(_value - step)
		accept_event()
	elif event.is_action_pressed("ui_right", true):
		_set_value(_value + step)
		accept_event()


func _set_from_x(x: float) -> void:
	var bar := _bar_rect()
	var share := (x - bar.position.x) / maxf(bar.size.x, 1.0)
	_set_value(lerpf(min_value, max_value, share))


# Snapped to whole steps from `min_value`.
func _set_value(new_value: float) -> void:
	var steps := roundf((new_value - min_value) / step)
	# Steps of 1/n are divided rather than multiplied back, so 97 steps of 0.01 are
	# exactly 0.97 and not 0.9700000000000001 in the settings file. Any other step
	# (0.3) is multiplied: dividing by a rounded 1/step would land off its steps.
	var per_unit := 1.0 / step
	var offset := steps / roundf(per_unit) \
		if step < 1.0 and is_equal_approx(per_unit, roundf(per_unit)) else steps * step
	new_value = clampf(min_value + offset, min_value, max_value)
	if is_equal_approx(new_value, _value):
		return
	_value = new_value
	_move_fill()
	queue_redraw()
	value_changed.emit(_value)


func _set_hovered(hovered: bool) -> void:
	_hovered = hovered
	queue_redraw()


func _value_text() -> String:
	if lock.locked and not lock.text.is_empty():
		return lock.text
	if is_equal_approx(_value, min_value) and not min_text.is_empty():
		return min_text
	if is_equal_approx(_value, max_value) and not max_text.is_empty():
		return max_text
	if percent:
		if decimals > 0:
			return NelvarSlider.format_percent(_value, decimals)
		return "%d%%" % roundi(_value * 100.0)
	return "%d%s" % [roundi(_value), suffix]


## `share` as a percent with up to `places` decimals, trailing zeros dropped: "37.5%".
static func format_percent(share: float, places: int) -> String:
	var text := String.num(share * 100.0, places)
	if text.contains("."):
		text = text.rstrip("0").trim_suffix(".")
	return text + "%"


## 0..1: how far along the range the value is.
func _share() -> float:
	return clampf((_value - min_value) / maxf(max_value - min_value, 0.0001), 0.0, 1.0)


func _bar_rect() -> Rect2:
	# With no value column (the «Расширенные» rows) the bar takes the whole row.
	var width := snappedf(minf(BAR_WIDTH, size.x * 0.45) if value_width > 0.0
		else size.x - PADDING, ART_PIXEL)
	var left := snappedf(size.x - value_width - width, ART_PIXEL)
	var top := snappedf((size.y - BAR_HEIGHT) / 2.0, ART_PIXEL)
	return Rect2(Vector2(left, top), Vector2(width, BAR_HEIGHT))


func _draw() -> void:
	var font := get_theme_font("font", "Label")
	var hot := has_focus() or _hovered or _dragging
	var active := hot and not lock.locked
	var label_color := lock.title_color(focus_color if active else text_color, hot)
	var value_color := lock.color(focus_color if active else text_color)
	var frame := lock.color(focus_color if active else frame_color)
	var baseline := (size.y - font.get_height(FONT_SIZE)) / 2.0 + font.get_ascent(FONT_SIZE)
	draw_string(font, Vector2(PADDING, baseline), title, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
		FONT_SIZE, label_color)
	var bar := _bar_rect()
	if value_width > 0.0:
		draw_string(font, Vector2(bar.end.x + VALUE_GAP, baseline), _value_text(),
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, value_color)

	draw_rect(bar, back_color)
	draw_rect(bar.grow(-ART_PIXEL / 2.0), frame, false, ART_PIXEL)
	var inner := bar.grow(-ART_PIXEL * 2.0)
	var fill := snappedf(inner.size.x * _shown, ART_PIXEL)
	if fill > 0.0:
		draw_rect(Rect2(inner.position, Vector2(fill, inner.size.y)), lock.color(fill_color))
	# A notch where the value is, so even 0% shows where the handle sits.
	var notch_x := inner.position.x + clampf(fill - ART_PIXEL, 0.0, inner.size.x - ART_PIXEL)
	draw_rect(Rect2(Vector2(notch_x, bar.position.y), Vector2(ART_PIXEL, bar.size.y)), frame)
