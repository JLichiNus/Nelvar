class_name NelvarObjectives
extends Control
## What is left to do to leave the map (GDD §7.1), a short list left of the meter in the top
## right corner: "Чтобы уйти:" and a line per objective of the map (NelvarLocation.objectives():
## the meter to the full, the mini-boss's death). A done line gets its tick, is struck
## through and dims, after a short flash and a chime. Small and see-through: it stays up
## through the titles and the rupture.
##
## Sizes are whole art pixels (the UI is drawn at 3x), like the meter's. On a screen too
## narrow for it beside the boss bar it stands below the bar.

const ART_PIXEL := 3.0
## 2x the 11 px bitmap font.
const FONT_SIZE := 22
const HEADER := "Чтобы уйти:"
const LINE_HEIGHT := 30.0
const PADDING := Vector2(12.0, 9.0)
## The box's side, and the gap between it and the text.
const BOX := 12.0
const BOX_GAP := 9.0
## The list's right edge left of the meter, from the screen's right edge; its top as the meter's.
const RIGHT := 78.0
## The boss bar's half width and the bottom of its phase line (boss_hud.tscn, centred at the
## top): a list that would reach under it goes below it instead.
const BOSS_HALF_WIDTH := 260.0
const BOSS_BOTTOM := 150.0
const BACK := Color(0.03, 0.03, 0.05, 0.45)
const TEXT := Color(0.93, 0.92, 0.88)
const DIM := Color(0.62, 0.62, 0.6, 0.8)
const HEAD := Color(0.75, 0.74, 0.7, 0.85)
const EDGE := Color(0.02, 0.02, 0.04, 0.8)
const TICK := Color(0.62, 0.95, 0.55)
## Seconds a line flashes when done, or when it is called to (flash()).
const FLASH_TIME := 1.2
const DONE_SOUND := preload("res://assets/audio/sfx/objective_done.wav")

var map: NelvarLocation
## The lines as drawn: [{id, text, done}].
var lines: Array[Dictionary] = []
## Line id -> its flash, 1 -> 0.
var _flash := {}
var _sound: AudioStreamPlayer


func bind(on_map: NelvarLocation) -> void:
	map = on_map


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 1.0
	anchor_right = 1.0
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
	GameSettings.display_changed.connect(_place)
	get_viewport().size_changed.connect(_place)
	lines = map.objectives()
	_place()


## The map's objectives read again; a line just done flashes and chimes.
func refresh() -> void:
	if not is_instance_valid(map):
		return
	var fresh := map.objectives()
	var changed := fresh.size() != lines.size()
	for line in fresh:
		var old := _line(line.id)
		if old.is_empty() or old.text != line.text or old.done != line.done:
			changed = true
		if not old.is_empty() and line.done and not old.done:
			_flash[line.id] = 1.0
			_sound.play()
	if not changed:
		return
	lines = fresh
	_place()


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


func _place() -> void:
	var font := get_theme_font("font", "Label")
	var width := font.get_string_size(HEADER, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	for line in lines:
		width = maxf(width, BOX + BOX_GAP + font.get_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x)
	var full := Vector2(snappedf(width + PADDING.x * 2.0, ART_PIXEL),
		snappedf(LINE_HEIGHT * (lines.size() + 1) + PADDING.y * 2.0, ART_PIXEL))
	var top := NelvarIntoleranceBar.INSET_UNDER_COUNTER if GameSettings.show_fps else NelvarIntoleranceBar.INSET
	top -= NelvarIntoleranceBar.MARGIN * ART_PIXEL
	var view := get_viewport_rect().size.x
	if view - RIGHT - full.x < view * 0.5 + BOSS_HALF_WIDTH + ART_PIXEL * 4.0:
		top = maxf(top, BOSS_BOTTOM)
	offset_right = -RIGHT
	offset_left = offset_right - full.x
	offset_top = top
	offset_bottom = offset_top + full.y
	set_process(true)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	var font := get_theme_font("font", "Label")
	var ascent := font.get_ascent(FONT_SIZE)
	var y := PADDING.y
	_text(font, Vector2(PADDING.x, y + ascent), HEADER, HEAD)
	for line in lines:
		y += LINE_HEIGHT
		var glow: float = _flash.get(line.id, 0.0)
		var color := DIM if line.done else TEXT
		if glow > 0.0:
			color = color.lerp(Color.WHITE, glow)
			draw_rect(Rect2(0.0, y - 3.0, size.x, LINE_HEIGHT), Color(1.0, 1.0, 0.9, 0.18 * glow))
		var box := Rect2(Vector2(PADDING.x, y + (LINE_HEIGHT - BOX) * 0.5 - 3.0).snapped(Vector2.ONE * ART_PIXEL),
			Vector2(BOX, BOX))
		draw_rect(box.grow(ART_PIXEL), EDGE)
		draw_rect(box, color, false, ART_PIXEL)
		if line.done:
			# The tick: two strokes of whole art pixels.
			for cell: Vector2 in [Vector2(0, 2), Vector2(1, 3), Vector2(2, 2), Vector2(3, 1), Vector2(4, 0)]:
				draw_rect(Rect2(box.position + (cell - Vector2(0, 1)) * ART_PIXEL, Vector2.ONE * ART_PIXEL), TICK)
		var at := Vector2(PADDING.x + BOX + BOX_GAP, y + ascent)
		_text(font, at, line.text, color)
		if line.done:
			var length := font.get_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
			var strike := snappedf(y + LINE_HEIGHT * 0.5 - 3.0, ART_PIXEL)
			draw_rect(Rect2(at.x - ART_PIXEL, strike, length + ART_PIXEL * 2.0, ART_PIXEL), color)


func _text(font: Font, at: Vector2, text: String, color: Color) -> void:
	for offset in [Vector2(-ART_PIXEL, 0.0), Vector2(ART_PIXEL, 0.0), Vector2(0.0, -ART_PIXEL), Vector2(0.0, ART_PIXEL)]:
		draw_string(font, at + offset, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, EDGE)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)
