class_name NelvarSoulBar
extends Control
## The Soul Devourer's souls (GDD §2.3.4) over the HP bar: as wide, lower, the same frame and
## glass, cells of crimson soul-fire behind it (soul_bar.gdshader) — at most MAX_CELLS of
## them, so a cell holds one soul or several (the fifty souls take two each) and lights up
## in part for a part of that; no number. The last lit cell gutters while souls burn
## out (NelvarSoulDevourer.is_burning_out()); a soul gained makes the fire flare. Hidden
## for a Wanderer without souls. Sizes are whole art pixels (the UI is drawn at 3x).

const SHADER := preload("res://ui/location_ui/hud/soul_bar.gdshader")
const ART_PIXEL := NelvarUiStyle.ART_PIXEL
## A cell's width (the seam after it is one more), in art pixels: 25 cells are as wide as
## the HP bar (103 art pixels).
const CELL := 3
## Height in art pixels: about half the HP bar's.
const HEIGHT := 8
## More cells than this do not fit over the HP bar: a cell takes more souls instead.
const MAX_CELLS := 25
## Seconds a flare takes to die down.
const FLARE_TIME := 0.35

@export var player: NelvarPlayer

var _glass: ColorRect
var _material: ShaderMaterial
var _count := 25
var _maximum := 50.0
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
	_resize(float(player.get(&"MAX_SOULS")))
	_souls = player.get(&"souls")
	_update()


## Cells for `maximum` souls; width: frame and gap on each side, then the cells with
## their seams.
func _resize(maximum: float) -> void:
	_maximum = maximum
	var per_cell := ceilf(maximum / MAX_CELLS)
	var count := ceili(maximum / per_cell)
	_count = count
	var cells := Vector2(4 + count * (CELL + 1) - 1, HEIGHT)
	custom_minimum_size = cells * ART_PIXEL
	size = custom_minimum_size
	_glass.size = size
	_material.set_shader_parameter(&"cells", cells)
	_material.set_shader_parameter(&"cell", float(CELL))
	_material.set_shader_parameter(&"count", float(count))
	_material.set_shader_parameter(&"per_cell", per_cell)


func _on_souls_changed(souls: float, maximum: float) -> void:
	if not is_equal_approx(maximum, _maximum):
		_resize(maximum)
	if souls > _souls:
		_flare = 1.0
	_souls = souls
	_update()


func _draw() -> void:
	# The dark edge round the frame, as every HUD box has it (the glass draws the rest).
	NelvarHudStyle.draw_edge(self, Rect2(Vector2.ZERO, size))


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
