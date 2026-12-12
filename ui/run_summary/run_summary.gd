class_name NelvarRunSummary
extends Control
## The run's summary (GDD §1.5): after a death and after the ending, GameFlow.finish_run()
## shows it in place of the map. The last frame of the run stays behind it, broken into big
## pixels and drained (summary_backdrop.gdshader).
##
## At the top, one word in the font of the reality the run ended in («Отторгнут»; a won run
## «Пустота обрела форму» in the Void's colour) and the run's time under it. In the middle,
## the route: a gem for every map passed through, in order (NelvarRouteShard), the one the
## run ended on cracked; a grey «?» for every reality not reached and the Void last. Under
## each map passed through: its time and the tiles of the mutations gained there
## (NelvarMutationIcon, the stage reached by the end of that map); pointing at a tile shows
## its full card, as in the inventory. At the bottom: the Wanderer, the level and the
## kills, the run's seed (a press copies it), «В меню» and «Ещё раз» (focused: Enter starts a
## new run of the same Wanderer).
##
## It comes up in steps — the title, the time, then the route stop by stop with its
## tiles, the crack last — and any key or click shows the rest at once; the buttons take
## no keys before that, so keys still held from the fight do not press them.

const ART_PIXEL := 3.0
const TITLE_SIZE := 66
const TEXT_SIZE := 33
const SMALL_SIZE := 22
const BACK := Color(0.02, 0.03, 0.05)
const MUTED := Color(0.62, 0.64, 0.7)
const DIM := Color(0.36, 0.37, 0.42)
const IDLE_TEXT := Color(0.78, 0.78, 0.78)
## A stop's column: wide enough for three tiles and the longest reality name.
const STOP_WIDTH := 186.0
## Space between two stops' columns.
const STOP_GAP := 24
## A stop's name line: the realities' 16 px line at 3x.
const NAME_HEIGHT := 48.0
const TILE_COLUMNS := 3
const TILE_GAP := 9
const SLOT_PADDING := 3.0
const CARD_OFFSET := 12.0
const DEFEAT_TITLE := "Отторгнут"
const VICTORY_TITLE := "Пустота обрела форму"
const VOID_REALITY := preload("res://core/realities/void.tres")
const PIXEL_FONT := preload("res://assets/fonts/nelvar_pixel.fnt")
const BACKDROP_SHADER := preload("res://ui/run_summary/summary_backdrop.gdshader")
const HOVER_SOUND := preload("res://assets/audio/sfx/ui_hover.wav")
const CLICK_SOUND := preload("res://assets/audio/sfx/ui_click.wav")
const CRACK_SOUND := preload("res://assets/audio/sfx/rejection_tear_crackle.wav")
const WON_SOUND := preload("res://assets/audio/sfx/rejection_arrive.wav")
const MutationText := preload("res://ui/mutations/mutation_text.gd")
## Seconds of the coming up.
const START_DELAY := 0.35
const FADE_TIME := 0.2
const LINK_TIME := 0.12
const TILE_STEP := 0.04
const CRACK_TIME := 0.35
const COPIED_TIME := 1.2

var run: NelvarRunState
var won := false
## The last frame of the run; null: a dark screen.
var frame: Texture2D

var again_button: Button
var menu_button: Button
var seed_button: Button
## The route's gems in order, and the one the run ended on.
var shards: Array[NelvarRouteShard] = []
var ended_shard: NelvarRouteShard
## Every tile slot, in the order they come up.
var tiles: Array[Button] = []

var _accent := Color.WHITE
var _reality: NelvarMenuElement
var _title: Label
var _time: Label
var _route: HBoxContainer
var _path: NelvarRouteShard.Path
var _bottom: Control
var _card: PanelContainer
var _shown: Button
var _tween: Tween
var _revealed := false
var _highlight_style: StyleBox
var _idle_style: StyleBox
var _pressed_style: StyleBox
var _hover_sound: AudioStreamPlayer
var _click_sound: AudioStreamPlayer
var _effect_sound: AudioStreamPlayer
var _button_sounds: NelvarButtonSounds
var _mutations := {}


