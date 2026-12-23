class_name NelvarPropGenerator
extends RefCounted
## Scatters rocks and bushes over each island after the forest. Rocks keep hubs, current
## routes, the spawn area and passages open just like trunks do; bushes gather at the
## foot of trees and in the open. Nothing is placed where a tree crown would hide it. No rock
## lies in the Sky Jelly's clearing, and round it (LAIR_RING) stand at least LAIR_BUSHES
## bushes for it to sift through.

const ATTEMPTS_PER_PROP := 40
const LAIR_RING := Vector2(260.0, 420.0)
const LAIR_BUSHES := 4


func generate(world: NelvarWorldData, forest: NelvarForestData,
		forest_config: NelvarForestConfig, config: NelvarPropConfig) -> NelvarPropData:
	var result := NelvarPropData.new()
	for island in world.islands:
		var rng := RandomNumberGenerator.new()
		rng.seed = ("%d:props:%d" % [world.world_seed, island.id]).hash()
		# A crown on a neighbouring island can reach over this one's edge.
		var trees: Array[NelvarForestData.TreeSpec] = []
		for tree in forest.trees:
			if tree.island_id == island.id \
					or tree.position.distance_to(island.center) < island.radius * 1.2 + 400.0:
				trees.append(tree)
		# Nothing solid in Тайник: its upper island has bushes only.
		if world.cache == null or island.id != world.cache.sky:
			_place_rocks(island, trees, world, forest_config, config, rng, result)
		_place_bushes(island, trees, world, forest_config, config, rng, result)
		if world.jelly_lair != null and world.jelly_lair.island_id == island.id:
			_lair_bushes(island, trees, world, forest_config, config, rng, result)
	return result


## Линька (GDD §3.6): at least this far from the start and from the Sky Jelly's clearing
## (3/4 and then half of it when nothing fits); its circle; the cast skin's half width and
## height (it lies north of its front edge) and the gap between it and the circle.
## Share of maps that get a Линька at all (about one in six).
const SHED_CHANCE := 0.175
const SHED_START := 1200.0
const SHED_LAIR := 800.0
const SHED_RADIUS := 40.0
const SHED_SKIN := Vector2(72.0, 96.0)
const SHED_GAP := 12.0
const SHED_TRIES := 48
## Линька and the marks keep this far off the currents' mouths and their landings.
const LINK_GAP := 80.0


## Линька (NelvarWorldData.Shed): a cloud ray's cast skin on firm ground, its circle straight
## south of it, both clear of the shores, trunks, crowns, rocks and bushes,
## away from the start and the Sky Jelly's clearing. Islands other than the start's and the
## lair's first. Runs after the props and draws from its own stream: the layout before it
## stays as it was. Every island is reached by the currents. None fits (rarely): no
## Линька. Only on about one map in six (`chance`), rolled on a stream of its own.
static func place_shed(world: NelvarWorldData, forest: NelvarForestData, props: NelvarPropData,
		chance: float = SHED_CHANCE) -> void:
	var roll := RandomNumberGenerator.new()
	roll.seed = ("%d:shed_chance" % world.world_seed).hash()
	if roll.randf() >= chance:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:shed" % world.world_seed).hash()
	var lair := world.jelly_lair
	var start := world.island_at(world.spawn_position)
	var order := world.islands.duplicate()
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: NelvarWorldData.Island = order[i]
		order[i] = order[j]
		order[j] = swap
	var preferred: Array[NelvarWorldData.Island] = []
	var others: Array[NelvarWorldData.Island] = []
	for island: NelvarWorldData.Island in order:
		if world.in_cache(island.id):
			continue
		if island.id == start or lair != null and island.id == lair.island_id:
			others.append(island)
		else:
			preferred.append(island)
	for share: float in [1.0, 0.75, 0.5]:
		for group: Array[NelvarWorldData.Island] in [preferred, others]:
			for island in group:
				for attempt in SHED_TRIES:
					var spot := island.center + Vector2.from_angle(rng.randf() * TAU) \
						* sqrt(rng.randf()) * island.radius * 0.8
					if not _shed_fits(spot, island, share, world, forest, props):
						continue
					var shed := NelvarWorldData.Shed.new()
					shed.island_id = island.id
					shed.spot = spot
					shed.radius = SHED_RADIUS
					shed.skin = shed_skin(spot, SHED_RADIUS)
					shed.appearance_seed = int(rng.randi())
					world.shed = shed
					return


## The skin's front edge for a circle at `spot`.
static func shed_skin(spot: Vector2, radius: float) -> Vector2:
	return spot + Vector2.UP * (radius + SHED_GAP)


