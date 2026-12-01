class_name NelvarFireThing
extends NelvarThing
## Anything standing on a fire map (NelvarThing): plants lean in the hot gusts, and
## sparks fly up from vents and smouldering trees.

const Kind = NelvarFireData.Kind


func _kind_names() -> Array:
	return Kind.keys()


func _is_rock() -> bool:
	return thing.kind in [Kind.ROCK, Kind.CRYSTALS]


func _is_round() -> bool:
	return thing.kind == Kind.TREE or thing.kind == Kind.SNAG


func occludes() -> bool:
	return thing.kind not in [Kind.VENT, Kind.ASH_FLOWER, Kind.EMBER_GRASS]


## World points where sparks fly up from this thing.
func spark_points() -> PackedVector2Array:
	var points := PackedVector2Array()
	for point in (art as NelvarFireArt).sparks:
		points.append(position + point * STEP)
	return points
