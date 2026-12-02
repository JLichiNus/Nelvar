class_name NelvarDebugOutlines
extends Node2D
## A map's F3 outlines: the edges, the hazards, what moves. The map only gives the function
## that draws them on this node (paint: (NelvarDebugOutlines) -> void) through
## NelvarLocation.add_outlines(); the location shows and hides them on F3. While shown they
## are drawn anew every frame, so they follow what moves.

const Z_INDEX := 30

var _paint: Callable


func _init(paint: Callable) -> void:
	_paint = paint
	name = "Outlines"
	visible = false
	z_index = Z_INDEX


func _ready() -> void:
	# _process turns itself on at ready: off until shown.
	set_process(visible)


func set_shown(shown: bool) -> void:
	visible = shown
	set_process(shown)
	queue_redraw()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	_paint.call(self)


## A closed outline: `polygon` with its last point joined back to the first.
func draw_loop(polygon: PackedVector2Array, color: Color, width := -1.0) -> void:
	var line := polygon.duplicate()
	line.append(polygon[0])
	draw_polyline(line, color, width)
