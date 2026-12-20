extends Node
## Autoload: what the screen settings draw over the whole game, menus included
## (GameSettings): the brightness curve, the frames-per-second counter and under it the
## player's coordinates (during a run: the numbers /tp takes). They sit on canvas layers
## above everything else and ignore the mouse.
## Brightness at 100% is not drawn at all, so it costs nothing by default.

const SHADER := preload("res://ui/brightness.gdshader")
## Above every game layer (the pause menu is 10); the counter above the
## brightness pass, so it reads the same at any brightness.
const BRIGHTNESS_LAYER := 126
const COUNTER_LAYER := 127
const COUNTER_MARGIN := 12.0
const COUNTER_FONT_SIZE := 22
const COUNTER_INTERVAL := 0.25

var _brightness: ColorRect
## The counter and the coordinates, one line each down from the top right corner.
var _corner: VBoxContainer
var _counter: Label
var _coords: Label
var _counter_wait := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var brightness_layer := CanvasLayer.new()
	brightness_layer.layer = BRIGHTNESS_LAYER
	add_child(brightness_layer)
	_brightness = ColorRect.new()
	_brightness.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brightness.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var material := ShaderMaterial.new()
	material.shader = SHADER
	_brightness.material = material
	brightness_layer.add_child(_brightness)

	var counter_layer := CanvasLayer.new()
	counter_layer.layer = COUNTER_LAYER
	add_child(counter_layer)
	_corner = VBoxContainer.new()
	_corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_corner.add_theme_constant_override("separation", 0)
	counter_layer.add_child(_corner)
	# Grows to the left from the top right corner as the numbers get longer.
	_corner.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_corner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_corner.offset_right = -COUNTER_MARGIN
	_corner.offset_top = COUNTER_MARGIN
	_counter = _corner_label()
	_coords = _corner_label()

	GameSettings.display_changed.connect(_apply)
	_apply()


func _corner_label() -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.add_theme_font_size_override("font_size", COUNTER_FONT_SIZE)
	label.size_flags_horizontal = Control.SIZE_SHRINK_END
	_corner.add_child(label)
	return label


## Lines the corner shows in a run (the counter, the coordinates) and the height of one:
## the intolerance bar sits under them.
func corner_lines() -> int:
	return int(GameSettings.show_fps) + int(GameSettings.show_coords)


func line_height() -> float:
	return _counter.get_theme_font(&"font").get_height(COUNTER_FONT_SIZE)


func _process(delta: float) -> void:
	if GameSettings.show_coords:
		# Only in a run: the menus have no player.
		var player := get_tree().get_first_node_in_group(&"player") as Node2D
		_coords.visible = player != null and player.is_inside_tree()
		if _coords.visible:
			var at := player.global_position
			var text := "%d, %d" % [roundi(at.x), roundi(at.y)]
			if text != _coords.text:
				_coords.text = text
	if not _counter.visible:
		return
	_counter_wait -= delta
	if _counter_wait <= 0.0:
		_counter_wait = COUNTER_INTERVAL
		_counter.text = "%d FPS" % roundi(Engine.get_frames_per_second())


func _apply() -> void:
	var gamma := GameSettings.brightness
	_brightness.visible = not is_equal_approx(gamma, 1.0)
	(_brightness.material as ShaderMaterial).set_shader_parameter("gamma", gamma)
	_counter.visible = GameSettings.show_fps
	_counter_wait = 0.0
	if not GameSettings.show_coords:
		_coords.visible = false
