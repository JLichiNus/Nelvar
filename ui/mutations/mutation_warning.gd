class_name NelvarMutationWarning
extends ColorRect
## The mutation waits to be chosen: the screen edges beat turquoise, the damage vignette's
## blocky look (damage_vignette.gdshader), so a choice ripened in the middle of a fight is
## not missed and left to be seized. A big flare when it ripens, then a slow beat; in the
## last URGENT_TIME seconds before it is seized, a fast and stronger one. Always the whole
## edge: the warning comes from no side, so the "only the side of the hit" setting of the
## damage vignette does not touch it. Nothing while the game is paused (the choice itself,
## the pause menu).

const SHADER := preload("res://ui/location_ui/hud/damage_vignette.gdshader")
const COLOR := Color(0.1, 0.85, 0.78, 0.7)
## Reaches further in than the damage vignette's edge.
const INNER := 0.45
## The flare when the mutation ripens: its strength and how long it takes to die down.
const FLARE := 1.0
const FLARE_TIME := 1.4
## The beat while it waits: seconds a beat and its strength at the peak.
const PERIOD := 2.0
const STRENGTH := 0.45
## The last seconds before it is seized: the adaptation meter turns red then too.
const URGENT_TIME := NelvarAdaptationWidget.URGENT_TIME
const URGENT_PERIOD := 0.55
const URGENT_STRENGTH := 0.8

var _director: NelvarMutationDirector
var _material := ShaderMaterial.new()
## Seconds since the mutation ripened, and where the beat is (0..1).
var _time := 0.0
var _phase := 0.0


func _ready() -> void:
	# Runs in the pause too, so it can go dark there and not hang frozen over the menus.
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color.WHITE
	_material.shader = SHADER
	_material.set_shader_parameter("color", COLOR)
	_material.set_shader_parameter("inner", INNER)
	material = _material
	hide()
	resized.connect(func() -> void: _material.set_shader_parameter("rect_size", size))
	_material.set_shader_parameter("rect_size", size)
	set_process(false)


func bind(director: NelvarMutationDirector) -> void:
	_director = director
	director.pending_changed.connect(_on_pending_changed)
	_on_pending_changed(director.has_pending())


## The strength the edges are drawn at now (0: none).
func strength() -> float:
	return _material.get_shader_parameter("strength") if visible else 0.0


func _on_pending_changed(pending: bool) -> void:
	_time = 0.0
	# The first beat starts after the flare has died down.
	_phase = 0.0
	set_process(pending)
	if not pending:
		hide()


func _process(delta: float) -> void:
	if not is_instance_valid(_director) or not _director.has_pending():
		hide()
		set_process(false)
		return
	if get_tree().paused:
		hide()
		return
	_time += delta
	var urgent := _director.pending_time_left() <= URGENT_TIME
	var value := 0.0
	if _time < FLARE_TIME:
		var fade := _time / FLARE_TIME
		value = FLARE * (1.0 - fade * fade)
	else:
		_phase = fposmod(_phase + delta / (URGENT_PERIOD if urgent else PERIOD), 1.0)
		var beat := sin(PI * _phase)
		value = beat * beat * (URGENT_STRENGTH if urgent else STRENGTH)
	_material.set_shader_parameter("strength", value)
	visible = value > 0.0
