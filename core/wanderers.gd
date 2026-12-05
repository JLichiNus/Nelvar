class_name NelvarWanderers
extends RefCounted
## The Wanderers one can play (GDD §2): each one's id, scene and name. Every map scene is
## made with the Air Wanderer at Actors/Player; a run of another one swaps it in
## (NelvarLocation) — the run keeps which one it plays (NelvarRunState.wanderer).

const AIR := &"air"
const SOUL_DEVOURER := &"soul_devourer"
## In the order the developer menu lists them.
const ALL: Array[StringName] = [AIR, SOUL_DEVOURER]
const _SCENES := {
	AIR: "res://player/player.tscn",
	SOUL_DEVOURER: "res://player/soul_devourer/soul_devourer.tscn",
}
const _NAMES := {
	AIR: "Вихрь",
	SOUL_DEVOURER: "Пожиратель",
}


static func has(id: StringName) -> bool:
	return _SCENES.has(id)


## The Wanderer's scene; empty for an id nobody knows.
static func scene_path(id: StringName) -> String:
	return _SCENES.get(id, "")


## The Wanderer's short name, as the developer menu shows it.
static func display_name(id: StringName) -> String:
	return _NAMES.get(id, String(id))
