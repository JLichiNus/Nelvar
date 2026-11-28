@abstract
class_name NelvarFireData
extends NelvarGround
## A fire map: ground of ash and basalt (basin) with lava lakes, roads of cooled lava,
## fumarole fields under smoke, and what stands on it: burnt trees, boulders, crystals,
## vents and the few plants that live in the heat. A map's data extends it
## (NelvarCraterData); the map's generator fills it, its ground shader and painter
## (NelvarFirePainter) draw it. It is the enemies' ground (NelvarGround): a map adds
## its drops.
##
## Lava stops whoever walks (physics layer 7, «Lava»); the flying player passes over it,
## and whoever comes down in it burns.

## World units per art pixel, as on the other maps.
const PIXEL := NelvarPixelArt.PIXEL
## Physics layer 7 ("Lava"): stops the walking player; the flight passes over it.
const LAVA_LAYER := 64
const LAVA_LAYER_NUMBER := 7

enum Kind { TREE, SNAG, ROCK, CRYSTALS, VENT, EMBER_GRASS, ASH_FLOWER, SHRUB }
## Burnt trees and the one that lives in the heat.
enum Species { CHARRED, SMOULDERING, ASHEN, EMBERLEAF }
## Look of a rock (Thing.variant of Kind.ROCK): bare basalt, a cap of ash, glowing cracks.
enum Stone { PLAIN, ASHEN, EMBER }


## Anything standing on the ground. The position is the ground origin: it drives
## Y-sorting and the collider's centre.
class Thing:
	var id := 0
	var kind := Kind.ROCK
	## Species for trees, look variant for other kinds.
	var variant := 0
	var position := Vector2.ZERO
	## Trees: trunk radius. Others: half-width of the footprint.
	var radius := 16.0
	## Trees: reach of the branches and total height.
	var size := Vector2.ZERO
	var solid := false
	var appearance_seed := 0
	## Trees: still smouldering (smoke from the top). Vents: a big one.
	var accent := false

	## Collision ellipse half-axes of solid things (trees and snags use a circle).
	func footprint() -> Vector2:
		match kind:
			Kind.ROCK:
				return Vector2(radius, radius * 0.56)
			Kind.CRYSTALS:
				return Vector2(radius, radius * 0.6)
			Kind.VENT:
				return Vector2(radius, radius * 0.5)
		return Vector2(radius, radius)

	## Distance used to keep things apart: the larger half-axis of the footprint.
	func spread() -> float:
		var axes := footprint()
		return maxf(axes.x, axes.y)

	func crown_center() -> Vector2:
		return position + Vector2(0.0, -size.y * 0.66)

	func crown_axes() -> Vector2:
		return Vector2(size.x, size.y * 0.36)

	## True when the point lies under this tree's branches and behind the tree (so they
	## would hide whatever stands there).
	func crown_hides(point: Vector2, margin: float = 0.0) -> bool:
		if kind != Kind.TREE or point.y >= position.y:
			return false
		return ((point - crown_center()) / (crown_axes() + Vector2.ONE * margin)).length_squared() < 1.0

	func is_plant() -> bool:
		return kind in [Kind.EMBER_GRASS, Kind.ASH_FLOWER, Kind.SHRUB]


var world_seed := 0
## The walkable basin: the foot of the ridges is its outline.
var basin := NelvarRadial.new()
var boundary := PackedVector2Array()
var lakes: Array[NelvarRadial] = []
var lake_polygons: Array[PackedVector2Array] = []
## Roads of cooled lava.
var flows: Array[NelvarTrail] = []
## Fumarole fields: smoke banks gather over them; centre and radius (z).
var smoke_banks: Array[Vector3] = []
var things: Array[Thing] = []

const _GRID := 192.0
const _CELL := 128.0
var _solid_grid := {}
## Cell -> flow segments [a, b, half width] passing near it.
var _flow_grid := {}


func count(kind: Kind) -> int:
	var total := 0
	for thing in things:
		if thing.kind == kind:
			total += 1
	return total


## How deep the point lies in lava, world units: positive in a lake, negative on the
## ground (how far to the nearest lava within a couple of hundred units; -1000 further
## away). A map with other lava overrides it.
func lava_depth(point: Vector2) -> float:
	var best := -1000.0
	for lake in lakes:
		if point.distance_squared_to(lake.center) > pow(lake.reach() + 400.0, 2.0):
			continue
		best = maxf(best, lake.signed_distance(point))
	return best


## Ground one can stand on: in the basin and out of the lava (with `margin` to spare).
func is_open_ground(point: Vector2, margin: float = 0.0) -> bool:
	if basin.signed_distance(point) < margin:
		return false
	return lava_depth(point) <= -margin


## Where a hopper may come down (NelvarHopper asks before it jumps).
func is_safe_landing(point: Vector2) -> bool:
	return is_open_ground(point, 22.0)


func distance_to_flows(point: Vector2) -> float:
	var best := INF
	for flow in flows:
		best = minf(best, flow.distance_to(point))
	return best


## Like distance_to_flows, but only sees flows within about a hundred units (INF
## further away); fast, for placement checks.
func flow_clearance(point: Vector2) -> float:
	var best := INF
	for segment: Array in _flow_grid.get(_cell(point), []):
		var closest := Geometry2D.get_closest_point_to_segment(point, segment[0], segment[1])
		best = minf(best, point.distance_to(closest) - segment[2])
	return best


## Free ground for a body of `radius`: in the basin, out of the lava and clear of trunks, rocks and other solid things. The enemy spawner uses it too.
func has_clearance(point: Vector2, radius: float) -> bool:
	if not is_open_ground(point, radius):
		return false
	var cell := Vector2i((point / _GRID).floor())
	for y in range(cell.y - 1, cell.y + 2):
		for x in range(cell.x - 1, cell.x + 2):
			for thing: Thing in _solid_grid.get(Vector2i(x, y), []):
				if ((point - thing.position) / (thing.footprint() + Vector2.ONE * radius)).length_squared() < 1.0:
					return false
	return true


## Free ground for a new enemy (NelvarGround): what has_clearance says.
func can_spawn_at(point: Vector2, radius: float) -> bool:
	return has_clearance(point, radius)


func _cell(point: Vector2) -> Vector2i:
	return Vector2i((point / _CELL).floor())


func index_flows() -> void:
	_flow_grid.clear()
	for flow in flows:
		for i in flow.points.size() - 1:
			var a := flow.points[i]
			var b := flow.points[i + 1]
			var from := _cell(a.min(b)) - Vector2i.ONE
			var to := _cell(a.max(b)) + Vector2i.ONE
			for y in range(from.y, to.y + 1):
				for x in range(from.x, to.x + 1):
					var key := Vector2i(x, y)
					if not _flow_grid.has(key):
						_flow_grid[key] = []
					_flow_grid[key].append([a, b, flow.half_width])


## Called once the things are final: numbers them and indexes the solid ones.
func finish() -> void:
	index_flows()
	_solid_grid.clear()
	for i in things.size():
		var thing := things[i]
		thing.id = i
		if not thing.solid:
			continue
		var reach := thing.spread()
		var from := Vector2i(((thing.position - Vector2.ONE * reach) / _GRID).floor())
		var to := Vector2i(((thing.position + Vector2.ONE * reach) / _GRID).floor())
		for y in range(from.y, to.y + 1):
			for x in range(from.x, to.x + 1):
				var key := Vector2i(x, y)
				if not _solid_grid.has(key):
					_solid_grid[key] = []
				_solid_grid[key].append(thing)
