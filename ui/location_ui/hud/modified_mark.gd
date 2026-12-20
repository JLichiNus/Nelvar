class_name NelvarModifiedMark
extends Control
## A small red dot in the lower left corner, under the health bar, lit while the run is modified (GameMode):
## everything on screen may have come from the console, and nothing is counted. A standard
## run has no dot. Drawn in whole art pixels (the UI is drawn at 3x), round: a 4×4
## square without its corners, in a one-pixel dark rim that keeps it seen on light ground.

const ART_PIXEL := NelvarUiStyle.ART_PIXEL
@export var color := Color(0.92, 0.16, 0.14)
@export var rim_color := Color(0.0, 0.0, 0.0, 0.55)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mode := get_node_or_null(^"/root/GameMode")
	if mode == null:
		hide()
		return
	visible = mode.modified
	mode.modified_changed.connect(func(modified: bool) -> void: visible = modified)


func _draw() -> void:
	var center := (size / 2.0 / ART_PIXEL).round() * ART_PIXEL
	_round_square(center, 6, rim_color)
	_round_square(center, 4, color)


## A square `side` art pixels wide around `center` (even: `center` is a pixel corner)
## without its corner pixels.
func _round_square(center: Vector2, side: int, fill: Color) -> void:
	var width := side * ART_PIXEL
	var top_left := center - Vector2.ONE * width / 2.0
	draw_rect(Rect2(top_left + Vector2(ART_PIXEL, 0.0), Vector2(width - ART_PIXEL * 2.0, width)), fill)
	draw_rect(Rect2(top_left + Vector2(0.0, ART_PIXEL), Vector2(width, width - ART_PIXEL * 2.0)), fill)
