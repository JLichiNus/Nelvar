class_name NelvarWorldData
extends RefCounted
## Authoritative geometry shared by generation, rendering and physics.

## Shores and bridge sides sit on their own physics layer (NelvarGround.EDGE_LAYER): they
## stop enemies but not the player, who can walk off them and fall into the clouds
## (islands_main.gd).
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


class Bridge:
	var island_a: int
	var island_b: int
	var start: Vector2
	var finish: Vector2
	var width: float
	var polygon: PackedVector2Array
	var bounds: Rect2


class Border:
	var start: Vector2
	var finish: Vector2
	var shore: bool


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


class Chunk:
	var rect: Rect2
	var depth: int
	var children: Array[Chunk] = []
	var island_ids: Array[int] = []
	var bridge_ids: Array[int] = []
	var ground_polygons: Array[PackedVector2Array] = []
	var ground_ids: Array[int] = []
	var bridge_polygons: Array[PackedVector2Array] = []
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
var bridges: Array[Bridge] = []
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


## The island the point is on (its id), or -1 on a bridge or over the sky.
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
	for id in chunk.bridge_ids:
		if in_polygon(point, bridges[id].polygon):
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


## The closest point of a border (a shore, a bridge side) within `reach` of the point, or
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
