class_name NelvarThrownBody
extends Node2D
## The Wanderer in an expulsion's picture (NelvarExpulsion): a copy of their body's sprites as
## they stood, turning about its middle, on a layer over the map where the body itself cannot
## be. The body is hidden by of(); whoever asked shows it again.

## The body's middle as it stood, and the feet, in the world.
var stood := Vector2.ZERO
var feet := Vector2.ZERO

var _copy: Node2D


## A copy of `player`'s body where they stand, for a parent lying on the world.
static func of(player: NelvarPlayer) -> NelvarThrownBody:
	var body := player.body_visual
	var sprites := body.sprites()
	var top := sprites[sprites.size() - 1]
	var thrown := NelvarThrownBody.new()
	thrown.name = "Flyer"
	thrown.feet = player.global_position
	thrown.stood = body.global_position + (top.position + top.offset) * body.global_scale
	thrown.position = thrown.stood
	thrown._copy = Node2D.new()
	thrown._copy.name = "Copy"
	thrown._copy.position = body.global_position - thrown.stood
	thrown._copy.scale = body.global_scale
	thrown._copy.modulate = body.modulate
	thrown.add_child(thrown._copy)
	for sprite in sprites:
		# No signals: they would reach the body itself.
		var twin := sprite.duplicate(0) as AnimatedSprite2D
		if sprite.material is ShaderMaterial:
			twin.material = sprite.material.duplicate()
		thrown._copy.add_child(twin)
		twin.play(sprite.animation)
		twin.set_frame_and_progress(sprite.frame, sprite.frame_progress)
		twin.speed_scale = 1.0 / maxf(Engine.time_scale, 0.1)
	player.visible = false
	return thrown


## Nothing under them any more for a shadow to lie on.
func drop_shadow() -> void:
	for twin: CanvasItem in _copy.get_children():
		if twin.material is ShaderMaterial:
			(twin.material as ShaderMaterial).set_shader_parameter(&"hide_shadow", true)


## They stand still as they are (frozen), or move again.
func stop(still := true) -> void:
	for twin: AnimatedSprite2D in _copy.get_children():
		twin.speed_scale = 0.0 if still else 1.0 / maxf(Engine.time_scale, 0.1)
