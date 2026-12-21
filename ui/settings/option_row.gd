class_name NelvarOptionRow
extends Control
## A settings row that picks one of a few values: the name on the left,
## "< value >" on the right, drawn with pixel arrows (whole art pixels).
## Left/right while focused and the mouse wheel over its right part (NelvarRowWheel)
## step through the values (no wrap-around); Enter or a click on the row moves to the next
## one (wrapping); a click on an arrow steps that way. Same height and focus
## frame as a CheckButton row. While `lock` is locked (the value is set more exactly in
## «Расширенные») the row is grey, shows `lock.text` and asks before it changes
## (NelvarRowLock).
## A change slides the old value out, fading, then the new one in from the side it comes
## from (SLIDE_DISTANCE, SLIDE_DURATION, SLIDE_OUT; whole art pixels); the arrow
## it went towards pokes out an art pixel. A change made out of sight or before the
## first frame (the panel setting it up) shows at once.

signal index_changed(index: int)

const ART_PIXEL := NelvarUiStyle.ART_PIXEL
const FONT_SIZE := NelvarUiStyle.SMALL
## Same as the theme's CheckButton content margins.
const PADDING := 6.0
## Space for the value between the arrows; the widest value must fit.
const VALUE_WIDTH := 168.0
## Arrow: a pixel triangle ARROW_LENGTH art pixels long, 2 * ARROW_LENGTH - 1 tall.
const ARROW_LENGTH := 3
## How far a value slides in or out, in art pixels, and for how long.
const SLIDE_DISTANCE := 8
const SLIDE_DURATION := 0.2
## The share of the slide the old value takes to leave; the new one comes in after it.
const SLIDE_OUT := 0.4

@export var title := ""
@export var options: PackedStringArray = []
@export var text_color := NelvarUiStyle.TEXT
@export var focus_color := Color.WHITE
@export var dim_color := NelvarUiStyle.DIM

var index := 0:
	set(value):
		value = clampi(value, 0, maxi(options.size() - 1, 0))
		if value != index:
			_slide(_shown_text(), signi(value - index))
		index = value
		queue_redraw()

var lock := NelvarRowLock.new(self)
var _hovered := false
## The value sliding out, and the side the new one comes from (1: from the right).
var _old_text := ""
var _slide_direction := 0
var _elapsed := SLIDE_DURATION
var _started := false


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(_set_hovered.bind(true))
	mouse_exited.connect(_set_hovered.bind(false))
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _process(delta: float) -> void:
	_started = true
	if _elapsed >= SLIDE_DURATION or not is_visible_in_tree():
		_elapsed = SLIDE_DURATION
		set_process(false)
	else:
		_elapsed = minf(_elapsed + delta, SLIDE_DURATION)
	queue_redraw()


## True while a value is on its way in.
func is_sliding() -> bool:
	return _elapsed < SLIDE_DURATION


## 0..1 along the slide; 1 at rest.
func _slide_progress() -> float:
	return _elapsed / SLIDE_DURATION


func _slide(old_text: String, direction: int) -> void:
	if not _started or not is_visible_in_tree() or direction == 0:
		return
	_old_text = old_text
	_slide_direction = direction
	_elapsed = 0.0
	set_process(true)


func _shown_text() -> String:
	if lock.locked and not lock.text.is_empty():
		return lock.text
	return options[index] if index < options.size() else ""


func _get_minimum_size() -> Vector2:
	var font := get_theme_font("font", "Label")
	var arrows := _arrow_width() * 2.0 + VALUE_WIDTH
	var label := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	return Vector2(label + arrows + PADDING * 4.0, font.get_height(FONT_SIZE) + PADDING * 2.0)


func _gui_input(event: InputEvent) -> void:
	# The wheel over the name scrolls the page, even over a locked row.
	if NelvarRowWheel.passes(self, event, _left_arrow_x()):
		return
	if lock.intercept(event, true):
		return
	var button := event as InputEventMouseButton
	var wheel := NelvarRowWheel.direction(event)
	if wheel != 0:
		_step(wheel, false)
		accept_event()
	elif button != null and button.button_index == MOUSE_BUTTON_LEFT and button.pressed:
		grab_focus()
		var value_box := _value_rect()
		if button.position.x < value_box.position.x and button.position.x >= _left_arrow_x():
			_step(-1, false)
		elif button.position.x >= value_box.end.x:
			_step(1, false)
		else:
			_step(1, true)
		accept_event()
	elif event.is_action_pressed("ui_left", true):
		_step(-1, false)
		accept_event()
	elif event.is_action_pressed("ui_right", true):
		_step(1, false)
		accept_event()
	elif event.is_action_pressed("ui_accept"):
		_step(1, true)
		accept_event()


