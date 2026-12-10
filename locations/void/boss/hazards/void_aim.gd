class_name NelvarVoidAim
extends NelvarVoidHazard
## Where a dash is about to go: a line of light from the boss to its target that
## tightens and brightens as the wind-up ends. While it still follows the player
## it is two loose dotted lines; once `locked` it snaps into one pale line with
## chevrons racing along it. Does no harm by itself.

var from := Vector2.ZERO
var to := Vector2.ZERO
## 0..1, how close the dash is.
var charge := 0.0
var locked := false
var _locked_at := -1.0

func _step(_delta: float) -> void:
	if locked and _locked_at < 0.0:
		_locked_at = age
		NelvarVoidFx.burst(get_parent(), to, 12, PALE, 160.0, 0.35)

func _draw_glow() -> void:
	var length := from.distance_to(to)
	if length < 1.0:
		return
	var direction := from.direction_to(to)
	var side := direction.orthogonal()
	if not locked:
		var spread := (1.0 - charge) * 26.0 + 4.0
		var color := VIOLET.lerp(PALE, charge * 0.6)
		var trail := 0.0
		while trail < length:
			var pulse := 0.5 + 0.5 * sin(trail * 0.05 - age * 22.0)
			color.a = (0.2 + 0.5 * charge) * (0.5 + 0.5 * pulse)
			dot(from + direction * trail + side * spread, 3.0, color, true)
			dot(from + direction * trail - side * spread, 3.0, color, true)
			trail += 9.0
		var seek := VIOLET
		seek.a = 0.4 + 0.4 * charge
		_glow.draw_arc(to, 16.0 + 12.0 * (1.0 - charge), age * 3.0, age * 3.0 + TAU * 0.75, 18, seek, 3.0)
		return
	# Locked: no more turning. A snap of light, then chevrons racing to the target.
	var snap := clampf(1.0 - (age - _locked_at) / 0.15, 0.0, 1.0)
	var beam := PALE
	beam.a = 0.55 + 0.45 * snap
	_glow.draw_line(from, to, beam, 3.0 + 6.0 * snap)
	var haze := VIOLET
	haze.a = 0.22 + 0.2 * charge
	_glow.draw_line(from, to, haze, 16.0)
	var chevron := PALE
	var gap := 42.0
	var offset := fmod((age - _locked_at) * 900.0, gap)
	var along := offset
	while along < length:
		chevron.a = 0.5 + 0.5 * (along / length)
		var tip := from + direction * along
		_glow.draw_polyline(PackedVector2Array([tip - direction * 9.0 + side * 9.0, tip,
			tip - direction * 9.0 - side * 9.0]), chevron, 3.0)
		along += gap
	# The target: a cross that closes in.
	var size := 18.0 - 8.0 * charge
	for k in 4:
		var axis := Vector2.from_angle(PI / 4.0 + k * PI / 2.0)
		_glow.draw_line(to + axis * size, to + axis * (size + 10.0), PALE, 3.0)
	_glow.draw_arc(to, size, 0.0, TAU, 24, beam, 2.0)
