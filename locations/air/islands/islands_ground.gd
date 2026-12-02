class_name NelvarIslandsGround
extends NelvarGround
## The ground of the air islands for enemies: the islands and bridges (NelvarWorldData)
## with the trees (NelvarForestData) and rocks (NelvarPropData) standing on them.

enum Fall { NONE, SKY }

var world: NelvarWorldData
var forest: NelvarForestData
var props: NelvarPropData


func _init(world_data: NelvarWorldData, forest_data: NelvarForestData,
		prop_data: NelvarPropData) -> void:
	world = world_data
	forest = forest_data
	props = prop_data
	spawn_position = world.spawn_position


## Off the islands and bridges is the sky. Enemies never get there: the brinks
## (EDGE_LAYER) stop them.
func fall_at(point: Vector2) -> int:
	return Fall.NONE if world.is_walkable(point) else Fall.SKY


## Anywhere: a hopper that jumps at a brink bounces off it.
func is_safe_landing(_point: Vector2) -> bool:
	return true


## On an island or a bridge, away from its brinks, the trunks and the rocks.
func can_spawn_at(point: Vector2, radius: float) -> bool:
	return world.has_clearance(point, radius) and forest.has_clearance(point, radius) \
		and props.has_clearance(point, radius)
