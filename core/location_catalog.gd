class_name NelvarLocationCatalog
extends Resource
## Every map of the game (locations/catalog.tres, NelvarLocations.catalog()), in the order
## the developer menu lists them. Adding a map: its NelvarLocationDef in locations/, a line
## here, `definition` on the scene's root — nothing else needs to know about it.

@export var locations: Array[NelvarLocationDef] = []


## The map `id`; null if there is none.
func find(id: StringName) -> NelvarLocationDef:
	for location in locations:
		if location.id == id:
			return location
	return null


## The maps «Играть» picks among at random.
func random_starts() -> Array[NelvarLocationDef]:
	var result: Array[NelvarLocationDef] = []
	result.assign(locations.filter(func(location: NelvarLocationDef) -> bool: return location.random_start))
	return result


## Where «Играть» opens: `chosen_id` (the console's /start) if it names a map, else one of
## random_starts(), picked with `rng` (the run's, NelvarRunState.start_rng()) or at random.
func start_location(chosen_id: StringName = &"", rng: RandomNumberGenerator = null) -> NelvarLocationDef:
	var chosen := find(chosen_id) if not chosen_id.is_empty() else null
	if chosen != null:
		return chosen
	var starts := random_starts()
	if rng == null:
		return starts.pick_random()
	return starts[rng.randi_range(0, starts.size() - 1)] if not starts.is_empty() else null
