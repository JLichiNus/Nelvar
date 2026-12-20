class_name NelvarAbilityInfo
extends Resource
## One of a Wanderer's abilities as the Wanderer choice in the main menu shows it
## (NelvarWandererPanel): its icon, its key and a short exact description (VISION §10:
## read at a glance, true to what it does). The numbers are the GDD's (§2.2, §2.3); keep
## them in step with it.

## The ability's id (NelvarPlayer.abilities()).
@export var id: StringName
@export var title: String
## The input action it is on (NelvarInputLabels.ABILITY_ACTIONS); empty for a passive.
@export var action: StringName
## The key written for it when its action has none in the InputMap: «ЛКМ», «Shift».
@export var key: String
@export var icon: Texture2D
@export_multiline var description: String


## The key it is on, as the player presses it (the InputMap's, so a rebind shows); empty
## for a passive.
func key_label() -> String:
	return NelvarInputLabels.key_name(action, key) if action != &"" else key
