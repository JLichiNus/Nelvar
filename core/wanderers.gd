class_name NelvarWanderers
extends RefCounted
## The Wanderers one can play (GDD §2): each one's id and what the Wanderer choice of the
## main menu tells of it (NelvarWandererInfo: name, reality, scene, abilities). Every map
## scene is made with the Air Wanderer at Actors/Player; a run of another one swaps it in
## (NelvarLocation) — the run keeps which one it plays (NelvarRunState.wanderer).

const AIR := &"air"
const SOUL_DEVOURER := &"soul_devourer"
const SCULPTOR := &"sculptor"
const FROSTBOUND := &"frostbound"
## In the order of their realities in the menu: air, earth, fire, ice.
const ALL: Array[StringName] = [AIR, SCULPTOR, SOUL_DEVOURER, FROSTBOUND]
const _INFOS := {
	AIR: preload("res://core/wanderers/air.tres"),
	SCULPTOR: preload("res://core/wanderers/sculptor.tres"),
	SOUL_DEVOURER: preload("res://core/wanderers/soul_devourer.tres"),
	FROSTBOUND: preload("res://core/wanderers/frostbound.tres"),
}


static func has(id: StringName) -> bool:
	return _INFOS.has(id)


## What the menu tells of the Wanderer; null for an id nobody knows.
static func info(id: StringName) -> NelvarWandererInfo:
	return _INFOS.get(id)


## The Wanderer's scene; empty for an id nobody knows.
static func scene_path(id: StringName) -> String:
	var known := info(id)
	return known.scene if known != null else ""


## The Wanderer's short name.
static func display_name(id: StringName) -> String:
	var known := info(id)
	return known.title if known != null else String(id)


## The Wanderer of reality `reality_id` (NelvarMenuElement.id); empty if it has none yet.
static func of_reality(reality_id: StringName) -> StringName:
	for id in ALL:
		if info(id).reality.id == reality_id:
			return id
	return &""
