class_name NelvarObjectives
extends Control
## What is left to do to leave the map (GDD §7.1), a short list in the top right corner
## (clear of the boss bar at the top centre; the frames-per-second counter, when it is on, moves
## under it: DisplayOverlay.place_counter()), no header: a line per objective of the map (NelvarLocation.objectives(): the meter to
## the full, the mini-boss's death). A done line gets its tick, is struck through and dims,
## after a short flash and a chime. Boxed like every HUD widget (NelvarHudStyle: dark edge,
## white frame) on a see-through glass, so it stays up through the titles and the rupture;
## on the glass the text needs only a one-pixel shadow, not the full dark edge.
##
## Under a thin rule, quieter, what may be done besides (NelvarLocation.extras(): the nests,
## the Version Marks): a small picture in place of the box, the name, and how many of how
## many at the right edge. One more flashes its line; all of them make it a done line.
##
## Sizes are whole art pixels (the UI is drawn at 3x), like the meter's.

const ART_PIXEL := NelvarUiStyle.ART_PIXEL
## 2x the 11 px bitmap font.
const FONT_SIZE := NelvarHudStyle.SMALL
const LINE_HEIGHT := 30.0
## From the box's outside to the text: the frame and room inside it.
const PADDING := Vector2(18.0, 12.0)
## The box's side, and the gap between it and the text.
const BOX := 12.0
const BOX_GAP := 12.0
## The room the rule between the objectives and the extras takes, and the least gap between
## an extra's name and its count.
const RULE_ROOM := 12.0
const COUNT_GAP := 18.0
## The list's distance from the screen's right and top edges (one margin, as the health bar
## and the adaptation keep from their corners), and the frames-per-second counter's under it.
const RIGHT := 24.0
const TOP := RIGHT
const COUNTER_GAP := 6.0
const BACK := Color(0.04, 0.05, 0.07, 0.62)
const TEXT := Color(0.93, 0.92, 0.88)
const DIM := Color(0.62, 0.62, 0.6, 0.8)
const EDGE := Color(0.02, 0.02, 0.04, 0.8)
const TICK := Color(0.62, 0.95, 0.55)
const RULE := Color(0.93, 0.92, 0.88, 0.28)
## An extra's name, and its count while it is nought.
const QUIET := Color(0.76, 0.76, 0.73)
## The extras' pictures, a letter a cell of one art pixel: a mound with its hole, a light
## in its facets.
const ICONS := {
	&"nests": [".###.", "##.##", "#...#", "#####"],
	&"marks": ["..#..", ".#.#.", "#.#.#", ".#.#.", "..#.."],
}
const ICON_COLORS := {
	&"nests": Color(0.87, 0.67, 0.4),
	&"marks": Color(0.7, 0.74, 1.0),
}
## Seconds a line flashes when done, or when it is called to (flash()).
const FLASH_TIME := 1.2
const DONE_SOUND := preload("res://assets/audio/sfx/objective_done.wav")

var map: NelvarLocation
## The lines as drawn: [{id, text, done}], then the extras: [{id, text, done, count, total}].
var lines: Array[Dictionary] = []
## Line id -> its flash, 1 -> 0.
var _flash := {}
var _sound: AudioStreamPlayer


func bind(on_map: NelvarLocation) -> void:
	map = on_map


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Anchored to the top right corner.
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 0.0
	_sound = AudioStreamPlayer.new()
	_sound.stream = DONE_SOUND
	_sound.bus = &"SFX"
	_sound.volume_db = -6.0
	add_child(_sound)
	map.objectives_changed.connect(refresh)
	if map.rejection != null:
		map.rejection.changed.connect(refresh.unbind(1))
		map.rejection.rupture_started.connect(refresh)
		map.rejection.capped.connect(flash.bind(&"mini_boss"))
	lines = _read()
	_measure()


func _exit_tree() -> void:
	DisplayOverlay.place_counter()


## The map's objectives, then its extras: done when all of them are.
func _read() -> Array[Dictionary]:
	var list := map.objectives()
	for extra in map.extras():
		extra.done = extra.count >= extra.total
		list.append(extra)
	return list


## The map's lines read again; a line just done flashes and chimes, an extra's count gone up
## flashes.
func refresh() -> void:
	if not is_instance_valid(map):
		return
	var fresh := _read()
	var changed := fresh.size() != lines.size()
	for line in fresh:
		var old := _line(line.id)
		if old != line:
			changed = true
		if not old.is_empty() and line.get("count", 0) > old.get("count", 0):
			_flash[line.id] = 1.0
		if not old.is_empty() and line.done and not old.done:
			_flash[line.id] = 1.0
			_sound.play()
	if not changed:
		return
	lines = fresh
	_measure()


## The line `id` flashes (the meter stopped at the mini-boss's cap).
func flash(id: StringName) -> void:
	if not _line(id).is_empty():
		_flash[id] = 1.0
		set_process(true)


func is_done(id: StringName) -> bool:
	return _line(id).get("done", false)


func _line(id: StringName) -> Dictionary:
	for line in lines:
		if line.id == id:
			return line
	return {}