func _step(direction: int, wraps: bool) -> void:
	if options.is_empty():
		return
	var next := index + direction
	if wraps:
		next = posmod(next, options.size())
	next = clampi(next, 0, options.size() - 1)
	if next == index:
		return
	index = next
	# A wrap (last to first) still slides on the way it was asked: forwards.
	_slide_direction = direction
	index_changed.emit(index)


func _set_hovered(hovered: bool) -> void:
	_hovered = hovered
	queue_redraw()


func _arrow_width() -> float:
	return ARROW_LENGTH * ART_PIXEL


func _value_rect() -> Rect2:
	var right := size.x - PADDING - _arrow_width() - ART_PIXEL * 2.0
	return Rect2(Vector2(right - VALUE_WIDTH, 0.0), Vector2(VALUE_WIDTH, size.y))


func _left_arrow_x() -> float:
	return _value_rect().position.x - ART_PIXEL * 2.0 - _arrow_width()


func _draw() -> void:
	if has_focus():
		get_theme_stylebox("focus", "CheckButton").draw(get_canvas_item(), Rect2(Vector2.ZERO, size))
	var font := get_theme_font("font", "Label")
	var hot := has_focus() or _hovered
	var active := hot and not lock.locked
	var color := lock.color(focus_color if active else text_color)
	var baseline := (size.y - font.get_height(FONT_SIZE)) / 2.0 + font.get_ascent(FONT_SIZE)
	draw_string(font, Vector2(PADDING, baseline), title, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
		FONT_SIZE, lock.title_color(focus_color if active else text_color, hot))
	if options.is_empty():
		return
	var box := _value_rect()
	var t := _slide_progress()
	if is_sliding() and t < SLIDE_OUT:
		# First the old value leaves on the far side, fading, speeding up (ease in).
		var out := pow(t / SLIDE_OUT, 2.0)
		var away := snappedf(-_slide_direction * SLIDE_DISTANCE * out, 1.0) * ART_PIXEL
		draw_string(font, Vector2(box.position.x + away, baseline), _old_text,
			HORIZONTAL_ALIGNMENT_CENTER, box.size.x, FONT_SIZE, Color(color, color.a * (1.0 - out)))
	else:
		# Then the new one comes in from the near side, settling softly (ease out).
		var come := 1.0 - pow(1.0 - (t - SLIDE_OUT) / (1.0 - SLIDE_OUT), 3.0) if is_sliding() \
			else 1.0
		var offset := snappedf(_slide_direction * SLIDE_DISTANCE * (1.0 - come), 1.0) * ART_PIXEL
		draw_string(font, Vector2(box.position.x + offset, baseline), _shown_text(),
			HORIZONTAL_ALIGNMENT_CENTER, box.size.x, FONT_SIZE, Color(color, color.a * come))
	var at_start := index == 0 or lock.locked
	var at_end := index == options.size() - 1 or lock.locked
	# The arrow the value went towards pokes out an art pixel while the old value leaves.
	var poke := ART_PIXEL if is_sliding() and t < SLIDE_OUT else 0.0
	_draw_arrow(_left_arrow_x() - (poke if _slide_direction < 0 else 0.0), -1,
		dim_color if at_start else color)
	_draw_arrow(box.end.x + ART_PIXEL * 2.0 + (poke if _slide_direction > 0 else 0.0), 1,
		dim_color if at_end else color)


## A pixel triangle starting at `x`, pointing left (-1) or right (1).
func _draw_arrow(x: float, direction: int, color: Color) -> void:
	var rows := ARROW_LENGTH * 2 - 1
	var top := snappedf((size.y - rows * ART_PIXEL) / 2.0, ART_PIXEL)
	x = snappedf(x, ART_PIXEL)
	for row in rows:
		var length := ARROW_LENGTH - absi(row - (ARROW_LENGTH - 1))
		var start := x if direction > 0 else x + (ARROW_LENGTH - length) * ART_PIXEL
		draw_rect(Rect2(start, top + row * ART_PIXEL, length * ART_PIXEL, ART_PIXEL), color)
