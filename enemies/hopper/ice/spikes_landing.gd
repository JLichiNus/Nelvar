class_name NelvarSpikesLanding
extends NelvarHopperLanding
## The ice hopper's landing: a ring of sharp ice spikes shoots up from the floor round it
## (NelvarIceSpikes) and hurts a player on foot inside it once. Its mark is a star of frost.
## On thin ice the landing also cracks it (NelvarIceHazards.enemies(), any landing).

const SPIKES := preload("res://enemies/hopper/ice/ice_spikes.gd")

@export var mark_color := Color(0.55, 0.82, 1.0, 1.0)
@export var damage: float = 8.0
@export var spike_count: int = 8
@export var stand_time: float = 0.6


func _init() -> void:
	radius = 48.0
	max_active = 4
	group = &"hopper_spikes"


func mark(hopper: NelvarHopper, point: Vector2, lead: float) -> Node2D:
	return NelvarHopperMark.spawn(hopper.get_parent(), point, NelvarHopperMark.Style.FROST,
		radius, mark_color, lead)


func land(hopper: NelvarHopper, point: Vector2) -> void:
	var spikes: NelvarIceSpikes = SPIKES.new()
	spikes.radius = radius
	spikes.damage = damage
	spikes.count = spike_count
	spikes.stand_time = stand_time
	spikes.add_to_group(group)
	hopper.get_parent().add_child(spikes)
	spikes.global_position = (point / NelvarHopperMark.TEXEL).round() * NelvarHopperMark.TEXEL
