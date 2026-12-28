class_name NelvarWandererPanel
extends NelvarMorphPanel
## The Wanderer choice: «Играть» on the main menu grows into it (NelvarPanelMorph), as
## «Настройки» grows into the settings. Each Wanderer is a version of one reality (GDD §2),
## so choosing one turns the menu into its reality (`wanderer_shown`, the main menu sends
## the wave).
##
## Left, one slot per reality in the menu's order — a reality with no Wanderer yet is an
## empty dim frame. The chosen slot is lit, and the one under the cursor too (pointing does
## not choose: the way to «Начать» crosses other slots). In the middle the chosen Wanderer itself, turning to the cursor. Right,
## its card: the name in its own colour over the style of play in a line or two,
## health, armour and speed in numbers (read from the Wanderer's scene, never written
## twice), its passive (if it has one) set apart from its four abilities — pointed at or
## focused, an ability's description shows in the hint frame.
## «Начать» starts the run (`start_requested`); the panel opens with it in focus, so
## Enter, Enter starts a run as the Wanderer chosen last.

signal wanderer_shown(id: StringName, reality: NelvarMenuElement, origin: Vector2)
signal start_requested(id: StringName)

## The realities of the menu, one slot each, in the order of the menu's buttons
## (main_menu.tscn: «Играть», «Настройки», «Об игре», «Выход»).
const REALITIES: Array[NelvarMenuElement] = [
	preload("res://core/realities/air.tres"),
	preload("res://core/realities/ice.tres"),
	preload("res://core/realities/earth.tres"),
	preload("res://core/realities/fire.tres"),
]
const STAT_NAMES: Array[String] = ["Здоровье", "Броня", "Скорость"]
## The style of play always has room for this many lines, its text up by the name: the
## card does not jump from one Wanderer to another.
const STYLE_LINES := 4
const STAT_FONT_SIZE := NelvarUiStyle.SMALL
const STAT_NAME_WIDTH := 150.0
const STAT_NAME_COLOR := NelvarUiStyle.DIM
## Between the passive and the abilities.
const PASSIVE_GAP := 9.0
const SLOT_FONT_SIZE := NelvarUiStyle.BIG
## Slot text inset and its slide when chosen, as on the menu's buttons.
const EMPTY_SLOT_ALPHA := 0.35
## Every Wanderer stands this many times larger than in the game, the same for all (whole
## numbers keep the pixels square), its feet this far down the stage.
const PREVIEW_SCALE := 3.0
const FEET := 0.9
## The shadow under the Wanderer, in its own texels.
const SHADOW_RADIUS := Vector2(11.0, 3.0)
const SHADOW_COLOR := Color(0.0, 0.0, 0.0, 0.35)

## The Wanderer chosen; empty before the first choose().
var chosen := StringName()

## Wanderer id -> its slot.
var _slots: Dictionary = {}
## Slot -> the label drawing its name (a label of its own, so the text can slide one art
## pixel without moving the frame).
var _slot_labels: Dictionary = {}
## Per reality: the slot's frame when chosen, as the menu's highlighted buttons.
var _chosen_styles: Dictionary = {}
var _idle_style: StyleBox
## The slot under the cursor: lit like the chosen one.
var _hovered_slot: Button
## Wanderer id -> its body standing on the stage (made the first time it is chosen).
var _previews: Dictionary = {}
## Wanderers whose bodies are still to be made ahead (_make_ahead()), the first one's files
## loading now: its scene, then its body's sheets.
var _coming: Array[StringName] = []
var _coming_files: Array[String] = []
## The files of the first one loaded already, held until its body is made.
var _coming_loaded: Array[Resource] = []
## Wanderer id -> Vector3(health, armour, speed) from its scene.
var _stats: Dictionary = {}
var _stat_values: Array[Label] = []
## The passive first, then the four abilities.
var _ability_slots: Array[NelvarAbilitySlot] = []
var _passive_rule: ColorRect
var _hovered_ability: NelvarAbilitySlot
var _focused_ability: NelvarAbilitySlot

@onready var slots: VBoxContainer = %Slots
@onready var divider: ColorRect = %Divider
@onready var stage: Control = %Stage
@onready var pivot: Node2D = %Pivot
@onready var card: VBoxContainer = %Card
@onready var name_label: Label = %Name
@onready var style_label: Label = %Style
@onready var stats: VBoxContainer = %Stats
@onready var abilities: HBoxContainer = %Abilities
@onready var footer: HBoxContainer = %Footer
@onready var start_button: Button = %Start


