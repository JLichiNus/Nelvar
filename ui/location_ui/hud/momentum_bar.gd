class_name NelvarMomentumBar
extends Control
## Напор Вихря (GDD §2.2.3) beside the HP bar, where the Soul Devourer has its souls: the
## same frame, height and glass, cells of wind behind it (momentum_bar.gdshader) filling
## from the left, streaks running through them the faster the more Напор there is; no
## number. The wave taking it all makes the bar flare white as it empties; a hit makes
## the cells it knocked out blink. Hidden for a Wanderer without Напор. Sizes are whole art
## pixels (the UI is drawn at 3x).

const SHADER := preload("res://ui/location_ui/hud/momentum_bar.gdshader")
const ART_PIXEL := 3.0
## A cell's width and the seam after it, in art pixels.
const CELL := 4
## Height in art pixels: the HP bar's.
const HEIGHT := 14
const CELLS := 25
## Seconds a release flare and a hit's blink take to die down.
const FLARE_TIME := 0.35
const HIT_TIME := 0.5

@export var player: NelvarPlayer

var _glass: ColorRect
var _material: ShaderMaterial
var _momentum: NelvarPlayerMomentum
var _time := 0.0
var _flare := 0.0
var _hit := 0.0
## Where the cells a hit knocked out ended (Напор before the hit).
var _lost_to := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The player may not be ready yet: its node, not its @onready field.
	_momentum = player.get_node_or_null(^"Momentum") as NelvarPlayerMomentum if player != null else null
	if _momentum == null:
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
	var cells := Vector2(4 + CELLS * (CELL + 1) - 1, HEIGHT)
	custom_minimum_size = cells * ART_PIXEL
	size = custom_minimum_size
	_glass.size = size
	_material.set_shader_parameter(&"cells", cells)
	_material.set_shader_parameter(&"cell", float(CELL))
	_material.set_shader_parameter(&"count", float(CELLS))
	_material.set_shader_parameter(&"per_cell", NelvarPlayerMomentum.MAXIMUM / CELLS)
	_momentum.spent.connect(_on_spent)
	_update()


func _on_spent(amount: float, by_hit: bool) -> void:
	if by_hit:
		_hit = 1.0
		_lost_to = _momentum.value + amount
	else:
		_flare = 1.0


func _process(delta: float) -> void:
	# Струи бегут тем быстрее, чем больше Напор.
	_time += delta * (0.4 + _momentum.share() * 1.6)
	_flare = maxf(_flare - delta / FLARE_TIME, 0.0)
	_hit = maxf(_hit - delta / HIT_TIME, 0.0)
	_update()


func _update() -> void:
	_material.set_shader_parameter(&"momentum", _momentum.value)
	_material.set_shader_parameter(&"time", _time)
	_material.set_shader_parameter(&"flare", _flare)
	_material.set_shader_parameter(&"hit", _hit)
	_material.set_shader_parameter(&"lost_to", _lost_to)
