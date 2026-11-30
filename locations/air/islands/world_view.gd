class_name NelvarWorldView
extends Node2D
## Island surfaces (one node per occupied chunk), island undersides and bridges.
## The sky below is NelvarCloudSea on its own canvas layer.

const BridgeDetails = preload("res://locations/air/islands/bridge_details.gd")

@export var terrain_style: NelvarTerrainStyle = preload("res://locations/air/islands/terrain_style.tres")

var world: NelvarWorldData
var terrain_art: Array[NelvarIslandArt] = []
var bridge_art: Array[NelvarBridgeArt] = []
var details: Node2D


## `islands` and `bridges`: their art, baked (in the order of the data's islands and bridges).
func build(data: NelvarWorldData, islands: Array[NelvarIslandArt], bridges: Array[NelvarBridgeArt]) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	world = data
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	terrain_art = islands
	bridge_art = bridges
	for leaf in data.leaves:
		var chunk := NelvarWorldChunk.new()
		chunk.setup(data, leaf, terrain_art)
		add_child(chunk)
	details = BridgeDetails.new()
	details.world = data
	details.bridge_art = bridge_art
	add_child(details)
	queue_redraw()


## F3: the chunk grid and the collision boundaries.
func show_chunks(shown: bool) -> void:
	if details == null:
		return
	details.show_chunks = shown
	details.queue_redraw()


func _draw() -> void:
	if world == null:
		return
	for art in terrain_art:
		draw_texture_rect(art.underside_texture, art.world_rect, false)
