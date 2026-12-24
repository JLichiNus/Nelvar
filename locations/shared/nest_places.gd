class_name NelvarNestPlaces
extends RefCounted
## Where a map's nests go (GDD §3.8), the same rules on the islands, the volcano and the cave
## (the forest keeps its own, NelvarThicketHazardStage._nests()): 3–4 nests (the cave's own
## count: NelvarCaveConfig.nests), the kinds in turn, so four are two of each. At least START
## from the start, LAIR from the mini-boss's lair, APART from each other (SAME_APART from one
## of the same kind: the grounds where they call their kind do not meet) and GAP from the
## Version Marks and Линька; 3/4 and then half of all these when none fits. The map's
## generator finds the open spots of each kind on its own ground (in the order it likes them
## best) and passes them here; a kind that finds no place gives its turn to the other.

const COUNT := Vector2i(3, 4)
const START := 1000.0
const LAIR := 800.0
const APART := 800.0
const SAME_APART := 1800.0
const GAP := 400.0
## Distances are cut to these shares in turn while a kind finds no place.
const SHARES: Array[float] = [1.0, 0.75, 0.5]


## The nests: [kind, index into spots[kind]] each. `spots[kind]` lists that kind's open
## spots (Array[Vector2], best first); `lairs` and `gaps` the points to keep away from (the
## lair's, and the marks' and Линька's); `counts` how many nests, least and most.
static func pick(spots: Array, start: Vector2, lairs: Array[Vector2], gaps: Array[Vector2],
		rng: RandomNumberGenerator, counts := COUNT) -> Array:
	var count := rng.randi_range(counts.x, counts.y)
	var picked: Array = []
	var taken: Array[Vector2] = []
	var taken_of := {}
	for kind in turns(spots.size(), counts.y, rng):
		if picked.size() >= count:
			break
		var same: Array[Vector2] = []
		same.assign(taken_of.get(kind, []))
		var found := _first(spots[kind], start, lairs, gaps, taken, same)
		if found >= 0:
			var spot: Vector2 = spots[kind][found]
			picked.append([kind, found])
			taken.append(spot)
			taken_of[kind] = same + [spot]
	return picked


## The kinds in the order they are tried: shuffled, round and round, each as often as `most`
## nests shared evenly need (four of two kinds: two each at most).
static func turns(kinds: int, most: int, rng: RandomNumberGenerator) -> Array[int]:
	var order: Array = range(kinds)
	NelvarVersionMarkPlaces.shuffle(order, rng)
	var tried: Array[int] = []
	for _round in ceili(float(most) / kinds):
		tried.append_array(order)
	return tried


## The first of `spots` far enough from everything, at the largest share that has one; -1.
static func _first(spots: Array, start: Vector2, lairs: Array[Vector2], gaps: Array[Vector2],
		taken: Array[Vector2], same: Array[Vector2]) -> int:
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
			if same.any(func(point: Vector2) -> bool: return spot.distance_to(point) < SAME_APART * share):
				continue
			return i
	return -1
