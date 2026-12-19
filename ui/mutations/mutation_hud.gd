class_name NelvarMutationHud
extends CanvasLayer
## Player-facing adaptation, mutation choices and applied effects.

const MutationText := preload("res://ui/mutations/mutation_text.gd")
const AdaptationWidget := preload("res://ui/mutations/adaptation_widget.gd")
const MutationChoice := preload("res://ui/mutations/mutation_choice.gd")
const MutationFlash := preload("res://ui/mutations/mutation_flash.gd")
const ShedChoice := preload("res://ui/mutations/shed_choice.gd")
## The HUD finds itself here for Линька (NelvarShed): open_shed().
const GROUP := &"mutation_hud"
const MAX_TOASTS := 3
const TOAST_DURATION := 4.5
const TOAST_FADE := 0.6
## A new toast pops in this much larger and brighter, then settles.
const TOAST_POP_SCALE := 1.18
const TOAST_POP_TIME := 0.35
## The tiles' row ends this far left of where a boss's bar begins (NelvarBossHud).
const BOSS_BAR_GAP := 24.0

## Player whose Mutations child this HUD displays.
@export var player: NelvarPlayer

## The "ripened" notice, gone once the mutation is chosen or seized.
var _ripe_toast: PanelContainer
## Линька's choice (built here: after Choice, so its _input comes first too).
var _shed_choice: ShedChoice

@onready var _flash: MutationFlash = $Flash
@onready var _adaptation: AdaptationWidget = $Adaptation
@onready var _choice: MutationChoice = $Choice
@onready var _toasts: VBoxContainer = $Toasts
@onready var _strip: HFlowContainer = $Strip
## Where the row ends on a wide enough screen (the scene's own).
@onready var _strip_right := _strip.offset_right


func _ready() -> void:
	_fit_strip()
	get_viewport().size_changed.connect(_fit_strip)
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
	_adaptation.bind(director)
	_choice.bind(director)
	_shed_choice.bind(director)
	director.mutation_shed.connect(_show_shed)
	director.turn_claimed.connect(_show_claim.bind(director))
	_strip.call("bind", director)
	director.mutation_applied.connect(_show_toast.bind(director))
	director.mutation_applied.connect(_celebrate)
	director.pending_changed.connect(_on_pending_changed.bind(director))


# A mutation took hold: the world around the player and the screen edges
# flare in the colour of the version that picked it.
func _celebrate(_mutation: NelvarMutation, _stage: int, holder: int, intercepted: bool) -> void:
	var color := NelvarMutation.version_color(holder)
	if is_instance_valid(player):
		NelvarMutationBurst.spawn(player, color, true)
	_flash.play(color, 1.0, 2 if intercepted else 1)


# The player's mutation ripened: a softer flare and a notice, so the choice
# is not missed and left to be seized.
func _on_pending_changed(pending: bool, director: NelvarMutationDirector) -> void:
	if not pending:
		if is_instance_valid(_ripe_toast):
			_remove_toast(_ripe_toast)
		return
	var color := NelvarMutation.version_color(director.player_version)
	if is_instance_valid(player):
		NelvarMutationBurst.spawn(player, color, false)
	_flash.play(color, 0.6)
	var key := action_key_name(&"mutate")
	var rows := _add_toast([MutationText.line("Мутация созрела — %s, чтобы выбрать" % key, color, 24)])
	_ripe_toast = rows.get_parent() as PanelContainer


## Линька (NelvarShed): its choice opens over the paused game. False if it cannot (another
## choice or the pause is open, nothing to shed).
func open_shed(shed: NelvarShed, wanderer: NelvarPlayer) -> bool:
	return _shed_choice != null and _shed_choice.open(shed, wanderer)


## True while Линька's choice is open.
func shedding() -> bool:
	return _shed_choice != null and _shed_choice.visible


# Линька took a stage: a pale flare and a line of what is left.
func _show_shed(mutation: NelvarMutation, stage: int) -> void:
	_flash.play(ShedChoice.SHED_COLOR, 0.5)
	var text := "Линька: %s — осталась стадия %s" % [mutation.title, NelvarMutation.stage_name(stage)] \
		if stage > 0 else "Линька: %s сброшена" % mutation.title
	_add_toast([MutationText.line(text, ShedChoice.SHED_COLOR, 24)])


# A Version Mark gave the next turn: a flare of its colour and a line of whose it is.
func _show_claim(version: int, director: NelvarMutationDirector) -> void:
	var color := NelvarMutation.version_color(version)
	_flash.play(color, 0.5)
	var text := "След: следующая мутация — твой выбор" if version == director.player_version \
		else "След: следующая мутация — %s" % NelvarMutation.version_name(version)
	_add_toast([MutationText.line(text, color, 24)])


func _show_toast(mutation: NelvarMutation, stage: int, holder: int, intercepted: bool,
		director: NelvarMutationDirector) -> void:
	var version := NelvarMutation.version_name(holder)
	var title := mutation.title
	var header: String
	if intercepted:
		header = "%s перехватывает мутацию: %s" % [version, title]
	elif holder == NelvarMutation.SPONTANEOUS:
		header = "Спонтанная мутация: %s" % title
	elif holder == director.player_version:
		header = "Мутация: %s %s" % [title, NelvarMutation.stage_name(stage)]
	else:
		header = "%s выбирает за тебя: %s" % [version, title]

	var header_line := MutationText.line(header, NelvarMutation.version_color(holder), 24)
	var rows := _add_toast([header_line])
	MutationText.add_effects(rows, mutation, stage)


func _add_toast(lines: Array[Label]) -> VBoxContainer:
	if _toasts.get_child_count() >= MAX_TOASTS:
		var oldest := _toasts.get_child(0)
		_toasts.remove_child(oldest)
		oldest.queue_free()

	var toast := PanelContainer.new()
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.add_child(toast)

	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 3)
	toast.add_child(rows)
	for label in lines:
		rows.add_child(label)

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
	return rows


## The key bound to `action` (the first one), as the player sees it.
static func action_key_name(action: StringName) -> String:
	for event in InputMap.action_get_events(action):
		var key := event as InputEventKey
		if key != null:
			var code := key.physical_keycode if key.keycode == KEY_NONE else key.keycode
			return OS.get_keycode_string(code)
	return String(action)


## The tiles' row starts `top` screen pixels from the top (under the info panel, F12).
func set_strip_top(top: float) -> void:
	var height := _strip.offset_bottom - _strip.offset_top
	_strip.offset_top = top
	_strip.offset_bottom = top + height


## The tiles' row wraps before a boss's bar at the top centre, so they never meet; kept
## so with no boss as well, the row does not reflow when one appears.
func _fit_strip() -> void:
	var centre := get_viewport().get_visible_rect().size.x / 2.0
	_strip.offset_right = minf(_strip_right, centre - NelvarBossHud.HALF_WIDTH - BOSS_BAR_GAP)


func _remove_toast(toast: PanelContainer) -> void:
	if toast.get_parent() != _toasts:
		return
	_toasts.remove_child(toast)
	toast.queue_free()
