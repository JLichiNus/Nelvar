class_name NelvarCaveThingStage
extends NelvarCaveLairStage
## The ice cave generator's things on the floor and the shared rules for placing them
## (on the floor, off the drops and the water, apart, a neighbour grid): the geysers'
## vents, statues in the grottos, pines and drifts on the snow, crystals, stones,
## stalagmites, blocks of ice, bones, and the creatures caught in ice flows at the foot
## of the south faces.

## How far placed things look for neighbours.
const GRID := 160.0
const PINE_TRUNK := Vector2(11.0, 16.0)
const PINE_CROWN := Vector2(40.0, 58.0)
const PINE_HEIGHT := Vector2(170.0, 240.0)
const DEAD_TRUNK := Vector2(9.0, 13.0)
const DEAD_CROWN := Vector2(28.0, 44.0)
const DEAD_HEIGHT := Vector2(120.0, 180.0)

var _grid := NelvarPointGrid.new(GRID)
## Per main hall: its centre and the radius of its free middle (Hall.arena()), see _list_arenas().
var _arena_centers := PackedVector2Array()
var _arena_radii := PackedFloat64Array()
var _arenas_ready := false


# --- Placement rules -------------------------------------------------------------------------

func _add(thing: NelvarIceData.Thing) -> void:
	_data.things.append(thing)
	_grid.add(thing, thing.position)


## Shared rules for anything standing in the cave: on the floor (`wall_gap` from the ice),
## off the drops, the water and (unless `on_ice`) the lakes; solid things keep off the
## passages' ways, the halls' middles, the start and the geysers' mouths, and keep a
## passage between each other.
func _fits(point: Vector2, radius: float, solid: bool, wall_gap: float = 4.0, on_ice: bool = false) -> bool:
	if _data.wall_depth(point) > -(radius * (0.6 if solid else 0.8) + wall_gap):
		return false
	if not _clear_of_hazards(point, radius + 24.0):
		return false
	if _data.beast_lair != null and _data.beast_lair.covers(point, radius):
		return false
	if on_ice:
		if _data.lake_depth(point) < radius + 30.0 or _data.thin_depth(point) > -(radius + 30.0):
			return false
		var lake := _data.lake_at(point)
		if lake < 0 or _data.pools[lake] != Pool.FROZEN:
			return false
	elif _data.lake_depth(point) > -(radius + 14.0):
		return false
	for geyser in _data.geysers:
		if point.distance_to(geyser.position) < geyser.mouth + radius + (40.0 if solid else 10.0):
			return false
	if solid:
		if point.distance_to(_data.spawn_position) < 180.0 + radius:
			return false
		# Only the solid things keep off the passages' ways: the dearest test, so not for the rest.
		var near := _data.passage_near(point)
		if near.x >= 0 and near.y < _data.passages[int(near.x)].half_width_at(near.z) + radius + 4.0:
			return false
		if not _arenas_ready:
			_list_arenas()
		for k in _arena_centers.size():
			if point.distance_to(_arena_centers[k]) < _arena_radii[k] + radius:
				return false
		for chasm in _data.chasms:
			for arch in chasm.arches:
				if minf(point.distance_to(arch.a), point.distance_to(arch.b)) < radius + arch.half_width + 50.0:
					return false
			for leap in chasm.leaps:
				if point.distance_to(Vector2(leap.x, leap.y)) < radius + 130.0:
					return false
		for crevasse in _data.crevasses:
			for bridge in crevasse.bridges:
				if point.distance_to(bridge.center) < radius + bridge.half_length + 50.0:
					return false
	elif point.distance_to(_data.spawn_position) < 50.0 + radius:
		return false
	for other: NelvarIceData.Thing in _grid.nearby(point, 260.0):
		var distance := point.distance_to(other.position)
		if other.solid and solid:
			var gap := _config.passage_width
			if other.is_tree() and radius > 0.0:
				gap = maxf(gap, 92.0 - other.radius - radius)
			if distance < radius + other.spread() + gap:
				return false
		elif other.solid or solid:
			if distance < (radius + other.spread()) * 0.85:
				return false
		elif distance < (radius + other.radius) * 0.8:
			return false
		if other.crown_hides(point, radius * 0.3):
			return false
	return true


## The main halls' middles for _fits(), listed at its first call: the halls are all laid
## out and zoned by then.
func _list_arenas() -> void:
	_arena_centers.clear()
	_arena_radii.clear()
	for hall in _data.halls:
		if hall.is_main():
			_arena_centers.append(hall.shape.center)
			_arena_radii.append(hall.arena())
	_arenas_ready = true


## A random point of the floor: in a hall (at `edge` 0..1 of the way out from its middle,
## or anywhere when negative) or along a passage (next to a wall when `edge` > 0.6).
func _floor_point(rng: RandomNumberGenerator, edge: float, halls_only: bool = false) -> Vector2:
	if halls_only or rng.randf() < 0.68:
		var hall := _data.halls[rng.randi_range(0, _data.halls.size() - 1)]
		var reach := sqrt(rng.randf()) if edge < 0.0 else clampf(edge + rng.randf_range(-0.12, 0.12), 0.0, 1.05)
		return hall.shape.point_at(rng.randf() * TAU, 0.0).lerp(hall.shape.center, 1.0 - reach)
	var passage := _data.passages[rng.randi_range(0, _data.passages.size() - 1)]
	var along := passage.length() * rng.randf()
	var across := rng.randf_range(-1.0, 1.0) if edge < 0.6 else (rng.randf_range(0.7, 1.1) * (-1.0 if rng.randf() < 0.5 else 1.0))
	if not passage.niches.is_empty() and rng.randf() < 0.4:
		var niche := passage.niches[rng.randi_range(0, passage.niches.size() - 1)]
		return niche.center + Vector2.from_angle(rng.randf() * TAU) * niche.axes.y * rng.randf_range(0.0, 0.6)
	return passage.point_at(along) + passage.direction_at(along).orthogonal() * passage.half_width_at(along) * across


func _thing(kind: Kind, point: Vector2, radius: float, solid: bool, rng: RandomNumberGenerator) -> NelvarIceData.Thing:
	var thing := NelvarIceData.Thing.new()
	thing.kind = kind
	thing.position = point
	thing.radius = radius
	thing.solid = solid
	thing.appearance_seed = rng.randi()
	return thing


# --- Things -----------------------------------------------------------------------------------

func _things(rng: RandomNumberGenerator) -> void:
	for geyser in _data.geysers:
		var vent := _thing(Kind.VENT, geyser.position, geyser.mouth, true, rng)
		_add(vent)
	_statues(rng)
	_sunny_things(rng)
	_crystals(rng)
	_stones(rng)
	_stalagmites(rng)
	_ice_blocks(rng)
	_bones(rng)


## Petrified creatures in the grottos.
func _statues(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.statues.x, _config.statues.y)
	var placed := 0
	for h in _data.halls.size():
		var hall := _data.halls[h]
		if placed >= wanted or hall.zone != Zone.GROTTO or h == _data.cache_hall:
			continue
		for attempt in 20:
			var radius := rng.randf_range(28.0, 36.0)
			var point := hall.shape.center + Vector2.from_angle(rng.randf() * TAU) * minf(hall.shape.axes.x, hall.shape.axes.y) * rng.randf_range(0.2, 0.5)
			var statue := _thing(Kind.STATUE, point, radius, true, rng)
			statue.accent = rng.randf() < 0.5
			if _fits(point, statue.spread(), true, 10.0):
				_add(statue)
				placed += 1
				break


