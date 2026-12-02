class_name NelvarEarthThing
extends NelvarThing
## Anything standing on an earth map (NelvarThing): plants sway, a petrified creature
## opens its eye while the player is near and watches them.

const Kind = NelvarEarthData.Kind
const EYE_COLORS := [Color8(46, 50, 54), Color8(232, 222, 168), Color8(36, 22, 26)]


func setup(spec, artwork: NelvarSpriteArt = null) -> void:
	if spec.kind == Kind.LILY:
		# Flat on the water, under everything that stands.
		z_index = -1
	set_process(spec.kind == Kind.STATUE)
	super.setup(spec, artwork)


func _kind_names() -> Array:
	return Kind.keys()


func _is_rock() -> bool:
	return thing.kind == Kind.ROCK


func _eye_colors() -> PackedColorArray:
	return PackedColorArray(EYE_COLORS)


## Tiny things on the ground never hide the player.
func occludes() -> bool:
	return thing.kind != Kind.LILY


func _process(delta: float) -> void:
	_watch(delta)
