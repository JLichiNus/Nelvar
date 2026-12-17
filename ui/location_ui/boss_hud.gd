class_name NelvarBossHud
extends CanvasLayer
## A boss fight over the game: the boss's bar at the top of the screen (its name, its
## health, one diamond per phase, NelvarBossPips, and the phase's line under it) and big
## titles in the middle of the screen.
##
## track() binds the bar to a boss by its signals: health_changed(current, maximum) moves
## the fill, and the pale chip catches up later; phase_changed(phase) empties the bar and
## fills it again in the phase's colour (phase_colors). A hit jolts the bar, a soft sheen
## glides along it. What the boss and its phases are called is the map's to say
## (set_phase_line(), show_title()).
##
## A mini-boss (NelvarMiniBoss) has one bar for all its health: track() with `refill` off,
## a new phase then only marks its diamond and recolours the fill. It may leave and come
## back (untrack(), track() again).
##
## Its colours are those of the scene (the Void's) until set_style() gives others (a map's
## own, NelvarMiniBoss.hud_style).

## Half the bar's width; it hangs from the top centre of the screen. The mutations' row
## stops short of it (NelvarMutationHud).
const HALF_WIDTH := 260.0

## The bar's colour in each phase (the boss's own, set on the instance).
@export var phase_colors: Array[Color] = []

var _chip_tween: Tween
var _refill_tween: Tween
var _bar_tween: Tween
## A new phase empties the bar and fills it again (the One), or only recolours it.
var _refill := true
## The boss the bar follows now (track()).
var _boss: Node
var _title_tween: Tween
var _last_health := -1.0
## Seconds left of a hit's jolt, and where the bar stood when it began (INF at rest).
var _shake := 0.0
var _bar_home := Vector2.INF
var _time := 0.0
var _edge_color: Color
var _hit_color := Color(0.95, 0.9, 1.0)
## The scene's own colours (set_style(null) brings them back).
var _scene_style: NelvarBossHudStyle

@onready var bar: Control = $BossBar
@onready var name_label: Label = $BossBar/Name
@onready var fill: ColorRect = $BossBar/Bar/Fill
@onready var chip: ColorRect = $BossBar/Bar/Chip
@onready var edge: ReferenceRect = $BossBar/Bar/Edge
## A bright sliver riding the end of the fill while the bar fills up for a new phase.
@onready var glint: ColorRect = $BossBar/Bar/Glint
@onready var sheen: ColorRect = $BossBar/Bar/Fill/Sheen
@onready var pips: NelvarBossPips = $BossBar/Phases
@onready var phase_line: Label = $BossBar/Hint
@onready var title_box: Control = $BossTitle
@onready var title_label: Label = $BossTitle/Title
@onready var subtitle_label: Label = $BossTitle/Subtitle


func _ready() -> void:
	bar.offset_left = -HALF_WIDTH
	bar.offset_right = HALF_WIDTH
	_edge_color = edge.border_color
	_scene_style = _read_style()


## The bar's and titles' colours from `style`; null: the scene's own.
func set_style(style: NelvarBossHudStyle) -> void:
	if style == null:
		style = _scene_style
	name_label.add_theme_color_override(&"font_color", style.name_color)
	phase_line.add_theme_color_override(&"font_color", style.hint_color)
	_edge_color = style.edge_color
	edge.border_color = _edge_color
	_hit_color = style.hit_color
	(edge.get_parent() as ColorRect).color = style.track_color
	chip.color = style.chip_color
	sheen.color = style.sheen_color
	glint.color = style.glint_color
	pips.dim = style.pip_dim
	pips.lit = style.pip_lit
	pips.burn = style.pip_burn
	pips.dark = style.pip_dark
	pips.queue_redraw()
	title_label.add_theme_color_override(&"font_color", style.title_color)
	title_label.add_theme_color_override(&"font_shadow_color", style.title_shadow)
	subtitle_label.add_theme_color_override(&"font_color", style.subtitle_color)


## The colours the scene was made with.
func _read_style() -> NelvarBossHudStyle:
	var style := NelvarBossHudStyle.new()
	style.name_color = name_label.get_theme_color(&"font_color")
	style.hint_color = phase_line.get_theme_color(&"font_color")
	style.edge_color = edge.border_color
	style.hit_color = _hit_color
	style.track_color = (edge.get_parent() as ColorRect).color
	style.chip_color = chip.color
	style.sheen_color = sheen.color
	style.glint_color = glint.color
	style.pip_dim = pips.dim
	style.pip_lit = pips.lit
	style.pip_burn = pips.burn
	style.pip_dark = pips.dark
	style.title_color = title_label.get_theme_color(&"font_color")
	style.title_shadow = title_label.get_theme_color(&"font_shadow_color")
	style.subtitle_color = subtitle_label.get_theme_color(&"font_color")
	return style


## Shows the bar for `boss` (its name, `phases` diamonds), fading in after `delay` seconds,
## and follows its health_changed and phase_changed. `colors`: the phases' colours (else
## phase_colors); `refill` off: one bar over every phase (a mini-boss).
func track(boss: Node, boss_name: String, phases: int, delay := 1.0, colors: Array[Color] = [],
		refill := true) -> void:
	untrack()
	_boss = boss
	_refill = refill
	if not colors.is_empty():
		phase_colors = colors
	boss.connect(&"health_changed", _on_health)
	boss.connect(&"phase_changed", _on_phase)
	_last_health = -1.0
	name_label.text = boss_name
	pips.count = phases
	pips.set_phase(0)
	if not phase_colors.is_empty():
		fill.color = phase_colors[0]
	if _bar_tween != null:
		_bar_tween.kill()
	bar.modulate.a = 0.0
	bar.show()
	_bar_tween = create_tween()
	_bar_tween.tween_property(bar, "modulate:a", 1.0, 1.5).set_delay(delay)


