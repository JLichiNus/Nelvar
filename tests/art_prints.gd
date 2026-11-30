extends "res://tests/support/nelvar_test.gd"
## Fingerprints of every map's art (not a test, not in run_all): for before/after checks of
## speed work that must not change a pixel. Per map and seed: the generator's data (every
## script variable, deep) and every texture and image in the scene once all art is in
## (enemies left out: when they come is timing). Prints one SHA-256 per map and seed, and
## with --out writes the per-texture hashes as JSON to diff two runs.
##
##   godot --headless --path . --script tests/art_prints.gd -- --out=prints.json
##   ... -- --maps=crater,cave   ... -- --seeds=3

const MAPS := {
	"islands": "res://locations/air/islands/islands.tscn",
	"thicket": "res://locations/earth/thicket/thicket.tscn",
	"crater": "res://locations/fire/crater/crater.tscn",
	"cave": "res://locations/ice/cave/cave.tscn",
	"void": "res://locations/void/void.tscn",
}
const FIRST_SEED := 20261130
const SEED_STEP := 7919

var _seen := {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var maps: Array = MAPS.keys()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--maps="):
			maps = Array(argument.trim_prefix("--maps=").split(",", false))
	var seeds := arg_int("seeds", 3)
	var all := {}
	for id: String in maps:
		for index in seeds:
			var world_seed := FIRST_SEED + index * SEED_STEP
			printerr("prints %s %d" % [id, world_seed])
			var entry := {"data": _data_print(id, world_seed)}
			var game = (load(MAPS[id]) as PackedScene).instantiate()
			game.visit = NelvarVisit.standalone(game.definition, world_seed)
			root.add_child(game)
			current_scene = game
			while _painting(game):
				await process_frame
			await process_frame
			var textures := _textures(game)
			entry["textures"] = textures
			var whole := HashingContext.new()
			whole.start(HashingContext.HASH_SHA256)
			whole.update(entry["data"].to_utf8_buffer())
			whole.update(",".join(textures).to_utf8_buffer())
			entry["all"] = whole.finish().hex_encode()
			print("%-8s %d  %s  (%d textures)" % [id, world_seed, entry["all"], textures.size()])
			all["%s/%d" % [id, world_seed]] = entry
			game.queue_free()
			for _i in 5:
				await process_frame
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			var file := FileAccess.open(argument.trim_prefix("--out="), FileAccess.WRITE)
			file.store_string(JSON.stringify(all, "  "))
			file.close()
	await _silence()
	quit(0)


func _painting(game) -> bool:
	if game.has_method("is_painting"):
		return game.is_painting()
	var queue = game.get("_queue")
	return queue != null and queue.busy()


## The generator's output on the scene's own config, every script variable deep.
func _data_print(id: String, world_seed: int) -> String:
	var game = (load(MAPS[id]) as PackedScene).instantiate()
	var data: Array = []
	match id:
		"islands":
			var world := NelvarWorldGenerator.new().generate(game.world_config, world_seed)
			var forest := NelvarForestGenerator.new().generate(world, game.forest_config)
			data = [world, forest, NelvarPropGenerator.new().generate(world, forest, game.forest_config,
				game.prop_config)]
		"thicket":
			data = [NelvarThicketGenerator.new().generate(game.config, world_seed)]
		"crater":
			data = [NelvarCraterGenerator.new().generate(game.config, world_seed)]
		"cave":
			data = [NelvarCaveGenerator.new().generate(game.config, world_seed)]
		"void":
			data = [NelvarVoidGenerator.new().generate(world_seed)]
	game.free()
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	_seen.clear()
	_feed(context, data, 0)
	return context.finish().hex_encode()


func _feed(context: HashingContext, value: Variant, depth: int) -> void:
	if depth > 12:
		return
	if value is Object:
		if value == null or not is_instance_valid(value):
			context.update("null".to_utf8_buffer())
			return
		if value is Node or value is Resource and not value is Image:
			if value is Texture2D:
				context.update(_image_hash((value as Texture2D).get_image()).to_utf8_buffer())
			return
		if value is Image:
			context.update(_image_hash(value).to_utf8_buffer())
			return
		var id: int = value.get_instance_id()
		if _seen.has(id):
			context.update(("ref%d" % _seen[id]).to_utf8_buffer())
			return
		_seen[id] = _seen.size()
		for property in value.get_property_list():
			if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
				context.update(String(property["name"]).to_utf8_buffer())
				_feed(context, value.get(property["name"]), depth + 1)
		return
	if value is Array:
		for item in value:
			_feed(context, item, depth + 1)
		return
	if value is Dictionary:
		for key in value:
			_feed(context, key, depth + 1)
			_feed(context, value[key], depth + 1)
		return
	if value is Callable or value is Signal:
		return
	context.update(var_to_bytes(value))


## Hashes of every texture and image in the scene (each object once), sorted: the order
## the late art comes in is timing.
func _textures(game: Node) -> Array:
	var found := {}
	var stack: Array[Node] = [game]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node.is_in_group(&"enemies"):
			continue
		for child in node.get_children(true):
			stack.append(child)
		for property in node.get_property_list():
			var value: Variant = node.get(property["name"])
			_collect(value, found)
	var hashes: Array = []
	for object: Variant in found.values():
		if not object is Object:
			continue
		if object is Texture2D:
			var image := (object as Texture2D).get_image()
			hashes.append(_image_hash(image))
		elif object is Image:
			hashes.append(_image_hash(object))
	for key: Variant in found:
		if key is String:
			hashes.append(_bytes_hash(found[key]))
	hashes.sort()
	return hashes


func _collect(value: Variant, found: Dictionary, depth: int = 0) -> void:
	if depth > 8:
		return
	if value is Object:
		if not is_instance_valid(value) or value is Node:
			return
		var id: int = value.get_instance_id()
		if found.has(id):
			return
		if value is Texture2D or value is Image:
			found[id] = value
		elif value is ShaderMaterial:
			found[id] = null
			var material := value as ShaderMaterial
			if material.shader != null:
				for uniform in material.shader.get_shader_uniform_list():
					_collect(material.get_shader_parameter(uniform["name"]), found, depth + 1)
		elif value is RefCounted and value.get_script() != null:
			found[id] = null
			for property in value.get_property_list():
				if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
					var inner: Variant = value.get(property["name"])
					if inner is PackedByteArray or inner is PackedFloat32Array or inner is PackedColorArray:
						found["%d.%s" % [id, property["name"]]] = inner
					else:
						_collect(inner, found, depth + 1)
	elif value is Array:
		for item in value:
			if item is Object or item is Array or item is Dictionary:
				_collect(item, found, depth + 1)
	elif value is Dictionary:
		for item in value.values():
			if item is Object or item is Array or item is Dictionary:
				_collect(item, found, depth + 1)


func _image_hash(image: Image) -> String:
	if image == null:
		return "null"
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(var_to_bytes([image.get_width(), image.get_height(), image.get_format()]))
	context.update(image.get_data())
	return context.finish().hex_encode()


func _bytes_hash(value: Variant) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(var_to_bytes(value))
	return context.finish().hex_encode()