static func _shed_fits(spot: Vector2, island: NelvarWorldData.Island, share: float,
		world: NelvarWorldData, forest: NelvarForestData, props: NelvarPropData) -> bool:
	var radius := SHED_RADIUS
	if spot.distance_to(world.spawn_position) < SHED_START * share:
		return false
	var lair := world.jelly_lair
	if lair != null and spot.distance_to(lair.clearing) < maxf(SHED_LAIR * share, lair.radius + radius + SHED_SKIN.y * 2.0):
		return false
	if world.island_at(spot) != island.id or world.nearest_border(spot, radius + 48.0) != Vector2.INF:
		return false
	var skin := shed_skin(spot, radius)
	var middle := skin + Vector2.UP * SHED_SKIN.y * 0.5
	var reach := SHED_SKIN.length() * 0.5
	if world.island_at(middle) != island.id or world.nearest_border(middle, reach + 24.0) != Vector2.INF \
			or world.near_link(spot, radius, LINK_GAP) or world.near_link(middle, reach, LINK_GAP):
		return false
	for tree in forest.trees:
		if tree.position.distance_to(middle) > 600.0:
			continue
		var gap := tree.trunk_radius + 48.0
		if spot.distance_to(tree.position) < radius + gap or middle.distance_to(tree.position) < reach + gap:
			return false
		# No crown over the skin nor the circle.
		var crown := tree.position + tree.canopy_center()
		var axes := tree.canopy_axes() * 1.15
		for point: Vector2 in [spot, middle, skin + Vector2(-SHED_SKIN.x, -SHED_SKIN.y * 0.5),
				skin + Vector2(SHED_SKIN.x, -SHED_SKIN.y * 0.5), skin + Vector2.UP * SHED_SKIN.y]:
			if ((point - crown) / axes).length_squared() < 1.0:
				return false
	for prop in props.props:
		var gap := prop.radius + (48.0 if prop.is_solid() else 16.0)
		if spot.distance_to(prop.position) < radius + gap or middle.distance_to(prop.position) < reach + gap:
			return false
	return true


## Следы версий (GDD §3.7): at least this far from the start, from each other and from the
## Sky Jelly's clearing (3/4 and then half of it when three do not fit); the circle; the
## sign over it (NelvarVersionMarkLook.SIGN_AT), kept out from under the crowns.
const MARK_START := 1200.0
const MARK_APART := 1000.0
const MARK_RADIUS := 40.0
const MARK_SIGN := NelvarVersionMarkLook.SIGN_AT * NelvarVersionMarkLook.STEP
const MARK_TRIES := 32


## Следы версий (NelvarWorldData.Mark): three, one for each version but the
## map's own, each on an island of its own:
## the small islands first, the large ones only when the small leave no room; never the
## start's island. On firm ground clear of the shores, trunks, crowns,
## rocks and bushes, away from Линька. Every island is reached by the currents.
## Runs after Линька and draws from its own stream: the layout before it stays as it was.
static func place_marks(world: NelvarWorldData, forest: NelvarForestData, props: NelvarPropData) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:marks" % world.world_seed).hash()
	var start := world.island_at(world.spawn_position)
	var small: Array[Vector2] = []
	var large: Array[Vector2] = []
	var island_of := {}
	for island in world.islands:
		if island.id == start or world.in_cache(island.id):
			continue
		# One spot an island: the first that fits.
		for attempt in MARK_TRIES:
			var spot := island.center + Vector2.from_angle(rng.randf() * TAU) \
				* sqrt(rng.randf()) * island.radius * 0.7
			if _mark_fits(spot, island, world, forest, props):
				(large if island.large else small).append(spot)
				island_of[spot] = island.id
				break
	var away: Array[Vector2] = []
	if world.jelly_lair != null:
		away.append(world.jelly_lair.clearing)
	var picked := NelvarVersionMarkPlaces.pick(small, large, world.spawn_position,
		MARK_START, MARK_APART, away, rng)
	var versions := NelvarVersionMarkPlaces.versions(rng, NelvarMutation.Version.AIR)
	for i in picked.size():
		var mark := NelvarWorldData.Mark.new()
		mark.island_id = island_of[picked[i]]
		mark.version = versions[i]
		mark.spot = picked[i]
		mark.radius = MARK_RADIUS
		mark.appearance_seed = int(rng.randi())
		world.marks.append(mark)


