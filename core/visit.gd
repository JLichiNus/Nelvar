class_name NelvarVisit
extends RefCounted
## One visit of a map: what the map is given before it enters the tree — which map, the
## run it belongs to, its seed and where the Wanderer comes in. The map takes nothing
## else from outside: GameFlow makes the visit, the map builds from it.
##
## A map opened on its own (F6 in the editor, a test that adds a scene by hand) makes a
## standalone() visit: a run of its own, seeded from `--seed`, an explicit seed or at
## random.

## Where a map is entered when nothing else is asked for.
const START := &"start"

## The map (its catalog entry); null for a scene that is not in the catalog.
var location: NelvarLocationDef
## The run this visit belongs to: the player's progress and mutations live there.
var run: NelvarRunState
## The map's seed: the same seed gives the same map.
@warning_ignore("shadowed_global_identifier")
var seed := 0
## Where the Wanderer comes in. Every map knows START.
var entry: StringName = START
## Which visit of the run this is, from 0.
var number := 0
## Made ahead to be seen, not played: the next map GameFlow shows through the Rejection's
## cracks (foresee()). It has no enemies, no interface and no player to steer, and nothing
## in it counts for the run.
var preview := false


## The next visit of `of_run`: map `map_def`, entry `at_entry`. Its seed comes from the
## run's seed, the map and the visit's number (NelvarRunState.seed_for_visit), and the run
## remembers it.
static func next(of_run: NelvarRunState, map_def: NelvarLocationDef, at_entry: StringName = START) -> NelvarVisit:
	var visit := NelvarVisit.new()
	visit.location = map_def
	visit.run = of_run
	visit.entry = at_entry
	visit.number = of_run.visits.size()
	var id := map_def.id if map_def != null else &""
	visit.seed = of_run.seed_for_visit(id, visit.number)
	of_run.close_visit()
	of_run.visits.append({id = id, seed = visit.seed, entry = at_entry, time = 0.0, stages = {}})
	return visit


## A generator for one purpose of this visit (`purpose`: "spawner", "boss"), seeded from
## the visit's seed: the same visit rolls the same.
func rng(purpose: String) -> RandomNumberGenerator:
	var result := RandomNumberGenerator.new()
	result.seed = ("%d/%s" % [seed, purpose]).hash()
	return result


## The visit next() would give `of_run` on `map_def` now, for a preview: the same map, seed
## and number, on a run of its own (copied, so the real one does not remember it). The
## copy plays the same Wanderer: the preview is the very map the Rejection goes on to.
static func foresee(of_run: NelvarRunState, map_def: NelvarLocationDef) -> NelvarVisit:
	var copy := NelvarRunState.create(of_run.seed)
	copy.wanderer = of_run.wanderer
	copy.visits = of_run.visits.duplicate(true)
	var visit := next(copy, map_def)
	visit.preview = true
	return visit


## A visit with no run going: a run of its own whose first visit this is. `with_seed`: an
## explicit seed (the tests); null takes `--seed` or a random one.
static func standalone(map_def: NelvarLocationDef = null, with_seed: Variant = null) -> NelvarVisit:
	var run_seed: int = with_seed if with_seed != null else NelvarRunState.pick_seed()
	return next(NelvarRunState.create(run_seed), map_def)