## Pines on the snow of the sunny halls (off the middle), a dead tree now and then, drifts
## along the walls and in the ways out, dry grass and a few bare shrubs.
func _sunny_things(rng: RandomNumberGenerator) -> void:
	for skylight in _data.skylights:
		var hall := _data.halls[skylight.hall]
		var wanted := rng.randi_range(_config.pines_per_hall.x, _config.pines_per_hall.y)
		var grown := 0
		for attempt in 80:
			if grown >= wanted:
				break
			var point := hall.shape.point_at(rng.randf() * TAU, 0.0).lerp(hall.shape.center, 1.0 - rng.randf_range(0.45, 0.85))
			if _data.snow_depth(point) < 30.0:
				continue
			var pine := _tree(rng, Kind.PINE, point)
			if pine != null:
				pine.accent = rng.randf() < 0.5
				grown += 1
		if rng.randf() < 0.55:
			for attempt in 30:
				var point := hall.shape.point_at(rng.randf() * TAU, 0.0).lerp(hall.shape.center, 1.0 - rng.randf_range(0.4, 0.85))
				if _data.snow_depth(point) > 20.0 and _tree(rng, Kind.DEAD_TREE, point) != null:
					break
		for i in rng.randi_range(2, 4):
			for attempt in 20:
				var radius := rng.randf_range(30.0, 54.0)
				var point := hall.shape.point_at(rng.randf() * TAU, radius * 0.6 + 6.0)
				if _data.snow_depth(point) < 10.0:
					continue
				var drift := _thing(Kind.DRIFT, point, radius, true, rng)
				drift.variant = rng.randi_range(0, 2)
				drift.accent = rng.randf() < 0.5
				if _fits(point, drift.spread(), true, 0.0):
					_add(drift)
					break
		_scatter_on_snow(rng, hall, Kind.DRY_GRASS, rng.randi_range(3, 6), Vector2(10.0, 18.0), 3)
		_scatter_on_snow(rng, hall, Kind.SHRUB, rng.randi_range(1, 3), Vector2(16.0, 24.0), 2)


func _tree(rng: RandomNumberGenerator, kind: Kind, point: Vector2) -> NelvarIceData.Thing:
	var pine := kind == Kind.PINE
	var trunk := PINE_TRUNK if pine else DEAD_TRUNK
	var crown := PINE_CROWN if pine else DEAD_CROWN
	var height := PINE_HEIGHT if pine else DEAD_HEIGHT
	var scale := rng.randf()
	var tree := _thing(kind, point, lerpf(trunk.x, trunk.y, scale), true, rng)
	tree.size = Vector2(lerpf(crown.x, crown.y, scale * 0.7 + rng.randf() * 0.3),
		lerpf(height.x, height.y, scale * 0.6 + rng.randf() * 0.4))
	tree.variant = rng.randi_range(0, 2)
	if not _fits(point, tree.radius, true, tree.size.x * 0.4):
		return null
	# A crown never reaches into the wall above.
	if _data.wall_depth(tree.crown_center()) > -tree.size.x * 0.5:
		return null
	for other: NelvarIceData.Thing in _grid.nearby(point, 300.0):
		if other.kind != Kind.PINE and tree.crown_hides(other.position):
			return null
	_add(tree)
	return tree


func _scatter_on_snow(rng: RandomNumberGenerator, hall: NelvarCaveData.Hall, kind: Kind, count: int,
		radii: Vector2, variants: int) -> void:
	var placed := 0
	for attempt in count * 12:
		if placed >= count:
			break
		var point := hall.shape.point_at(rng.randf() * TAU, 0.0).lerp(hall.shape.center, 1.0 - sqrt(rng.randf()))
		var radius := rng.randf_range(radii.x, radii.y)
		if _data.snow_depth(point) < radius or not _fits(point, radius, false):
			continue
		var plant := _thing(kind, point, radius, false, rng)
		plant.variant = rng.randi_range(0, variants - 1)
		plant.accent = rng.randf() < (0.3 if kind == Kind.SHRUB else 0.5)
		_add(plant)
		placed += 1


## Crystals of every size and look, thickest along the walls and in the grottos; some
## glow and light the dark.
func _crystals(rng: RandomNumberGenerator) -> void:
	var sizes: Array[Array] = [
		[rng.randi_range(_config.large_crystals.x, _config.large_crystals.y), Vector2(28.0, 40.0),
			[Crystal.COLUMN, Crystal.CLUSTER, Crystal.FAN]],
		[rng.randi_range(_config.medium_crystals.x, _config.medium_crystals.y), Vector2(14.0, 24.0),
			[Crystal.CLUSTER, Crystal.COLUMN, Crystal.FAN, Crystal.SLAB, Crystal.SHARD]],
		[rng.randi_range(_config.small_crystals.x, _config.small_crystals.y), Vector2(6.0, 12.0),
			[Crystal.SHARD, Crystal.CLUSTER, Crystal.SLAB, Crystal.SHARD]],
	]
	# The grottos first: druses.
	for hall in _data.halls:
		if hall.zone != Zone.GROTTO:
			continue
		for k in rng.randi_range(5, 9):
			var size_index := 2 if k > 2 else (1 if k > 0 else rng.randi_range(0, 1))
			var spec: Array = sizes[size_index]
			var point := hall.shape.point_at(rng.randf() * TAU, 0.0).lerp(hall.shape.center, 1.0 - rng.randf_range(0.6, 0.95))
			if _crystal(rng, point, spec[1], spec[2], 1.6):
				spec[0] = maxi(0, int(spec[0]) - 1)
	for spec: Array in sizes:
		var placed := 0
		for attempt in int(spec[0]) * 16:
			if placed >= int(spec[0]):
				break
			var near_wall := rng.randf() < 0.75
			var point := _floor_point(rng, 0.92 if near_wall else -1.0)
			if near_wall and _data.wall_depth(point) < -70.0:
				continue
			if _crystal(rng, point, spec[1], spec[2], 1.0):
				placed += 1


func _crystal(rng: RandomNumberGenerator, point: Vector2, radii: Vector2, looks: Array, glow_boost: float) -> bool:
	var radius := rng.randf_range(radii.x, radii.y)
	var solid := radius >= 14.0
	if not _fits(point, radius, solid, 0.0):
		return false
	var crystal := _thing(Kind.CRYSTAL, point, radius, solid, rng)
	crystal.variant = looks[rng.randi_range(0, looks.size() - 1)]
	var roll := rng.randf()
	crystal.size = Vector2(NelvarCaveData.Tint.VIOLET if roll < 0.08 else (NelvarCaveData.Tint.DEEP if roll < 0.4
		else NelvarCaveData.Tint.CLEAR), 1.0 if rng.randf() < _config.glowing_share * glow_boost else 0.0)
	_add(crystal)
	return true


## Boulders and small stones (snow caps on the snow, frost caps in the dark), smooth
## stones of ice.
func _stones(rng: RandomNumberGenerator) -> void:
	var boulders := rng.randi_range(_config.boulders.x, _config.boulders.y)
	var stones := rng.randi_range(_config.stones.x, _config.stones.y)
	for spec: Array in [[boulders, Vector2(30.0, 46.0)], [stones, Vector2(10.0, 24.0)]]:
		var laid := 0
		for attempt in int(spec[0]) * 14:
			if laid >= int(spec[0]):
				break
			var radius := rng.randf_range((spec[1] as Vector2).x, (spec[1] as Vector2).y)
			var point := _floor_point(rng, 0.9 if rng.randf() < 0.7 else -1.0)
			if not _fits(point, radius, true, 0.0):
				continue
			var rock := _thing(Kind.ROCK, point, radius, true, rng)
			rock.variant = 0 if _data.snow_depth(point) > 0.0 else 1
			rock.accent = rng.randf() < 0.45
			_add(rock)
			laid += 1
	var ice_stones := rng.randi_range(_config.ice_stones.x, _config.ice_stones.y)
	var placed := 0
	for attempt in ice_stones * 14:
		if placed >= ice_stones:
			break
		var size := rng.randi_range(0, 2)
		var radius: float = [rng.randf_range(12.0, 18.0), rng.randf_range(20.0, 28.0), rng.randf_range(32.0, 46.0)][size]
		var point := _floor_point(rng, 0.8 if rng.randf() < 0.6 else -1.0)
		if not _fits(point, radius, true, 0.0):
			continue
		var stone := _thing(Kind.ICE_STONE, point, radius, true, rng)
		stone.variant = size
		stone.accent = rng.randf() < 0.5
		_add(stone)
		placed += 1


