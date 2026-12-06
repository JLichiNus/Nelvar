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
## Wanderer is chosen, and its font and accent dress the Wanderer's name.
@export var reality: NelvarMenuElement
@export_file("*.tscn") var scene: String
## The style of play, a line or two.
@export_multiline var style: String
## What works by itself, with no key (the Soul Devourer's souls); null if none.
@export var passive: NelvarAbilityInfo
## In the order of the ability bar (NelvarPlayer.abilities()).
@export var abilities: Array[NelvarAbilityInfo] = []