static func _mark_fits(spot: Vector2, island: NelvarWorldData.Island, world: NelvarWorldData,
		forest: NelvarForestData, props: NelvarPropData) -> bool:
	var radius := MARK_RADIUS
	if world.island_at(spot) != island.id or world.nearest_border(spot, radius + 48.0) != Vector2.INF \
			or world.near_link(spot, radius, LINK_GAP):
		return false
	var shed := world.shed
	if shed != null and (spot.distance_to(shed.spot) < 400.0 or spot.distance_to(shed.skin) < 400.0):
		return false
	var sign_at := spot + Vector2.UP * MARK_SIGN
	for tree in forest.trees:
		if tree.position.distance_to(spot) > 600.0:
			continue
		if spot.distance_to(tree.position) < radius + tree.trunk_radius + 48.0:
			return false
		var crown := tree.position + tree.canopy_center()
		var axes := tree.canopy_axes() * 1.15
		for point: Vector2 in [spot, sign_at]:
			if ((point - crown) / axes).length_squared() < 1.0:
				return false
	for prop in props.props:
		var gap := prop.radius + (48.0 if prop.is_solid() else 16.0)
		if spot.distance_to(prop.position) < radius + gap:
			return false
	return true


## Гнёзда (GDD §3.8): each kind's body radius (NelvarWorldData.Nest.Kind order), how high
## its look stands over its spot (kept out from under the crowns), spots tried on an island (again and
## more while fewer nests than NelvarNestPlaces.COUNT asks for stand) and how many are kept.
const NEST_RADIUS: Array[float] = [64.0, 48.0]
const NEST_HEIGHT: Array[float] = [72.0, 124.0]
const NEST_TRIES: Array[int] = [60, 300, 600]
const NEST_SPOTS := 4


## Гнёзда (NelvarWorldData.Nest): three or four, two of a kind at most (NelvarNestPlaces: away
## from the start, the Sky Jelly's clearing, the marks, Линька and each other), the
## Mosquitoes' rain basin and the Runners' nest in tall grass, on islands other than the start's.
## On firm grass clear of the shores, the routes to the currents, the trunks, the crowns, the
## rocks and the bushes; every island is reached by the currents. Runs after the
## marks and draws from its own stream: the layout before it stays as it was.
static func place_nests(world: NelvarWorldData, forest: NelvarForestData, props: NelvarPropData,
		forest_config: NelvarForestConfig) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:nests" % world.world_seed).hash()
	var start := world.island_at(world.spawn_position)
	var order := world.islands.duplicate()
	NelvarVersionMarkPlaces.shuffle(order, rng)
	var lairs: Array[Vector2] = []
	if world.jelly_lair != null:
		lairs.append(world.jelly_lair.clearing)
	var gaps: Array[Vector2] = []
	for mark in world.marks:
		gaps.append(mark.spot)
	if world.shed != null:
		gaps.append_array([world.shed.spot, world.shed.skin])
	var spots: Array = []
	var islands_of: Array = []
	var chosen: Array = []
	for tries in NEST_TRIES:
		spots = [[], []]
		islands_of = [[], []]
		for island: NelvarWorldData.Island in order:
			if island.id == start or world.in_cache(island.id):
				continue
			for kind in spots.size():
				# A few spots an island for each kind: one is often too near a mark or another nest.
				var found := 0
				for attempt in tries:
					var spot := island.center + Vector2.from_angle(rng.randf() * TAU) \
						* sqrt(rng.randf()) * island.radius * 0.75
					if _nest_fits(spot, kind, island, world, forest, props, forest_config):
						spots[kind].append(spot)
						islands_of[kind].append(island.id)
						found += 1
						if found >= NEST_SPOTS:
							break
		chosen = NelvarNestPlaces.pick(spots, world.spawn_position, lairs, gaps, rng)
		if chosen.size() >= NelvarNestPlaces.COUNT.x:
			break
	for picked: Array in chosen:
		var kind: int = picked[0]
		var nest := NelvarWorldData.Nest.new()
		nest.kind = kind as NelvarWorldData.Nest.Kind
		nest.island_id = islands_of[kind][picked[1]]
		nest.spot = spots[kind][picked[1]]
		nest.radius = NEST_RADIUS[kind]
		nest.appearance_seed = int(rng.randi())
		world.nests.append(nest)