## The bar lets go of the boss it followed (it fades with fade_out()).
func untrack() -> void:
	if is_instance_valid(_boss):
		if _boss.is_connected(&"health_changed", _on_health):
			_boss.disconnect(&"health_changed", _on_health)
		if _boss.is_connected(&"phase_changed", _on_phase):
			_boss.disconnect(&"phase_changed", _on_phase)
	_boss = null


## The phase the bar shows now, without the refill (a bar shown again mid-fight).
func show_phase(phase: int) -> void:
	pips.set_phase(phase)
	if not phase_colors.is_empty():
		fill.color = phase_colors[mini(phase, phase_colors.size() - 1)]


## The bar fades away over `duration` seconds (the fight is over).
func fade_out(duration: float) -> void:
	if _bar_tween != null:
		_bar_tween.kill()
	_bar_tween = create_tween()
	_bar_tween.tween_property(bar, "modulate:a", 0.0, duration)
	_bar_tween.tween_callback(bar.hide)


## The line under the bar: which phase the fight is in.
func set_phase_line(text: String) -> void:
	phase_line.text = text


## A big title in the middle of the screen: letters appear, hold `hold` seconds, fade.
func show_title(title: String, subtitle: String, hold: float) -> void:
	if _title_tween != null:
		_title_tween.kill()
	title_label.text = title
	subtitle_label.text = subtitle
	title_label.visible_ratio = 0.0
	title_box.modulate.a = 1.0
	subtitle_label.modulate.a = 0.0
	title_box.show()
	_title_tween = create_tween()
	_title_tween.tween_property(title_label, "visible_ratio", 1.0, 0.6)
	_title_tween.tween_property(subtitle_label, "modulate:a", 1.0, 0.4)
	_title_tween.tween_interval(hold)
	_title_tween.tween_property(title_box, "modulate:a", 0.0, 0.8)
	_title_tween.tween_callback(title_box.hide)


func _on_health(current: float, maximum: float) -> void:
	if current < _last_health:
		_on_hit(_last_health - current)
	_last_health = current
	# While the bar fills up for a new phase it runs on its own.
	if _refill_tween != null and _refill_tween.is_running():
		return
	# Whole pixels of the bar, not a smooth slide; the pale chip catches up later.
	var right := _bar_right(current / maxf(maximum, 1.0))
	fill.offset_right = right
	if _chip_tween != null:
		_chip_tween.kill()
	_chip_tween = create_tween()
	_chip_tween.tween_interval(0.35)
	_chip_tween.tween_property(chip, "offset_right", right, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## A hit: the bar jolts and its frame flashes pale, more for bigger hits.
func _on_hit(amount: float) -> void:
	_shake = clampf(0.08 + amount / 400.0, 0.08, 0.3)
	edge.border_color = _hit_color
	edge.create_tween().tween_property(edge, "border_color", _edge_color, 0.25)


## The bar of the broken phase is empty; it fills again in the new phase's colour, the
## pale chip racing ahead and the glint riding the end of the fill.
func _on_phase(phase: int) -> void:
	if not _refill:
		show_phase(phase)
		return
	pips.set_phase(phase)
	if _chip_tween != null:
		_chip_tween.kill()
	if _refill_tween != null:
		_refill_tween.kill()
	if not phase_colors.is_empty():
		fill.color = phase_colors[mini(phase, phase_colors.size() - 1)]
	fill.offset_right = _bar_right(0.0)
	chip.offset_right = _bar_right(0.0)
	_refill_tween = create_tween()
	_refill_tween.tween_interval(0.25)
	_refill_tween.tween_callback(glint.show)
	_refill_tween.tween_method(_set_refill, 0.0, 1.0, 0.95).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_refill_tween.tween_callback(glint.hide)


func _set_refill(share: float) -> void:
	fill.offset_right = _bar_right(share)
	chip.offset_right = _bar_right(minf(share * 1.25, 1.0))
	var at := fill.get_parent_control().size.x + fill.offset_right
	glint.offset_left = at - 3.0
	glint.offset_right = at + 3.0
	glint.modulate.a = 0.6 + 0.4 * sin(share * 40.0)


## The fill's right offset for `share` of the bar, snapped to whole art pixels.
func _bar_right(share: float) -> float:
	var width := fill.get_parent_control().size.x - 6.0
	return -3.0 - roundf(width * (1.0 - clampf(share, 0.0, 1.0)) / 3.0) * 3.0


## Shake and sheen of the bar, every frame while it is shown.
func _process(delta: float) -> void:
	if not bar.visible:
		return
	_time += delta
	_shake = maxf(_shake - delta, 0.0)
	# The bar is moved only while it shakes, from where the layout put it when the shake
	# began; at rest the layout owns it (a resize after F11 moves it).
	if _shake > 0.0:
		if _bar_home == Vector2.INF:
			_bar_home = bar.position
		var jolt := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).round() * 3.0 * ceilf(_shake * 10.0)
		bar.position = _bar_home + jolt
	elif _bar_home != Vector2.INF:
		bar.position = _bar_home
		_bar_home = Vector2.INF
	var run := fmod(_time * 420.0, fill.size.x + 500.0) - 60.0
	sheen.position = Vector2(roundf(run / 3.0) * 3.0, 0.0)
	sheen.size = Vector2(36.0, fill.size.y)
