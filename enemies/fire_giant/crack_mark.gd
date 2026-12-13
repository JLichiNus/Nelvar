class_name NelvarCrackMark
extends NelvarRhinoMark
## Where the Fire Giant's cracks will open (NelvarFireGiant, its second phase): a chain of
## glowing dots along each, lighting up from the giant outward while they warn; then the
## lava comes out along them (NelvarLavaSplashes) and the dots go.

const GAP := 20.0

var glow := Color(1.0, 0.62, 0.2, 1.0)

## [from, to] of each crack.
var _lines: Array[PackedVector2Array] = []


func aim(lines: Array[PackedVector2Array], progress: float) -> void:
	_shown = true
	_striking = 0.0
	_lines = lines
	_progress = clampf(progress, 0.0, 1.0)
	set_process(true)
	queue_redraw()


func _draw() -> void:
	if not _shown:
		return
	var lit: Array[Vector2] = []
	var dim: Array[Vector2] = []
	for line in _lines:
		var length := line[0].distance_to(line[1])
		var count := maxi(1, floori(length / GAP))
		for i in count + 1:
			var t := float(i) / count
			var at := line[0].lerp(line[1], t)
			# The dots light from the giant outward, and flicker once lit.
			if t <= _progress * 1.3 and (int(Time.get_ticks_msec() / 90.0 + i) % 5 != 0 or _progress > 0.8):
				lit.append(at)
			else:
				dim.append(at)
	_draw_cells(dim, Color(glow, 0.35))
	_draw_cells(lit, glow)


func _process(delta: float) -> void:
	if _striking > 0.0:
		super(delta)
		return
	queue_redraw()