## Before the scene enters the tree: the run that is over, whether it was won and the last
## frame to show behind (null: none).
func setup(finished: NelvarRunState, run_won: bool, last_frame: Texture2D) -> void:
	run = finished
	won = run_won
	frame = last_frame


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if run == null:
		run = NelvarRunState.new()
	for mutation in NelvarMutationCatalog.all():
		_mutations[mutation.id] = mutation
	_reality = _ended_reality()
	_accent = _reality.accent if _reality != null else Color.WHITE
	_hover_sound = _make_player(HOVER_SOUND, -6.0)
	_click_sound = _make_player(CLICK_SOUND, -6.0)
	_effect_sound = _make_player(CRACK_SOUND, -8.0)
	_button_sounds = NelvarButtonSounds.new(_hover_sound, _click_sound)

	_build_backdrop()
	_path = NelvarRouteShard.Path.new()
	_path.name = "Path"
	add_child(_path)
	_build_top()
	_build_route()
	_build_bottom()
	_build_card()
	_button_sounds.watch(_bottom)
	_style_buttons()
	_reveal()


func _enter_tree() -> void:
	var cursor := _cursor()
	if cursor != null and get_viewport() == get_tree().root:
		NelvarLocationCursor.apply(cursor)


func _exit_tree() -> void:
	if get_viewport() == get_tree().root:
		NelvarLocationCursor.apply(null)


# --- What the run was ----------------------------------------------------------------

## The reality of the map the run ended on (the Void for a won run).
func _ended_reality() -> NelvarMenuElement:
	if won:
		return VOID_REALITY
	var last := _visit_reality(run.visits.size() - 1)
	return last if last != null else VOID_REALITY


func _visit_reality(index: int) -> NelvarMenuElement:
	if index < 0 or index >= run.visits.size():
		return null
	var map := NelvarLocations.catalog().find(run.visits[index].id)
	return map.reality if map != null else null


## The cursor of the reality the run ended in.
func _cursor() -> Texture2D:
	var reality := _ended_reality() if run != null else null
	return reality.cursor if reality != null else null


## The run's time as «27:41» or «1:02:03».
static func format_time(seconds: float) -> String:
	var whole := floori(seconds)
	var hours := floori(whole / 3600.0)
	var minutes := floori(whole / 60.0) % 60
	var rest := whole % 60
	if hours > 0:
		return "%d:%02d:%02d" % [hours, minutes, rest]
	return "%d:%02d" % [minutes, rest]


## «1 убийство», «3 убийства», «214 убийств».
static func plural(count: int, one: String, few: String, many: String) -> String:
	var tens := count % 100
	var units := count % 10
	if tens >= 11 and tens <= 14:
		return many
	if units == 1:
		return one
	if units >= 2 and units <= 4:
		return few
	return many