func _ready() -> void:
	super()
	_idle_style = start_button.get_theme_stylebox("normal")
	var group := ButtonGroup.new()
	for reality in REALITIES:
		_chosen_styles[reality] = NelvarUiStyle.lit_plate(start_button, reality.accent)
		var slot := _make_slot(reality, group)
		slots.add_child(slot)
		# In the tree now: its label's font is resolved and can be measured.
		_fit_slot(slot)
	for i in STAT_NAMES.size():
		stats.add_child(_make_stat_row(STAT_NAMES[i]))
	for i in 5:
		if i == 1:
			_passive_rule = _make_passive_rule()
			abilities.add_child(_passive_rule)
		var slot := NelvarAbilitySlot.new()
		slot.mouse_entered.connect(_set_hovered_ability.bind(slot))
		slot.mouse_exited.connect(_set_hovered_ability.bind(null))
		slot.focus_entered.connect(_set_focused_ability.bind(slot))
		slot.focus_exited.connect(_set_focused_ability.bind(null))
		abilities.add_child(slot)
		_ability_slots.append(slot)
	for button: Button in [back_button, start_button]:
		button.mouse_entered.connect(button.grab_focus)
		button.focus_entered.connect(_light_footer_button.bind(button, true))
		button.focus_exited.connect(_light_footer_button.bind(button, false))
	start_button.pressed.connect(func() -> void: start_requested.emit(chosen))
	var font := style_label.get_theme_font("font")
	var font_size := style_label.get_theme_font_size("font_size")
	var spacing := style_label.get_theme_constant("line_spacing")
	style_label.custom_minimum_size.y = font.get_height(font_size) * STYLE_LINES + spacing * (STYLE_LINES - 1)
	pivot.scale = Vector2.ONE * PREVIEW_SCALE
	stage.resized.connect(_place_pivot)
	_place_pivot()
	_add_shadow()


func _process(delta: float) -> void:
	_make_ahead()
	var body: NelvarWandererBody = _previews.get(chosen)
	if body == null or not is_visible_in_tree():
		return
	body.hover(delta)
	# Stands still, looking at the cursor.
	var aim := (get_global_mouse_position() - pivot.global_position).normalized()
	body.animate(Vector2.ZERO, aim if aim != Vector2.ZERO else Vector2.DOWN, false, false)


func first_focus() -> Control:
	return start_button


## Wanderer `id` is chosen: its slot lit, its card and body shown, and `wanderer_shown`
## sent so the menu turns into its reality. An unknown id is ignored.
func choose(id: StringName) -> void:
	var info := NelvarWanderers.info(id)
	if info == null:
		return
	chosen = id
	var reality := info.reality
	accent = reality.accent
	for other: StringName in _slots:
		(_slots[other] as Button).set_pressed_no_signal(other == id)
		_light_slot(_slots[other])
	_show_card(info)
	for preview: StringName in _previews:
		(_previews[preview] as Node2D).visible = preview == id
	_preview(id).visible = true
	for button: Button in [back_button, start_button]:
		NelvarUiStyle.prepare_button(button, NelvarUiStyle.pressed_plate(button, accent))
		_light_footer_button(button, button.has_focus())
	var slot: Button = _slots[id]
	wanderer_shown.emit(id, reality, slot.get_global_rect().get_center())


func reset_view() -> void:
	_hovered_ability = null
	_focused_ability = null
	_set_hovered_slot(null)
	_refresh_hint()
	set_reveal(0.0)


## The rule is drawn from its center, then the slots, the Wanderer with its card and the
## footer follow one after another.
func set_reveal(amount: float) -> void:
	super(amount)
	slots.modulate.a = NelvarUiStyle.phase(amount, 0.2, 0.65)
	divider.modulate.a = slots.modulate.a
	stage.modulate.a = NelvarUiStyle.phase(amount, 0.3, 0.8)
	card.modulate.a = stage.modulate.a
	footer.modulate.a = NelvarUiStyle.phase(amount, 0.45, 1.0)


# --- Slots -------------------------------------------------------------------

func _make_slot(reality: NelvarMenuElement, group: ButtonGroup) -> Button:
	var slot := Button.new()
	slot.toggle_mode = true
	slot.button_group = group
	slot.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	slot.add_theme_font_size_override("font_size", SLOT_FONT_SIZE)
	var id := NelvarWanderers.of_reality(reality.id)
	if not id.is_empty():
		slot.text = NelvarWanderers.display_name(id)
	var label := NelvarUiStyle.make_button_label(slot, reality.font, SLOT_FONT_SIZE)
	_slot_labels[slot] = label
	if id.is_empty():
		# No Wanderer of this reality yet: an empty frame, out of reach.
		slot.disabled = true
		slot.focus_mode = Control.FOCUS_NONE
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.self_modulate.a = EMPTY_SLOT_ALPHA
		slot.add_theme_stylebox_override("disabled", _idle_style)
		return slot
	slot.set_meta(&"reality", reality)
	_slots[id] = slot
	# Moving through the slots with the keyboard chooses each, as settings tabs open.
	slot.pressed.connect(choose.bind(id))
	slot.focus_entered.connect(func() -> void:
		if chosen != id:
			choose(id))
	slot.mouse_entered.connect(_set_hovered_slot.bind(slot))
	slot.mouse_exited.connect(_set_hovered_slot.bind(null))
	_light_slot(slot)
	return slot