static func _nest_fits(spot: Vector2, kind: int, island: NelvarWorldData.Island, world: NelvarWorldData,
		forest: NelvarForestData, props: NelvarPropData, forest_config: NelvarForestConfig) -> bool:
	var radius := NEST_RADIUS[kind]
	if world.island_at(spot) != island.id or world.nearest_border(spot, radius + 48.0) != Vector2.INF:
		return false
	if spot.distance_to(island.center) < forest_config.hub_radius + radius \
			or NelvarForestGenerator.in_path(spot, radius, island, world, forest_config) \
			or NelvarForestGenerator.in_lair(spot, radius + 40.0, world):
		return false
	var top := spot + Vector2.UP * NEST_HEIGHT[kind]
	for tree in forest.trees:
		if tree.position.distance_to(spot) > 600.0:
			continue
		if spot.distance_to(tree.position) < radius + tree.trunk_radius + 48.0:
			return false
		var crown := tree.position + tree.canopy_center()
		var axes := tree.canopy_axes() * 1.15
		for point: Vector2 in [spot, top]:
			if ((point - crown) / axes).length_squared() < 1.0:
				return false
	for prop in props.props:
		var gap := prop.radius + (48.0 if prop.is_solid() else 16.0)
		if spot.distance_to(prop.position) < radius + gap:
			return false
	return true


## Bushes round the Sky Jelly's clearing, LAIR_BUSHES at least in LAIR_RING of it.
func _lair_bushes(island: NelvarWorldData.Island, trees: Array[NelvarForestData.TreeSpec],
		world: NelvarWorldData, forest_config: NelvarForestConfig, config: NelvarPropConfig,
		rng: RandomNumberGenerator, result: NelvarPropData) -> void:
	var clearing := world.jelly_lair.clearing
	var count := lair_bushes(result, clearing)
	for attempt in LAIR_BUSHES * ATTEMPTS_PER_PROP * 2:
		if count >= LAIR_BUSHES:
			return
		var radius := rng.randf_range(config.bush_radius.x, config.bush_radius.y)
		var point := clearing + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(LAIR_RING.x, LAIR_RING.y)
		if not _bush_fits(point, radius, island, trees, world, forest_config, result):
			continue
		var bush := _add(result, NelvarPropData.Kind.BUSH, island, point, radius, rng)
		bush.palette = rng.randi_range(0, 2)
		bush.accent = rng.randf() < config.blossom_chance
		count += 1


## Bushes in LAIR_RING of the clearing.
static func lair_bushes(props: NelvarPropData, clearing: Vector2) -> int:
	var count := 0
	for prop in props.props:
		var distance := prop.position.distance_to(clearing)
		if prop.kind == NelvarPropData.Kind.BUSH and distance >= LAIR_RING.x and distance <= LAIR_RING.y:
			count += 1
	return count


func _place_rocks(island: NelvarWorldData.Island, trees: Array[NelvarForestData.TreeSpec],
		world: NelvarWorldData, forest_config: NelvarForestConfig, config: NelvarPropConfig,
		rng: RandomNumberGenerator, result: NelvarPropData) -> void:
	var count_range := config.large_island_rocks if island.large else config.small_island_rocks
	var target := rng.randi_range(count_range.x, count_range.y)
	var placed := 0
	for attempt in target * ATTEMPTS_PER_PROP:
		if placed >= target:
			break
		var radius := rng.randf_range(config.rock_radius.x, config.rock_radius.y)
		if rng.randf() < config.boulder_chance:
			radius = rng.randf_range(config.boulder_radius.x, config.boulder_radius.y)
		var point := _random_point(island, rng)
		if not _rock_fits(point, radius, null, island, trees, world, forest_config, result):
			continue
		var rock := _add(result, NelvarPropData.Kind.ROCK, island, point, radius, rng)
		rock.accent = rng.randf() < config.moss_chance
		placed += 1
		if rng.randf() >= config.companion_chance:
			continue
		# A small stone resting against the rock's side, slightly in front of it.
		var small := maxf(11.0, radius * rng.randf_range(0.38, 0.55))
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var spot := point + Vector2(side * (radius + small) * rng.randf_range(0.72, 0.86),
			radius * NelvarPropData.FOOTPRINT * rng.randf_range(0.2, 0.7))
		if _rock_fits(spot, small, rock, island, trees, world, forest_config, result):
			var stone := _add(result, NelvarPropData.Kind.ROCK, island, spot, small, rng)
			stone.anchor_id = rock.id
			stone.accent = rock.accent and rng.randf() < 0.5


