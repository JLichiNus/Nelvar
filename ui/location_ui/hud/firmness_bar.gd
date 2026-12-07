class_name NelvarFirmnessBar
extends Control
## Твердь Ваятеля (GDD §2.4.2) beside the HP bar, where the Soul Devourer has its souls:
## the same frame, height and glass, and behind it BLOCKS stone blocks filling from the
## left as the Sculptor slows down (firmness_bar.gdshader) — all of them standing still,
## none at its full walking speed; no number. A full bar settles with a short flash.
## Hidden for a Wanderer without Твердь. Sizes are whole art pixels (the UI is drawn at 3x).

const SHADER := preload("res://ui/location_ui/hud/firmness_bar.gdshader")
const ART_PIXEL := 3.0
const BLOCKS := 5
## Width of the blocks together (art pixels): the soul bar's.
const INNER := 124
## Height in art pixels: the HP bar's.
const HEIGHT := 14
## The bar follows the firmness this fast (share per second): no flicker between frames.
const FOLLOW := 6.0
## Seconds the flash of a full bar takes to die down.
const FLARE_TIME := 0.3

@export var player: NelvarPlayer

var _glass: ColorRect
var _material: ShaderMaterial
var _shown := 0.0
var _flare := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if player == null or not player.has_method(&"firmness"):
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
	var cells := Vector2(4 + INNER - 1, HEIGHT)
	custom_minimum_size = cells * ART_PIXEL
	size = custom_minimum_size
	_glass.size = size
	_material.set_shader_parameter(&"cells", cells)
	_material.set_shader_parameter(&"count", float(BLOCKS))
	_update()


func _process(delta: float) -> void:
	var target := float(player.call(&"firmness")) if player.is_node_ready() else 0.0
	var was := _shown
	_shown = move_toward(_shown, target, FOLLOW * delta)
	if _shown >= 1.0 and was < 1.0:
		_flare = 1.0
	_flare = maxf(_flare - delta / FLARE_TIME, 0.0)
	_update()


func _update() -> void:
	_material.set_shader_parameter(&"fill", _shown)
	_material.set_shader_parameter(&"flare", _flare)
