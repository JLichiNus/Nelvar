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