## The mutations gained on visit `index`: [{mutation, stage, owners}], every one whose
## stage rose there, with the stage it reached by the end of the visit.
func gained_on(index: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var now: Dictionary = run.visits[index].get("stages", {})
	var before: Dictionary = run.visits[index - 1].get("stages", {}) if index > 0 else {}
	var ids: Array = run.mutations.order.duplicate()
	for id in now:
		if not ids.has(id):
			ids.append(id)
	for id in ids:
		var stage := int(now.get(id, 0))
		var mutation: NelvarMutation = _mutations.get(id)
		if mutation == null or stage <= int(before.get(id, 0)):
			continue
		var owners: Array = run.mutations.owners.get(id, [])
		result.append({"mutation": mutation, "stage": stage, "owners": owners.slice(0, stage)})
	return result


# --- Building ----------------------------------------------------------------------

func _build_backdrop() -> void:
	var back := ColorRect.new()
	back.name = "Back"
	back.color = BACK
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	if frame == null:
		return
	var picture := TextureRect.new()
	picture.name = "LastFrame"
	picture.texture = frame
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = BACKDROP_SHADER
	picture.material = material
	add_child(picture)


func _build_top() -> void:
	var column := VBoxContainer.new()
	column.name = "Top"
	column.set_anchors_preset(Control.PRESET_TOP_WIDE)
	column.offset_top = 84.0
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)

	_title = Label.new()
	_title.name = "Title"
	_title.text = VICTORY_TITLE if won else DEFEAT_TITLE
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", TITLE_SIZE)
	_set_reality_font(_title, _reality)
	column.add_child(_title)

	_time = Label.new()
	_time.name = "Time"
	_time.text = format_time(run.time)
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time.add_theme_font_size_override("font_size", TEXT_SIZE)
	_time.add_theme_color_override("font_color", MUTED)
	column.add_child(_time)

	var gap := Control.new()
	gap.custom_minimum_size.y = 54.0
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(gap)

	_route = HBoxContainer.new()
	_route.name = "Route"
	_route.alignment = BoxContainer.ALIGNMENT_CENTER
	_route.add_theme_constant_override("separation", STOP_GAP)
	_route.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_route.resized.connect(_path.queue_redraw)
	column.add_child(_route)


## The route: the maps passed through in order, then a «?» for each reality not reached,
## then the Void if it was not reached either.
func _build_route() -> void:
	var catalog := NelvarLocations.catalog()
	var seen := {}
	var last := run.visits.size() - 1
	for i in run.visits.size():
		var reality := _visit_reality(i)
		if reality != null:
			seen[reality.id] = true
		var look := NelvarRouteShard.Look.PASSED
		if i == last:
			look = NelvarRouteShard.Look.WON if won else NelvarRouteShard.Look.ENDED
		_add_stop(look, reality, String(run.visits[i].id), i, _link_color(true))
	var unknown := {}
	for map in catalog.random_starts():
		if map.reality != null and not seen.has(map.reality.id):
			unknown[map.reality.id] = true
	for i in unknown.size():
		_add_stop(NelvarRouteShard.Look.UNKNOWN, null, "?", -1, _link_color(false))
	if not seen.has(VOID_REALITY.id):
		_add_stop(NelvarRouteShard.Look.AHEAD, VOID_REALITY, VOID_REALITY.title, -1, _link_color(false))


func _link_color(passed: bool) -> Color:
	return Color(0.48, 0.5, 0.56) if passed else Color(0.2, 0.21, 0.25)


## A stop of the route, with the path to it from the last one (none before the first) in
## `path_color`.
func _add_stop(look: NelvarRouteShard.Look, reality: NelvarMenuElement, fallback: String,
		visit_index: int, path_color: Color) -> void:
	var stop := VBoxContainer.new()
	stop.custom_minimum_size.x = STOP_WIDTH
	stop.add_theme_constant_override("separation", 6)
	stop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stop.modulate.a = 0.0
	_route.add_child(stop)

	var shard := NelvarRouteShard.new()
	shard.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var color := reality.accent if reality != null else Color.WHITE
	shard.setup(look, color)
	stop.add_child(shard)
	if not shards.is_empty():
		_path.add(shards[-1], shard, path_color)
	shards.append(shard)
	if look == NelvarRouteShard.Look.ENDED:
		ended_shard = shard

	var name_label := Label.new()
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# The realities' fonts and the plain one differ in height: the row keeps one line.
	name_label.custom_minimum_size.y = NAME_HEIGHT
	name_label.add_theme_font_size_override("font_size", TEXT_SIZE)
	if look == NelvarRouteShard.Look.UNKNOWN:
		name_label.text = "?"
		name_label.add_theme_color_override("font_color", DIM)
	elif look == NelvarRouteShard.Look.AHEAD:
		name_label.text = fallback
		name_label.add_theme_color_override("font_color", reality.accent.darkened(0.55))
	else:
		name_label.text = reality.title if reality != null else fallback
		_set_reality_font(name_label, reality)
	stop.add_child(name_label)

	if visit_index < 0:
		return
	var time := Label.new()
	time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	time.text = format_time(float(run.visits[visit_index].get("time", 0.0)))
	time.add_theme_font_size_override("font_size", SMALL_SIZE)
	time.add_theme_color_override("font_color", MUTED)
	stop.add_child(time)

	var gained := gained_on(visit_index)
	if gained.is_empty():
		return
	var grid := GridContainer.new()
	grid.columns = mini(TILE_COLUMNS, gained.size())
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", TILE_GAP)
	grid.add_theme_constant_override("v_separation", TILE_GAP)
	stop.add_child(grid)
	for entry in gained:
		var slot := _tile(entry)
		slot.modulate.a = 0.0
		grid.add_child(slot)
		tiles.append(slot)


