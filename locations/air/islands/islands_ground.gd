class_name NelvarIslandsGround
extends NelvarGround
## The ground of the air islands for enemies: the islands (NelvarWorldData)
## with the trees (NelvarForestData) and rocks (NelvarPropData) standing on them. Nothing
## comes on Тайник's upper island nor in the sky SKY_QUIET round it (it hangs high over the
## hub: the level below does not reach it), and nobody rests on its bushes.

enum Fall { NONE, SKY }

const SKY_QUIET := 240.0
## The straight way to a mouth is looked over for sky this often (world units).
const WAY_STEP := 40.0

var world: NelvarWorldData
var forest: NelvarForestData
var props: NelvarPropData
## The island the Wanderer is on or is being carried to (follow()), and by which link one goes
## toward it from each other island: its id -> the index in world.links.
var _wanted := -1
var _ways := {}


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


## The map says where the Wanderer is, an island's id (over the sky, -1: the last one stands).
## A new one: the ways to it over the links from every island, the fewest crossings.
func follow(island: int) -> void:
	if island < 0 or island == _wanted:
		return
	_wanted = island
	_ways.clear()
	var queue: Array[int] = [island]
	while not queue.is_empty():
		var at: int = queue.pop_front()
		for i in world.links.size():
			var link := world.links[i]
			if not link.joins(at):
				continue
			var next := link.other(at)
			if next != island and not _ways.has(next):
				_ways[next] = i
				queue.append(next)


## The link (its index in world.links) that leads from the island toward the Wanderer's; -1:
## none, or it is theirs.
func way_from(island: int) -> int:
	return _ways.get(island, -1)


## The mouth of the current toward the Wanderer's island; with a bay on the straight way to
## it, the island's middle first (from there the ways to the mouths are kept clear).
func crossing(point: Vector2) -> Vector2:
	var island := world.island_at(point)
	var way := way_from(island)
	if way < 0:
		return Vector2.INF
	var mouth := world.links[way].mouth_on(island)
	var steps := ceili(point.distance_to(mouth) / WAY_STEP)
	for i in range(1, steps):
		if not world.is_walkable(point.lerp(mouth, float(i) / steps)):
			return world.islands[island].center
	return mouth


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
