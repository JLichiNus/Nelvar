class_name NelvarScrollBar
extends Control
## The settings' scroll bar, drawn in whole art pixels like the rows' slider bars instead
## of the theme's smooth one: a framed dark track and a light thumb inside it. It shows
## and moves `scroll` (a ScrollContainer whose own bar is hidden, SCROLL_MODE_SHOW_NEVER)
## through that container's inner VScrollBar, which still keeps the range and the value.
## Drag the thumb, click the track to bring the thumb's middle there (and drag on), or
## turn the wheel over the bar. With nothing to scroll the bar keeps its place, empty,
## so the rows do not change width from one page to the next.

const ART_PIXEL := 3.0
## Width and the shortest thumb, in art pixels.
const WIDTH := 6
const MIN_THUMB := 6
## One wheel click moves this share of the page, as the ScrollContainer's own wheel does.
const WHEEL_SHARE := 0.125

@export var scroll: ScrollContainer
@export var frame_color := Color(0.62, 0.58, 0.54)
@export var hot_frame_color := Color.WHITE
@export var back_color := Color(0.05, 0.06, 0.08, 0.75)
@export var thumb_color := Color(0.93, 0.9, 0.8)
@export var hot_thumb_color := Color.WHITE

var _hovered := false
var _dragging := false
## Where in the thumb it was taken, from its top.
var _grab := 0.0


func _ready() -> void:
	custom_minimum_size.x = WIDTH * ART_PIXEL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(_set_hovered.bind(true))
	mouse_exited.connect(_set_hovered.bind(false))
	var bar := scroll.get_v_scroll_bar()
	bar.changed.connect(queue_redraw)
	bar.value_changed.connect(queue_redraw.unbind(1))
	resized.connect(queue_redraw)


## True when the page is taller than the view.
func is_needed() -> bool:
	var bar := scroll.get_v_scroll_bar()
	return bar.max_value - bar.min_value > bar.page + 0.5


func _gui_input(event: InputEvent) -> void:
	if not is_needed():
		return
	var bar := scroll.get_v_scroll_bar()
	var button := event as InputEventMouseButton
	if button != null and button.pressed and button.button_index in [
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var down := button.button_index == MOUSE_BUTTON_WHEEL_DOWN
		bar.value += bar.page * WHEEL_SHARE * button.factor * (1.0 if down else -1.0)
		accept_event()
	elif button != null and button.button_index == MOUSE_BUTTON_LEFT:
		_dragging = button.pressed
		if button.pressed:
			var thumb := _thumb_rect()
			_grab = button.position.y - thumb.position.y if thumb.has_point(button.position) \
				else thumb.size.y / 2.0
			_drag_to(button.position.y)
		queue_redraw()
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_drag_to((event as InputEventMouseMotion).position.y)
		accept_event()


func _drag_to(y: float) -> void:
	var bar := scroll.get_v_scroll_bar()
	var track := _track_rect()
	var travel := track.size.y - _thumb_rect().size.y
	var share := clampf((y - _grab - track.position.y) / maxf(travel, 1.0), 0.0, 1.0)
	bar.value = bar.min_value + share * (bar.max_value - bar.page - bar.min_value)


func _set_hovered(hovered: bool) -> void:
	_hovered = hovered
	queue_redraw()


## Inside the frame, a pixel of gap all round.
func _track_rect() -> Rect2:
	var inset := ART_PIXEL * 2.0
	var height := snappedf(size.y, ART_PIXEL)
	return Rect2(Vector2(inset, inset), Vector2(WIDTH * ART_PIXEL - inset * 2.0,
		height - inset * 2.0))


func _thumb_rect() -> Rect2:
	var bar := scroll.get_v_scroll_bar()
	var track := _track_rect()
	var range_size := maxf(bar.max_value - bar.min_value, 1.0)
	var length := clampf(snappedf(track.size.y * bar.page / range_size, ART_PIXEL),
		MIN_THUMB * ART_PIXEL, track.size.y)
	var travel := maxf(range_size - bar.page, 1.0)
	var share := clampf((bar.value - bar.min_value) / travel, 0.0, 1.0)
	var top := snappedf(track.position.y + (track.size.y - length) * share, ART_PIXEL)
	return Rect2(Vector2(track.position.x, top), Vector2(track.size.x, length))


func _draw() -> void:
	if not is_needed():
		return
	var hot := _hovered or _dragging
	var frame := Rect2(Vector2.ZERO, Vector2(WIDTH * ART_PIXEL, snappedf(size.y, ART_PIXEL)))
	draw_rect(frame, back_color)
	draw_rect(frame.grow(-ART_PIXEL / 2.0), hot_frame_color if hot else frame_color, false,
		ART_PIXEL)
	draw_rect(_thumb_rect(), hot_thumb_color if _dragging else thumb_color)
