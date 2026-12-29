class_name NelvarExpulsion
extends Node2D
## How a map throws the Wanderer out (GDD §1.2), the map's own: NelvarLocationDef.expulsion
## names the script, a map without one tears in rifts (NelvarRifts). NelvarRejection puts one
## on the map as the reality begins to tear.
##
## Two parts. While the reality tears (RUPTURE_TIME s, rejection.rupture_progress() 0..1) it is
## on the map, drawing its signs in its own _process: the Wanderer still plays, so nothing may
## hurt them or take the ground away. Then GameFlow calls throw_out(), and when that returns
## the Void's cracks (NelvarRejectionTear) open over whatever it left on the screen.
##
## It may be freed at any time (the console heals the reality, the change fails): what it
## changed outside itself (the Wanderer's body, the camera, the map) it puts back in its
## _exit_tree().
##
## It knows nothing of the map to come. GameFlow and the tear are not named here: the
## tests compile this class before the autoloads exist.

var rejection: NelvarRejection

## What of the map is not drawn (hide_part()): [node, property, what it was].
var _hidden: Array[Array] = []


func setup(on_map: NelvarRejection) -> void:
	rejection = on_map


## The Wanderer can be thrown out from where they are now. If not, the tear alone takes them,
## as on a map with no expulsion. Here: they stand on the ground, on their own feet.
func can_throw() -> bool:
	var player := rejection.player
	return is_instance_valid(player) and not (player.is_dead() or player.is_falling()
		or player.is_airborne() or player.is_tethered())


## The reality throws the Wanderer out; returns when the cracks may open. It runs in real
## time (real_tween()): the game slows to a tenth meanwhile. This node is processed even in a
## paused game, the Wanderer is `held` and nothing hurts them. /rejection comes here with no
## rupture before it.
func throw_out() -> void:
	pass


## A tween on `node` that neither the slow motion nor the pause holds back, its steps parallel.
static func real_tween(node: Node) -> Tween:
	var tween := node.create_tween().set_parallel()
	tween.set_ignore_time_scale(true)
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	return tween


# --- For a map's own expulsion: a picture of its own over the map's -----------------------

## A view of `pixels` art pixels, a fragment each. `still`: not drawn till asked.
func art_view(title: String, pixels: Vector2i, still: bool) -> SubViewport:
	var view := SubViewport.new()
	view.name = title
	view.disable_3d = true
	view.transparent_bg = true
	view.size = pixels
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED if still else SubViewport.UPDATE_ALWAYS
	add_child(view)
	return view


## `shader` over all of `view`; its material.
static func backdrop(view: SubViewport, shader: Shader) -> ShaderMaterial:
	var rect := ColorRect.new()
	rect.size = Vector2(view.size)
	rect.material = ShaderMaterial.new()
	(rect.material as ShaderMaterial).shader = shader
	view.add_child(rect)
	return rect.material


## `view` on the screen, `art` units an art pixel.
static func shown(view: SubViewport, art: float) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.texture = view.get_texture()
	sprite.scale = Vector2.ONE * art
	return sprite


## A part of the map under the picture need not be drawn: `property` of `node` is `value` till
## show_parts().
func hide_part(node: Node, property: StringName, value: bool) -> void:
	if node != null:
		_hidden.append([node, property, node.get(property)])
		node.set(property, value)


## All that hide_part() hid is as it was.
func show_parts() -> void:
	for entry in _hidden:
		if is_instance_valid(entry[0]):
			(entry[0] as Node).set(entry[1], entry[2])
	_hidden.clear()


## A sound over the whole screen, once.
func play(stream: AudioStream, volume: float) -> void:
	var sound := AudioStreamPlayer.new()
	sound.stream = stream
	sound.bus = &"SFX"
	sound.volume_db = volume
	sound.finished.connect(sound.queue_free)
	add_child(sound)
	sound.play()
