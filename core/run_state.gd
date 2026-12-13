class_name NelvarRunState
extends RefCounted
## What one run keeps between locations: the player's progress, their mutations, the
## run's seed and the visits made so far. Plain data, no nodes: the nodes that use it
## (NelvarPlayer, NelvarMutationDirector) hold the rules, GameFlow holds the run.
##
## The run's seed decides everything else: the map «Играть» opens (start_rng()), every
## visit's seed (seed_for_visit()) and the mutations' rolls, and each visit's seed in turn
## the map, where enemies appear and the boss's choices (NelvarVisit.rng()). The first
## visit takes the run's seed itself: `--seed=N` gives the same map N as it always did.
## Not seeded: the enemies' own behaviour (their AI and effects use the global randf()),
## so a fight replays only as far as the player and the enemies do the same.

## The map every run ends in, once each reality has thrown the Wanderer out.
const VOID := &"void"

## Which Wanderer the run plays (NelvarWanderers): the maps swap it in for their own.
var wanderer := NelvarWanderers.AIR
var player := NelvarPlayerProgress.new()
var mutations := NelvarMutationState.new()
var rejection := NelvarRejectionState.new()
## The run's seed.
@warning_ignore("shadowed_global_identifier")
var seed := 0
## Every visit so far, in order: {id, seed, entry, time, stages} (NelvarVisit.next()).
## `time`: seconds played there (GameFlow counts them); `stages`: the mutations' stages
## (id -> stage) as the visit ended (close_visit()) — the run's summary shows under each
## map what was gained on it.
var visits: Array[Dictionary] = []
## Seconds played in the whole run: the time on the maps, not under the pause or a curtain.
var time := 0.0


static func create(run_seed: int) -> NelvarRunState:
	var state := NelvarRunState.new()
	state.seed = run_seed
	state.mutations.rng.seed = ("%d/mutations" % run_seed).hash()
	return state


## A run's seed: `--seed=N` after `--` on the command line, else a random one.
static func pick_seed() -> int:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seed="):
			var value := argument.trim_prefix("--seed=")
			if value.is_valid_int():
				return value.to_int()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return int(rng.randi())


## The number of the map `player` plays in its run, from 1: the visits its run has made
## (the map being played is the last). 1 without a player or a run (a test, the arena).
static func map_number_of(player: Node) -> int:
	var run: Variant = player.get(&"run") if is_instance_valid(player) else null
	if run is NelvarRunState:
		return maxi((run as NelvarRunState).visits.size(), 1)
	return 1


## The seed of visit `number` (from 0) of this run, to map `id`: the run's own seed for
## the first, a mix of the three for the rest.
func seed_for_visit(id: StringName, number: int) -> int:
	if number == 0:
		return seed
	return ("%d/%s/%d" % [seed, id, number]).hash()


## The visit being played ends: it remembers the mutations' stages as they are now. The
## next visit (NelvarVisit.next()) and the end of the run (GameFlow) call it.
func close_visit() -> void:
	if not visits.is_empty():
		visits[-1].stages = mutations.stages.duplicate()


## `seconds` more played on the visit going now.
func add_time(seconds: float) -> void:
	time += seconds
	if not visits.is_empty():
		visits[-1].time = float(visits[-1].get("time", 0.0)) + seconds


## The generator «Играть» picks the first map with.
func start_rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d/start" % seed).hash()
	return rng


## Where the Rejection carries the Wanderer from the map being played (the visits made so
## far): a map of a reality this run has not been in yet, picked among the maps «Играть»
## may start on with a generator of the run's seed and the visit's number — the realities'
## order is random and the same for the same seed (GDD §1.1). Every reality visited: the
## Void (VOID). Null if neither is in the catalog.
func next_location(catalog: NelvarLocationCatalog) -> NelvarLocationDef:
	var seen := {}
	for visit in visits:
		var map := catalog.find(visit.id)
		if map != null and map.reality != null:
			seen[map.reality.id] = true
	var left: Array[NelvarLocationDef] = []
	for map in catalog.random_starts():
		if map.reality != null and not seen.has(map.reality.id):
			left.append(map)
	if left.is_empty():
		return catalog.find(VOID)
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d/route/%d" % [seed, visits.size()]).hash()
	return left[rng.randi_range(0, left.size() - 1)]
