class_name NelvarRowWheel
## The mouse wheel over a settings row (NelvarSlider, NelvarOptionRow, NelvarToggle).
## Over the row's right part it changes the setting: up or right is more, the next value,
## on; down or left the other way. The right part is the right half of the row, or more
## of it when the row's control (a slider's bar) starts further left. A turn there is
## taken even when the value is already at its end, so the page does not scroll away
## from under the cursor. Over the left part, the row's name, the wheel is left to the
## page behind (NelvarSettingsPanel's ScrollContainer) and scrolls it.

const WHEEL := [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN,
	MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]


## True when `event` is the wheel (a turn or its release) over the left part of `row`,
## whose control starts at `control_left`: the row should leave it to the page.
static func passes(row: Control, event: InputEvent, control_left: float) -> bool:
	var button := event as InputEventMouseButton
	if button == null or button.button_index not in WHEEL:
		return false
	return button.position.x < minf(row.size.x * 0.5, control_left)


## 1 for a turn up or right, -1 down or left, 0 for anything else.
static func direction(event: InputEvent) -> int:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed or button.button_index not in WHEEL:
		return 0
	return 1 if button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_RIGHT] else -1