## As tall as a line of the theme's font plus the frame's padding, empty slots too and
## whatever font the slot's name is in (as the menu's buttons): all the slots are the same height.
func _fit_slot(slot: Button) -> void:
	NelvarUiStyle.fit_button_height(slot, SLOT_FONT_SIZE)


func _set_hovered_slot(slot: Button) -> void:
	var before := _hovered_slot
	_hovered_slot = slot
	for changed: Button in [before, slot]:
		if changed != null:
			_light_slot(changed)


## Lit while its Wanderer is the chosen one or the cursor is on it.
func _light_slot(slot: Button) -> void:
	var lit := slot.button_pressed or slot == _hovered_slot
	var reality: NelvarMenuElement = slot.get_meta(&"reality")
	var look: StyleBox = _chosen_styles[reality] if lit else _idle_style
	for state in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		slot.add_theme_stylebox_override(state, look)
	NelvarUiStyle.light_label(_slot_labels[slot], lit)


## «Назад» and «Начать» light up in the chosen Wanderer's accent while in focus (the mouse
## takes focus), as the menu's buttons.
func _light_footer_button(button: Button, lit: bool) -> void:
	var info := NelvarWanderers.info(chosen)
	if info != null:
		NelvarUiStyle.light_button(button, lit, _idle_style, _chosen_styles[info.reality])


# --- Card --------------------------------------------------------------------

