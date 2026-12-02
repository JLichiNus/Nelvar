@abstract
class_name NelvarEarthData
extends NelvarGround
## An earth map: a floor of a bent oval (valley) with ponds, trails, clearings and the
## things that stand on it. A map's data extends it (NelvarThicketData); the map's
## generator fills it, its ground shader and painter (NelvarEarthPainter) draw it. It is
## the enemies' ground (NelvarGround): a map adds its drops and where a hopper may land.

## World units per art pixel, as on the air map.
const PIXEL := NelvarPixelArt.PIXEL

## What a thing is, on every earth map (an enum can't grow in a subclass, so the maps'
## kinds are all here). Rocks and statues are the earth's own (NelvarEarthPainter); the
## rest are the giant forest's (NelvarThicketData, NelvarThicketPainter).
enum Kind { ROCK, STATUE, REEDS, LILY,
	ACORN, GIANT_MUSHROOM, GRASS_BLADES, CLOVER, GIANT_FLOWER, LEAF, TWIG, SHELL, FEATHER, DEW,
	AMBER, BONES, RIB }


class Clearing:
	var center: Vector2
	var radius: float


## Anything placed on the floor. The position is the ground origin: it drives Y-sorting
## and the collider's centre.
class Thing:
	var id := 0
	var kind := Kind.ROCK
	## Look variant.
	var variant := 0
	var position := Vector2.ZERO
	## Half-width of the footprint.
	var radius := 16.0
	## Long things: length (and height).
	var size := Vector2.ZERO
	var solid := false
	var appearance_seed := 0
	## Moss on rocks, a statue facing left, a flower on a lily.
	var accent := false

	## Collision ellipse half-axes of solid things.
	func footprint() -> Vector2:
		match kind:
			Kind.ROCK:
				return Vector2(radius, radius * 0.56)
			Kind.STATUE:
				return Vector2(radius * 1.45, radius * 0.62)
		return Vector2(radius, radius)

	## Distance used to keep things apart: the larger half-axis of the footprint.
	func spread() -> float:
		var axes := footprint()
		return maxf(axes.x, axes.y)


var world_seed := 0
var valley := NelvarRadial.new()
var boundary := PackedVector2Array()
var ponds: Array[NelvarRadial] = []
var pond_polygons: Array[PackedVector2Array] = []
var trails: Array[NelvarTrail] = []
var clearings: Array[Clearing] = []
var things: Array[Thing] = []

const _TRAIL_CELL := 128.0
## Cell -> trail segments [a, b, half width] passing near it.
var _trail_grid := {}


func count(kind: Kind) -> int:
	var total := 0
	for thing in things:
		if thing.kind == kind:
			total += 1
	return total


## Ground one can stand on: inside the floor and out of the ponds (with `margin` to spare).
func is_open_ground(point: Vector2, margin: float = 0.0) -> bool:
	if valley.signed_distance(point) < margin:
		return false
	return pond_depth(point) < -margin


## Signed distance into the nearest pond: positive in the water.
func pond_depth(point: Vector2) -> float:
	var best := -INF
	for pond in ponds:
		if point.distance_squared_to(pond.center) > pow(pond.reach() + 400.0, 2.0):
			continue
		best = maxf(best, pond.signed_distance(point))
	return best


func distance_to_trails(point: Vector2) -> float:
	var best := INF
	for trail in trails:
		best = minf(best, trail.distance_to(point))
	return best


## Like distance_to_trails, but only sees trails within about a hundred units (INF
## further away); fast, for placement checks.
func trail_clearance(point: Vector2) -> float:
	var best := INF
	for segment: Array in _trail_grid.get(Vector2i((point / _TRAIL_CELL).floor()), []):
		var closest := Geometry2D.get_closest_point_to_segment(point, segment[0], segment[1])
		best = minf(best, point.distance_to(closest) - segment[2])
	return best


func index_trails() -> void:
	_trail_grid.clear()
	for trail in trails:
		for i in trail.points.size() - 1:
			var a := trail.points[i]
			var b := trail.points[i + 1]
			# Each segment is listed in every cell within a cell of its bounds.
			var from := Vector2i((a.min(b) / _TRAIL_CELL).floor()) - Vector2i.ONE
			var to := Vector2i((a.max(b) / _TRAIL_CELL).floor()) + Vector2i.ONE
			for y in range(from.y, to.y + 1):
				for x in range(from.x, to.x + 1):
					var key := Vector2i(x, y)
					if not _trail_grid.has(key):
						_trail_grid[key] = []
					_trail_grid[key].append([a, b, trail.half_width])


## Free ground for a body of `radius`: on the floor, out of the water and clear
## of trunks, rocks and other solid things. The enemy spawner uses it too.
func has_clearance(point: Vector2, radius: float) -> bool:
	return is_open_ground(point, radius) and not hits_solid(point, radius)


## Free ground for a new enemy (NelvarGround): what has_clearance says.
func can_spawn_at(point: Vector2, radius: float) -> bool:
	return has_clearance(point, radius)


## Called once the things are final: numbers them and indexes the solid ones. The trails
## are indexed (index_trails) by the generator as soon as they are laid: placing things asks
## trail_clearance.
func finish() -> void:
	index_things(things)
