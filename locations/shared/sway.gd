class_name NelvarSway
extends RefCounted
## The wind a map's plants lean in: two slow waves rolling across the world. Each map gives
## its own (strength, how fast they change along x and along y, how fast they roll), adds
## the plants that sway (art.sway > 0) and calls update() each frame; a plant on screen is
## told the wind's strength at its place through set_gust(value) and redraws its lean.

## The waves: (strength, per world unit along x, along y, radians a second).
var _waves: Array[Vector4] = []
## The plants: Node2D with set_gust(float).
var _nodes: Array = []


func _init(slow: Vector4, quick: Vector4) -> void:
	_waves = [slow, quick]


## The wind's strength at `world` at `time` (the map's animation seconds): about -1..1.
func gust(world: Vector2, time: float) -> float:
	var sum := 0.0
	for wave in _waves:
		sum += wave.x * sin(world.x * wave.y + world.y * wave.z - time * wave.w)
	return sum


## A plant that sways from now on (a Node2D with set_gust(float)).
func add(node: Node2D) -> void:
	_nodes.append(node)


## Leans the plants within `view` (the world on screen) in the wind at `time`; the rest wait.
func update(time: float, view: Rect2) -> void:
	for node in _nodes:
		if view.has_point(node.position):
			node.set_gust(gust(node.position, time))
