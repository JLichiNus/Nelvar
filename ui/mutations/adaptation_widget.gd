class_name NelvarAdaptationWidget
extends Control
## Shows adaptation, the owner queue and the time to interception. The meter is a living
## gauge in the player's version's colour (NelvarHudGauge, as the HP bar): it brightens in
## pulses while a mutation waits to be chosen and turns red when it is about to be seized.
## No caption over it but «E — мутация» while a mutation waits.

const ART_PIXEL := NelvarUiStyle.ART_PIXEL
## The text at 2x, as the other captions of the HUD.
const FONT_SIZE := NelvarHudStyle.SMALL
const EDGE := Color(NelvarUiStyle.BACK, 0.88)
const BACK := Color(NelvarUiStyle.BACK, 0.72)
const URGENT := Color(1.0, 0.49, 0.48)
const URGENT_TIME := 10.0
## A Version Mark's claimed turn: the first sigil flares white into its colour this long.
const CLAIM_FLARE := 1.6

var _director: NelvarMutationDirector
var _owners: Array[int] = []
var _progress := 0.0
var _pulse := 0.0
var _flare := 0.0
var _gauge: NelvarHudGauge


func _ready() -> void:
	_gauge = NelvarHudGauge.new()
	_gauge.name = "Meter"
	_gauge.show_behind_parent = true
	add_child(_gauge)
	resized.connect(_fit_gauge)
	_fit_gauge()


func _fit_gauge() -> void:
	# No bare glass inside the frame: the meter is only three art pixels tall inside.
	_gauge.fit(_meter_rect(), 0)


func bind(director: NelvarMutationDirector) -> void:
	_director = director
	director.adaptation_changed.connect(_update_adaptation)
	director.queue_changed.connect(_update_queue)
	director.pending_changed.connect(_update_pending)
	director.turn_claimed.connect(_on_turn_claimed)
	_update_adaptation(director.adaptation, director.threshold)
	_update_queue()
	_update_pending(director.has_pending())


func _update_adaptation(value: float, threshold: float) -> void:
	_progress = clampf(value / threshold, 0.0, 1.0) if threshold > 0.0 else 0.0
	_gauge.level = _progress


func _update_queue() -> void:
	_owners = _director.upcoming_owners()
	queue_redraw()


func _update_pending(pending: bool) -> void:
	_pulse = 0.0
	set_process(pending or _flare > 0.0)
	_update_gauge()
	queue_redraw()


func _on_turn_claimed(_version: int) -> void:
	_flare = CLAIM_FLARE
	set_process(true)


func _process(delta: float) -> void:
	if _flare > 0.0:
		_flare = maxf(_flare - delta, 0.0)
		queue_redraw()
		if _flare <= 0.0 and not _director.has_pending():
			set_process(false)
	if not _director.has_pending():
		return
	var period := 0.55 if _director.pending_time_left() <= URGENT_TIME else 1.35
	_pulse = fposmod(_pulse + delta * TAU / period, TAU)
	_update_gauge()
	queue_redraw()


## The meter itself is the gauge (behind this drawing): the player's version's colour,
## pulsing in the accent while a mutation waits (red once it is urgent).
func _update_gauge() -> void:
	var pending := _director.has_pending()
	var urgent := pending and _director.pending_time_left() <= URGENT_TIME
	var own := NelvarMutation.version_color(_director.player_version)
	_gauge.base_color = URGENT if urgent else own
	_gauge.glow = (1.0 - cos(_pulse)) * 0.5 * (0.6 if urgent else 0.4) if pending else 0.0


