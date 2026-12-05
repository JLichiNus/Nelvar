class_name NelvarSoulBar
extends Control
## The Soul Devourer's souls (GDD §2.3.4) beside the HP bar: the same frame, height and
## glass, twenty cells of crimson soul-fire behind it (soul_bar.gdshader) — a cell per
## soul, half a cell for half a soul; no number. The last lit cell gutters while souls burn
## out (NelvarSoulDevourer.is_burning_out()); a soul gained makes the fire flare. Hidden
## for a Wanderer without souls. Sizes are whole art pixels (the UI is drawn at 3x).

const SHADER := preload("res://ui/location_ui/hud/soul_bar.gdshader")
const ART_PIXEL := 3.0
## A cell's width and the seam after it, in art pixels.
const CELL := 4
## Height in art pixels: the HP bar's.
const HEIGHT := 14
## Seconds a flare takes to die down.
const FLARE_TIME := 0.35

@export var player: NelvarPlayer

var _glass: ColorRect
var _material: ShaderMaterial
var _count := 20
var _souls := 0.0
var _time := 0.0
var _flare := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if player == null or not player.has_signal(&"souls_changed"):
		hide()
		set_process(false)
		return
	_glass = ColorRect.new()
	_glass.name = "Glass"
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_glass.material = _material
	add_child(_glass)
	player.connect(&"souls_changed", _on_souls_changed)
	_resize(roundi(float(player.get(&"MAX_SOULS"))))
	_souls = player.get(&"souls")
	_update()


## Width for `count` cells: frame and gap on each side, then the cells with their seams.
func _resize(count: int) -> void:
	_count = count
	var cells := Vector2(4 + count * (CELL + 1) - 1, HEIGHT)
	custom_minimum_size = cells * ART_PIXEL
	size = custom_minimum_size
	_glass.size = size
	_material.set_shader_parameter(&"cells", cells)
	_material.set_shader_parameter(&"cell", float(CELL))
	_material.set_shader_parameter(&"count", float(count))


func _on_souls_changed(souls: float, maximum: float) -> void:
	if roundi(maximum) != _count:
		_resize(roundi(maximum))
	if souls > _souls:
		_flare = 1.0
	_souls = souls
	_update()


func _process(delta: float) -> void:
	_time += delta
	_flare = maxf(_flare - delta / FLARE_TIME, 0.0)
	_update()


func _update() -> void:
	_material.set_shader_parameter(&"souls", _souls)
	_material.set_shader_parameter(&"time", _time)
	_material.set_shader_parameter(&"flare", _flare)
	var burning := player.has_method(&"is_burning_out") and bool(player.call(&"is_burning_out"))
	_material.set_shader_parameter(&"burning", 1.0 if burning else 0.0)
