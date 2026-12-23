class_name NelvarMutationStrip
extends GridContainer
## Received mutations down the left edge of the screen: a column two tiles wide, in the order
## they came, from under the info panel (F12) down to the HUD's bottom row. When more came
## than fit, the last cell says «+N» (the rest are in the pause menu's inventory).
## Hovering a tile shows its short summary at once, right of it; the full
## description is in the pause menu's inventory.
##
## The hint is drawn here, inside the HUD, rather than as Godot's tooltip: a
## tooltip waits before it appears and lives in its own popup window, where
## the pixel font is filtered smoothly and looks blurry.

const GAP := 9
const COLUMNS := 2
## The column stops this far over the screen's bottom edge: over the bottom left column
## (the level line over the souls over the HP bar, location_ui.tscn).
const BOTTOM_RESERVE := 162.0
const MORE_HINT := "Ещё %d — в инвентаре (Esc → Инвентарь)"
## Space between a tile and its hint, and the hint's distance from screen edges.
const HINT_OFFSET := 9.0
## A tile that just got its mutation (or a new stage) pops and glows this long.
const HIGHLIGHT_TIME := 0.9

var _director: NelvarMutationDirector
var _hint: PanelContainer
var _hovered: Control


func bind(director: NelvarMutationDirector) -> void:
	_director = director
	columns = COLUMNS
	add_theme_constant_override("h_separation", GAP)
	add_theme_constant_override("v_separation", GAP)
	_hint = PanelContainer.new()
	# Out of the row's layout, but still inheriting its theme.
	_hint.top_level = true
	_hint.visible = false
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_stylebox_override("panel", get_theme_stylebox("panel", "TooltipPanel"))
	add_child(_hint)
	director.mutation_applied.connect(func(mutation: NelvarMutation, _s, _o, _i) -> void:
		_rebuild()
		_highlight(mutation.id))
	director.mutation_removed.connect(func(_mutation: NelvarMutation) -> void: _rebuild())
	director.mutation_shed.connect(func(_mutation: NelvarMutation, _stage: int) -> void: _rebuild())
	_rebuild()


func hint_visible() -> bool:
	return _hint != null and _hint.visible


## The tiles again, for a new screen height or a new top (NelvarMutationHud).
func relayout() -> void:
	if _director != null:
		_rebuild()


## How many cells fit from the column's top down to BOTTOM_RESERVE over the screen's bottom.
func capacity() -> int:
	if not is_inside_tree():
		# Out of the screen (a scene changing): nothing to fit to, all are kept.
		return maxi(_director.owned().size() if _director != null else 0, 1)
	var room := get_viewport_rect().size.y - BOTTOM_RESERVE - offset_top
	var rows := maxi(floori((room + GAP) / (NelvarMutationIcon.SIDE + GAP)), 1)
	return rows * COLUMNS


func _rebuild() -> void:
	_hide_hint(_hovered)
	for child in get_children():
		if child == _hint:
			continue
		remove_child(child)
		child.queue_free()
	var owned := _director.owned()
	var shown := owned.size()
	if shown > capacity():
		shown = capacity() - 1
	for entry in owned.slice(0, shown):
		var icon := NelvarMutationIcon.new()
		icon.setup(entry["mutation"], entry["stage"], entry["owners"])
		icon.mouse_entered.connect(_show_hint.bind(icon))
		icon.mouse_exited.connect(_hide_hint.bind(icon))
		add_child(icon)
	if shown < owned.size():
		add_child(_more_cell(owned.size() - shown))
	# The hint stays drawn above the tiles.
	move_child(_hint, -1)


## The last cell when not all fit: «+N», boxed like a tile; pointed at, it says where the
## rest are.
func _more_cell(count: int) -> Control:
	var cell := Control.new()
	cell.name = "More"
	cell.custom_minimum_size = Vector2.ONE * NelvarMutationIcon.SIDE
	cell.draw.connect(func() -> void:
		var font := cell.get_theme_font("font", "Label")
		var rect := Rect2(Vector2.ZERO, cell.size)
		NelvarHudStyle.draw_box(cell, rect)
		var baseline := rect.get_center().y \
			+ (font.get_ascent(NelvarHudStyle.SMALL) - font.get_descent(NelvarHudStyle.SMALL)) / 2.0
		NelvarHudStyle.draw_text(cell, font, Vector2(0.0, baseline), "+%d" % count, NelvarHudStyle.SMALL,
			Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x))
	cell.mouse_entered.connect(func() -> void:
		var label := Label.new()
		label.text = MORE_HINT % count
		_place_hint(cell, label))
	cell.mouse_exited.connect(_hide_hint.bind(cell))
	return cell


func _highlight(id: StringName) -> void:
	for child in get_children():
		var icon := child as NelvarMutationIcon
		if icon == null or icon.mutation == null or icon.mutation.id != id:
			continue
		# Its place in the row is set on the next sort, so the pivot follows it.
		icon.pivot_offset = icon.custom_minimum_size / 2.0
		icon.scale = Vector2.ONE * 1.6
		icon.modulate = Color(2.2, 2.2, 2.2)
		var tween := icon.create_tween().set_parallel()
		tween.tween_property(icon, "scale", Vector2.ONE, HIGHLIGHT_TIME * 0.5) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(icon, "modulate", Color.WHITE, HIGHLIGHT_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _show_hint(icon: NelvarMutationIcon) -> void:
	_place_hint(icon, icon.build_hint())


## `content` in the hint, right of `tile`, level with its top, kept inside the screen.
func _place_hint(tile: Control, content: Control) -> void:
	for child in _hint.get_children():
		_hint.remove_child(child)
		child.queue_free()
	if content == null:
		return
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_child(content)
	_hint.reset_size()
	_hovered = tile
	var rect := tile.get_global_rect()
	var hint_size := _hint.get_combined_minimum_size()
	var screen := get_viewport_rect().size
	var y := clampf(rect.position.y, HINT_OFFSET, maxf(screen.y - hint_size.y - HINT_OFFSET, HINT_OFFSET))
	_hint.position = Vector2(rect.end.x + HINT_OFFSET, y).round()
	_hint.show()


func _hide_hint(icon: Control) -> void:
	if _hint == null or icon != _hovered:
		return
	_hovered = null
	_hint.hide()
