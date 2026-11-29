class_name NelvarCraterLayout
extends RefCounted
## The volcano's generator, lowest layer: the working state every stage shares (the
## config, the data being made, the grid things are filed by), points of the rim and the
## rules for placing things on it. The stages build on it in the order they run:
## NelvarCraterRimStage (the lake, the rim, the roads), NelvarCraterThingStage (geysers,
## fumaroles, rocks, crystals, snags, plants), then NelvarCraterGenerator (generate()).
## The floes are laid by NelvarCraterFloes.

const GRID := 160.0

var _config: NelvarCraterConfig
var _data: NelvarCraterData
var _grid := {}


## A point of the rim: `across` 0 at the shore, 1 at the edge.
func _rim_point(angle: float, across: float) -> Vector2:
	var shore := _data.lake.radius_at(angle)
	return _data.vent + Vector2.from_angle(angle) * (shore + _data.rim_width_at(angle) * across)


# --- Placement rules ------------------------------------------------------------

func _add(thing: NelvarFireData.Thing) -> void:
	_data.things.append(thing)
	var cell := Vector2i((thing.position / GRID).floor())
	if not _grid.has(cell):
		_grid[cell] = []
	_grid[cell].append(thing)


func _nearby(point: Vector2, reach: float) -> Array:
	var result := []
	var from := Vector2i(((point - Vector2.ONE * reach) / GRID).floor())
	var to := Vector2i(((point + Vector2.ONE * reach) / GRID).floor())
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			result.append_array(_grid.get(Vector2i(x, y), []))
	return result


## Shared rules for anything on the rim. `trail_gap` is the free ground kept
## beside roads (negative: none), `lava_gap` the ground kept from lava. Solid things keep
## a passage between each other; the ring road keeps the way round free of them.
func _fits(point: Vector2, radius: float, solid: bool, trail_gap: float, lava_gap: float,
		plant_spacing: float = 0.7) -> bool:
	if _data.rim_depth(point) < radius + (18.0 if solid else 10.0):
		return false
	if _data.lava_depth(point) > -(radius + lava_gap):
		return false
	var spawn_gap := _config.spawn_clearance if solid else 50.0
	if point.distance_to(_data.spawn_position) < spawn_gap + radius:
		return false
	for geyser in _data.geysers:
		if point.distance_to(geyser.position) < geyser.radius + radius + (40.0 if solid else 16.0):
			return false
	if trail_gap >= 0.0 and _data.flow_clearance(point) < radius + trail_gap:
		return false
	for other: NelvarFireData.Thing in _nearby(point, 200.0):
		var distance := point.distance_to(other.position)
		if other.solid and solid:
			if distance < radius + other.spread() + _config.passage_width:
				return false
		elif other.solid or solid:
			if distance < (radius + other.spread()) * 0.85:
				return false
		elif distance < (radius + other.radius) * plant_spacing:
			return false
		if other.crown_hides(point, radius * 0.3):
			return false
	return true


## A random point of the rim.
func _random_ground(rng: RandomNumberGenerator) -> Vector2:
	return _rim_point(rng.randf() * TAU, rng.randf_range(0.06, 0.94))
