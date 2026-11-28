class_name NelvarWind
extends RefCounted
## The air over a map and the player's wind in it: ash, smoke, steam and spores drift
## with DRIFT, and the player's wind attacks blow them away (gusts_in()).

## The drift of the air, world units a second.
const DRIFT := Vector2(16.0, 5.0)


## The player's wind attacks now flying in `scene`: [position, velocity, radius].
static func gusts_in(scene: Node) -> Array:
	var result := []
	if scene == null:
		return result
	for child in scene.get_children():
		if not child is Area2D or not "direction" in child:
			continue
		var area := child as Area2D
		var direction: Vector2 = child.get("direction")
		if "speed" in child:
			result.append([area.global_position, direction * float(child.get("speed")), 34.0])
		elif "travel_distance" in child:
			var reach := 40.0 * area.scale.x
			result.append([area.global_position,
				direction * float(child.get("travel_distance")) / maxf(0.1, float(child.get("duration"))), reach])
	return result