## A flat button around a tile: pointing at it shows the card.
func _tile(entry: Dictionary) -> Button:
	var side := NelvarMutationIcon.SIDE
	var slot := Button.new()
	slot.focus_mode = Control.FOCUS_NONE
	slot.custom_minimum_size = Vector2.ONE * (side + SLOT_PADDING * 2.0)
	for state in ["normal", "disabled", "focus"]:
		slot.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var lit := StyleBoxFlat.new()
	lit.bg_color = Color(1.0, 1.0, 1.0, 0.1)
	for state in ["hover", "pressed", "hover_pressed"]:
		slot.add_theme_stylebox_override(state, lit)
	slot.set_meta(&"entry", entry)
	var icon := NelvarMutationIcon.new()
	icon.hint = false
	icon.setup(entry["mutation"], entry["stage"], entry["owners"])
	icon.position = Vector2.ONE * SLOT_PADDING
	slot.add_child(icon)
	slot.mouse_entered.connect(_show_card.bind(slot))
	slot.mouse_exited.connect(func() -> void:
		if _shown == slot:
			_show_card(null))
	return slot


func _build_bottom() -> void:
	_bottom = HBoxContainer.new()
	_bottom.name = "Bottom"
	_bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bottom.offset_left = 48.0
	_bottom.offset_right = -48.0
	_bottom.offset_top = -102.0
	_bottom.offset_bottom = -42.0
	_bottom.add_theme_constant_override("separation", 18)
	_bottom.modulate.a = 0.0
	add_child(_bottom)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_END
	info.add_theme_constant_override("separation", 0)
	_bottom.add_child(info)
	var line := Label.new()
	line.name = "Stats"
	var kills := run.player.kills
	line.text = "%s · уровень %d · %d %s" % [NelvarWanderers.display_name(run.wanderer),
		run.player.level, kills, plural(kills, "убийство", "убийства", "убийств")]
	line.add_theme_font_size_override("font_size", SMALL_SIZE)
	line.add_theme_color_override("font_color", MUTED)
	info.add_child(line)
	seed_button = Button.new()
	seed_button.name = "Seed"
	seed_button.text = _seed_text()
	seed_button.focus_mode = Control.FOCUS_NONE
	seed_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	seed_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	seed_button.add_theme_font_size_override("font_size", SMALL_SIZE)
	var flat := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		seed_button.add_theme_stylebox_override(state, flat)
	seed_button.add_theme_color_override("font_color", DIM)
	for state in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		seed_button.add_theme_color_override(state, Color.WHITE)
	seed_button.pressed.connect(_copy_seed)
	info.add_child(seed_button)

	menu_button = _button("В меню")
	menu_button.name = "Menu"
	menu_button.pressed.connect(_to_menu)
	again_button = _button("Ещё раз")
	again_button.name = "Again"
	again_button.pressed.connect(_again)
	menu_button.focus_neighbor_right = menu_button.get_path_to(again_button)
	again_button.focus_neighbor_left = again_button.get_path_to(menu_button)