func _make_stat_row(title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = STAT_NAME_WIDTH
	label.add_theme_font_size_override("font_size", STAT_FONT_SIZE)
	label.add_theme_color_override("font_color", STAT_NAME_COLOR)
	row.add_child(label)
	var value := Label.new()
	value.add_theme_font_size_override("font_size", STAT_FONT_SIZE)
	value.add_theme_color_override("font_color", Color.WHITE)
	row.add_child(value)
	_stat_values.append(value)
	return row


## A thin upright line between the passive and the abilities, level with the squares.
func _make_passive_rule() -> ColorRect:
	var bar := ColorRect.new()
	bar.color = Color(NelvarUiStyle.DIM, 0.35)
	bar.custom_minimum_size = Vector2(3.0, NelvarAbilitySlot.SQUARE)
	bar.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return bar


func _show_card(info: NelvarWandererInfo) -> void:
	var reality := info.reality
	name_label.text = info.title
	# In its reality's font, as its slot; that font's colours are baked in, so the
	# Wanderer's own colour is for the theme's plain font only.
	if reality.font != null:
		name_label.add_theme_font_override("font", reality.font)
		name_label.add_theme_color_override("font_color", Color.WHITE)
	else:
		name_label.remove_theme_font_override("font")
		name_label.add_theme_color_override("font_color", info.color)
	name_label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	style_label.text = info.style
	var values := stats_of(info.id)
	_stat_values[0].text = "%d" % roundi(values.x)
	_stat_values[1].text = "%d%%" % roundi(values.y)
	_stat_values[2].text = "%d" % roundi(values.z)
	var shown: Array[NelvarAbilityInfo] = [info.passive]
	shown.append_array(info.abilities)
	for i in _ability_slots.size():
		var slot := _ability_slots[i]
		slot.ability = shown[i] if i < shown.size() else null
		slot.visible = slot.ability != null
		slot.accent = reality.accent
	_passive_rule.visible = info.passive != null
	_refresh_hint()


## Health, armour and speed, as the Wanderer's scene sets them.
func stats_of(id: StringName) -> Vector3:
	_preview(id)
	return _stats.get(id, Vector3.ZERO)


# --- The Wanderer on the stage -----------------------------------------------

## The Wanderer's body (node Body of its scene), standing on the stage hidden; made from
## its scene the first time, which also gives its stats. The rest of the scene — the
## player with its camera, attacks and sounds — is never in the tree.
func _preview(id: StringName) -> NelvarWandererBody:
	if _previews.has(id):
		return _previews[id]
	var scene := load(NelvarWanderers.scene_path(id)) as PackedScene
	var player := scene.instantiate() as NelvarPlayer
	_stats[id] = Vector3(player.max_health, player.armor, player.speed)
	var body := player.get_node(^"Body") as NelvarWandererBody
	var parts: Array[Node] = [body]
	# Air's body turns its wind trail off as it stands: the trail comes along.
	var trail: Variant = body.get(&"wind_trail")
	if trail is Node:
		parts.push_front(trail)
	for part in parts:
		player.remove_child(part)
		_drop_owner(part)
		part.visible = part == body
		pivot.add_child(part)
	player.free()
	# The stage draws its own shadow under every Wanderer.
	if body is NelvarSheetBody:
		body.hide_baked_shadow()
	body.visible = false
	_previews[id] = body
	return body


## From now on every Wanderer's body is made before it is chosen, `first` (the one the choice
## opens on) before the others, one after another (_make_ahead()).
func prepare(first: StringName) -> void:
	_coming.assign(NelvarWanderers.ALL)
	if first in _coming:
		_coming.erase(first)
		_coming.push_front(first)


## A step of it, every frame: a Wanderer's files load on the engine's threads, and only the
## making itself is on this one. Loaded in the press that first shows it, a Wanderer stopped
## the menu for 0.25-0.5 s on a weak PC. One chosen sooner than that is loaded on the spot
## (_preview()).
func _make_ahead() -> void:
	if _coming.is_empty():
		return
	var id := _coming[0]
	if not _previews.has(id):
		if _coming_files.is_empty():
			_load_ahead([NelvarWanderers.scene_path(id)])
			return
		for file in _coming_files:
			if ResourceLoader.load_threaded_get_status(file) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				return
		var sheets_next := _coming_loaded.is_empty()
		_take_loaded()
		if sheets_next:
			var sheets := _sheets_of(_coming_loaded[0] as PackedScene)
			if not sheets.is_empty():
				_load_ahead(sheets)
				return
		_preview(id)
	# Chosen meanwhile, it was made without these: what was asked for is still to be taken.
	_take_loaded()
	_coming_loaded.clear()
	_coming.pop_front()


func _load_ahead(files: Array[String]) -> void:
	_coming_files = files
	for file in files:
		ResourceLoader.load_threaded_request(file)


func _take_loaded() -> void:
	for file in _coming_files:
		_coming_loaded.append(ResourceLoader.load_threaded_get(file))
	_coming_files = []


## The sheets a Wanderer's body cuts its sprites from: the scene does not name them.
static func _sheets_of(scene: PackedScene) -> Array[String]:
	if scene == null:
		return []
	var player := scene.instantiate()
	var body := player.get_node(^"Body") as NelvarSheetBody
	var sheets: Array[String] = body.sheets() if body != null else ([] as Array[String])
	player.free()
	return sheets


static func _drop_owner(node: Node) -> void:
	node.owner = null
	for child in node.get_children():
		_drop_owner(child)


func _place_pivot() -> void:
	pivot.position = Vector2(stage.size.x / 2.0, stage.size.y * FEET).snappedf(ART_PIXEL)


## A pixel ellipse, one image pixel per texel of the Wanderer, its edges on the same
## grid as the body's sprites (centred, even sizes).
func _add_shadow() -> void:
	var size := Vector2i(SHADOW_RADIUS * 2.0)
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			var cell := (Vector2(x, y) + Vector2(0.5, 0.5) - SHADOW_RADIUS) / SHADOW_RADIUS
			if cell.length_squared() <= 1.0:
				image.set_pixel(x, y, SHADOW_COLOR)
	var shadow := Sprite2D.new()
	shadow.texture = ImageTexture.create_from_image(image)
	shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# The bodies are drawn at 3x in their scenes.
	shadow.scale = Vector2(3.0, 3.0)
	pivot.add_child(shadow)


# --- Hint --------------------------------------------------------------------

func _set_hovered_ability(slot: NelvarAbilitySlot) -> void:
	_hovered_ability = slot
	_refresh_hint()


func _set_focused_ability(slot: NelvarAbilitySlot) -> void:
	_focused_ability = slot
	_refresh_hint()


func _refresh_hint() -> void:
	hint_changed.emit(current_hint())


## The ability under the cursor, else the one in focus: its name and description; "" if none.
func current_hint() -> String:
	var slot := _hovered_ability if _hovered_ability != null else _focused_ability
	if slot == null or slot.ability == null or not slot.is_visible_in_tree():
		return ""
	var title := slot.ability.title
	if slot == _ability_slots[0]:
		title += " (пассивно)"
	return "%s. %s" % [title, slot.ability.description]
