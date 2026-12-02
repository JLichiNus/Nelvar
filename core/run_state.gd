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

var player := NelvarPlayerProgress.new()
var mutations := NelvarMutationState.new()
## The run's seed.
var seed := 0
## Every visit so far, in order: {id, seed, entry} (NelvarVisit.next()).
var visits: Array[Dictionary] = []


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


## The seed of visit `number` (from 0) of this run, to map `id`: the run's own seed for
## the first, a mix of the three for the rest.
func seed_for_visit(id: StringName, number: int) -> int:
	if number == 0:
		return seed
	return ("%d/%s/%d" % [seed, id, number]).hash()


## The generator «Играть» picks the first map with.
func start_rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d/start" % seed).hash()
	return rng
