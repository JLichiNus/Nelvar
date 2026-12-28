class_name NelvarLocationDef
extends Resource
## One map, as the game knows it without opening it: which reality it belongs to, its
## name, its scene, whether «Играть» may start there. Every map has one in locations/,
## listed in the catalog (NelvarLocationCatalog); the map's scene points back to it
## (NelvarLocation.definition). A reality may have any number of maps.

## Stable name: typed in the console (/start), used by the transitions.
@export var id: StringName
## The reality the map belongs to: colours, cursor, pause menu, music.
@export var reality: NelvarMenuElement
## The info panel's title, before the seed: "ЛЁД 2 · ПЕЩЕРА".
@export var title := ""
@export_file("*.tscn") var scene := ""
## «Играть» picks among the maps with this on when no start is chosen (/start); the
## Rejection carries the Wanderer on among them too (NelvarRunState.next_location()).
@export var random_start := false
## The map's reality grows intolerant of the Wanderer and throws them on (NelvarRejection,
## GDD §1.2). Off on the Void, where the run ends.
@export var rejection := true
## How the map throws the Wanderer out (a script extending NelvarExpulsion); none: rifts and
## the tear, as from every map to the Void.
@export var expulsion: GDScript
## How the Wanderer comes down on the map after a Rejection (a script extending
## NelvarLanding); none: the tear's shockwave alone.
@export var landing: GDScript
## The shaders of the map's backdrops (its NelvarCloudSea layers): GameFlow has them compiled
## under a run's first curtain, or each would stop the game when the map is made ahead. Any
## other shader first needed in the middle of play goes here too (the crater's splashes).
@export var backdrops: Array[Shader] = []
## The same for shaders of the map that draw a mesh (a wind current's): on a mesh the engine
## compiles a shader apart, one drawn on a rectangle does not count.
@export var mesh_shaders: Array[Shader] = []
## For a map with lights (Light2D), its shaders that a light may fall on: what is lit is drawn
## by a variant of its shader compiled apart. Such a map also has the engine's plain shader and
## the Wanderer's compiled lit.
@export var lit_shaders: Array[Shader] = []
