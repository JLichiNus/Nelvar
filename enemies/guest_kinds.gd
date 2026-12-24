class_name NelvarGuestKinds
extends RefCounted
## The guests of a Version Mark's trial (GDD §3.7): enemies of the mark's version's own
## reality, come through it into this one alongside the map's own. Only the kinds that need
## nothing of their home map (no lava, sky or dark ceiling: the shark, the Cloud Ray and the
## Icicler stay home) and no pushers (the Butterfly, the Salamander, the Shield Bearer: the
## pushers' cap, ENEMIES rule 5). Their caps are as on their home map; the hoppers weigh
## half as much as at home, so the guests are mostly the kinds that tell their reality.
##
## The fire hopper off the crater only hops (its lava needs the crater: NelvarLavaLanding).

## Per version (Air, Earth, Fire, Ice): [scene, weight, cap, group, group spacing].
const TABLE := [
	[
		["res://enemies/hopper/air/hopper_air.tscn", 1.5, 0, Vector2i(1, 1), 30.0],
		["res://enemies/runner/runner.tscn", 2.0, 4, Vector2i(1, 1), 30.0],
		["res://enemies/mosquito/mosquito.tscn", 2.0, 4, Vector2i(1, 1), 30.0],
	],
	[
		["res://enemies/hopper/earth/hopper_earth.tscn", 1.5, 0, Vector2i(1, 1), 30.0],
		["res://enemies/whistler/whistler.tscn", 1.0, 3, Vector2i(1, 1), 30.0],
	],
	[
		["res://enemies/hopper/fire/hopper_fire.tscn", 1.5, 0, Vector2i(1, 1), 30.0],
		["res://enemies/pterodactyl/pterodactyl.tscn", 1.5, 2, Vector2i(1, 1), 30.0],
	],
	[
		["res://enemies/hopper/ice/hopper_ice.tscn", 1.5, 0, Vector2i(1, 1), 30.0],
		["res://enemies/snowball/snowball.tscn", 1.5, 12, Vector2i(4, 6), 26.0],
	],
]

static var _cache := {}


## The guests a mark of `version` brings on a map whose own version is `home` (-1: none
## known): none when the two are the same. Maps put no mark of their own version (GDD §3.7);
## one `/mark` puts brings only the map's own enemies.
static func for_mark(version: int, home: int) -> Array[NelvarEnemyKind]:
	var result: Array[NelvarEnemyKind] = []
	if version < 0 or version >= TABLE.size() or version == home:
		return result
	if not _cache.has(version):
		var kinds: Array[NelvarEnemyKind] = []
		for row: Array in TABLE[version]:
			var kind := NelvarEnemyKind.new()
			kind.scene = load(row[0])
			kind.weight = row[1]
			kind.max_alive = row[2]
			kind.group = row[3]
			kind.group_spacing = row[4]
			kinds.append(kind)
		_cache[version] = kinds
	result.assign(_cache[version])
	return result


## Every guest's scene loaded, for whoever holds the result: on a thread before a map with
## marks is made, for_mark() then finds them loaded.
static func load_scenes() -> Array[PackedScene]:
	var scenes: Array[PackedScene] = []
	for rows: Array in TABLE:
		for row: Array in rows:
			scenes.append(load(row[0]) as PackedScene)
	return scenes


## The version whose reality `map` (a NelvarLocation) is; -1 when it is none of the four
## (the Void, a scene that is no map).
static func home_of(map: Node) -> int:
	if map == null:
		return -1
	var definition: Variant = map.get(&"definition")
	if definition == null or definition.get(&"reality") == null:
		return -1
	return NelvarMutation.VERSION_REALITIES.find((definition.get(&"reality") as Resource).resource_path)
