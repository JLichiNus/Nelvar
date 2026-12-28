class_name NelvarLanding
extends Node2D
## How the Wanderer comes down on a map after the Rejection (GDD §1.2), the map's own:
## NelvarLocationDef.landing names the script; on a map without one they are simply there when
## the tear's shockwave runs out. GameFlow puts one on the new map, where the Wanderer
## stands, while the tear still covers the screen, then calls in turn:
##
## prepare(), nothing of the map seen yet; fall(), the map shown in a fading flash; hit(), at
## the moment fall() returns, together with the tear's shockwave.
##
## Until hit() the Wanderer is `held` and nothing hurts them; the game runs slowed, so the
## fall is in real time (NelvarExpulsion.real_tween()). The body is what falls
## (player.body_visual): the Wanderer's own place is the spot they come down on.
##
## It knows nothing of the map left behind. GameFlow is not named here, as in NelvarExpulsion.

var player: NelvarPlayer


func setup(the_player: NelvarPlayer) -> void:
	player = the_player


## Everything ready for the fall: the body out of sight.
func prepare() -> void:
	pass


## The Wanderer comes down; returns as they hit the ground, the body back in its place.
func fall() -> void:
	pass


## They have landed and play on. What the landing leaves (dust, light) goes on by itself;
## the landing frees itself when that is over.
func hit() -> void:
	queue_free()
