class_name NelvarMutationHud
extends CanvasLayer
## Player-facing adaptation, mutation choices and applied effects.

const ShedChoice := preload("res://ui/mutations/shed_choice.gd")
## The HUD finds itself here for Линька (NelvarShed): open_shed().
const GROUP := &"mutation_hud"
## One line each (the tile and the title): the exact numbers are in the strip's hint and
## the pause's inventory, so the notices stay small at the top of the fight.
const MAX_TOASTS := 3
const TOAST_DURATION := 3.0
const TOAST_FADE := 0.4
## Room inside a notice's frame, whole art pixels.
const TOAST_MARGIN := Vector2(18.0, 12.0)
## A new toast pops in this much larger and brighter, then settles.
const TOAST_POP_SCALE := 1.18
const TOAST_POP_TIME := 0.35
## The toasts stand this far under a boss's bar while it is up (follow_boss_bar()).
const TOASTS_UNDER_BAR := 12.0

## Player whose Mutations child this HUD displays.
@export var player: NelvarPlayer

## Линька's choice (built here: after Choice, so its _input comes first too).
var _shed_choice: ShedChoice
## A boss's bar at the top centre the toasts keep under (follow_boss_bar()); null if none.
var _boss_bar: Control
## The notices' frame (_toast_style()), made once.
var _toast_frame: StyleBox
## The screen edges beating turquoise while a mutation waits to be chosen.
var _warning: NelvarMutationWarning

@onready var _flash: NelvarMutationFlash = $Flash
@onready var _adaptation: NelvarAdaptationWidget = $Adaptation
@onready var _choice: NelvarMutationChoice = $Choice
@onready var _toasts: VBoxContainer = $Toasts
@onready var _strip: NelvarMutationStrip = $Strip
## Where the toasts start from the top with no boss's bar up (the scene's own).
@onready var _toasts_top := _toasts.offset_top


func _ready() -> void:
	get_viewport().size_changed.connect(_strip.relayout)
	var director: NelvarMutationDirector
	if player != null:
		director = player.get_node_or_null("Mutations") as NelvarMutationDirector
	if director == null:
		push_warning("Интерфейс мутаций не нашёл узел Mutations у игрока.")
		hide()
		process_mode = Node.PROCESS_MODE_DISABLED
		_choice.set_process_input(false)
		return

	add_to_group(GROUP)
	_shed_choice = ShedChoice.new()
	add_child(_shed_choice)
	_warning = NelvarMutationWarning.new()
	_warning.name = "Warning"
	add_child(_warning)
	# Under the flare and everything else of the HUD.
	move_child(_warning, _flash.get_index())
	_warning.bind(director)
	_adaptation.bind(director)
	_choice.bind(director)
	_shed_choice.bind(director)
	director.mutation_shed.connect(_show_shed.bind(director))
	director.turn_claimed.connect(_show_claim.bind(director))
	_strip.bind(director)
	director.mutation_applied.connect(_show_toast.bind(director))
	director.mutation_applied.connect(_celebrate)
	director.pending_changed.connect(_on_pending_changed.bind(director))
	# Signals of the tree run while it is paused, unlike this layer's own processing.
	get_tree().process_frame.connect(_hide_toasts_while_paused)


# A mutation took hold: the world around the player and the screen edges
# flare in the colour of the version that picked it.
func _celebrate(_mutation: NelvarMutation, _stage: int, holder: int, intercepted: bool) -> void:
	var color := NelvarMutation.version_color(holder)
	if is_instance_valid(player):
		NelvarMutationBurst.spawn(player, color, true)
	_flash.play(color, 1.0, 2 if intercepted else 1)


# The player's mutation ripened: a burst around the player; the screen edges beat
# turquoise until it is chosen (NelvarMutationWarning) and «E — мутация» comes up over
# the adaptation meter, so the choice is not missed and left to be seized. No notice of its own.
func _on_pending_changed(pending: bool, director: NelvarMutationDirector) -> void:
	if not pending:
		return
	var color := NelvarMutation.version_color(director.player_version)
	if is_instance_valid(player):
		NelvarMutationBurst.spawn(player, color, false)


## Линька (NelvarShed): its choice opens over the paused game. False if it cannot (another
## choice or the pause is open, nothing to shed).
func open_shed(shed: NelvarShed, wanderer: NelvarPlayer) -> bool:
	return _shed_choice != null and _shed_choice.open(shed, wanderer)


## True while Линька's choice is open.
func shedding() -> bool:
	return _shed_choice != null and _shed_choice.visible


# Линька took a stage: a pale flare, the tile as it is now and the same «II → I» as on the
# choice's tile; one gone whole has no tile.
func _show_shed(mutation: NelvarMutation, stage: int, director: NelvarMutationDirector) -> void:
	_flash.play(ShedChoice.SHED_COLOR, 0.5)
	var owners: Array[int] = []
	if stage > 0:
		owners.assign(director.state.owners[mutation.id])
	_add_toast(mutation if stage > 0 else null, stage, owners,
		"Линька: %s %s" % [mutation.title, ShedChoice.change(stage + 1)], ShedChoice.SHED_COLOR,
		"мутация осталась" if stage > 0 else "исчезла целиком")


