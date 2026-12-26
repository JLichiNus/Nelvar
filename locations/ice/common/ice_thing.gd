class_name NelvarIceThing
extends NelvarThing
## Anything standing on an ice map (NelvarThing): plants lean in the wind, ice glints now
## and then, a petrified creature opens its eye while the player is near and watches them.
## The map keeps only those near the screen at it (attend()): there are hundreds.

const Kind = NelvarIceData.Kind
const EYE_COLORS := [Color8(58, 62, 70), Color8(214, 236, 244), Color8(22, 34, 58)]
const SPARKLE := Color(1.0, 1.0, 1.0, 0.95)

## The sparkle shown now (index into art.sparkles, -1 none) and when it changes.
var _sparkle := -1
var _sparkle_timer := 0.0
## Its art has something to do each frame.
var _lively := false


func setup(spec, artwork: NelvarSpriteArt = null) -> void:
	_sparkle_timer = fmod(float(spec.appearance_seed & 0xffff) / 997.0, 3.0)
	set_process(false)
	super.setup(spec, artwork)


func set_art(artwork: NelvarSpriteArt) -> void:
	var ice := artwork as NelvarIceArt
	_lively = thing.kind == Kind.STATUE or ice.eye.is_finite() or not ice.sparkles.is_empty()
	set_process(_lively)
	super.set_art(artwork)


## Glints and watches only within `view`.
func attend(view: Rect2) -> void:
	set_process(_lively and view.has_point(position))


func _kind_names() -> Array:
	return Kind.keys()


func _is_rock() -> bool:
	return thing.kind in [Kind.ROCK, Kind.ICE_BLOCK, Kind.DRIFT, Kind.ICE_STONE, Kind.CRYSTAL, Kind.STALAGMITE]


func _is_round() -> bool:
	return thing.is_tree()


func _eye_colors() -> PackedColorArray:
	return PackedColorArray(EYE_COLORS)


## Low things on the ground never hide the player.
func occludes() -> bool:
	return thing.kind not in [Kind.DRY_GRASS, Kind.DRIFT, Kind.BONES]


func _process(delta: float) -> void:
	# Processing comes on by itself when the node is ready, art or not.
	if art == null:
		return
	var sparkles := (art as NelvarIceArt).sparkles
	if not sparkles.is_empty():
		_sparkle_timer -= delta
		if _sparkle_timer <= 0.0:
			# A short glint, then a while of nothing.
			if _sparkle >= 0:
				_sparkle = -1
				_sparkle_timer = randf_range(1.5, 4.5)
			else:
				_sparkle = randi_range(0, sparkles.size() - 1)
				_sparkle_timer = 0.18
			queue_redraw()
	_watch(delta)


func _draw_marks() -> void:
	var sparkles := (art as NelvarIceArt).sparkles
	if _sparkle < 0 or _sparkle >= sparkles.size():
		return
	var at := sparkles[_sparkle] * STEP
	var cell := Vector2.ONE * STEP
	draw_rect(Rect2(at, cell), SPARKLE)
	for offset: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_rect(Rect2(at + offset * STEP, cell), Color(1, 1, 1, 0.45))
