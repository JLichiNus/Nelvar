class_name NelvarShockMark
extends NelvarRhinoMark
## The Fire Giant's ring of shock in its second phase (NelvarFireGiant): from the last blow of
## its fists a glowing ring of rubble runs outward and fades as it goes. It is the blow
## itself, not a warning: whoever it passes over on the ground is hurt.

var glow := Color(1.0, 0.86, 0.38, 1.0)
var fill := Color(1.0, 0.46, 0.1, 1.0)
var width := 28.0

var _center := Vector2.ZERO
var _radius := 0.0
var _fade := 1.0


func aim(center: Vector2, radius: float, fade: float) -> void:
	_shown = true
	_striking = 0.0
	_center = center
	_radius = radius
	_fade = clampf(fade, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	if not _shown or _radius <= 0.0:
		return
	draw_arc(_center, _radius, 0.0, TAU, 64, Color(fill, 0.42 * _fade), width)
	var bright: Array[Vector2] = []
	var dim: Array[Vector2] = []
	# Its front edge bright and doubled, the trailing edge dim.
	for ring: float in [_radius + width * 0.4, _radius + width * 0.4 - TEXEL, _radius - width * 0.4]:
		if ring <= 0.0:
			continue
		var count := ceili(TAU * ring / TEXEL)
		for i in count:
			var at := _center + Vector2.from_angle(TAU * i / count) * ring
			if ring > _radius - width * 0.2:
				bright.append(at)
			else:
				dim.append(at)
	_draw_cells(dim, Color(glow, 0.45 * _fade))
	_draw_cells(bright, Color(glow, _fade))
