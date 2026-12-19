class_name NelvarNestPlaces
extends RefCounted
## Where a map's nests go (GDD §3.8), the same rules on the islands, the volcano and the cave
## (the forest keeps its own, NelvarThicketHazardStage._nests()): 1–2 nests, each of another
## kind, at least START from the start, LAIR from the mini-boss's lair, APART from each
## other and GAP from the Version Marks and Линька; 3/4 and then half of all these when none
## fits. The map's generator finds the open spots of each kind on its own ground (in the
## order it likes them best) and passes them here; a kind that finds no place gives its turn
## to the other, so one nest at least stands whenever any spot does.

const COUNT := Vector2i(1, 2)
const START := 1000.0
const LAIR := 800.0
const APART := 800.0
const GAP := 400.0
## Distances are cut to these shares in turn while a kind finds no place.
const SHARES: Array[float] = [1.0, 0.75, 0.5]


## The nests: [kind, index into spots[kind]] each. `spots[kind]` lists that kind's open
## spots (Array[Vector2], best first); `lairs` and `gaps` the points to keep away from (the
## lair's, and the marks' and Линька's).
static func pick(spots: Array, start: Vector2, lairs: Array[Vector2], gaps: Array[Vector2],
		rng: RandomNumberGenerator) -> Array:
	var count := rng.randi_range(COUNT.x, COUNT.y)
	var kinds: Array = range(spots.size())
	NelvarVersionMarkPlaces.shuffle(kinds, rng)
	var picked: Array = []
	var taken: Array[Vector2] = []
	for kind: int in kinds:
		if picked.size() >= count:
			break
		var found := _first(spots[kind], start, lairs, gaps, taken)
		if found >= 0:
			picked.append([kind, found])
			taken.append(spots[kind][found])
	return picked


## The first of `spots` far enough from everything, at the largest share that has one; -1.
static func _first(spots: Array, start: Vector2, lairs: Array[Vector2], gaps: Array[Vector2],
		taken: Array[Vector2]) -> int:
	for share in SHARES:
		for i in spots.size():
			var spot: Vector2 = spots[i]
			if spot.distance_to(start) < START * share:
				continue
			if lairs.any(func(point: Vector2) -> bool: return spot.distance_to(point) < LAIR * share):
				continue
			if gaps.any(func(point: Vector2) -> bool: return spot.distance_to(point) < GAP * share):
				continue
			if taken.any(func(point: Vector2) -> bool: return spot.distance_to(point) < APART * share):
				continue
			return i
	return -1
