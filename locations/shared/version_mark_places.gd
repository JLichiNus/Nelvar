class_name NelvarVersionMarkPlaces
extends RefCounted
## Where a map's Version Marks go (GDD §3.7), the same on every map: three, one for each
## version but the map's own (its version lives here: it touches no reality from outside),
## at least `start_distance` from the start and `apart` from each other and from the lair
## (3/4 and then half of both when three do not fit). The map's generator finds the open
## spots of its own ground (the giants' roots, the small islands, the capes, the grottos)
## and passes them here; the pick is a few greedy tries over them in a random order, the
## best kept.


## Marks on a map: every version but the map's own.
const COUNT := 3
## Distances are cut to these shares in turn while COUNT do not fit.
const SHARES: Array[float] = [1.0, 0.75, 0.5]
## Greedy tries at each share.
const TRIES := 8


## Up to COUNT of the spots, far enough apart (see above). The `preferred` come first in
## every try; the `spare` (may be empty) fill in only when the preferred leave room. Fewer
## than COUNT only when even half the distances leave no room.
static func pick(preferred: Array[Vector2], spare: Array[Vector2], start: Vector2,
		start_distance: float, apart: float, away: Array[Vector2],
		rng: RandomNumberGenerator) -> Array[Vector2]:
	var want := COUNT
	var best: Array[Vector2] = []
	for share in SHARES:
		var far_preferred := _far(preferred, start, start_distance * share, apart * share, away)
		var far_spare := _far(spare, start, start_distance * share, apart * share, away)
		for _try in TRIES:
			var order := far_preferred.duplicate()
			shuffle(order, rng)
			var extra := far_spare.duplicate()
			shuffle(extra, rng)
			order.append_array(extra)
			var picked: Array[Vector2] = []
			for spot: Vector2 in order:
				if picked.all(func(other: Vector2) -> bool: return other.distance_to(spot) >= apart * share):
					picked.append(spot)
					if picked.size() == want:
						break
			if picked.size() > best.size():
				best = picked
			if best.size() == want:
				return best
	return best


## The versions but `home` (the map's own, NelvarMutation.Version) in a random order: the
## i-th picked spot gets the i-th.
static func versions(rng: RandomNumberGenerator, home: int) -> Array:
	var result: Array = range(NelvarMutation.Version.size())
	result.erase(home)
	shuffle(result, rng)
	return result


static func shuffle(items: Array, rng: RandomNumberGenerator) -> void:
	for i in range(items.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: Variant = items[i]
		items[i] = items[j]
		items[j] = swap


static func _far(spots: Array[Vector2], start: Vector2, start_distance: float, apart: float,
		away: Array[Vector2]) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for spot in spots:
		if spot.distance_to(start) >= start_distance \
				and away.all(func(point: Vector2) -> bool: return spot.distance_to(point) >= apart):
			result.append(spot)
	return result
