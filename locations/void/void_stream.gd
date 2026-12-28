class_name NelvarVoidStream
extends RefCounted
## A stream of white light over one of the Void's widest gaps (NelvarVoidData.Gap.FLIGHT; GDD
## §5.1): whoever steps off the edge onto it is carried across and set down on the other
## piece, either way, so every Wanderer gets over, not only the one that flies. The islands'
## wind currents (NelvarWindCurrent) work the same way; this one is straight, joins two still
## pieces and takes nobody standing on the ground.
##
## NelvarVoidMain carries the Wanderer along it (_ride()), NelvarVoidThreads draws it.

## Half its width, and how much further out a rider is still held.
const HALF_WIDTH := 32.0
const HOLD := 10.0
## How fast it carries, and how hard it pulls a rider back to its middle (per unit off it).
const SPEED := 450.0
const CENTERING := 2.5
## It sets one down this far in from the edge (no further than the middle of the piece).
const LANDING := 44.0
## One goes the way they were moving if they moved this fast, at least this much of it along
## the stream; otherwise away from the nearer end.
const DRIFT := 60.0
const DRIFT_ALONG := 0.35

## Where it sets one down on the first piece and on the second, its way from one to the
## other and how long it is.
var from: Vector2
var to: Vector2
var way: Vector2
var length: float
## Which way it carries the Wanderer now: +1 to the second piece, -1 back, 0 nobody.
var carrying := 0.0


func _init(first: NelvarVoidData.Debris, second: NelvarVoidData.Debris) -> void:
	var edges := NelvarVoidData.crossing_points(first.position, first.world_polygon(),
		second.position, second.world_polygon())
	way = first.position.direction_to(second.position)
	from = edges[0] - way * minf(LANDING, first.position.distance_to(edges[0]))
	to = edges[1] + way * minf(LANDING, second.position.distance_to(edges[1]))
	length = from.distance_to(to)


## The streams of the route, one over each FLIGHT gap (both its pieces are always still).
static func along_route(data: NelvarVoidData) -> Array[NelvarVoidStream]:
	var streams: Array[NelvarVoidStream] = []
	for i in data.route.size() - 1:
		var here := data.debris[data.route[i]]
		if here.gap == NelvarVoidData.Gap.FLIGHT:
			streams.append(NelvarVoidStream.new(here, data.debris[data.route[i + 1]]))
	return streams


## How far along it the point is, and how far off its middle.
func locate(point: Vector2) -> Vector2:
	return Vector2((point - from).dot(way), way.cross(point - from))


## True when it takes one who is over the abyss at `point`.
func takes(point: Vector2) -> bool:
	var at := locate(point)
	return at.x > 0.0 and at.x < length and absf(at.y) < HALF_WIDTH


## Which way it carries one taken at `point` and moving at `velocity` (carrying).
func sense_at(point: Vector2, velocity: Vector2) -> float:
	var ahead := velocity.dot(way)
	if velocity.length() > DRIFT and absf(ahead) > velocity.length() * DRIFT_ALONG:
		return signf(ahead)
	return 1.0 if locate(point).x < length * 0.5 else -1.0


## True when one carried toward `sense` has come to where it sets them down.
func ends(point: Vector2, sense: float) -> bool:
	var along := locate(point).x
	return along >= length if sense > 0.0 else along <= 0.0


## True while a rider at `point` is still in it.
func holds(point: Vector2) -> bool:
	return absf(locate(point).y) < HALF_WIDTH + HOLD


## How it carries one at `point` toward `sense` (world units a second).
func flow(point: Vector2, sense: float) -> Vector2:
	return way * SPEED * sense + way.orthogonal() * locate(point).y * CENTERING
