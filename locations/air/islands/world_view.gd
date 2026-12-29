class_name NelvarWorldView
extends Node2D
## Island surfaces (one node per occupied chunk) and island undersides.
## The sky below is NelvarCloudSea on its own canvas layer.

const WorldDetails = preload("res://locations/air/islands/world_details.gd")

@export var terrain_style: NelvarTerrainStyle = preload("res://locations/air/islands/terrain_style.tres")

var world: NelvarWorldData
var terrain_art: Array[NelvarIslandArt] = []
var details: Node2D
## An island drawn elsewhere (Тайник's upper island, over everything: the map's own), or -1.
var hidden_island := -1
## The islands sinking into the clouds or gone (NelvarFallingIsland draws them), id -> true.
var _taken := {}


## `islands`: their art, baked (in the order of the data's islands); `breathe`: awaited after
## each chunk (NelvarLocation.breathe()).
func build(data: NelvarWorldData, islands: Array[NelvarIslandArt], breathe := Callable()) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	world = data
	terrain_art = islands
	for leaf in data.leaves:
		var chunk := NelvarWorldChunk.new()
		chunk.setup(data, leaf, terrain_art)
		add_child(chunk)
		if breathe.is_valid():
			await breathe.call()
	details = WorldDetails.new()
	details.world = data
	add_child(details)
	queue_redraw()


## Island `id` is drawn by someone else from now on, or here again.
func take(id: int, taken: bool) -> void:
	if taken == _taken.has(id):
		return
	if taken:
		_taken[id] = true
	else:
		_taken.erase(id)
	queue_redraw()
	for child in get_children():
		if child is NelvarWorldChunk and (child as NelvarWorldChunk).chunk.island_ids.has(id):
			(child as NelvarWorldChunk).queue_redraw()


## The island is drawn here.
func shows(id: int) -> bool:
	return id != hidden_island and not _taken.has(id)


## F3: the chunk grid and the collision boundaries.
func show_chunks(shown: bool) -> void:
	if details == null:
		return
	details.show_chunks = shown
	details.queue_redraw()


func _draw() -> void:
	if world == null:
		return
	for i in terrain_art.size():
		if shows(i):
			draw_texture_rect(terrain_art[i].underside_texture, terrain_art[i].world_rect, false)
