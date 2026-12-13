class_name NelvarEnemyMutations
extends RefCounted
## Отвергнутое (GDD §3.5): the cards the player did not take go to the enemies of every
## ordinary location — both sides of each, as they would be for the player.
##
## An enemy has no kit, so every stat a card changes lands on one of three of its aspects:
## - health — what the player would endure with (health, armour, healing, invulnerability);
## - damage — what the player would hit with (every kind of damage, more shots, piercing);
## - speed — everything else: moving, cooldowns, reach, control.
## A card's side helps or hurts the enemy as it would the player (NelvarStats.goodness),
## by its size (NelvarStats.magnitude) times SHARE: the enemies get two cards for each one
## the player takes. An aspect's factor stays within MIN_FACTOR..MAX_FACTOR.
##
## The Only One has no mutations (LORE): he is no NelvarEnemy and gets none of this.

const SHARE := 0.5
const MIN_FACTOR := 0.5
const MAX_FACTOR := 2.0
const ASPECTS: Array[StringName] = [&"health", &"damage", &"speed"]
const ASPECT_NAMES := {&"health": "здоровье", &"damage": "урон", &"speed": "скорость"}
const HEALTH_STATS: Array[StringName] = [
	&"max_health", &"damage_taken", &"armor", &"invulnerability", &"regen", &"kill_heal",
	&"still_armor", &"moving_vulnerability", &"soul_heal", &"souls_lost",
]
const DAMAGE_STATS: Array[StringName] = [
	&"damage", &"soul_power", &"exodus_rays", &"primary_projectiles", &"projectile_pierce",
]


## The enemies' aspect a player stat lands on.
static func aspect_of(stat: StringName) -> StringName:
	if stat in HEALTH_STATS:
		return &"health"
	if stat in DAMAGE_STATS or String(stat).ends_with("_damage"):
		return &"damage"
	return &"speed"


## Percent each aspect changes by from `cards` (mutation -> how many times the enemies got
## it): {health, damage, speed}, before the limits.
static func percents(cards: Dictionary) -> Dictionary:
	var result := {}
	for aspect in ASPECTS:
		result[aspect] = 0.0
	for mutation: NelvarMutation in cards:
		var times := int(cards[mutation])
		for modifier in mutation.modifiers_at(1):
			var change := NelvarStats.goodness(modifier) * NelvarStats.magnitude(modifier) * SHARE * times
			var aspect := aspect_of(modifier["stat"])
			result[aspect] = float(result[aspect]) + change
	return result


## Multipliers of the enemies' health, damage and speed from `cards`.
static func factors(cards: Dictionary) -> Dictionary:
	var result := {}
	var changes := percents(cards)
	for aspect in ASPECTS:
		result[aspect] = clampf(1.0 + float(changes[aspect]) / 100.0, MIN_FACTOR, MAX_FACTOR)
	return result


## "здоровье +10% · скорость +20%": the aspects that changed, empty when none did.
static func describe(factors_now: Dictionary) -> String:
	var parts := PackedStringArray()
	for aspect in ASPECTS:
		var percent := roundi((float(factors_now.get(aspect, 1.0)) - 1.0) * 100.0)
		if percent != 0:
			parts.append("%s %s%d%%" % [ASPECT_NAMES[aspect], "+" if percent > 0 else "−", absi(percent)])
	return " · ".join(parts)
