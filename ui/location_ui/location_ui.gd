class_name NelvarLocationUI
extends Node
## Everything a location shows over the world, the same on every map: health, abilities
## and level, the damage vignette, the reality's intolerance (NelvarIntoleranceBar, on a
## map with the Rejection), the mutations (NelvarMutationHud), the pause menu, the
## reality's cursor, the info panel (seed, status, controls; F12) and the messages.
##
## NelvarLocation sets `player`, `reality` and `controls` in its _enter_tree, before any of
## the widgets below are ready, so they all bind to the location's own player.

## A pause between two lines of one say().
const LINE_GAP := 0.4
## Where the message line sits when it is low (message_low): above the health bar.
const LOW_MESSAGE_TOP := -132.0
const LOW_MESSAGE_BOTTOM := -84.0
const LOW_MESSAGE_SIZE := 33

## Where the mutations' tiles start from the top, and their space under the info panel.
const MUTATIONS_TOP := 27.0
const MUTATIONS_GAP := 12.0

## Seconds the message line takes to fade in and out.
@export var message_fade := 0.6
## The message line sits low on the screen and is larger: a map that tells its story in
## it and keeps the top of the screen for a boss bar (the Void).
@export var message_low := false

var player: NelvarPlayer
var reality: NelvarMenuElement
## The info panel's controls line: what this map's keys do.
var controls := ""

var _message_tween: Tween

@onready var info_panel: Control = $HUD/Margin/Stack/Panel
@onready var seed_label: Label = $HUD/Margin/Stack/Panel/Padding/Rows/Seed
@onready var status_label: Label = $HUD/Margin/Stack/Panel/Padding/Rows/Status
@onready var controls_label: Label = $HUD/Margin/Stack/Panel/Padding/Rows/Controls
@onready var message: Label = $HUD/Message
## A mini-boss's bar and titles (NelvarMiniBoss finds it here).
@onready var boss_hud: NelvarBossHud = get_node_or_null(^"BossHud")


func _enter_tree() -> void:
	for path: NodePath in [^"HUD/DamageVignette", ^"HUD/HealthBar", ^"HUD/AbilityBar", ^"HUD/SoulBar", ^"HUD/MomentumBar",
			^"HUD/LevelLine", ^"MutationHud"]:
		get_node(path).set(&"player", player)
	(get_node(^"PauseMenu") as NelvarPauseMenu).reality = reality
	if reality != null:
		(get_node(^"LocationCursor") as NelvarLocationCursor).cursor = reality.cursor


func _ready() -> void:
	info_panel.visible = GameSettings.show_info_panel
	GameSettings.info_panel_changed.connect(info_panel.set_visible)
	# The mutations' tiles keep out from under the info panel.
	info_panel.visibility_changed.connect(_place_mutations)
	info_panel.resized.connect(_place_mutations)
	_place_mutations.call_deferred()
	controls_label.text = controls
	message.modulate.a = 0.0
	if message_low:
		message.anchor_top = 1.0
		message.anchor_bottom = 1.0
		message.offset_top = LOW_MESSAGE_TOP
		message.offset_bottom = LOW_MESSAGE_BOTTOM
		message.grow_vertical = Control.GROW_DIRECTION_BEGIN
		message.add_theme_font_size_override(&"font_size", LOW_MESSAGE_SIZE)
	if reality != null:
		seed_label.add_theme_color_override(&"font_color", reality.hud_color)
		message.add_theme_color_override(&"font_color", reality.message_color)
		message.add_theme_color_override(&"font_outline_color", reality.message_outline)


## Lines over the game, one after another, the first after `delay` seconds: each fades
## in, holds `hold` seconds and fades out. A new say() cuts the old one short.
func say(lines: Array[String], hold: float, delay := 0.0) -> void:
	if _message_tween != null:
		_message_tween.kill()
	if lines.is_empty():
		return
	_message_tween = create_tween()
	if delay > 0.0:
		_message_tween.tween_interval(delay)
	else:
		message.text = lines[0]
	for i in lines.size():
		if i > 0:
			_message_tween.tween_interval(LINE_GAP)
		if i > 0 or delay > 0.0:
			_message_tween.tween_callback(message.set_text.bind(lines[i]))
		_message_tween.tween_property(message, "modulate:a", 1.0, message_fade)
		_message_tween.tween_interval(hold)
		_message_tween.tween_property(message, "modulate:a", 0.0, message_fade)


func _place_mutations() -> void:
	var hud := get_node(^"MutationHud") as NelvarMutationHud
	if not is_instance_valid(hud) or not hud.is_node_ready():
		return
	var top := MUTATIONS_TOP
	if info_panel.visible:
		top = info_panel.get_global_rect().end.y + MUTATIONS_GAP
	hud.set_strip_top(top)


## The reality's intolerance in the top right corner; nothing if `rejection` is null (the
## Void). `state`: the run's part of it, which the meter also reads its stripes from.
func show_rejection(rejection: NelvarRejection, state: NelvarRejectionState) -> void:
	if rejection == null:
		return
	var bar := NelvarIntoleranceBar.new()
	bar.name = "IntoleranceBar"
	bar.bind(rejection, state)
	$HUD.add_child(bar)


## What is left to do to leave `map` (its objectives()), in the bottom right corner over
## the ability bar; nothing on a map without the Rejection (the Void).
func show_objectives(map: NelvarLocation) -> void:
	if map.rejection == null or get_node_or_null(^"HUD/Objectives") != null:
		return
	var list := NelvarObjectives.new()
	list.name = "Objectives"
	list.bind(map)
	$HUD.add_child(list)


## A scene takes the game over (the end of the run): over `duration` seconds everything on
## the HUD but the message line fades, and the mutations step aside (hidden, stopped: no
## choice comes up any more).
func hide_hud(duration: float) -> void:
	for path: NodePath in [^"HUD/DamageVignette", ^"HUD/Margin", ^"HUD/HealthBar", ^"HUD/AbilityBar", ^"HUD/SoulBar",
			^"HUD/MomentumBar", ^"HUD/LevelLine", ^"HUD/IntoleranceBar", ^"HUD/Objectives"]:
		var item := get_node_or_null(path) as CanvasItem
		if item != null:
			create_tween().tween_property(item, "modulate:a", 0.0, duration)
	var mutations := get_node(^"MutationHud") as CanvasLayer
	mutations.visible = false
	mutations.process_mode = Node.PROCESS_MODE_DISABLED


## The map could not be built: the error stays on the panel even if it is turned off.
func show_error(text: String) -> void:
	seed_label.text = text
	status_label.text = "Ошибка генерации. Подробности в Output."
	info_panel.show()