func _process(delta: float) -> void:
	for id: StringName in _flash.keys():
		_flash[id] -= delta / FLASH_TIME
		if _flash[id] <= 0.0:
			_flash.erase(id)
	queue_redraw()
	if _flash.is_empty():
		set_process(false)


func _measure() -> void:
	var font := get_theme_font("font", "Label")
	var width := 0.0
	for line in lines:
		var wide := BOX + BOX_GAP + _width(font, line.text)
		if line.has("count"):
			wide += COUNT_GAP + _width(font, _count(line))
		width = maxf(width, wide)
	var rule := RULE_ROOM if _first_extra() > 0 else 0.0
	var full := Vector2(snappedf(width + PADDING.x * 2.0, ART_PIXEL),
		snappedf(LINE_HEIGHT * lines.size() + rule + PADDING.y * 2.0, ART_PIXEL))
	offset_right = -RIGHT
	offset_left = offset_right - full.x
	offset_top = TOP
	offset_bottom = offset_top + full.y
	DisplayOverlay.place_counter(offset_bottom + COUNTER_GAP, RIGHT)
	set_process(true)
	queue_redraw()


## Where the extras begin in `lines`; -1: none.
func _first_extra() -> int:
	return lines.find_custom(func(line: Dictionary) -> bool: return line.has("count"))


func _count(line: Dictionary) -> String:
	return "%d/%d" % [line.count, line.total]


func _width(font: Font, text: String) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x


func _draw() -> void:
	NelvarHudStyle.draw_box(self, Rect2(Vector2.ZERO, size), NelvarHudStyle.FRAME, BACK)
	var font := get_theme_font("font", "Label")
	var ascent := font.get_ascent(FONT_SIZE)
	var y := PADDING.y - LINE_HEIGHT
	var first_extra := _first_extra()
	for i in lines.size():
		var line := lines[i]
		var extra := line.has("count")
		y += LINE_HEIGHT
		if i == first_extra and i > 0:
			draw_rect(Rect2(PADDING.x, snappedf(y + RULE_ROOM * 0.5 - 3.0, ART_PIXEL), size.x - PADDING.x * 2.0, ART_PIXEL), RULE)
			y += RULE_ROOM
		var glow: float = _flash.get(line.id, 0.0)
		var color := DIM if line.done else (QUIET if extra else TEXT)
		if glow > 0.0:
			color = color.lerp(Color.WHITE, glow)
			draw_rect(Rect2(ART_PIXEL * 2.0, y - 3.0, size.x - ART_PIXEL * 4.0, LINE_HEIGHT),
				Color(1.0, 1.0, 0.9, 0.18 * glow))
		var box := Rect2(Vector2(PADDING.x, y + (LINE_HEIGHT - BOX) * 0.5 - 3.0).snapped(Vector2.ONE * ART_PIXEL),
			Vector2(BOX, BOX))
		if extra and not line.done:
			_icon(line.id, box.get_center(), glow)
		else:
			draw_rect(box.grow(ART_PIXEL), EDGE)
			draw_rect(box, color, false, ART_PIXEL)
		if line.done:
			# The tick: two strokes of whole art pixels.
			for cell: Vector2 in [Vector2(0, 2), Vector2(1, 3), Vector2(2, 2), Vector2(3, 1), Vector2(4, 0)]:
				draw_rect(Rect2(box.position + (cell - Vector2(0, 1)) * ART_PIXEL, Vector2.ONE * ART_PIXEL), TICK)
		var at := Vector2(PADDING.x + BOX + BOX_GAP, y + ascent)
		_text(font, at, line.text, color)
		if extra:
			var count := _count(line)
			_text(font, Vector2(size.x - PADDING.x - _width(font, count), at.y), count,
				TEXT.lerp(Color.WHITE, glow) if line.count > 0 and not line.done else color)
		if line.done:
			var strike := snappedf(y + LINE_HEIGHT * 0.5 - 3.0, ART_PIXEL)
			draw_rect(Rect2(at.x - ART_PIXEL, strike, _width(font, line.text) + ART_PIXEL * 2.0, ART_PIXEL), color)


## An extra's picture (ICONS) round `middle`, on a dark plate one art pixel wider, as the boxes' edge.
func _icon(id: StringName, middle: Vector2, glow: float) -> void:
	var rows: Array = ICONS[id]
	var corner := (middle - Vector2(rows[0].length(), rows.size()) * ART_PIXEL * 0.5).snapped(Vector2.ONE * ART_PIXEL)
	draw_rect(Rect2(corner, Vector2(rows[0].length(), rows.size()) * ART_PIXEL).grow(ART_PIXEL), EDGE)
	var color: Color = ICON_COLORS[id].lerp(Color.WHITE, glow)
	for row in rows.size():
		for column in rows[row].length():
			if rows[row][column] == "#":
				draw_rect(Rect2(corner + Vector2(column, row) * ART_PIXEL, Vector2.ONE * ART_PIXEL), color)


## A line on the glass with a one-pixel shadow under it, as the HP bar's digits.
func _text(font: Font, at: Vector2, text: String, color: Color) -> void:
	draw_string(font, at + Vector2(0.0, ART_PIXEL), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, EDGE)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)
