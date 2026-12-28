class_name NelvarHealthBar
extends Control
## Player health: a living green gauge (NelvarHudGauge, the intolerance meter's look) with
## "current / max" in white across its middle. A hit lights the frame red and leaves the
## health lost as a pale chip that the fill catches up with a moment later, so the size
## of a hit reads at a glance; healing sends a bright wave along the fill. Low on health the
## fill turns amber, then red, and beats like a heart. Sizes are whole art pixels (the UI is
## drawn at 3x).

const ART_PIXEL := NelvarUiStyle.ART_PIXEL
## 3x the 11 px bitmap font: one font pixel = one art pixel, so the digits
## scale as evenly as the rest of the art on non-integer window scales.
const FONT_SIZE := NelvarUiStyle.BIG
## Label top inside the bar: puts the digits one art pixel inside the fill.
const TEXT_TOP := 3.0
## The chip of health lost holds this long after the first hit of a run of hits (more hits
## do not hold it longer), then shrinks to the fill over CHIP_TIME.
const CHIP_DELAY := 0.4
const CHIP_TIME := 0.35
## Seconds a hit lights the frame, and a healing wave takes to cross the fill.
const HIT_TIME := 0.3
const HEAL_TIME := 0.6
## Below this share of health the fill warms and beats; the beat quickens towards none.
const LOW_SHARE := 0.3
const BEAT_SLOW := 1.0
const BEAT_FAST := 0.55

@export var player: Node
@export var text_color := Color.WHITE
@export var fill_color := Color(0.3, 0.82, 0.36)
@export var low_color := Color(0.95, 0.72, 0.25)
@export var critical_color := Color(0.92, 0.27, 0.22)

var _current := 0.0
var _maximum := 1.0
var _shown := false
var _label: Label
var _gauge: NelvarHudGauge
## The share of health the chip reaches (>= the fill's while it catches up).
var _chip := 0.0:
	set(value):
		_chip = value
		if _gauge != null:
			_gauge.chip = value
## Seconds the chip still holds; then it shrinks at _chip_speed (shares a second).
var _chip_wait := 0.0
var _chip_speed := 0.0
var _hit_tween: Tween
var _heal_tween: Tween
var _beat := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gauge = NelvarHudGauge.new()
	_gauge.name = "Gauge"
	_gauge.base_color = fill_color
	add_child(_gauge)
	resized.connect(_fit)
	_fit()
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_label.offset_top = TEXT_TOP
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_color_override("font_color", text_color)
	# A one-pixel dark shadow keeps the white text readable over the green.
	_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.6))
	_label.add_theme_constant_override("shadow_offset_x", 0)
	_label.add_theme_constant_override("shadow_offset_y", int(ART_PIXEL))
	add_child(_label)
	if player == null or not player.has_signal("health_changed"):
		push_warning("Полоске HP не назначен игрок.")
		return
	player.connect("health_changed", _on_health_changed)
	# The maximum with the mutations (a map entered later in the run has them from the start).
	var maximum: float = player.call("get_max_health") if player.has_method("get_max_health") \
		else player.get("max_health")
	_on_health_changed(player.get("health"), maximum)


func _fit() -> void:
	_gauge.fit(Rect2(Vector2.ZERO, size))


func _process(delta: float) -> void:
	_shrink_chip(delta)
	var low := _low()
	if low <= 0.0:
		if _beat != 0.0:
			_beat = 0.0
			_gauge.glow = 0.0
		return
	# A heartbeat: a short double pulse, quicker the lower the health.
	_beat += delta / lerpf(BEAT_SLOW, BEAT_FAST, low)
	var phase := fposmod(_beat, 1.0)
	var pulse := maxf(0.0, 1.0 - absf(phase - 0.08) * 9.0) + 0.6 * maxf(0.0, 1.0 - absf(phase - 0.3) * 9.0)
	_gauge.glow = pulse * (0.35 + 0.4 * low)


func _on_health_changed(current: float, maximum: float) -> void:
	var before := _ratio()
	var hurt := _shown and current < _current
	_current = current
	_maximum = maximum
	_follow_chip(before, hurt)
	if _shown and hurt:
		_hit()
	elif _shown and _ratio() > before:
		_heal()
	_shown = true
	_gauge.level = _ratio()
	_gauge.base_color = _fill()
	# Rounded up, so the last fraction of health never reads as 0; but a maximum with a
	# fraction (mutations change it by percents) must not read as 50 / 49.
	var whole := roundi(maximum)
	_label.text = "%d / %d" % [mini(ceili(current), whole), whole]


## 0 above LOW_SHARE of health, rising to 1 at none.
func _low() -> float:
	return clampf(1.0 - _ratio() / LOW_SHARE, 0.0, 1.0) if _maximum > 0.0 and _current > 0.0 else 0.0


## Green, then amber and red as health runs low.
func _fill() -> Color:
	var low := _low()
	if low < 0.5:
		return fill_color.lerp(low_color, low * 2.0)
	return low_color.lerp(critical_color, low * 2.0 - 1.0)


func _hit() -> void:
	if not is_inside_tree():
		return
	if _hit_tween != null:
		_hit_tween.kill()
	_gauge.flash = 1.0
	_hit_tween = create_tween()
	_hit_tween.tween_property(_gauge, "flash", 0.0, HIT_TIME)


func _heal() -> void:
	if not is_inside_tree():
		return
	if _heal_tween != null:
		_heal_tween.kill()
	_gauge.wave = 0.0
	_heal_tween = create_tween()
	_heal_tween.tween_property(_gauge, "wave", 1.1, HEAL_TIME)
	_heal_tween.tween_callback(_gauge.set.bind(&"wave", -1.0))


func _ratio() -> float:
	return clampf(_current / _maximum, 0.0, 1.0) if _maximum > 0.0 else 0.0


## Health lost (`hurt`) leaves the chip where the fill was (`before`), held CHIP_DELAY from
## the first hit; a chip already there stays and keeps its time. Anything else (healing, a
## new maximum) takes a resting chip along at once; one catching up goes on, to the new fill.
func _follow_chip(before: float, hurt: bool) -> void:
	var now := _ratio()
	var lagging := _chip > now and _chip_wait + _chip_speed > 0.0
	if hurt and is_inside_tree():
		if not lagging:
			_chip = maxf(before, now)
			_chip_wait = CHIP_DELAY
			_chip_speed = 0.0
		elif _chip_speed > 0.0:
			# Hit again while it shrinks: it shrinks fast enough to be gone CHIP_TIME after this.
			_chip_speed = maxf(_chip_speed, (_chip - now) / CHIP_TIME)
		return
	if not lagging or _chip <= now:
		_chip = now
		_chip_wait = 0.0
		_chip_speed = 0.0


func _shrink_chip(delta: float) -> void:
	var now := _ratio()
	if _chip <= now:
		return
	if _chip_wait > 0.0:
		_chip_wait -= delta
		if _chip_wait > 0.0:
			return
		_chip_speed = (_chip - now) / CHIP_TIME
	_chip = move_toward(_chip, now, _chip_speed * delta)
	if _chip <= now:
		_chip_speed = 0.0