func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.size_flags_vertical = Control.SIZE_SHRINK_END
	button.add_theme_font_size_override("font_size", TEXT_SIZE)
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom.add_child(button)
	button.mouse_entered.connect(func() -> void:
		if button.focus_mode != Control.FOCUS_NONE:
			button.grab_focus())
	button.focus_entered.connect(_set_highlight.bind(button, true))
	button.focus_exited.connect(_set_highlight.bind(button, false))
	return button


func _seed_text() -> String:
	return "сид %d" % run.seed


func _build_card() -> void:
	_card = PanelContainer.new()
	_card.name = "Card"
	_card.top_level = true
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	add_child(_card)


# --- Look --------------------------------------------------------------------------

## The reality's own pixel font (its colours baked in); the Void has none: the plain pixel
## font in its colour.
func _set_reality_font(label: Label, reality: NelvarMenuElement) -> void:
	if reality != null and reality.font != null:
		label.add_theme_font_override("font", reality.font)
		if reality.text_material != null:
			label.material = reality.text_material
		label.add_theme_color_override("font_color", Color.WHITE)
	else:
		label.add_theme_font_override("font", PIXEL_FONT)
		label.add_theme_color_override("font_color", reality.accent if reality != null else Color.WHITE)


## As in the pause menu: the theme's button plate, lit in the accent when focused, and the
## ending reality's font.
func _style_buttons() -> void:
	_idle_style = again_button.get_theme_stylebox("normal")
	var hover: StyleBox = again_button.get_theme_stylebox("hover").duplicate()
	if hover is StyleBoxTexture:
		(hover as StyleBoxTexture).modulate_color = _accent
	_highlight_style = hover
	var pressed: StyleBox = again_button.get_theme_stylebox("pressed").duplicate()
	if pressed is StyleBoxTexture:
		(pressed as StyleBoxTexture).modulate_color = _accent.darkened(0.2)
	_pressed_style = pressed
	var font: Font = _reality.font if _reality != null else null
	for button in [menu_button, again_button]:
		if font != null:
			button.add_theme_font_override("font", font)
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("pressed", _pressed_style)
		button.add_theme_stylebox_override("hover_pressed", _pressed_style)
		_set_highlight(button, false)


func _set_highlight(button: Button, highlighted: bool) -> void:
	var look := _highlight_style if highlighted else _idle_style
	button.add_theme_stylebox_override("normal", look)
	button.add_theme_stylebox_override("hover", look)
	var text := Color.WHITE if highlighted else IDLE_TEXT
	for state in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color",
			"font_hover_pressed_color"]:
		button.add_theme_color_override(state, text)


# --- Coming up ---------------------------------------------------------------------

func _reveal() -> void:
	_title.modulate.a = 0.0
	_time.modulate.a = 0.0
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_interval(START_DELAY)
	_tween.tween_property(_title, "modulate:a", 1.0, FADE_TIME)
	_tween.tween_property(_time, "modulate:a", 1.0, FADE_TIME)
	for i in _route.get_child_count():
		if i > 0:
			_tween.tween_method(_path.set_progress.bind(i - 1), 0.0, 1.0, LINK_TIME)
		var stop := _route.get_child(i) as Control
		var shard := stop.get_child(0) as NelvarRouteShard
		shard.drop = 3.0
		_tween.tween_property(stop, "modulate:a", 1.0, FADE_TIME)
		_tween.parallel().tween_property(shard, "drop", 0.0, FADE_TIME)
		for slot in _stop_tiles(stop):
			_tween.tween_property(slot, "modulate:a", 1.0, TILE_STEP)
	if ended_shard != null:
		_tween.tween_callback(_effect_sound.play)
		_tween.tween_property(ended_shard, "crack", 1.0, CRACK_TIME)
	elif won:
		_tween.tween_callback(func() -> void:
			_effect_sound.stream = WON_SOUND
			_effect_sound.play())
	_tween.tween_property(_bottom, "modulate:a", 1.0, FADE_TIME)
	_tween.tween_callback(_on_revealed)


