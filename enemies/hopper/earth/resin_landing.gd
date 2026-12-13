class_name NelvarResinLanding
extends NelvarHopperLanding
## The earth hopper's landing: a puddle of resin (NelvarResinPuddle) that slows the player
## on foot in it and dries up after a few seconds. Its mark is a dashed ring of orange-yellow.

const PUDDLE := preload("res://enemies/hopper/earth/resin_puddle.gd")

@export var mark_color := Color(1.0, 0.66, 0.12, 1.0)
@export var slow: float = 0.55
@export var life: float = 4.0
@export var dry_time: float = 1.0


func _init() -> void:
	radius = 36.0
	max_active = 8
	group = &"hopper_resin"


func mark(hopper: NelvarHopper, point: Vector2, lead: float) -> Node2D:
	return NelvarHopperMark.spawn(hopper.get_parent(), point, NelvarHopperMark.Style.RING,
		radius, mark_color, lead)


func land(hopper: NelvarHopper, point: Vector2) -> void:
	var puddle: NelvarResinPuddle = PUDDLE.new()
	puddle.radius = radius
	puddle.slow = slow
	puddle.life = life
	puddle.dry_time = dry_time
	puddle.add_to_group(group)
	hopper.get_parent().add_child(puddle)
	puddle.global_position = (point / NelvarHopperMark.TEXEL).round() * NelvarHopperMark.TEXEL
