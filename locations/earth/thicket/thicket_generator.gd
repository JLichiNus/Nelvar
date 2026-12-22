class_name NelvarThicketGenerator
extends NelvarThicketCacheStage
## Lays out the giant forest from a seed: the floor and the ring of giants round
## it, the start on a southern clearing with a giant right north of it, the giants inside,
## the ponds, the fallen giant, the clearings, the ant trails between them (a spanning tree
## and a few loops, found round the trunks, the ponds and the fallen giant), the lily pads
## and the rafts, the hazards, the spiders' webs, the Rhino Beetle's lair, the Mushrooms
## among the puffballs and everything lying about; now and then Тайник.
##
## Every stage draws from its own seeded generator, so changing one stage leaves the others
## as they were. Solid things keep a passage wider than a hopper between them; trails, the
## clearings' middles and the start stay free.


func generate(config: NelvarThicketConfig, world_seed: int) -> NelvarThicketData:
	var error := config.validation_error()
	if not error.is_empty():
		push_error("Thicket config: " + error)
		return null
	_config = config
	_data = NelvarThicketData.new()
	_data.world_seed = world_seed
	_grid.clear()
	_reach_cache = null
	_floor(_rng("floor"))
	_fallen(_rng("fallen"))
	_ponds(_rng("ponds"))
	_inner_giants(_rng("giants"))
	_ring(_rng("ring"))
	_clearings(_rng("clearings"))
	_trails(_rng("trails"))
	_data.index_trails()
	_water(_rng("water"))
	_hazards(_rng("hazards"))
	_lair(_rng("lair"))
	_webs(_rng("webs"))
	_sleeper_mushrooms(_rng("mushrooms"))
	_data.index_hazards()
	_things(_rng("things"))
	# Last, so the layout before it stays as it was: it clears the few things in its way. On
	# about one map in six (shed_chance), rolled on a stream of its own.
	# The console may force it (NelvarShed.forced, /shed next).
	if _rng("shed_chance").randf() < _config.shed_chance or NelvarShed.forced:
		_shed(_rng("shed"))
	# After Линька, on a stream of its own: it clears the few things on its circles.
	_marks(_rng("marks"))
	# After the marks, on a stream of its own: it clears the few things round the nests.
	_nests(_rng("nests"))
	# Last, on a roll and a stream of its own (about one map in ten; the console may force it:
	# NelvarCache.forced, /cache next): it keeps the puffballs, the Mushrooms and the things off.
	if _rng("cache_chance").randf() < _config.cache_chance or NelvarCache.forced:
		_cache(_rng("cache"))
	_data.finish()
	var result := _data
	_data = null
	_grid.clear()
	_reach_cache = null
	return result


func _rng(stage: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:thicket:%s" % [_data.world_seed, stage]).hash()
	return rng