## Stalagmites under the drips: round the geysers' warmth and under the sun.
func _stalagmites(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.stalagmites.x, _config.stalagmites.y)
	var placed := 0
	for attempt in wanted * 20:
		if placed >= wanted:
			break
		var point := Vector2.INF
		var mineral := false
		if rng.randf() < 0.6 and not _data.geysers.is_empty():
			var geyser := _data.geysers[rng.randi_range(0, _data.geysers.size() - 1)]
			point = geyser.position + Vector2.from_angle(rng.randf() * TAU) * geyser.radius * rng.randf_range(0.35, 1.1)
			mineral = rng.randf() < 0.6
		elif not _data.skylights.is_empty():
			var skylight := _data.skylights[rng.randi_range(0, _data.skylights.size() - 1)]
			point = skylight.spot.point_at(rng.randf() * TAU, -rng.randf_range(0.0, 120.0))
		else:
			continue
		var radius := rng.randf_range(8.0, 20.0)
		var solid := radius >= 12.0
		if not _fits(point, radius, solid, 0.0):
			continue
		var stalagmite := _thing(Kind.STALAGMITE, point, radius, solid, rng)
		stalagmite.variant = 1 if mineral else 0
		stalagmite.size = Vector2(radius, radius * rng.randf_range(2.0, 4.6))
		_add(stalagmite)
		placed += 1


## Blocks of ice out on the frozen lakes (cover on the slippery ground) and pressure
## ridges along the walls of the cold halls.
func _ice_blocks(rng: RandomNumberGenerator) -> void:
	for l in _data.lakes.size():
		if _data.pools[l] != Pool.FROZEN:
			continue
		var lake := _data.lakes[l]
		var count := rng.randi_range(1, 2)
		var out := 0
		for attempt in count * 16:
			if out >= count:
				break
			var ridge := rng.randf() < 0.4
			var radius := rng.randf_range(30.0, 46.0) if ridge else rng.randf_range(18.0, 32.0)
			var point := lake.shape.center + Vector2.from_angle(rng.randf() * TAU) * lake.shape.axes * sqrt(rng.randf()) * 0.75
			var hides := false
			for creature in _data.frozen:
				if creature.lake == l and creature.position.distance_to(point) < creature.radius + radius + 20.0:
					hides = true
			var block := _thing(Kind.ICE_BLOCK, point, radius, true, rng)
			block.variant = NelvarIceData.Block.RIDGE if ridge else NelvarIceData.Block.CHUNK
			block.accent = true
			if not hides and _fits(point, block.spread(), true, 20.0, true):
				_add(block)
				out += 1
	for hall in _data.halls:
		if hall.zone != Zone.COLD:
			continue
		var count := rng.randi_range(2, 4)
		var placed := 0
		for attempt in count * 16:
			if placed >= count:
				break
			var ridge := rng.randf() < 0.5
			var radius := rng.randf_range(34.0, 52.0) if ridge else rng.randf_range(18.0, 36.0)
			var point := hall.shape.point_at(rng.randf() * TAU, radius * 0.7 + 10.0)
			var block := _thing(Kind.ICE_BLOCK, point, radius, true, rng)
			block.variant = NelvarIceData.Block.RIDGE if ridge else NelvarIceData.Block.CHUNK
			if _fits(point, block.spread(), true, 0.0):
				_add(block)
				placed += 1


## Bones half frozen into the floor: ribs, skulls, horns.
func _bones(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.bones.x, _config.bones.y)
	var placed := 0
	for attempt in wanted * 16:
		if placed >= wanted:
			break
		var radius := rng.randf_range(16.0, 30.0)
		var point := _floor_point(rng, -1.0)
		if _data.snow_depth(point) > -20.0 or not _fits(point, radius, false, 6.0):
			continue
		var bones := _thing(Kind.BONES, point, radius, false, rng)
		bones.variant = rng.randi_range(0, 2)
		bones.accent = rng.randf() < 0.5
		_add(bones)
		placed += 1


