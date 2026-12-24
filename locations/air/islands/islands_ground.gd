class_name NelvarIslandsGround
extends NelvarGround
## The ground of the air islands for enemies: the islands (NelvarWorldData)
## with the trees (NelvarForestData) and rocks (NelvarPropData) standing on them. Nothing
## comes on Тайник's upper island nor in the sky SKY_QUIET round it (it hangs high over the
## hub: the level below does not reach it), and nobody rests on its bushes.

enum Fall { NONE, SKY }

const SKY_QUIET := 240.0

var world: NelvarWorldData
var forest: NelvarForestData
var props: NelvarPropData


func _init(world_data: NelvarWorldData, forest_data: NelvarForestData,
		prop_data: NelvarPropData) -> void:
	world = world_data
	forest = forest_data
	props = prop_data
	spawn_position = world.spawn_position


## Off the islands is the sky. The brinks (EDGE_LAYER) stop enemies that
## walk; one that gets past them (a Runner's dash) falls, one that flies (a Butterfly)
## crosses it.
func fall_at(point: Vector2) -> int:
	return Fall.NONE if world.is_walkable(point) else Fall.SKY


## Anywhere: a hopper that jumps at a brink bounces off it.
func is_safe_landing(_point: Vector2) -> bool:
	return true


## The nearest shore: everywhere a push can send the player into the sky.
func nearest_drop(point: Vector2, reach: float) -> Vector2:
	return world.nearest_border(point, reach)


## The sky round the islands: 0 on land, else how far the nearest shore is (`reach` when
## none is nearer).
func sky_gap(point: Vector2, reach: float) -> float:
	if world.is_walkable(point) or _by_upper_island(point):
		return 0.0
	var border := world.nearest_border(point, reach)
	return reach if border == Vector2.INF else point.distance_to(border)


## The island the point is on (its id), -1 over the sky.
func island_at(point: Vector2) -> int:
	return world.island_at(point)


## The middle of island `id`.
func island_center(id: int) -> Vector2:
	return world.islands[id].center


## On the land, `radius` clear of every shore.
func is_firm(point: Vector2, radius: float) -> bool:
	return world.is_firm(point, radius)


## The bushes.
func resting_spots(point: Vector2, radius: float) -> PackedVector2Array:
	var spots := PackedVector2Array()
	var reach := radius * radius
	var sky := world.cache.sky if world.cache != null else -1
	for prop in props.props:
		if prop.kind == NelvarPropData.Kind.BUSH and prop.island_id != sky \
				and prop.position.distance_squared_to(point) <= reach:
			spots.append(prop.position)
	return spots


## On an island, away from its shore, the trunks and the rocks.
func can_spawn_at(point: Vector2, radius: float) -> bool:
	return not _by_upper_island(point) and world.has_clearance(point, radius) and forest.has_clearance(point, radius) \
		and props.has_clearance(point, radius)


## Near Тайник's upper island (none on a map without it).
func _by_upper_island(point: Vector2) -> bool:
	if world.cache == null:
		return false
	var sky := world.islands[world.cache.sky]
	return point.distance_to(sky.center) < sky.radius * 1.1 + SKY_QUIET
