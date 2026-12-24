class_name NelvarGustLanding
extends NelvarHopperLanding
## The air hopper's landing: a little gust (NelvarHopperGust) that wanders for a few
## seconds, hurts a player it touches, bends the LMB shots that pass through it and is
## blown onto enemies by the RMB wave. Its mark is a pale blue spiral of dust.

const GUST := preload("res://enemies/hopper/air/hopper_gust.tscn")

@export var mark_color := Color(0.72, 0.9, 1.0, 1.0)


func _init() -> void:
	radius = 50.0
	max_active = 5
	group = &"hopper_gusts"


func mark(hopper: NelvarHopper, point: Vector2, lead: float) -> Node2D:
	return NelvarHopperMark.spawn(hopper.get_parent(), point, NelvarHopperMark.Style.SPIRAL,
		radius * 1.1, mark_color, lead)


func land(hopper: NelvarHopper, point: Vector2) -> void:
	var gust := GUST.instantiate() as NelvarHopperGust
	gust.ground = hopper.ground
	gust.add_to_group(group)
	gust.position = hopper.get_parent().to_local(point) if hopper.get_parent() is Node2D else point
	hopper.get_parent().add_child(gust)


func ask_looks() -> void:
	for frame in range(1, NelvarHopperGust.FRAME_COUNT):
		NelvarHopperGust.frame_texture(frame)
