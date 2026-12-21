class_name NelvarHudGauge
extends ColorRect
## A horizontal gauge of the HUD drawn by hud_gauge.gdshader (the HP bar, the adaptation
## meter): a dark edge, a white frame, dark glass and a living fill in one colour, square
## corners, in the look of the intolerance meter. The owner places it over its bar with
## fit() and sets what it shows: `level`, `chip`, `base_color`, `flash`, `glow`, `wave`.

const SHADER := preload("res://ui/location_ui/hud/hud_gauge.gdshader")
const ART_PIXEL := NelvarUiStyle.ART_PIXEL

## Filled share, 0..1.
var level := 0.0:
	set(value):
		level = value
		_material.set_shader_parameter(&"level", value)
## The share a lost part still reaches (>= level while it catches up).
var chip := 0.0:
	set(value):
		chip = value
		_material.set_shader_parameter(&"chip", value)
var base_color := Color(0.3, 0.82, 0.36):
	set(value):
		base_color = value
		_material.set_shader_parameter(&"base_color", value)
## The frame lit in flash_color, 0..1 (a hit).
var flash := 0.0:
	set(value):
		flash = value
		_material.set_shader_parameter(&"flash", value)
var flash_color := Color(1.0, 0.45, 0.4):
	set(value):
		flash_color = value
		_material.set_shader_parameter(&"flash_color", value)
## The fill brighter, 0..1 (a pulse).
var glow := 0.0:
	set(value):
		glow = value
		_material.set_shader_parameter(&"glow", value)
## A bright band crossing the fill, 0..1 from its start; < 0: none.
var wave := -1.0:
	set(value):
		wave = value
		_material.set_shader_parameter(&"wave", value)

var _material := ShaderMaterial.new()
var _time := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color.WHITE
	_material.shader = SHADER
	material = _material


## Over `rect` (the bar with its frame, in the parent's coordinates, whole art pixels) and
## its dark edge one art pixel round it; `gap`: art pixels of bare glass inside the frame.
func fit(rect: Rect2, gap := 1) -> void:
	position = rect.position - Vector2.ONE * ART_PIXEL
	size = rect.size + Vector2.ONE * ART_PIXEL * 2.0
	_material.set_shader_parameter(&"cells", (size / ART_PIXEL).round())
	_material.set_shader_parameter(&"gap", float(gap))


func _process(delta: float) -> void:
	_time += delta
	_material.set_shader_parameter(&"time", _time)
