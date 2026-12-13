class_name NelvarMorphPanel
extends NelvarMenuPanel
## A menu panel that NelvarPanelMorph grows out of the button that opens it (the settings
## of both menus, the main menu's Wanderer choice): what the morph asks of the panel. The
## morph flies the button's text to `header`, shows the content through `set_reveal` and
## the hint of whatever is pointed at (`hint_changed`) in its own frame (NelvarHintBox).

## The hint of what is under the cursor or in focus; "" for none.
@warning_ignore("unused_signal")
signal hint_changed(text: String)

## Off while the panel grows or shrinks: nothing in it takes focus or input.
var _interactive := true


## The control that takes focus when the panel is open.
func first_focus() -> Control:
	return back_button


## While off, the panel's controls can't be focused or clicked (it is half-transparent
## and moving).
func set_interactive(on: bool) -> void:
	_interactive = on
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED if on else Control.FOCUS_BEHAVIOR_DISABLED
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED if on else Control.MOUSE_BEHAVIOR_DISABLED


## Opening anew: nothing revealed yet.
func reset_view() -> void:
	set_reveal(0.0)


## Shows the content as the panel opens: 0 = only the frame, 1 = all of it. The header is
## the morph's.
func set_reveal(amount: float) -> void:
	_set_rule_width(ease(_reveal_phase(amount, 0.1, 0.7), 0.4))


## Fully open: the rule starts breathing.
func finish_reveal() -> void:
	_stop()
	_pulse_rule()


## Closing: the rule stops breathing so `set_reveal` can take it back.
func begin_hide() -> void:
	_stop()


static func _reveal_phase(amount: float, from: float, to: float) -> float:
	return clampf((amount - from) / (to - from), 0.0, 1.0)
