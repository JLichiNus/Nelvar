class_name NelvarWorldData
extends RefCounted
## Authoritative geometry shared by generation, rendering and physics.

## Shores sit on their own physics layer (NelvarGround.EDGE_LAYER): they stop enemies but
## not the player, who can walk off them and fall into the clouds (islands_main.gd).
const EDGE_LAYER := NelvarGround.EDGE_LAYER
## See in_polygon(): across the (+x, +y) way Geometry2D.is_point_in_polygon looks.
const RAY_NUDGE := Vector2(0.01, -0.01)

class Island:
	var id: int
	var large: bool
	var center: Vector2
	var radius: float
	var polygon: PackedVector2Array
	var bounds: Rect2


## Two islands joined by a pair of geysers (NelvarGeyser; NelvarWorldGenerator._link_between):
## the one on island_a at `start` throws the Wanderer to `landing_b` on island_b, the one on
## island_b at `finish` throws back to `landing_a`. Each landing lies a little inland of the
## other end's geyser, on the line between the islands' middles.
class Link:
	var island_a: int
	var island_b: int
	var start: Vector2
	var finish: Vector2
	var landing_a: Vector2
	var landing_b: Vector2

	## The geyser on island `id` (one of the two), and where a throw to `id` lands.
	func geyser_on(id: int) -> Vector2:
		return start if id == island_a else finish

	func landing_on(id: int) -> Vector2:
		return landing_a if id == island_a else landing_b

	func joins(id: int) -> bool:
		return id == island_a or id == island_b

	## The island across from `id`.
	func other(id: int) -> int:
		return island_b if id == island_a else island_a


## A piece of a shore.
class Border:
	var start: Vector2
	var finish: Vector2


## The Sky Jelly's lair (NelvarWorldGenerator._jelly_lair): a clearing on the large island
## farthest from the start, firm all round, kept free of trees and rocks.
class JellyLair:
	var island_id: int
	## The clearing's middle and how far it is clear.
	var clearing: Vector2
	var radius: float
	var appearance_seed: int


## Линька (GDD §3.6, NelvarPropGenerator.place_shed()): a cloud ray's cast skin lying over a
## few stones, and the circle before it (south) where the Wanderer sheds.
class Shed:
	var island_id: int
	## The skin's front edge, middle (it lies north of it), and the circle's middle.
	var skin: Vector2
	var spot: Vector2
	var radius := 40.0
	var appearance_seed: int


## A Version Mark (GDD §3.7, NelvarPropGenerator.place_marks()): where one version of the
## Wanderer touched the islands; at most one on an island.
class Mark:
	var island_id: int
	## NelvarMutation.Version.
	var version := 0
	var spot: Vector2
	var radius := 40.0
	var appearance_seed: int


## A nest (GDD §3.8, NelvarPropGenerator.place_nests()): where one kind of the islands'
## enemies comes from.
class Nest:
	enum Kind { MOSQUITO, RUNNER }
	var kind := Kind.MOSQUITO
	var island_id: int
	## The body's middle on the grass.
	var spot: Vector2
	var radius := 40.0
	var appearance_seed: int


## Тайник (GDD §3.9, NelvarIslandsCacheStage): «Остров-свирель». A hub island with a dead vent
## in its middle and three side holes on its edge, each a geyser facing one of three stone
## islands round it; on each stone island a plug stone in its pit and one or two slits that
## throw stones (and the Wanderer) to another island. The three plugs in the holes, the vent
## blows a column up to the upper island, out past the map: the Источник and two Линьки.
class Cache:
	## A slit in the rock of a stone island: it throws what stands in it to `landing`, on
	## island `target` (the hub, another stone island, or one out of the cluster: a dead end).
	class Slit:
		var island: int
		var spot: Vector2
		var target: int
		var landing: Vector2

	var hub: int
	## The stone islands, hole i facing stones[i]; its plug stone lies in homes[i] at first.
	var stones: Array[int] = []
	var sky: int
	var vent: Vector2
	## The holes on the hub's edge (geysers), and where hole i throws, on stones[i].
	var holes := PackedVector2Array()
	var hole_landings := PackedVector2Array()
	## The earth spouts round the vent (NelvarEarthSpout): a plug stone in each wakes it.
	var sockets := PackedVector2Array()
	var homes := PackedVector2Array()
	var slits: Array[Slit] = []
	## The upper island (high over the hub: drawn north of the vent): where the column sets one
	## down (straight over the vent), the Источник, its two Линьки, and where the vent sets one
	## down on the hub coming back.
	var arrival: Vector2
	var spring: Vector2
	var spring_radius := 44.0
	var sheds: Array[Shed] = []
	var back: Vector2
	## The upper island's shadow on the hub, straight under it.
	var shadow: Vector2
	var appearance_seed: int
	## Kept clear of trees, rocks and bushes: a lane from `lane_from[i]` to `lane_to[i]`,
	## `lane_width[i]` either side of it.
	var lane_from := PackedVector2Array()
	var lane_to := PackedVector2Array()
	var lane_width := PackedFloat32Array()

	## True for the islands of the cluster and the upper one.
	func owns(island_id: int) -> bool:
		return island_id == hub or island_id == sky or stones.has(island_id)

	func keep(from: Vector2, to: Vector2, width: float) -> void:
		lane_from.append(from)
		lane_to.append(to)
		lane_width.append(width)

	## True when a circle of `radius` at `point` reaches into a lane.
	func blocks(point: Vector2, radius: float) -> bool:
		for i in lane_from.size():
			var closest := Geometry2D.get_closest_point_to_segment(point, lane_from[i], lane_to[i])
			if point.distance_to(closest) < lane_width[i] + radius:
				return true
		return false

	## The slits on island `island_id`.
	func slits_on(island_id: int) -> Array[Slit]:
		var result: Array[Slit] = []
		for slit in slits:
			if slit.island == island_id:
				result.append(slit)
		return result

	## Throws the stone from stones[i]'s pit needs to reach the hub by the slits (the fewest),
	## or -1 when it cannot.
	func throws_to_hub(i: int) -> int:
		var seen := {stones[i]: 0}
		var queue: Array[int] = [stones[i]]
		while not queue.is_empty():
			var island: int = queue.pop_front()
			for slit in slits_on(island):
				if seen.has(slit.target):
					continue
				seen[slit.target] = seen[island] + 1
				if slit.target == hub:
					return seen[slit.target]
				queue.append(slit.target)
		return -1


