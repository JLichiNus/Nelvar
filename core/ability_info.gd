class_name NelvarAbilityInfo
extends Resource
## One of a Wanderer's abilities as the Wanderer choice in the main menu shows it
## (NelvarWandererPanel): its icon, its key and a short exact description (VISION §10:
## read at a glance, true to what it does). The numbers are the GDD's (§2.2, §2.3); keep
## them in step with it.

## The ability's id (NelvarPlayer.abilities()).
@export var id: StringName
@export var title: String
## The key it is on, as the player presses it: «ЛКМ», «Shift»; empty for a passive.
@export var key: String
@export var icon: Texture2D
@export_multiline var description: String