func _place_bushes(island: NelvarWorldData.Island, trees: Array[NelvarForestData.TreeSpec],
		world: NelvarWorldData, forest_config: NelvarForestConfig, config: NelvarPropConfig,
		rng: RandomNumberGenerator, result: NelvarPropData) -> void:
	var count_range := config.large_island_bushes if island.large else config.small_island_bushes
	var target := rng.randi_range(count_range.x, count_range.y)
	var own: Array[NelvarForestData.TreeSpec] = []
	for tree in trees:
		if tree.island_id == island.id:
			own.append(tree)
	var placed := 0
	for attempt in target * ATTEMPTS_PER_PROP:
		if placed >= target:
			break
		var radius := rng.randf_range(config.bush_radius.x, config.bush_radius.y)
		var palette := rng.randi_range(0, 2)
		var point: Vector2
		if not own.is_empty() and rng.randf() < config.grove_bush_share:
			# At the foot of a tree, beside or in front of the trunk, and in its colours.
			var tree := own[rng.randi_range(0, own.size() - 1)]
			var angle := rng.randf_range(-0.12, 1.12) * PI
			point = tree.position + Vector2.from_angle(angle) \
				* (tree.trunk_radius + radius * rng.randf_range(0.7, 1.3))
			palette = tree.palette
		else:
			point = _random_point(island, rng)
		if not _bush_fits(point, radius, island, trees, world, forest_config, result):
			continue
		var bush := _add(result, NelvarPropData.Kind.BUSH, island, point, radius, rng)
		bush.palette = palette
		bush.accent = rng.randf() < config.blossom_chance
		placed += 1


func _rock_fits(point: Vector2, radius: float, anchor: NelvarPropData.PropSpec,
		island: NelvarWorldData.Island, trees: Array[NelvarForestData.TreeSpec],
		world: NelvarWorldData, forest_config: NelvarForestConfig, result: NelvarPropData) -> bool:
	if not NelvarForestGenerator.inside_shore(point, island, radius + forest_config.shore_margin):
		return false
	if point.distance_to(island.center) < forest_config.hub_radius + radius:
		return false
	if point.distance_to(world.spawn_position) < forest_config.spawn_radius + radius:
		return false
	if NelvarForestGenerator.in_path(point, radius, island, world, forest_config):
		return false
	if NelvarForestGenerator.in_lair(point, radius, world) or NelvarForestGenerator.in_cache(point, radius, world):
		return false
	for tree in trees:
		if point.distance_to(tree.position) < tree.trunk_radius + radius + forest_config.passage_width:
			return false
		if _behind_crown(point, radius, tree):
			return false
	for other in result.props:
		if not other.is_solid():
			continue
		var spacing := radius + other.radius + forest_config.passage_width
		if other == anchor:
			# A stone may lean against its rock: together they are one obstacle.
			spacing = (radius + other.radius) * 0.6
		if point.distance_to(other.position) < spacing:
			return false
	return true


func _bush_fits(point: Vector2, radius: float, island: NelvarWorldData.Island,
		trees: Array[NelvarForestData.TreeSpec], world: NelvarWorldData,
		forest_config: NelvarForestConfig, result: NelvarPropData) -> bool:
	# Bushes do not block movement, but they keep the routes and the start readable.
	if not NelvarForestGenerator.inside_shore(point, island, radius + 8.0):
		return false
	if point.distance_to(island.center) < forest_config.hub_radius + radius * 0.5:
		return false
	if point.distance_to(world.spawn_position) < forest_config.spawn_radius * 0.75 + radius:
		return false
	if NelvarForestGenerator.in_path(point, radius * 0.5, island, world, forest_config) \
			or NelvarForestGenerator.in_cache(point, radius * 0.5, world):
		return false
	for tree in trees:
		if point.distance_to(tree.position) < tree.trunk_radius + radius * 0.7:
			return false
		if _behind_crown(point, radius, tree):
			return false
	for other in result.props:
		var spacing := (radius + other.radius) * (1.0 if other.is_solid() else 0.85)
		if point.distance_to(other.position) < spacing:
			return false
	return true


## True when a prop standing behind the trunk would disappear under the tree's crown.
static func _behind_crown(point: Vector2, radius: float, tree: NelvarForestData.TreeSpec) -> bool:
	if point.y > tree.position.y:
		return false
	var crown := tree.position + tree.canopy_center()
	var reach := tree.canopy_axes() * Vector2(1.25, 1.1) + Vector2.ONE * radius
	var top := point - Vector2(0.0, radius * 0.4)
	return ((top - crown) / reach).length_squared() < 1.0


static func _random_point(island: NelvarWorldData.Island, rng: RandomNumberGenerator) -> Vector2:
	return island.center + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * island.radius


static func _add(result: NelvarPropData, kind: NelvarPropData.Kind, island: NelvarWorldData.Island,
		point: Vector2, radius: float, rng: RandomNumberGenerator) -> NelvarPropData.PropSpec:
	var prop := NelvarPropData.PropSpec.new()
	prop.id = result.props.size()
	prop.kind = kind
	prop.island_id = island.id
	prop.position = point
	prop.radius = radius
	prop.appearance_seed = int(rng.randi())
	result.props.append(prop)
	return prop
