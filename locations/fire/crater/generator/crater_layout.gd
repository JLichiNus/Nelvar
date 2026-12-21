class_name NelvarCraterLayout
extends RefCounted
## The volcano's generator, lowest layer: the working state every stage shares (the
## config, the data being made, the grid things are filed by), points of the rim and the
## rules for placing things on it, and on the broad floes. The stages build on it in the order they run:
## NelvarCraterRimStage (the lake, the rim, the roads), NelvarCraterThingStage (geysers,
## fumaroles, rocks, crystals, snags, plants), then NelvarCraterGenerator (generate()).
## The floes are laid by NelvarCraterFloes.

const GRID := 160.0

var _config: NelvarCraterConfig
var _data: NelvarCraterData
var _grid := NelvarPointGrid.new(GRID)


## A point of the rim: `across` 0 at the shore, 1 at the edge.
func _rim_point(angle: float, across: float) -> Vector2:
	var shore := _data.lake.radius_at(angle)
	return _data.vent + Vector2.from_angle(angle) * (shore + _data.rim_width_at(angle) * across)


# --- Placement rules ------------------------------------------------------------

func _add(thing: NelvarFireData.Thing) -> void:
	_data.things.append(thing)
	_grid.add(thing, thing.position)


## Shared rules for anything on the rim. `trail_gap` is the free ground kept
## beside roads (negative: none), `lava_gap` the ground kept from lava. Solid things keep
## a passage between each other; the ring road keeps the way round free of them.
func _fits(point: Vector2, radius: float, solid: bool, trail_gap: float, lava_gap: float,
		plant_spacing: float = 0.7) -> bool:
	if _data.rim_depth(point) < radius + (18.0 if solid else 10.0):
		return false
	if _data.lava_depth(point) > -(radius + lava_gap):
		return false
	# The Fire Giant's lair: nothing solid in the ground before it, nothing at all where it lies.
	var lair := _data.giant_lair
	if lair != null and ((solid and lair.covers(point, radius)) or point.distance_to(lair.rest) < 90.0 + radius):
		return false
	var spawn_gap := _config.spawn_clearance if solid else 50.0
	if point.distance_to(_data.spawn_position) < spawn_gap + radius:
		return false
	for geyser in _data.geysers:
		if point.distance_to(geyser.position) < geyser.radius + radius + (40.0 if solid else 16.0):
			return false
	if trail_gap >= 0.0 and _data.flow_clearance(point) < radius + trail_gap:
		return false
	for other: NelvarFireData.Thing in _grid.nearby(point, 200.0):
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


# --- Broad floes ----------------------------------------------------------------

## The broad floes in a random order: they never sink, so Линька, the marks, the nests and the
## lava bubbles may stand on them as on the rim (and float with them: their points are where
## they are while the floe rests at its place).
func _broad_floes(rng: RandomNumberGenerator) -> Array[NelvarCraterData.Isle]:
	var found: Array[NelvarCraterData.Isle] = []
	for floe in _data.floes:
		if floe.broad and not floe.sinks():
			found.append(floe)
	NelvarVersionMarkPlaces.shuffle(found, rng)
	return found


## How far in from the edge of `floe` a point lies, the floe at its place: the nearest of
## its outline (the measure along the ray from its place overstates it by a lobe); negative
## off it.
func _floe_inset(floe: NelvarCraterData.Isle, point: Vector2) -> float:
	var local := point - floe.center
	var best := floe.signed_distance(local)
	if best <= 0.0:
		return best
	var outline := floe.outline
	var count := outline.size()
	# A side whose end lies further than `best` and a side's length cannot come nearer.
	var side := floe.outer * TAU / count + 1.0
	for i in count:
		if local.distance_squared_to(outline[i]) > (best + side) * (best + side):
			continue
		var near := Geometry2D.get_closest_point_to_segment(local, outline[i], outline[(i + 1) % count])
		best = minf(best, local.distance_to(near))
	return best


## A random point of `floe` at least `inset` in from its edge, or INF when `tries` miss.
func _floe_point(rng: RandomNumberGenerator, floe: NelvarCraterData.Isle, inset: float, tries: int = 12) -> Vector2:
	for _try in tries:
		var angle := rng.randf() * TAU
		var reach := floe.radius_at(angle) - inset
		if reach <= 0.0:
			continue
		var point := floe.center + Vector2.from_angle(angle) * reach * sqrt(rng.randf())
		if _floe_inset(floe, point) >= inset:
			return point
	return Vector2.INF


## `a` and `b` taken in turn, either first (the rest of the longer one after): places on the
## rim and on the floes, each as likely to come first.
static func _interleave(a: Array, b: Array, rng: RandomNumberGenerator) -> Array:
	if rng.randf() < 0.5:
		var swap := a
		a = b
		b = swap
	var result := []
	for i in maxi(a.size(), b.size()):
		if i < a.size():
			result.append(a[i])
		if i < b.size():
			result.append(b[i])
	return result