class Chunk:
	var rect: Rect2
	var depth: int
	var children: Array[Chunk] = []
	var island_ids: Array[int] = []
	var ground_polygons: Array[PackedVector2Array] = []
	var ground_ids: Array[int] = []
	var borders: Array[Border] = []

	func find_leaf(point: Vector2) -> Chunk:
		if not rect.has_point(point):
			return null
		if children.is_empty():
			return self
		for child in children:
			if child.rect.has_point(point):
				return child.find_leaf(point)
		return null


var world_seed: int
var islands: Array[Island] = []
## The geyser pairs between the islands: every island but Тайник's stone and upper ones is
## reached from the start by them.
var links: Array[Link] = []
var borders: Array[Border] = []
var root: Chunk
var leaves: Array[Chunk] = []
var bounds: Rect2
var spawn_position: Vector2
## The Sky Jelly's lair, or null where none fitted (no mini-boss on the map then).
var jelly_lair: JellyLair
## Линька; null where none fitted. Placed after the trees and the props.
var shed: Shed
## The Version Marks, one a version (fewer only when four did not fit). Placed last.
var marks: Array[Mark] = []
## The nests (GDD §3.8), each of another kind. Placed after the marks.
var nests: Array[Nest] = []
## Тайник; null on a map without one (most). Placed after the lair, before the trees.
var cache: Cache


## True when a circle of `radius` at `point` reaches within `gap` of a link's geyser or of
## where one throws: Линька and the marks keep off them.
func near_geyser(point: Vector2, radius: float, gap: float) -> bool:
	for link in links:
		for spot: Vector2 in [link.start, link.finish, link.landing_a, link.landing_b]:
			if point.distance_to(spot) < radius + gap:
				return true
	return false


## True for an island of Тайник's cluster or its upper island: Линька, the marks and the
## nests keep off them.
func in_cache(island_id: int) -> bool:
	return cache != null and cache.owns(island_id)


## The island the point is on (its id), or -1 over the sky.
func island_at(point: Vector2) -> int:
	if root == null:
		return -1
	var chunk := root.find_leaf(point)
	if chunk == null:
		return -1
	for id in chunk.island_ids:
		if in_polygon(point, islands[id].polygon):
			return id
	return -1


func is_walkable(point: Vector2) -> bool:
	if root == null:
		return false
	var chunk := root.find_leaf(point)
	if chunk == null:
		return false
	for id in chunk.island_ids:
		if in_polygon(point, islands[id].polygon):
			return true
	return false


## Geometry2D.is_point_in_polygon counts crossings on a segment to a far point past the
## polygon's (+x, +y) corner; when that segment runs through a vertex, both of its edges
## count and the answer flips (a hairline from every vertex away from that corner: a spot
## inside an island read as sky). A second ask RAY_NUDGE across the segment settles it: if
## the two disagree, a third on the other side decides.
static func in_polygon(point: Vector2, polygon: PackedVector2Array) -> bool:
	var inside := Geometry2D.is_point_in_polygon(point, polygon)
	if Geometry2D.is_point_in_polygon(point + RAY_NUDGE, polygon) == inside:
		return inside
	return Geometry2D.is_point_in_polygon(point - RAY_NUDGE, polygon)


## Like has_clearance, but checks only the borders of the leaves around the point:
## cheap enough for every physics frame. `radius` must stay below the smallest chunk
## size, so the leaves holding the corners of the surrounding square hold every border
## that can come that close.
func is_firm(point: Vector2, radius: float) -> bool:
	if not is_walkable(point):
		return false
	var seen: Array[Chunk] = []
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var leaf := root.find_leaf(point + corner * radius)
		if leaf == null or seen.has(leaf):
			continue
		seen.append(leaf)
		for border in leaf.borders:
			var closest := Geometry2D.get_closest_point_to_segment(point, border.start, border.finish)
			if point.distance_squared_to(closest) < radius * radius:
				return false
	return true


## The closest point of a shore within `reach` of the point, or
## Vector2.INF. It looks at the borders of every leaf the square round the point touches
## (a few dozen rectangles), not at all of them: a few times a second is cheap.
func nearest_border(point: Vector2, reach: float) -> Vector2:
	var best := Vector2.INF
	var best_distance := reach * reach
	var square := Rect2(point - Vector2.ONE * (reach + 1.0), Vector2.ONE * (reach + 1.0) * 2.0)
	for leaf in leaves:
		if not leaf.rect.intersects(square):
			continue
		for border in leaf.borders:
			var closest := Geometry2D.get_closest_point_to_segment(point, border.start, border.finish)
			var distance := point.distance_squared_to(closest)
			if distance <= best_distance:
				best_distance = distance
				best = closest
	return best


func has_clearance(point: Vector2, radius: float) -> bool:
	if not is_walkable(point):
		return false
	for border in borders:
		var closest := Geometry2D.get_closest_point_to_segment(
			point, border.start, border.finish
		)
		if point.distance_squared_to(closest) < radius * radius:
			return false
	return true
