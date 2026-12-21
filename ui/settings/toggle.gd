class_name NelvarToggle
extends CheckButton
## The settings' on/off switch, drawn here in whole art pixels instead of the theme's
## two pictures, so that it can move: a symmetric rounded track and a round knob as tall
## as the track (TRACK, KNOB). Off, the knob is grey on the left of a dark track; on, it
## is light on the right and green fills the track behind it. A change slides the knob
## across (DURATION, easing out), the green following it and the knob brightening on
## the way. A change made while the switch is out of sight,
## or before its first frame (the panel setting it up), shows at once. The state is
## watched only while the switch is in sight: set_pressed_no_signal() sends nothing.
## The mouse wheel over the right half of the row turns it on (up, right) or off (down,
## left), like a click: `pressed` is emitted too, for the menu's click sound
## (NelvarRowWheel); over the left half the wheel scrolls the page.

## The track and the knob in art pixels: "o" outline, "." nothing; in the track "-" is
## its inside, in the knob "H" highlight, "b" body, "s" shade. The theme's `toggle_*.png`
## (gen_ui.py) draw the same switch at rest and still give the row its size.
const TRACK: Array[String] = [
	"..oooooooooo..",
	".o----------o.",
	"o------------o",
	"o------------o",
	"o------------o",
	".o----------o.",
	"..oooooooooo..",
]
const KNOB: Array[String] = [
	"..ooo..",
	".oHHHo.",
	"oHHbbbo",
	"oHbbbbo",
	"obbbbso",
	".ossso.",
	"..ooo..",
]
const DURATION := 0.2

const OUTLINE := Color8(20, 18, 26)
const TRACK_OFF := Color8(40, 44, 56)
const TRACK_OFF_SHADE := Color8(28, 30, 40)
const TRACK_ON := Color8(120, 168, 96)
const TRACK_ON_SHADE := Color8(92, 136, 76)
## Knob colours, off and on: highlight, body, shade ("H", "b", "s").
const KNOB_OFF: Array[Color] = [Color8(200, 190, 172), Color8(150, 140, 130), Color8(90, 84, 80)]
const KNOB_ON: Array[Color] = [Color8(250, 244, 228), Color8(230, 220, 198), Color8(156, 140, 124)]

## Where the knob is shown: 0 off, 1 on; between the two while it slides.
var shown := 0.0
var _from := 0.0
var _to := 0.0
var _elapsed := DURATION
var _started := false


func _ready() -> void:
	var size_of := get_theme_icon("unchecked").get_size()
	var blank := _blank(size_of)
	for icon: StringName in [&"checked", &"unchecked", &"checked_mirrored", &"unchecked_mirrored",
			&"checked_disabled", &"unchecked_disabled", &"checked_disabled_mirrored",
			&"unchecked_disabled_mirrored"]:
		add_theme_icon_override(icon, blank)
	shown = 1.0 if button_pressed else 0.0
	_to = shown
	set_process(is_visible_in_tree())


func _notification(what: int) -> void:
	# Out of sight it stops watching; coming back it shows the state at once.
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready():
		_snap(1.0 if button_pressed else 0.0)
		set_process(is_visible_in_tree())


func _process(delta: float) -> void:
	var target := 1.0 if button_pressed else 0.0
	if target != _to:
		if not _started or not is_visible_in_tree():
			_snap(target)
		else:
			_from = shown
			_to = target
			_elapsed = 0.0
	_started = true
	if _elapsed >= DURATION:
		return
	_elapsed = minf(_elapsed + delta, DURATION)
	var t := _elapsed / DURATION
	# Ease out (cubic): quick off the mark, settling softly into place.
	shown = lerpf(_from, _to, 1.0 - pow(1.0 - t, 3.0))
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if disabled or NelvarRowWheel.passes(self, event, size.x):
		return
	var wheel := NelvarRowWheel.direction(event)
	var button := event as InputEventMouseButton
	if wheel == 0:
		# The release of a turn over the right half is taken with the turn.
		if button != null and button.button_index in NelvarRowWheel.WHEEL:
			accept_event()
		return
	accept_event()
	var on := wheel > 0
	if on != button_pressed:
		button_pressed = on
		pressed.emit()


## True while the knob is on its way.
func is_sliding() -> bool:
	return _elapsed < DURATION


func _snap(target: float) -> void:
	_from = target
	_to = target
	shown = target
	_elapsed = DURATION
	queue_redraw()


func _draw() -> void:
	var icon_size := get_theme_icon("unchecked").get_size()
	var art := icon_size.x / TRACK[0].length()
	var box := get_theme_stylebox("normal")
	var origin := Vector2(size.x - icon_size.x - box.get_margin(SIDE_RIGHT),
		(size.y - icon_size.y) / 2.0 + get_theme_constant("check_v_offset"))
	origin = origin.round()
	var knob_width := KNOB[0].length()
	var knob_x := roundi(shown * (TRACK[0].length() - knob_width))
	# Green from the left up to a point inside the knob that goes from its left edge
	# (off: no green) to its right edge (on: all green), so it shows only behind the knob.
	var green_end := knob_x + roundi(shown * knob_width)
	var px := func(x: int, y: int, color: Color) -> void:
		draw_rect(Rect2(origin + Vector2(x, y) * art, Vector2(art, art)), color)

	for y in TRACK.size():
		for x in TRACK[y].length():
			var c := TRACK[y][x]
			if c == ".":
				continue
			var green := x < green_end
			var color := OUTLINE
			if c != "o":
				color = (TRACK_ON_SHADE if green else TRACK_OFF_SHADE) if y == 1 else \
					(TRACK_ON if green else TRACK_OFF)
			px.call(x, y, color)

	var knob: Array[Color] = []
	for i in KNOB_OFF.size():
		knob.append(KNOB_OFF[i].lerp(KNOB_ON[i], shown))
	for y in KNOB.size():
		for x in knob_width:
			var c := KNOB[y][x]
			if c == ".":
				continue
			px.call(knob_x + x, y, OUTLINE if c == "o" else knob["Hbs".find(c)])


static var _blanks := {}


static func _blank(icon_size: Vector2) -> Texture2D:
	if not _blanks.has(icon_size):
		var image := Image.create(int(icon_size.x), int(icon_size.y), false, Image.FORMAT_RGBA8)
		_blanks[icon_size] = ImageTexture.create_from_image(image)
	return _blanks[icon_size]