func _stop_tiles(stop: Control) -> Array[Button]:
	var result: Array[Button] = []
	for slot in tiles:
		if stop.is_ancestor_of(slot):
			result.append(slot)
	return result


## Everything is up: the buttons take keys and the mouse, «Ещё раз» in focus.
func _on_revealed() -> void:
	_revealed = true
	for button in [menu_button, again_button]:
		button.focus_mode = Control.FOCUS_ALL
		button.mouse_filter = Control.MOUSE_FILTER_STOP
	again_button.grab_focus()


## Shows the rest at once (any key or click while it comes up).
func skip_reveal() -> void:
	if _revealed or _tween == null:
		return
	_tween.custom_step(3600.0)


func is_revealed() -> bool:
	return _revealed


func _input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventKey and event.pressed and not event.is_echo()) \
		or (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventJoypadButton and event.pressed)
	if not pressed:
		return
	if not _revealed:
		get_viewport().set_input_as_handled()
		skip_reveal()
	elif event.is_action_pressed("ui_cancel") and not _flow().busy:
		get_viewport().set_input_as_handled()
		_to_menu()


# --- The card ----------------------------------------------------------------------

func _show_card(slot: Button) -> void:
	_shown = slot
	for child in _card.get_children():
		_card.remove_child(child)
		child.queue_free()
	if slot == null:
		_card.hide()
		return
	var entry: Dictionary = slot.get_meta(&"entry")
	var owners: Array = entry["owners"]
	var color := NelvarMutation.version_color(owners[-1]) if not owners.is_empty() else Color.WHITE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.075, 0.09, 0.12)
	style.border_color = color
	style.set_border_width_all(3)
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0
	style.content_margin_top = 15.0
	style.content_margin_bottom = 15.0
	_card.add_theme_stylebox_override("panel", style)
	_card.add_child(MutationText.describe(entry["mutation"], entry["stage"], color))
	_card.show()
	_place_card()
	# Wrapped lines know their height only after a layout pass.
	_place_card.call_deferred()


## Under the tile, centred on it and kept on screen; above it when there is no room below.
func _place_card() -> void:
	if _shown == null or not _card.visible:
		return
	_card.reset_size()
	var tile := _shown.get_global_rect()
	var card_size := _card.size
	var screen := get_viewport_rect().size
	var x := clampf(tile.get_center().x - card_size.x / 2.0, CARD_OFFSET,
		maxf(screen.x - card_size.x - CARD_OFFSET, CARD_OFFSET))
	var y := tile.end.y + CARD_OFFSET
	if y + card_size.y > screen.y - CARD_OFFSET:
		y = maxf(tile.position.y - CARD_OFFSET - card_size.y, CARD_OFFSET)
	_card.position = Vector2(x, y).snappedf(ART_PIXEL)


# --- Buttons -----------------------------------------------------------------------

func _again() -> void:
	if not _flow().start_run(null, run.wanderer):
		return
	_lock_buttons()
	_flow().change_failed.connect(_unlock_buttons, CONNECT_ONE_SHOT)


func _to_menu() -> void:
	if not _flow().to_menu():
		return
	_lock_buttons()


func _lock_buttons() -> void:
	for button in [menu_button, again_button]:
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _unlock_buttons() -> void:
	for button in [menu_button, again_button]:
		button.mouse_filter = Control.MOUSE_FILTER_STOP
	again_button.grab_focus()


func _copy_seed() -> void:
	DisplayServer.clipboard_set(str(run.seed))
	seed_button.text = "скопировано"
	get_tree().create_timer(COPIED_TIME, true, false, true).timeout.connect(func() -> void:
		if is_instance_valid(seed_button):
			seed_button.text = _seed_text())


## The GameFlow autoload, untyped: the tests name this class before the autoloads exist.
func _flow() -> Node:
	return get_node("/root/GameFlow")


func _make_player(stream: AudioStream, volume: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = &"SFX"
	player.volume_db = volume
	player.max_polyphony = 4
	add_child(player)
	return player
