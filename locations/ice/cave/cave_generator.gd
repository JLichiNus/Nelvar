class_name NelvarCaveGenerator
extends NelvarCaveThingStage
## Lays out the ice cave from a seed: the halls (cold arenas, sunny halls, dark halls,
## grottos), the passages between them — a spanning tree of the Delaunay triangulation
## of the halls plus a share of its other edges, so there are loops and many ways to a
## place — winding, with niches and slits, a grotto at the end of each dead end; the ice
## pillars; the walls' distance field with the thin walls cut away; the sunny spots and
## their snow, the icy passages and the start; chasms with ice arches, crevasses with
## snow bridges, geysers, the lakes (frozen, melting, open water), the Frozen Beast's lair
## in a face of the biggest cold hall, the creatures frozen into the lakes and the walls
## and floating on the water, everything standing on the floor, and Линька.
##
## Every stage draws from its own seeded generator. After each chasm, crevasse and
## melting or open lake the floor is searched from the start: what would cut a hall off
## (or most of the floor) is not kept, so melting ice and open water never lie on the
## only way anywhere, and every chasm on a needed way has an arch.
##
## The stages are a chain of classes in generator/, one per group, each using only those
## below it: NelvarCaveLayout (the shared state, the halls, passages, grottos, niches,
## pillars and the zones), NelvarCaveDropStage (chasms, crevasses), NelvarCaveWaterStage
## (geysers, lakes, thin ice, creatures, floaters), NelvarCaveLairStage (the Frozen
## Beast's lair), NelvarCaveThingStage (the placement rules and the things); the walls
## (NelvarCaveCarver) and the reachability checks (NelvarCaveReach) are parts of their own.


func generate(config: NelvarCaveConfig, world_seed: int) -> NelvarCaveData:
	var error := config.validation_error()
	if not error.is_empty():
		push_error("Cave config: " + error)
		return null
	_config = config
	_data = NelvarCaveData.new()
	_data.world_seed = world_seed
	_data.bounds = Rect2(-config.size * 0.5, config.size)
	_grid.clear()
	_halls(_rng("halls"))
	_graph(_rng("graph"))
	# Тайник's grotto on about one map in ten (cache_chance), each on a stream of its own; the
	# console may force it (NelvarCache.forced, /cache next). Before the grottos, so it has
	# the first pick of the room between the halls; on a map without it nothing changes.
	if _rng("cache_chance").randf() < _config.cache_chance or NelvarCache.forced:
		_cache_grotto(_rng("cache_grotto"))
	_grottos(_rng("grottos"))
	_niches(_rng("niches"))
	_columns(_rng("columns"))
	NelvarCaveCarver.new().carve(_config, _data)
	_data.index_halls()
	_data.index_passages()
	_zones(_rng("zones"))
	_reach = NelvarCaveReach.new(_data)
	_chasms(_rng("chasms"))
	_data.index_chasms()
	_crevasses(_rng("crevasses"))
	_data.index_crevasses()
	_geysers(_rng("geysers"))
	_lair(_rng("lair"))
	_lakes(_rng("lakes"))
	_thin_ice(_rng("thin"))
	_creatures(_rng("creatures"))
	_floaters(_rng("floaters"))
	_things(_rng("things"))
	_embedded(_rng("embedded"))
	# Last, so the layout before it stays as it was: it clears the few things in its way. On
	# about one map in six (shed_chance), rolled on a stream of its own.
	# The console may force it (NelvarShed.forced, /shed next).
	if _rng("shed_chance").randf() < _config.shed_chance or NelvarShed.forced:
		_shed(_rng("shed"))
	# After Линька, on a stream of its own: it clears the few things on its circles.
	_marks(_rng("marks"))
	# After the marks, on a stream of its own: it clears the few things round the nests.
	_nests(_rng("nests"))
	# Тайник in its grotto, last: it clears the things in its way.
	_cache(_rng("cache"))
	_data.finish()
	var result := _data
	_data = null
	_reach = null
	_grid.clear()
	_hazard_boxes.clear()
	_arenas_ready = false
	return result
