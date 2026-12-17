class_name NelvarInputLabels
extends RefCounted
## What the player presses for an action, as the interface writes it: «E», «Shift», «ЛКМ».
## Read from the InputMap (its first key or mouse button), so the ability bar, the info
## panel, the adaptation meter and the Wanderer choice never disagree with the controls.

## Every Wanderer's four abilities sit on these actions, in the order of
## NelvarPlayer.abilities() and of the ability bar.
const ABILITY_ACTIONS: Array[StringName] = [&"attack_primary", &"attack_wave", &"speed_boost",
	&"special_compression"]
const MOUSE_NAMES := {
	MOUSE_BUTTON_LEFT: "ЛКМ",
	MOUSE_BUTTON_RIGHT: "ПКМ",
	MOUSE_BUTTON_MIDDLE: "СКМ",
}


## The first key or mouse button bound to `action`; `fallback` if it has none.
static func key_name(action: StringName, fallback := "") -> String:
	if not InputMap.has_action(action):
		return fallback
	for event in InputMap.action_get_events(action):
		var key := event as InputEventKey
		if key != null:
			var code := key.physical_keycode if key.keycode == KEY_NONE else key.keycode
			return OS.get_keycode_string(code)
		var mouse := event as InputEventMouseButton
		if mouse != null:
			return MOUSE_NAMES.get(mouse.button_index, "Мышь %d" % mouse.button_index)
	return fallback


## The key of the ability in slot `index` of the ability bar; empty past the fourth.
static func ability_key(index: int) -> String:
	if index < 0 or index >= ABILITY_ACTIONS.size():
		return ""
	return key_name(ABILITY_ACTIONS[index])
