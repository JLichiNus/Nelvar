class_name NelvarCraterGenerator
extends NelvarCraterCacheStage
## Lays out the volcano from a seed: the crater lake and its vent, the capes reaching
## into it, the broad rim with its terraces, the spawn on the southern terrace, boiling
## patches, broad floes of magma crust sharing out the lake and stones of crust in the
## open lava (some of the stones sink now and then and come up again), roads of cooled
## lava (a ring along the rim, spurs to the capes and terraces), the Fire Giant's lair on a
## far cape, geysers, fumaroles under
## smoke banks, the rocks, snags and few plants of the top, Линька's husk, and on some
## maps Тайник's islet in the lake's middle with the rock of its sleeping geyser.
##
## Every stage draws from its own seeded generator, so changing one leaves the others.
## The stages live in a chain of layers under this one (NelvarCraterLayout,
## NelvarCraterRimStage, NelvarCraterThingStage, NelvarCraterCacheStage); the floes are laid by NelvarCraterFloes.

var _floes := NelvarCraterFloes.new()


func generate(config: NelvarCraterConfig, world_seed: int) -> NelvarCraterData:
	var error := config.validation_error()
	if not error.is_empty():
		push_error("Crater config: " + error)
		return null
	_config = config
	_data = NelvarCraterData.new()
	_data.world_seed = world_seed
	_grid.clear()
	_lake(_rng("lake"))
	_capes(_rng("capes"))
	_summit(_rng("summit"))
	_spawn()
	# Тайник on about one map in ten, rolled on a stream of its own before the boils and the
	# floes: they keep out of the middle it needs (NelvarCraterCacheStage).
	_cache_roll(_rng("cache_chance"))
	_boils(_rng("boils"))
	_floes.lay(_data, _config, _rng("floes"))
	_data.index_floes()
	_flows(_rng("flows"))
	_data.index_flows()
	_lair(_rng("lair"))
	_geysers(_rng("geysers"))
	_vents(_rng("vents"))
	_rocks(_rng("rocks"))
	_crystals(_rng("crystals"))
	_snags(_rng("snags"))
	_plants(_rng("plants"))
	# Last, so the layout before it stays as it was: it clears the few things in its way. On
	# about one map in six (shed_chance), rolled on a stream of its own.
	# The console may force it (NelvarShed.forced, /shed next).
	if _rng("shed_chance").randf() < _config.shed_chance or NelvarShed.forced:
		_shed(_rng("shed"))
	# After Линька, on a stream of its own: it clears the few things on its circles.
	_marks(_rng("marks"))
	# After the marks, on a stream of its own: it clears the few things round the nests.
	_nests(_rng("nests"))
	# Тайник's rock, islet and puzzle in the lake's middle: nothing else is laid there.
	_cache(_rng("cache"))
	_data.finish()
	for i in _data.floes.size():
		_data.floes[i].id = i
	var result := _data
	_data = null
	_grid.clear()
	return result


func _rng(stage: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:crater:%s" % [_data.world_seed, stage]).hash()
	return rng
