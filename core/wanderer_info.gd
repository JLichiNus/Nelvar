class_name NelvarWandererInfo
extends Resource
## What the Wanderer choice in the main menu (NelvarWandererPanel) tells of one playable
## Wanderer (GDD §2): its name, its reality, its style of play in a line, its passive and its
## abilities.
## Its health, armour and speed are not repeated here: the panel reads them from the
## Wanderer's scene, so they never drift from the game's.

@export var id: StringName
@export var title: String
## The reality the Wanderer is a version of (GDD §2): the menu turns into it while the
## Wanderer is chosen.
@export var reality: NelvarMenuElement
## The Wanderer's own colour, close to its body's: its name on the card when its
## reality has no font of its own (a reality's font has its colours baked in).
## The reality's accent keeps dressing the rest of the menu.
@export var color := Color.WHITE
@export_file("*.tscn") var scene: String
## The style of play, a line or two.
@export_multiline var style: String
## What works by itself, with no key (the Soul Devourer's souls); null if none.
@export var passive: NelvarAbilityInfo
## In the order of the ability bar (NelvarPlayer.abilities()).
@export var abilities: Array[NelvarAbilityInfo] = []
## The shaders of its attacks: GameFlow has them compiled before the run's first map, or the
## first use of an ability would stop the game.
@export var shaders: Array[Shader] = []
