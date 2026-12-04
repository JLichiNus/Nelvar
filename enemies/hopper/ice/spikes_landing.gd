class_name NelvarSpikesLanding
extends NelvarHopperLanding
## The ice hopper's landing: a volley of ice shards (NelvarIceSpikes) bursts out of the
## landing point and flies off every way, along the rays of its mark, a star of frost; a
## shard hurts a player on foot it meets.
## On thin ice the landing also cracks it (NelvarIceHazards.enemies(), any landing).

const SPIKES := preload("res://enemies/hopper/ice/ice_spikes.gd")

@export var mark_color := Color(0.55, 0.82, 1.0, 1.0)
@export var damage: float = 8.0
@export var spike_count: int = 8
@export var spike_speed: float = 260.0
## How far a shard flies.
@export var spike_reach: float = 300.0


func _init() -> void:
	radius = 48.0
	max_active = 4
	group = &"hopper_spikes"


func mark(hopper: NelvarHopper, point: Vector2, lead: float) -> Node2D:
	return NelvarHopperMark.spawn(hopper.get_parent(), point, NelvarHopperMark.Style.FROST,
		radius, mark_color, lead)


func land(hopper: NelvarHopper, point: Vector2) -> void:
	var spikes: NelvarIceSpikes = SPIKES.new()
	spikes.damage = damage
	spikes.count = spike_count
	spikes.speed = spike_speed
	spikes.reach = spike_reach
	spikes.add_to_group(group)
	hopper.get_parent().add_child(spikes)
	spikes.global_position = (point / NelvarHopperMark.TEXEL).round() * NelvarHopperMark.TEXEL