# A Version Mark gave the next turn: a flare of its colour and a line of whose it is.
func _show_claim(version: int, director: NelvarMutationDirector) -> void:
	var color := NelvarMutation.version_color(version)
	_flash.play(color, 0.5)
	var text := "След: следующая мутация — твой выбор" if version == director.player_version \
		else "След: следующая мутация — %s" % NelvarMutation.version_name(version)
	_add_toast(null, 0, [], text, color, "")


## A mutation took hold: its tile and one line — the title with the stage, and who
## picked it when it was not the player.
func _show_toast(mutation: NelvarMutation, stage: int, holder: int, intercepted: bool,
		director: NelvarMutationDirector) -> void:
	var version := NelvarMutation.version_name(holder)
	var title := "%s %s" % [mutation.title, NelvarMutation.stage_name(stage)]
	var who := ""
	if intercepted:
		who = "перехват — %s" % version
	elif holder == NelvarMutation.SPONTANEOUS:
		who = "спонтанная"
	elif holder != director.player_version:
		who = "выбор — %s" % version
	var owners: Array[int] = [holder]
	if director.state != null and director.state.owners.has(mutation.id):
		owners.assign(director.state.owners[mutation.id])
	_add_toast(mutation, stage, owners, title, NelvarMutation.version_color(holder), who)


func _add_toast(mutation: NelvarMutation, stage: int, owners: Array[int], title: String,
		color: Color, who: String) -> HBoxContainer:
	if _toasts.get_child_count() >= MAX_TOASTS:
		var oldest := _toasts.get_child(0)
		_toasts.remove_child(oldest)
		oldest.queue_free()

	var toast := PanelContainer.new()
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_toasts.add_child(toast)
	toast.add_theme_stylebox_override("panel", _toast_style())

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 15)
	toast.add_child(row)
	# No tile for a notice of no mutation on the player (one shed whole, a Version Mark's turn).
	if mutation != null:
		var icon := NelvarMutationIcon.new()
		icon.hint = false
		icon.setup(mutation, stage, owners)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon)
	var name_label := NelvarMutationText.line(title, color)
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name_label)
	if not who.is_empty():
		var who_label := NelvarMutationText.line(who, NelvarMutationText.MUTED_COLOR)
		who_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		who_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(who_label)

	# Pops in from its centre; the container sets its size after this frame.
	toast.resized.connect(func() -> void: toast.pivot_offset = toast.size / 2.0)
	toast.scale = Vector2.ONE * TOAST_POP_SCALE
	toast.modulate = Color(1.8, 1.8, 1.8)
	var pop := toast.create_tween().set_parallel()
	pop.tween_property(toast, "scale", Vector2.ONE, TOAST_POP_TIME) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(toast, "modulate", Color.WHITE, TOAST_POP_TIME)

	var fade := toast.create_tween()
	fade.tween_interval(TOAST_DURATION - TOAST_FADE)
	fade.tween_property(toast, "modulate:a", 0.0, TOAST_FADE)
	fade.tween_callback(_remove_toast.bind(toast))
	return row


## The theme's frame with less room inside: a notice is one line high.
func _toast_style() -> StyleBox:
	if _toast_frame == null:
		_toast_frame = _toasts.get_theme_stylebox("panel", "PanelContainer").duplicate()
		_toast_frame.content_margin_left = TOAST_MARGIN.x
		_toast_frame.content_margin_right = TOAST_MARGIN.x
		_toast_frame.content_margin_top = TOAST_MARGIN.y
		_toast_frame.content_margin_bottom = TOAST_MARGIN.y
	return _toast_frame


## The notices step aside for the paused choice and the pause, and come back after.
func _hide_toasts_while_paused() -> void:
	# The tree's signal still reaches a map out of it for a frame: made ahead and taken
	# out of its view, or left and not yet freed.
	if not is_inside_tree():
		return
	_toasts.visible = not get_tree().paused


## The toasts keep under `bar` (NelvarBossHud.bar, also at the top centre) while it is
## shown, so a mutation in a boss fight never covers the boss's phases.
func follow_boss_bar(bar: Control) -> void:
	_boss_bar = bar
	bar.visibility_changed.connect(_place_toasts)
	bar.resized.connect(_place_toasts)
	_place_toasts()


func _place_toasts() -> void:
	var top := _toasts_top
	if is_instance_valid(_boss_bar) and _boss_bar.visible:
		top = maxf(top, _boss_bar.get_global_rect().end.y + TOASTS_UNDER_BAR)
	_toasts.offset_bottom += top - _toasts.offset_top
	_toasts.offset_top = top


## The adaptation meter's bottom sits `bottom` screen pixels from the screen's bottom: over
## the intolerance meter on a map with the Rejection (NelvarLocationUI.show_rejection()).
func set_adaptation_bottom(bottom: float) -> void:
	var height := _adaptation.offset_bottom - _adaptation.offset_top
	_adaptation.offset_bottom = -bottom
	_adaptation.offset_top = -bottom - height


## The tiles' column starts `top` screen pixels from the top (under the info panel, F12).
func set_strip_top(top: float) -> void:
	var height := _strip.offset_bottom - _strip.offset_top
	_strip.offset_top = top
	_strip.offset_bottom = top + height
	_strip.relayout()


func _remove_toast(toast: PanelContainer) -> void:
	if toast.get_parent() != _toasts:
		return
	_toasts.remove_child(toast)
	toast.queue_free()