func _draw() -> void:
	if not is_instance_valid(_director):
		return

	var own := _director.player_version
	var pending := _director.has_pending()
	var time_left := _director.pending_time_left()
	var urgent := pending and time_left <= URGENT_TIME
	var accent := NelvarMutation.version_color(own)
	if urgent:
		accent = URGENT

	var owners := _owners.duplicate()
	# The director has already popped the waiting turn from upcoming_owners().
	if pending:
		owners.push_front(own)

	# The key from the InputMap, as the toast has it: the two must not disagree after a rebind.
	var title := "%s — мутация" % NelvarInputLabels.key_name(&"mutate", "mutate") if pending else ""
	# Sigils stop one art pixel short of the title's dark outline.
	var sigil_limit := _text_x(title) - ART_PIXEL * 2.0
	var x := 18.0
	for i in mini(owners.size(), 5):
		# Outer edge of the sigil frame: half size, the extra pixel, the dark edge.
		var reach := ((3.0 if i == 0 else 2.0) + 3.0) * ART_PIXEL
		if i > 0 and x + reach > sigil_limit:
			break
		var color := NelvarMutation.version_color(owners[i])
		if pending and i == 0:
			color = accent.lerp(EDGE, (1.0 - cos(_pulse)) * 0.24)
		# The claimed turn is the first after a waiting one.
		var claimed := 1 if pending else 0
		if _flare > 0.0 and i == claimed:
			var left := _flare / CLAIM_FLARE
			color = color.lerp(Color.WHITE, left * (0.6 + 0.4 * sin(left * TAU * 3.0)))
		_draw_sigil(Vector2(x, 33.0), owners[i], color, i == 0)
		x += 33.0 if i == 0 else 30.0

	if pending:
		var ratio := time_left / maxf(_director.pending_duration, 0.001)
		_draw_bar(Rect2(0.0, 51.0, 36.0, 9.0), ratio, accent)
		_draw_text(title, 42.0, accent)
		if urgent:
			_draw_text("перехватят через %d с" % ceili(time_left), 9.0, URGENT)


## The small bar of the time left to choose, boxed as the meter is.
func _draw_bar(rect: Rect2, ratio: float, fill: Color) -> void:
	NelvarHudStyle.draw_box(self, rect, NelvarHudStyle.FRAME, BACK)
	var inner := rect.grow(-ART_PIXEL)
	var width := _fill_width(inner.size.x, ratio)
	if width > 0.0:
		draw_rect(Rect2(inner.position, Vector2(width, inner.size.y)), fill)


func _meter_rect() -> Rect2:
	return Rect2(0.0, 63.0, snappedf(size.x, ART_PIXEL), 15.0)


static func _fill_width(inner_width: float, ratio: float) -> float:
	return snappedf(inner_width * clampf(ratio, 0.0, 1.0), ART_PIXEL)


func _draw_sigil(center: Vector2, holder: int, color: Color, first: bool) -> void:
	var radius := 3 if first else 2
	var half_size := (radius + 1) * ART_PIXEL
	var frame := Rect2(center - Vector2.ONE * half_size, Vector2.ONE * (half_size * 2.0 + ART_PIXEL))
	draw_rect(frame.grow(ART_PIXEL), EDGE)
	if holder == _director.player_version:
		draw_rect(frame.grow(-ART_PIXEL / 2.0), Color.WHITE, false, ART_PIXEL)
	for y in range(-radius, radius + 1):
		var span := radius - absi(y)
		for x in range(-span, span + 1):
			if holder != NelvarMutation.SPONTANEOUS or absi(x) == span:
				var pos := center + Vector2(x, y) * ART_PIXEL
				draw_rect(Rect2(pos, Vector2.ONE * ART_PIXEL), color)


func _draw_text(value: String, baseline: float, color: Color) -> void:
	var font := get_theme_font("font", "Label")
	NelvarHudStyle.draw_text(self, font, Vector2(_text_x(value), baseline), value, FONT_SIZE, color,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, EDGE)


## Left edge of a right-aligned line; a line wider than the widget starts at
## its left edge instead.
func _text_x(value: String) -> float:
	var font := get_theme_font("font", "Label")
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	return maxf(snappedf(size.x - width, ART_PIXEL), 0.0)