## Creatures caught in ice flows at the foot of the south faces: a head with open jaws, a
## paw, a tail, a wing; some heads watch.
func _embedded(rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(_config.embedded.x, _config.embedded.y)
	var placed: Array[Vector2] = []
	for attempt in wanted * 60:
		if placed.size() >= wanted:
			break
		var start := _floor_point(rng, -1.0)
		if _data.wall_depth(start) > -10.0:
			continue
		# Up to the face above.
		var base := Vector2.INF
		var point := start
		for step in 60:
			var next := point + Vector2(0.0, -4.0)
			if _data.wall_depth(next) > 0.0:
				base = point
				break
			point = next
		if not base.is_finite():
			continue
		var tall := true
		for k in range(2, 16):
			if _data.wall_depth(base + Vector2(0.0, -4.0 * k)) <= 0.0:
				tall = false
		var radius := rng.randf_range(18.0, 26.0)
		for side: float in [-1.0, 1.0]:
			if _data.wall_depth(base + Vector2(side * (radius + 10.0), -10.0)) <= 0.0:
				tall = false
		if not tall or _data.wall_depth(base + Vector2(0.0, 30.0)) > -24.0:
			continue
		# The flow bulges a few art pixels out onto the floor: the origin is its front.
		var at := base + Vector2(0.0, 18.0)
		var apart := true
		for other in placed:
			if other.distance_to(at) < 220.0:
				apart = false
		if not apart or _data.snow_depth(at) > 0.0 or not _clear_of_hazards(at, 40.0) or _data.lake_depth(at) > -30.0:
			continue
		var crowded := false
		for other: NelvarIceData.Thing in _grid.nearby(at, 120.0):
			if other.position.distance_to(at) < other.spread() + radius + 16.0:
				crowded = true
		if crowded or at.distance_to(_data.spawn_position) < 200.0 or _near_lair(at, 0.0):
			continue
		var thing := _thing(Kind.EMBEDDED, at, radius, true, rng)
		thing.variant = rng.randi_range(0, NelvarCaveData.Part.size() - 1)
		thing.accent = thing.variant == NelvarCaveData.Part.HEAD and rng.randf() < 0.6
		thing.size = Vector2(radius, 0.0)
		_add(thing)
		placed.append(at)


# --- Линька ------------------------------------------------------------------------------------

## Points tried on each hall's north side.
const SHED_TRIES := 16
## The flow's half width on the face (NelvarFrozenHide.HALF_WIDTH), and how far it bulges
## onto the floor (its front, the look's origin).
const SHED_HALF := 76.0
const SHED_FRONT := 12.0


## Линька (NelvarCaveData.Shed): a hide in an ice flow at the foot of a south face of a hall
## (not the Frozen Beast's), the circle shed_out straight below the face (further, up to 80
## more, when the floor is too narrow there) on open floor reached on foot, off the drops,
## the lakes and the geysers' mouths, away from the start and from where the beast lands
## (shed_start_distance, shed_lair_distance; 3/4 and then half of them when nothing fits).
## Runs last: the things in the flow's way and between it and the circle are cleared. None
## fits (rarely): no Линька.
func _shed(rng: RandomNumberGenerator) -> void:
	var order: Array[int] = []
	for h in _data.halls.size():
		if (_data.beast_lair == null or _data.beast_lair.hall != h) and h != _data.cache_hall:
			order.append(h)
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := order[i]
		order[i] = order[j]
		order[j] = swap
	var radius := _config.shed_radius
	for share: float in [1.0, 0.75, 0.5]:
		for h in order:
			var shape := _data.halls[h].shape
			var start := rng.randf()
			for k in SHED_TRIES:
				# Along the north side of the hall, then straight up to the face.
				var angle := -PI * fposmod(start + k * 0.618, 1.0)
				var base := _face_above(shape.point_at(angle, 40.0))
				if not base.is_finite() or not _shed_face(base):
					continue
				for extra: float in [0.0, 40.0, 80.0]:
					var spot := base + Vector2.DOWN * (_config.shed_out + extra)
					if spot.distance_to(_data.spawn_position) < _config.shed_start_distance * share:
						continue
					var lair := _data.beast_lair
					if lair != null and (lair.rest.distance_to(spot) < _config.shed_lair_distance * share
							or lair.covers(spot, radius)):
						continue
					if not _shed_floor(base, spot, radius) or not _reach.reaches(spot):
						continue
					var shed := NelvarCaveData.Shed.new()
					shed.hall = h
					shed.base = base
					shed.spot = spot
					shed.radius = radius
					shed.appearance_seed = rng.randi()
					_data.shed = shed
					_clear_shed(shed)
					return
	push_warning("Ice cave %d: no place for Линька" % _data.world_seed)



## The foot of the face straight above `point` (on the floor): INF when there is none within
## 240 or the point is in the ice.
func _face_above(point: Vector2) -> Vector2:
	if _data.wall_depth(point) > -10.0:
		return Vector2.INF
	return _face_along(point, Vector2.UP, 240.0)


## A south face wide and tall enough for the flow, with floor before its whole width.
func _shed_face(base: Vector2) -> bool:
	return shed_face(_data, base)


static func shed_face(data: NelvarCaveData, base: Vector2) -> bool:
	var face := face_normal(data, base)
	if face.y < 0.8:
		return false
	for k in range(2, 14):
		if data.wall_depth(base + Vector2(0.0, -4.0 * k)) <= 0.0:
			return false
	for side: float in [-1.0, 1.0]:
		if data.wall_depth(base + Vector2(side * SHED_HALF, -16.0)) <= 0.0:
			return false
		if data.wall_depth(base + Vector2(side * SHED_HALF, SHED_FRONT + 8.0)) > -6.0:
			return false
	return true


## Open floor under the circle and on the way to it from the flow: no drop, lake, geyser's
## mouth nor ice of the walls.
func _shed_floor(base: Vector2, spot: Vector2, radius: float) -> bool:
	if _data.wall_depth(spot) > -(radius + 16.0) or not _clear_of_hazards(spot, radius + 30.0):
		return false
	if _data.lake_depth(spot) > -(radius + 24.0) or _data.melt_depth(spot) > -(radius + 24.0):
		return false
	for k in 5:
		var on_way := (base + Vector2.DOWN * SHED_FRONT).lerp(spot, k / 4.0)
		if not _data.is_open_ground(on_way, 12.0) or _data.lake_depth(on_way) > -12.0 \
				or not _clear_of_hazards(on_way, 16.0):
			return false
	for geyser in _data.geysers:
		if spot.distance_to(geyser.position) < geyser.mouth + radius + 120.0:
			return false
	return true


## The things on the flow's foot, on the way from it to the circle's far rim and round the
## circle, and the pines whose crowns would hide them.
func _clear_shed(shed: NelvarCaveData.Shed) -> void:
	var foot := shed.base + Vector2.DOWN * SHED_FRONT
	var kept: Array[NelvarIceData.Thing] = []
	for thing in _data.things:
		var on_way := Geometry2D.get_closest_point_to_segment(thing.position, foot, shed.spot)
		var gap := (_config.passage_width if thing.solid else 8.0) + thing.spread()
		var on_foot := Geometry2D.get_closest_point_to_segment(thing.position,
			foot + Vector2.LEFT * SHED_HALF, foot + Vector2.RIGHT * SHED_HALF)
		if thing.position.distance_to(on_way) < shed.radius + gap \
				or thing.position.distance_to(on_foot) < thing.spread() + 12.0 \
				or thing.crown_hides(shed.spot, shed.radius * 0.5) or thing.crown_hides(foot + Vector2.UP * 40.0, SHED_HALF * 0.5):
			continue
		kept.append(thing)
	_data.things = kept


# --- Следы версий --------------------------------------------------------------------------

## Spots tried in each hall.
const MARK_TRIES := 12


## Следы версий (NelvarCaveData.Mark): three, one for each version but the
## map's own, in the grottos at the ends of the
## dead ends; the other halls fill in only when the grottos leave no room. Never in the
## start's hall nor the Frozen Beast's. Away from the start, from each other and from where
## the beast lands (mark_start_distance, mark_apart; 3/4 and then half of them when three
## do not fit), on open floor reached on foot, off the drops, the lakes, the geysers' mouths
## and Линька. Runs last: the things on a circle and the pines whose crowns would hide it
## are cleared.
func _marks(rng: RandomNumberGenerator) -> void:
	var radius := _config.mark_radius
	var lair := _data.beast_lair
	var grottos: Array[Vector2] = []
	var halls: Array[Vector2] = []
	var hall_of := {}
	for h in _data.halls.size():
		if h == _data.start_hall or lair != null and lair.hall == h or h == _data.cache_hall:
			continue
		var shape := _data.halls[h].shape
		# One spot a hall: the first that fits.
		for _try in MARK_TRIES:
			var angle := rng.randf() * TAU
			var spot := shape.center.lerp(shape.point_at(angle, radius + 40.0), sqrt(rng.randf()) * 0.85)
			if _mark_room(spot, radius):
				(halls if _data.halls[h].is_main() else grottos).append(spot)
				hall_of[spot] = h
				break
	var away: Array[Vector2] = []
	if lair != null:
		away.append(lair.rest)
	var picked := NelvarVersionMarkPlaces.pick(grottos, halls, _data.spawn_position,
		_config.mark_start_distance, _config.mark_apart, away, rng)
	var versions := NelvarVersionMarkPlaces.versions(rng, NelvarMutation.Version.ICE)
	for i in picked.size():
		var mark := NelvarCaveData.Mark.new()
		mark.hall = hall_of[picked[i]]
		mark.version = versions[i]
		mark.spot = picked[i]
		mark.radius = radius
		mark.appearance_seed = rng.randi()
		_data.marks.append(mark)
	_clear_marks()


func _mark_room(spot: Vector2, radius: float) -> bool:
	if _data.wall_depth(spot) > -(radius + 16.0) or not _clear_of_hazards(spot, radius + 30.0):
		return false
	if _data.lake_depth(spot) > -(radius + 24.0) or _data.melt_depth(spot) > -(radius + 24.0):
		return false
	var lair := _data.beast_lair
	if lair != null and lair.covers(spot, radius):
		return false
	var shed := _data.shed
	if shed != null and (spot.distance_to(shed.spot) < 400.0 or spot.distance_to(shed.base) < 400.0):
		return false
	for geyser in _data.geysers:
		if spot.distance_to(geyser.position) < geyser.mouth + radius + 120.0:
			return false
	return _reach.reaches(spot)


## The things on and round the marks' circles, and the pines whose crowns would hide a
## circle or the sign over it.
func _clear_marks() -> void:
	var kept: Array[NelvarIceData.Thing] = []
	for thing in _data.things:
		var clear := true
		for mark in _data.marks:
			var gap := (_config.passage_width if thing.solid else 8.0) + thing.spread()
			var sign_at := mark.spot + Vector2.UP * NelvarVersionMarkLook.SIGN_AT * NelvarVersionMarkLook.STEP
			if thing.position.distance_to(mark.spot) < mark.radius + gap \
					or thing.crown_hides(mark.spot, mark.radius) or thing.crown_hides(sign_at, 12.0):
				clear = false
				break
		if clear:
			kept.append(thing)
	_data.things = kept


# --- Гнёзда --------------------------------------------------------------------------------

## Spots tried round each hole in the roof and how many of them are kept (the choice keeps
## away from the marks and Линька: one spot a hole is often not enough); the look's height
## over its spot (kept out from under the pines' crowns).
const NEST_TRIES := 40
const NEST_SPOTS := 4
const NEST_HEIGHT := 110.0


## Гнёзда (NelvarCaveData.Nest): the Snowballs' drifts on the snow under the holes in the roof
## and the Skaters' clutches on the shore of the frozen lakes, in turn (`nests` of them, two of
## a kind at most; NelvarNestPlaces: away from the start, where the Frozen Beast lands, the
## marks, Линька and each other); either in another hall where its own places have no room.
## Never in the start's hall nor the beast's; on open floor reached on foot, off the drops, the lakes
## and the geysers' mouths. Runs last: the things round it and the pines whose crowns would
## hide it are cleared.
func _nests(rng: RandomNumberGenerator) -> void:
	var lair := _data.beast_lair
	var drifts: Array[Vector2] = []
	var halls: Array[int] = []
	var skylights := _data.skylights.duplicate()
	NelvarVersionMarkPlaces.shuffle(skylights, rng)
	for skylight: NelvarCaveData.Skylight in skylights:
		if skylight.hall == _data.start_hall or lair != null and skylight.hall == lair.hall:
			continue
		var radius := _config.snow_burrow_radius
		var found := 0
		for _try in NEST_TRIES:
			var spot := skylight.spot.center + Vector2.from_angle(rng.randf() * TAU) \
				* sqrt(rng.randf()) * (skylight.spot.reach() + skylight.reach * 0.5)
			if _data.snow_depth(spot) > radius * 0.5 and _nest_room(spot, radius):
				drifts.append(spot)
				halls.append(skylight.hall)
				found += 1
				if found >= NEST_SPOTS:
					break
	# Where no hole in the roof has room, a drift blown into another hall: after the holes'
	# spots, so they come first.
	var order: Array = range(_data.halls.size())
	NelvarVersionMarkPlaces.shuffle(order, rng)
	for h: int in order:
		if h == _data.start_hall or lair != null and lair.hall == h or h == _data.cache_hall:
			continue
		var shape := _data.halls[h].shape
		var radius := _config.snow_burrow_radius
		for _try in NEST_TRIES:
			var spot := shape.center.lerp(shape.point_at(rng.randf() * TAU, radius + 40.0), sqrt(rng.randf()) * 0.85)
			if _nest_room(spot, radius):
				drifts.append(spot)
				halls.append(h)
				break
	var clutches := _clutch_spots(rng, order)
	var lairs: Array[Vector2] = []
	if lair != null:
		lairs.append(lair.rest)
	var gaps: Array[Vector2] = []
	for mark in _data.marks:
		gaps.append(mark.spot)
	if _data.shed != null:
		gaps.append_array([_data.shed.spot, _data.shed.base])
	for picked: Array in NelvarNestPlaces.pick([drifts, clutches], _data.spawn_position, lairs, gaps, rng, _config.nests):
		var nest := NelvarCaveData.Nest.new()
		var snow: bool = picked[0] == 0
		nest.kind = NelvarCaveData.Nest.Kind.SNOWBALL if snow else NelvarCaveData.Nest.Kind.SKATER
		nest.spot = drifts[picked[1]] if snow else clutches[picked[1]]
		nest.hall = halls[picked[1]] if snow else _data.hall_at(nest.spot)
		nest.radius = _config.snow_burrow_radius if snow else _config.skater_clutch_radius
		nest.appearance_seed = rng.randi()
		_data.nests.append(nest)
	_clear_nests()


## Open spots for the Skaters' clutches: on the shore of the frozen lakes (the lakes
## shuffled), then in the other halls (`order`), each inside a hall a nest may stand in.
func _clutch_spots(rng: RandomNumberGenerator, order: Array) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	var radius := _config.skater_clutch_radius
	var allowed := func(h: int) -> bool:
		return h >= 0 and h != _data.start_hall and h != _data.cache_hall \
			and (_data.beast_lair == null or h != _data.beast_lair.hall)
	var lakes: Array = range(_data.lakes.size()).filter(func(i: int) -> bool:
		return _data.pools[i] == NelvarCaveData.Pool.FROZEN)
	NelvarVersionMarkPlaces.shuffle(lakes, rng)
	for i: int in lakes:
		var shape := _data.lakes[i].shape
		var found := 0
		for _try in NEST_TRIES:
			var spot := shape.point_at(rng.randf() * TAU, -(radius + rng.randf_range(34.0, 110.0)))
			if allowed.call(_data.hall_at(spot)) and _nest_room(spot, radius):
				spots.append(spot)
				found += 1
				if found >= NEST_SPOTS:
					break
	for h: int in order:
		if not allowed.call(h):
			continue
		var shape := _data.halls[h].shape
		for _try in NEST_TRIES:
			var spot := shape.center.lerp(shape.point_at(rng.randf() * TAU, radius + 40.0), sqrt(rng.randf()) * 0.85)
			if _data.hall_at(spot) == h and _nest_room(spot, radius):
				spots.append(spot)
				break
	return spots


func _nest_room(spot: Vector2, radius: float) -> bool:
	if _data.wall_depth(spot) > -(radius + 40.0) or not _clear_of_hazards(spot, radius + 40.0):
		return false
	if _data.lake_depth(spot) > -(radius + 30.0) or _data.melt_depth(spot) > -(radius + 30.0):
		return false
	var lair := _data.beast_lair
	if lair != null and lair.covers(spot, radius):
		return false
	for geyser in _data.geysers:
		if spot.distance_to(geyser.position) < geyser.mouth + radius + 120.0:
			return false
	return _reach.reaches(spot)


## The things round the nests, and the pines whose crowns would hide them.
func _clear_nests() -> void:
	var kept: Array[NelvarIceData.Thing] = []
	for thing in _data.things:
		var clear := true
		for nest in _data.nests:
			var gap := (_config.passage_width if thing.solid else 8.0) + thing.spread()
			var top := nest.spot + Vector2.UP * NEST_HEIGHT
			if thing.position.distance_to(nest.spot) < nest.radius + gap \
					or thing.crown_hides(nest.spot, nest.radius) or thing.crown_hides(top, 24.0):
				clear = false
				break
		if clear:
			kept.append(thing)
	_data.things = kept


# --- Тайник ------------------------------------------------------------------------------

## Points along the north side of Тайник's grotto tried for the hides' faces.
const CACHE_TRIES := 72
## The two hides stand this far apart at least and at most (their flows run into one), at
## most CACHE_LEVEL apart up or down.
const CACHE_PAIR := Vector2(132.0, 220.0)
const CACHE_LEVEL := 16.0


## Тайник (NelvarCaveData.Cache, GDD §3.9) in its grotto (_cache_grotto()): the two
## Линьки side by side at the foot of its north face (each as the map's: a south face wide
## enough, open floor before it, the circle shed_out below it, inside the grotto), the warm
## puddle below them on open floor, everything reached on foot and at least
## cache_start_distance from the start. Then the grotto and its passage frozen shut
## (_sealed_walls()): where the passage's mouth was is a face of ice like any other, and
## sunlight brought to it by the prisms melts it open (_cache_light()). Runs last: the
## things in the grotto and its passage, round the prisms, on the light's way and under
## the shaft of sun are cleared. None fits: no Тайник (the grotto stays, empty and open).
func _cache(rng: RandomNumberGenerator) -> void:
	var h := _data.cache_hall
	if h < 0:
		return
	var shape := _data.halls[h].shape
	var passage := -1
	for p in _data.halls[h].exits:
		passage = p
	if passage < 0 or _data.passages[passage].to != h:
		push_warning("Ice cave %d: Тайник's grotto has no way in" % _data.world_seed)
		return
	var radius := _config.shed_radius
	var bases: Array[Vector2] = []
	for k in CACHE_TRIES:
		var angle := -PI * (0.04 + 0.92 * (k + 0.5) / CACHE_TRIES)
		var base := _face_above(shape.point_at(angle, 40.0))
		if not base.is_finite() or not _shed_face(base):
			continue
		var spot := base + Vector2.DOWN * _config.shed_out
		if shape.signed_distance(spot) < radius + 10.0 or not _shed_floor(base, spot, radius) \
				or not _reach.reaches(spot):
			continue
		bases.append(base)
	var pair: Array[Vector2] = []
	var best := INF
	for i in bases.size():
		for j in range(i + 1, bases.size()):
			var apart := absf(bases[j].x - bases[i].x)
			if apart < CACHE_PAIR.x or apart > CACHE_PAIR.y or absf(bases[j].y - bases[i].y) > CACHE_LEVEL:
				continue
			var off := absf((bases[i].x + bases[j].x) * 0.5 - shape.center.x)
			if off < best:
				best = off
				pair.clear()
				pair.append(bases[i] if bases[i].x < bases[j].x else bases[j])
				pair.append(bases[j] if bases[i].x < bases[j].x else bases[i])
	if pair.is_empty():
		push_warning("Ice cave %d: no room for Тайник's two Линьки" % _data.world_seed)
		return
	var cache := NelvarCaveData.Cache.new()
	cache.hall = h
	cache.passage = passage
	cache.spring_radius = _config.spring_radius
	for base in pair:
		var shed := NelvarCaveData.Shed.new()
		shed.hall = h
		shed.base = base
		shed.spot = base + Vector2.DOWN * _config.shed_out
		shed.radius = radius
		shed.appearance_seed = rng.randi()
		cache.sheds.append(shed)
	cache.spring = _spring_spot(cache, shape)
	if not cache.spring.is_finite():
		push_warning("Ice cave %d: no room for Тайник's Источник" % _data.world_seed)
		return
	for spot: Vector2 in [cache.spring, cache.sheds[0].spot, cache.sheds[1].spot]:
		if spot.distance_to(_data.spawn_position) < _config.cache_start_distance:
			push_warning("Ice cave %d: Тайник is too near the start" % _data.world_seed)
			return
	cache.open = _data.sdf
	cache.sealed = _sealed_walls(h, passage)
	# The light is planned on the sealed walls: they are the ones it meets in play.
	_data.sdf = cache.sealed
	_data.cache = cache
	var lit := _cache_light(rng, cache)
	_data.sdf = cache.open
	_data.cache = null
	if not lit:
		push_warning("Ice cave %d: no way for the light to Тайник" % _data.world_seed)
		return
	_thaw_order(cache)
	var source := cache.prisms[0].spot
	var shaft := NelvarCaveData.Skylight.new()
	shaft.hall = _data.hall_at(source)
	shaft.spot = radial(source + Vector2.UP * SHAFT_RISE, Vector2(SHAFT_RADIUS, SHAFT_RADIUS * 0.8), rng, 0.08, 0.15)
	shaft.reach = SHAFT_SNOW
	cache.shaft = _data.skylights.size()
	_data.skylights.append(shaft)
	cache.appearance_seed = rng.randi()
	_data.cache = cache
	_clear_cache(cache, shape)


## The prisms: room round one on the sealed walls' floor, room between two, where the
## Wanderer stands to turn one the way the light must go (behind it), how near another
## prism a leg of the light may pass, and attempts at the whole.
const PRISM_ROOM := 44.0
const PRISM_APART := 120.0
const PRISM_STAND := 56.0
const PRISM_CLEAR := 36.0
const PRISM_TRIES := 30
## The fewest prisms the light must pass to reach the mouth, however they are turned.
const PRISM_FEWEST := 3
## Steps along a leg tried for the prism before; the leg keeps this far off the walls.
const LEG_STEP := 10.0
const LEG_WALL := 8.0
## The shaft of sun over the first prism: its radius, how far its spot lies above the
## prism's foot (the light falls on its top), the snow round it.
const SHAFT_RADIUS := 34.0
const SHAFT_RISE := 6.0
const SHAFT_SNOW := 22.0


## The walls as carved without Тайник's grotto `h` and its passage `p` (NelvarCaveCarver):
## where they were is ice; the same grid as _data.sdf.
func _sealed_walls(h: int, p: int) -> PackedFloat32Array:
	var stand_in := NelvarCaveData.new()
	stand_in.bounds = _data.bounds
	stand_in.world_seed = _data.world_seed
	for i in _data.halls.size():
		if i != h:
			stand_in.halls.append(_data.halls[i])
	for i in _data.passages.size():
		if i != p:
			stand_in.passages.append(_data.passages[i])
	NelvarCaveCarver.new().carve(_config, stand_in)
	return stand_in.sdf


## The order the sealed ice melts in (Cache.thaw_cells, thaw_reach, thaw_far, thaw_box): the
## samples where the two fields differ, each with how many steps (of a sample, diagonals
## too) it lies from the mouth through such samples, in world units (no further than the
## farthest that opens floor); one cut off from the rest melts last.
func _thaw_order(cache: NelvarCaveData.Cache) -> void:
	var sealed := cache.sealed
	var open := cache.open
	var w := _data.sdf_size.x
	var h := _data.sdf_size.y
	var steps := PackedInt32Array()
	steps.resize(sealed.size())
	steps.fill(-1)
	var cells := PackedInt32Array()
	var low := Vector2i(w, h)
	var high := Vector2i(-1, -1)
	for i in sealed.size():
		if absf(sealed[i] - open[i]) > 0.001:
			cells.append(i)
			steps[i] = -2
			var at := Vector2i(i % w, i / w)
			low = low.min(at)
			high = high.max(at)
	if cells.is_empty():
		return
	var f := ((cache.mouth - _data.sdf_origin) / NelvarCaveData.CELL).round()
	var start := cells[0]
	var best := INF
	for i in cells:
		var d := Vector2(i % w, i / w).distance_squared_to(f)
		if d < best:
			best = d
			start = i
	var queue := PackedInt32Array([start])
	steps[start] = 0
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		var x := i % w
		var y := i / w
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var nx := x + dx
				var ny := y + dy
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var j := ny * w + nx
				if steps[j] == -2:
					steps[j] = steps[i] + 1
					queue.append(j)
	# The thaw is timed by the floor it opens; the ice further off only settles by then.
	var far := 0
	for i in cells:
		if open[i] < 0.0:
			far = maxi(far, steps[i])
	cache.thaw_cells = cells
	cache.thaw_reach.resize(cells.size())
	for k in cells.size():
		var step := steps[cells[k]]
		cache.thaw_reach[k] = (mini(step, far) if step >= 0 else far + 1) * NelvarCaveData.CELL
	cache.thaw_far = (far + 1) * NelvarCaveData.CELL
	cache.thaw_box = Rect2(_data.sdf_origin + Vector2(low) * NelvarCaveData.CELL,
		Vector2(high - low + Vector2i.ONE) * NelvarCaveData.CELL)


## On the sealed walls (_data.sdf while it runs): the mouth — where the passage's centre
## line from the hall it hangs on first meets the ice — and the prisms: a chain of
## cache_prisms from a dark spot at least cache_sun_distance from the mouth (the shaft of
## sun will fall there) to the mouth, laid out backwards from it (_prism_chain()), each
## leg cache_leg long along one of the PRISM_TURNS ways, the light turning at every prism;
## then cache_strays prisms on other ways out of them, off the chain's legs. Each starts
## turned wrong. Checked by following the light: turned right it falls on the whole chain
## and stops on the mouth; as they start it does not; turned any way, it reaches the mouth
## through no fewer than PRISM_FEWEST prisms. False when no such layout is found.
func _cache_light(rng: RandomNumberGenerator, cache: NelvarCaveData.Cache) -> bool:
	if not _cache_mouth(cache):
		return false
	for _attempt in PRISM_TRIES:
		cache.prisms.clear()
		var chain := _prism_chain(rng, cache)
		if chain.is_empty():
			continue
		var legs: Array[PackedVector2Array] = []
		for i in chain.size():
			var prism: NelvarCaveData.Prism = chain[i]
			var to := chain[i + 1].spot if i + 1 < chain.size() else cache.mouth
			legs.append(PackedVector2Array([prism.spot, to]))
			cache.prisms.append(prism)
		for _s in _config.cache_strays:
			var stray := _stray_prism(rng, cache, chain, legs)
			if stray != null:
				cache.prisms.append(stray)
		for prism in cache.prisms:
			prism.appearance_seed = rng.randi()
			prism.turn = rng.randi_range(0, NelvarCaveData.PRISM_TURNS - 1)
			if prism.aim >= 0 and prism.turn == prism.aim:
				prism.turn = (prism.turn + rng.randi_range(1, NelvarCaveData.PRISM_TURNS - 1)) % NelvarCaveData.PRISM_TURNS
		var right := _data.trace_light(cache.solution())
		if not right.on_mouth or right.lit.size() < chain.size():
			continue
		# No way round the chain: turned any way, fewer than PRISM_FEWEST prisms never reach it.
		if _data.fewest_to_mouth(PRISM_FEWEST - 1) < PRISM_FEWEST:
			continue
		# As it starts the light must not find the mouth: the first prism turned another way.
		for _turn in NelvarCaveData.PRISM_TURNS:
			if not _data.trace_light(cache.start_turns()).on_mouth:
				return true
			var first := cache.prisms[0]
			first.turn = (first.turn + 1) % NelvarCaveData.PRISM_TURNS
			if first.turn == first.aim:
				first.turn = (first.turn + 1) % NelvarCaveData.PRISM_TURNS
	cache.prisms.clear()
	return false


## The mouth on the sealed walls: along the passage from the hall it hangs on, where its
## centre line first enters the ice (found to a fraction of a cell); the way into the ice
## there (the field's slope); how near the light must land (most of the passage's half
## width). False when the passage starts in the ice or the floor before the mouth is not
## reached on foot.
func _cache_mouth(cache: NelvarCaveData.Cache) -> bool:
	var passage := _data.passages[cache.passage]
	var points := passage.points
	if _data.wall_depth(points[0]) > -LEG_WALL:
		return false
	for i in range(1, points.size()):
		if _data.wall_depth(points[i]) <= 0.0:
			continue
		var a := points[i - 1]
		var b := points[i]
		for _k in 12:
			var middle := (a + b) * 0.5
			if _data.wall_depth(middle) > 0.0:
				b = middle
			else:
				a = middle
		var mouth := (a + b) * 0.5
		var slope := Vector2(_data.wall_depth(mouth + Vector2(4.0, 0.0)) - _data.wall_depth(mouth - Vector2(4.0, 0.0)),
			_data.wall_depth(mouth + Vector2(0.0, 4.0)) - _data.wall_depth(mouth - Vector2(0.0, 4.0)))
		cache.mouth = mouth
		cache.inward = slope.normalized() if slope.length() > 0.001 else a.direction_to(b)
		cache.mouth_reach = clampf(passage.half_widths[i] * 0.8, 26.0, 48.0)
		return _reach.reaches(mouth - cache.inward * 40.0)
	return false


## The chain of prisms, from the one in the sun to the one that sends the light to the
## mouth, each with its aim; laid out backwards: before the mouth or a prism, a spot on one
## of the ways back from it, cache_leg away, with room (_prism_room()), the light's leg clear
## of the walls and of the prisms laid so far (and theirs of it), the light turning there;
## each step picks among all such spots at random. Empty when a step finds none.
func _prism_chain(rng: RandomNumberGenerator, cache: NelvarCaveData.Cache) -> Array[NelvarCaveData.Prism]:
	var chain: Array[NelvarCaveData.Prism] = []
	var legs: Array[PackedVector2Array] = []
	var target := cache.mouth
	var count := maxi(_config.cache_prisms, 1)
	for k in count:
		var first := k == count - 1
		var options: Array = []
		for turn in NelvarCaveData.PRISM_TURNS:
			var way := Vector2.from_angle(turn * TAU / NelvarCaveData.PRISM_TURNS)
			if k == 0 and way.dot(cache.inward) < 0.4:
				continue
			if k > 0 and (turn == chain[0].aim or (turn + NelvarCaveData.PRISM_TURNS / 2) % NelvarCaveData.PRISM_TURNS == chain[0].aim):
				continue
			var gone := _config.cache_leg.x
			while gone <= _config.cache_leg.y:
				var spot := ((target - way * gone) / PIXEL).round() * PIXEL
				gone += LEG_STEP
				if first and (spot.distance_to(cache.mouth) < _config.cache_sun_distance or _data.sun_at(spot) > 0.0):
					continue
				if not _prism_room(spot, way, cache, chain, legs):
					continue
				if k == 0:
					var end := _light_end(spot, way)
					if end.distance_to(cache.mouth) > cache.mouth_reach * 0.6:
						continue
				elif _light_end(spot, way, LEG_WALL).distance_to(spot) < spot.distance_to(target) + NelvarCaveData.PRISM_CATCH:
					continue
				if not _leg_clear(spot, target, chain):
					continue
				options.append([spot, turn])
		if options.is_empty():
			return []
		var pick: Array = options[rng.randi_range(0, options.size() - 1)]
		var prism := NelvarCaveData.Prism.new()
		prism.spot = pick[0]
		prism.aim = pick[1]
		chain.push_front(prism)
		legs.append(PackedVector2Array([prism.spot, target]))
		target = prism.spot
	return chain


## A stray prism: out of one of the chain's prisms along another way, partway along the
## light's reach there, with room, off the chain's legs (the right light never falls on it)
## and the other prisms. Null when none fits.
func _stray_prism(rng: RandomNumberGenerator, cache: NelvarCaveData.Cache, chain: Array[NelvarCaveData.Prism],
		legs: Array[PackedVector2Array]) -> NelvarCaveData.Prism:
	for _try in 40:
		var from: NelvarCaveData.Prism = chain[rng.randi_range(0, chain.size() - 1)]
		var turn := rng.randi_range(0, NelvarCaveData.PRISM_TURNS - 1)
		if turn == from.aim:
			continue
		var way := Vector2.from_angle(turn * TAU / NelvarCaveData.PRISM_TURNS)
		var reach := from.spot.distance_to(_light_end(from.spot, way, LEG_WALL)) - PRISM_ROOM
		if reach < _config.cache_leg.x * 0.8:
			continue
		var spot := ((from.spot + way * rng.randf_range(_config.cache_leg.x * 0.8, minf(reach, _config.cache_leg.y))) / PIXEL).round() * PIXEL
		if not _prism_room(spot, Vector2.ZERO, cache, cache.prisms, legs):
			continue
		var stray := NelvarCaveData.Prism.new()
		stray.spot = spot
		return stray
	return null


## Room for a prism at `spot` on the sealed walls' floor: PRISM_ROOM to the walls, off the
## drops, the lakes, the geysers, the lair, Линька, the marks and the nest, away from the
## start, the mouth and the other prisms, off their legs (and none of them on its own —
## from `spot` along `way` — later); the Wanderer can stand behind it (against `way`) to
## turn it that way. Reached on foot.
func _prism_room(spot: Vector2, way: Vector2, cache: NelvarCaveData.Cache, prisms: Array[NelvarCaveData.Prism],
		legs: Array[PackedVector2Array]) -> bool:
	if _data.wall_depth(spot) > -PRISM_ROOM or not _clear_of_hazards(spot, PRISM_ROOM):
		return false
	if _data.lake_depth(spot) > -PRISM_ROOM or _data.melt_depth(spot) > -PRISM_ROOM:
		return false
	if spot.distance_to(_data.spawn_position) < 400.0 or spot.distance_to(cache.mouth) < 100.0:
		return false
	for prism in prisms:
		if spot.distance_to(prism.spot) < PRISM_APART:
			return false
	for leg in legs:
		if spot.distance_to(Geometry2D.get_closest_point_to_segment(spot, leg[0], leg[1])) < PRISM_CLEAR:
			return false
	for geyser in _data.geysers:
		if spot.distance_to(geyser.position) < geyser.mouth + PRISM_ROOM + 60.0:
			return false
	var lair := _data.beast_lair
	if lair != null and lair.covers(spot, PRISM_ROOM + 40.0):
		return false
	var shed := _data.shed
	if shed != null and (spot.distance_to(shed.spot) < shed.radius + 120.0 or spot.distance_to(shed.base) < 140.0):
		return false
	for mark in _data.marks:
		if spot.distance_to(mark.spot) < mark.radius + PRISM_ROOM + 40.0:
			return false
	for nest in _data.nests:
		if spot.distance_to(nest.spot) < nest.radius + PRISM_ROOM + 60.0:
			return false
	if way != Vector2.ZERO:
		var stand := spot - way * PRISM_STAND
		if _data.wall_depth(stand) > -(NelvarPlayer.BODY_RADIUS + 6.0) or not _data.is_open_ground(stand, 8.0) \
				or not _reach.reaches(stand):
			return false
	return _reach.reaches(spot) or _reach.reaches(spot - way * PRISM_STAND)


## The light's leg from `from` to `to` keeps clear of the prisms laid (all but the one at
## `to`).
func _leg_clear(from: Vector2, to: Vector2, prisms: Array[NelvarCaveData.Prism]) -> bool:
	for prism in prisms:
		if prism.spot == to:
			continue
		if prism.spot.distance_to(Geometry2D.get_closest_point_to_segment(prism.spot, from, to)) < PRISM_CLEAR:
			return false
	return true


## Where light from `from` along `way` comes within `margin` of the walls (0: meets them),
## at most NelvarCaveData.LIGHT_REACH away.
func _light_end(from: Vector2, way: Vector2, margin: float = 0.0) -> Vector2:
	var gone := NelvarCaveData.LIGHT_STEP
	while gone <= NelvarCaveData.LIGHT_REACH:
		var point := from + way * gone
		if _data.wall_depth(point) > -margin:
			return point
		gone += NelvarCaveData.LIGHT_STEP
	return from + way * NelvarCaveData.LIGHT_REACH


## The puddle (an oval NelvarWarmPuddle.SQUASH as tall as wide, the spring's radius across):
## below the hides' circles, else further down or toward the middle of the grotto, else
## anywhere in its lower half; on open floor reached on foot with SPRING_ROOM round it, off
## the circles. INF where none fits.
func _spring_spot(cache: NelvarCaveData.Cache, shape: NelvarRadial) -> Vector2:
	var circles := (cache.sheds[0].spot + cache.sheds[1].spot) * 0.5
	var radius := cache.spring_radius
	var low := radius * NelvarWarmPuddle.SQUASH
	var tries: Array[Vector2] = []
	for down: float in [low + 70.0, low + 110.0, low + 40.0]:
		tries.append(circles + Vector2.DOWN * (_config.shed_radius + down))
	for share: float in [0.5, 0.25, 0.0, 0.75]:
		tries.append(shape.center.lerp(circles, share) + Vector2.DOWN * low)
	for row in 4:
		for column in 7:
			tries.append(shape.center + Vector2((column - 3) * shape.axes.x * 0.18, row * shape.axes.y * 0.15))
	for spot in tries:
		if not _spring_room(spot, radius, shape) or not _reach.reaches(spot):
			continue
		var apart := true
		for shed in cache.sheds:
			var off := shed.spot - spot
			# Its circle clear of the oval (the oval's metric, the circle's radius scaled up).
			if Vector2(off.x, off.y / NelvarWarmPuddle.SQUASH).length() < radius + shed.radius / NelvarWarmPuddle.SQUASH + 20.0:
				apart = false
		if apart:
			return (spot / PIXEL).round() * PIXEL
	return Vector2.INF


## Room round the puddle at `spot`: every point of the oval grown by SPRING_ROOM inside the
## grotto, on the floor, off the drops, the lakes and melting ice.
const SPRING_ROOM := 30.0


func _spring_room(spot: Vector2, radius: float, shape: NelvarRadial) -> bool:
	if not _clear_of_hazards(spot, radius * NelvarWarmPuddle.SQUASH + SPRING_ROOM):
		return false
	for k in 16:
		var angle := TAU * k / 16.0
		var edge := spot + Vector2(cos(angle) * (radius + SPRING_ROOM),
			sin(angle) * (radius * NelvarWarmPuddle.SQUASH + SPRING_ROOM))
		if shape.signed_distance(edge) < 0.0 or _data.wall_depth(edge) > -4.0 \
				or _data.lake_depth(edge) > -4.0 or _data.melt_depth(edge) > -4.0:
			return false
	return true


## Everything that stands in the grotto; anything at the edge of the ice the grotto and its
## passage are sealed with (_by_sealed_ice(), not the map's other walls: it would stick out
## of it; what lies inside the ice the map hides until it melts), on the hides'
## flows, on the way from them to their circles, round the circles and the puddle, round
## the prisms and where the Wanderer stands to turn them, on the right light's legs; and the
## pines whose crowns would hide any of these.
func _clear_cache(cache: NelvarCaveData.Cache, shape: NelvarRadial) -> void:
	var open := _data.sdf
	_data.sdf = cache.sealed
	var light := _data.trace_light(cache.solution()).points
	var kept: Array[NelvarIceData.Thing] = []
	for thing in _data.things:
		var gap := (_config.passage_width if thing.solid else 8.0) + thing.spread()
		var clear := not (thing.solid and shape.signed_distance(thing.position) > -gap)
		var sealed := _data.wall_depth(thing.position)
		clear = clear and not (sealed > -(thing.spread() + 8.0) and sealed <= 0.0
			and _by_sealed_ice(cache, thing.position, thing.spread() + 8.0))
		clear = clear and thing.position.distance_to(cache.spring) >= cache.spring_radius + gap \
			and not thing.crown_hides(cache.spring, cache.spring_radius)
		for shed in cache.sheds:
			var foot := shed.base + Vector2.DOWN * SHED_FRONT
			var on_way := Geometry2D.get_closest_point_to_segment(thing.position, foot, shed.spot)
			var on_foot := Geometry2D.get_closest_point_to_segment(thing.position,
				foot + Vector2.LEFT * SHED_HALF, foot + Vector2.RIGHT * SHED_HALF)
			clear = clear and thing.position.distance_to(on_way) >= shed.radius + gap \
				and thing.position.distance_to(on_foot) >= thing.spread() + 12.0 \
				and not thing.crown_hides(shed.spot, shed.radius * 0.5) \
				and not thing.crown_hides(foot + Vector2.UP * 40.0, SHED_HALF * 0.5)
		for prism in cache.prisms:
			clear = clear and thing.position.distance_to(prism.spot) >= PRISM_ROOM + thing.spread() + 8.0 \
				and not thing.crown_hides(prism.spot + Vector2.UP * 24.0, 20.0)
			if prism.aim >= 0:
				var way := Vector2.from_angle(prism.aim * TAU / NelvarCaveData.PRISM_TURNS)
				clear = clear and thing.position.distance_to(prism.spot - way * PRISM_STAND) >= NelvarPlayer.BODY_RADIUS + gap
		for i in light.size() - 1:
			var on_leg := Geometry2D.get_closest_point_to_segment(thing.position, light[i], light[i + 1])
			clear = clear and thing.position.distance_to(on_leg) >= thing.spread() + 12.0
		if clear:
			kept.append(thing)
	_data.sdf = open
	_data.things = kept


## Whether ice that seals the grotto or its passage (floor on the open walls, ice on the
## sealed ones) lies within `reach` of the point, to a sample of the fields.
func _by_sealed_ice(cache: NelvarCaveData.Cache, point: Vector2, reach: float) -> bool:
	var at := (point - _data.sdf_origin) / NelvarCaveData.CELL
	var r := reach / NelvarCaveData.CELL + 1.0
	var w := _data.sdf_size.x
	for y in range(maxi(ceili(at.y - r), 0), mini(floori(at.y + r), _data.sdf_size.y - 1) + 1):
		for x in range(maxi(ceili(at.x - r), 0), mini(floori(at.x + r), w - 1) + 1):
			var i := y * w + x
			if cache.sealed[i] > 0.0 and cache.open[i] <= 0.0 and at.distance_squared_to(Vector2(x, y)) <= r * r:
				return true
	return false
