class_name NelvarRowLock
extends RefCounted
## A settings row (NelvarSlider, NelvarOptionRow) whose value is set more exactly
## elsewhere (the settings' «Расширенные» category, GameSettings.is_exact()): the row is grey and shows
## the exact value as `text`. The first try to change it only warns (`armed`; the row's
## name turns WARN_COLOR); the next one gives the value back to the row (`confirmed`: the
## owner drops the exact value and unlocks the row) and then goes on as usual. The mouse
## wheel only warns, and held arrows do not repeat into a yes.

## Armed or disarmed (the hint of the row changes).
signal armed_changed
## The player chose the ordinary value over the exact one.
signal confirmed

const DIM_COLOR := Color(0.5, 0.48, 0.46)
const HOT_COLOR := Color(0.74, 0.71, 0.68)
const WARN_COLOR := Color(1.0, 0.58, 0.48)
const WHEEL := [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN,
	MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]

var locked := false
## Asked once: the next try confirms.
var armed := false
## The exact value as the row shows it while locked.
var text := ""

var _row: Control


func _init(row: Control) -> void:
	_row = row
	row.focus_exited.connect(disarm)
	row.mouse_exited.connect(func() -> void:
		if not _row.has_focus():
			disarm())


func set_locked(on: bool, shown: String = "") -> void:
	if on == locked and shown == text:
		return
	locked = on
	text = shown
	if not on:
		armed = false
	_row.queue_redraw()


func disarm() -> void:
	if not armed:
		return
	armed = false
	_row.queue_redraw()
	armed_changed.emit()


## While locked, takes the row's input first: true when `event` is used up here.
## `accepts`: Enter changes the row's value too (NelvarOptionRow).
func intercept(event: InputEvent, accepts: bool) -> bool:
	if not locked:
		return false
	var button := event as InputEventMouseButton
	var wheel := button != null and button.pressed and button.button_index in WHEEL
	var click := button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT
	var actions := ["ui_left", "ui_right"]
	if accepts:
		actions.append("ui_accept")
	var key_try := false
	var key_any := false
	for action: String in actions:
		if event.is_action(action):
			key_any = true
			key_try = key_try or (event.is_action_pressed(action) and not event.is_echo())
	if not (wheel or click or key_try):
		# The rest of a try (a release, a held key's repeats) changes nothing either.
		if key_any or (button != null and button.button_index in WHEEL + [MOUSE_BUTTON_LEFT]):
			_row.accept_event()
			return true
		return false
	_row.accept_event()
	if click:
		_row.grab_focus()
	if not armed or wheel:
		if not armed:
			armed = true
			_row.queue_redraw()
			armed_changed.emit()
		return true
	confirmed.emit()
	# Unlocked by the owner: the same try goes on and changes the value.
	return locked


## The row's name colour: `normal` unless locked; a locked row under the pointer or in
## focus (`hot`) is a little lighter, so it is still seen where it is.
func title_color(normal: Color, hot: bool) -> Color:
	if not locked:
		return normal
	if armed:
		return WARN_COLOR
	return HOT_COLOR if hot else DIM_COLOR


## Any other colour of the row: `normal` unless locked.
func color(normal: Color) -> Color:
	return DIM_COLOR if locked else normal
