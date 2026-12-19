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
	for hall in _data.halls:
		if placed >= wanted or hall.zone != Zone.GROTTO:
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
		if _data.beast_lair == null or _data.beast_lair.hall != h:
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
	var face := _face_normal(base)
	if face.y < 0.8:
		return false
	for k in range(2, 14):
		if _data.wall_depth(base + Vector2(0.0, -4.0 * k)) <= 0.0:
			return false
	for side: float in [-1.0, 1.0]:
		if _data.wall_depth(base + Vector2(side * SHED_HALF, -16.0)) <= 0.0:
			return false
		if _data.wall_depth(base + Vector2(side * SHED_HALF, SHED_FRONT + 8.0)) > -6.0:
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


## Следы версий (NelvarCaveData.Mark): four, one a version, in the grottos at the ends of the
## dead ends; the other halls fill in only when the grottos leave no room. Never in the
## start's hall nor the Frozen Beast's. Away from the start, from each other and from where
## the beast lands (mark_start_distance, mark_apart; 3/4 and then half of them when four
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
		if h == _data.start_hall or lair != null and lair.hall == h:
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
	var versions := NelvarVersionMarkPlaces.versions(rng)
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

## Spots tried round each hole in the roof and in each hall; the looks' height over their
## spots (kept out from under the pines' crowns); the defenders come out this far past the
## body (NelvarNest.RELEASE_OUT).
const NEST_TRIES := 12
const NEST_HEIGHT := 110.0
const NEST_RELEASE := 34.0


## Гнёзда (NelvarCaveData.Nest): one or two, each of another kind (NelvarNestPlaces: away
## from the start, where the Frozen Beast lands, the marks, Линька and each other). The
## Snowballs' drift on the snow under a hole in the roof, the Iciclers' наледь under the dark
## ceiling with dark ceiling round it for them to come out on. Never in the start's hall nor
## the beast's; on open floor reached on foot, off the drops, the lakes and the geysers'
## mouths. Runs last: the things round them and the pines whose crowns would hide them are
## cleared.
func _nests(rng: RandomNumberGenerator) -> void:
	var lair := _data.beast_lair
	var drifts: Array[Vector2] = []
	var crusts: Array[Vector2] = []
	var halls_of: Array = [[], []]
	var skylights := _data.skylights.duplicate()
	NelvarVersionMarkPlaces.shuffle(skylights, rng)
	for skylight: NelvarCaveData.Skylight in skylights:
		if skylight.hall == _data.start_hall or lair != null and skylight.hall == lair.hall:
			continue
		var radius := _config.snow_burrow_radius
		for _try in NEST_TRIES:
			var spot := skylight.spot.center + Vector2.from_angle(rng.randf() * TAU) \
				* sqrt(rng.randf()) * (skylight.spot.reach() + skylight.reach * 0.5)
			if _data.snow_depth(spot) > radius * 0.5 and _nest_room(spot, radius):
				drifts.append(spot)
				halls_of[0].append(skylight.hall)
				break
	var order: Array = range(_data.halls.size())
	NelvarVersionMarkPlaces.shuffle(order, rng)
	for h: int in order:
		if h == _data.start_hall or lair != null and lair.hall == h:
			continue
		var shape := _data.halls[h].shape
		var radius := _config.ice_crust_radius
		for _try in NEST_TRIES:
			var spot := shape.center.lerp(shape.point_at(rng.randf() * TAU, radius + 40.0), sqrt(rng.randf()) * 0.85)
			if _under_dark(spot, radius) and _nest_room(spot, radius):
				crusts.append(spot)
				halls_of[1].append(h)
				break
	var lairs: Array[Vector2] = []
	if lair != null:
		lairs.append(lair.rest)
	var gaps: Array[Vector2] = []
	for mark in _data.marks:
		gaps.append(mark.spot)
	if _data.shed != null:
		gaps.append_array([_data.shed.spot, _data.shed.base])
	var spots: Array = [drifts, crusts]
	for picked: Array in NelvarNestPlaces.pick(spots, _data.spawn_position, lairs, gaps, rng):
		var kind: int = picked[0]
		var nest := NelvarCaveData.Nest.new()
		nest.kind = kind as NelvarCaveData.Nest.Kind
		nest.hall = halls_of[kind][picked[1]]
		nest.spot = spots[kind][picked[1]]
		nest.radius = _config.snow_burrow_radius if kind == NelvarCaveData.Nest.Kind.SNOWBALL else _config.ice_crust_radius
		nest.appearance_seed = rng.randi()
		_data.nests.append(nest)
	_clear_nests()


## The dark ceiling over the spot and over three at least of the four places round it where
## the Iciclers come out (NelvarEnemyKind.ceiling).
func _under_dark(spot: Vector2, radius: float) -> bool:
	if _data.ceiling_at(spot) < 0:
		return false
	var dark := 0
	for k in 4:
		if _data.ceiling_at(spot + Vector2.from_angle(PI * 0.5 * k) * (radius + NEST_RELEASE)) >= 0:
			dark += 1
	return dark >= 3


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
