class_name NelvarEnemyKind
extends Resource
## One kind of enemy the spawner can bring: its scene, how often it is picked
## among the others and how many of it may be alive at once.

@export var scene: PackedScene
## Relative chance among the kinds that are not at their cap.
@export var weight: float = 1.0
## 0 — no cap of its own (the spawner's max_alive still applies).
@export var max_alive: int = 0
## How many come together at one spot (a column of ants): a count in this range, in a
## line `group_spacing` apart running away from the player. The first is told who came
## with it (NelvarEnemy.gather). The kind is picked only while there is room for the least.
@export var group := Vector2i(1, 1)
@export var group_spacing: float = 30.0
## Lives in the lava (the Fire Shark): it comes where NelvarGround.can_swim_at, never on
## land, and the walk to the player is not measured. Not without a map.
@export var swims := false
## Free ground it needs round the point it comes at (radius, world units), over the
## spawner's own spawn_clearance: a big one that keeps to the halls (the Shield Bearer)
## asks more room than any passage has. 0 — the spawner's clearance.
@export var spawn_room := 0.0
## Lives on a dark ceiling (the Icicler): it comes only where NelvarGround.ceiling_at is not
## -1. Without a map it comes anywhere.
@export var ceiling := false
## Lives in the open sky past the islands' edge (the Cloud Ray): it comes only where
## NelvarGround.sky_gap(point, sky_room.y) is in sky_room, and the walk to the player is
## not measured. Not without a map.
@export var sky := false
## How far from the land (world units) a sky kind may come: at least x, less than y.
@export var sky_room := Vector2(180.0, 600.0)
## The first threat step it comes at (NelvarThreat, GDD §6.2): heavies and pushers come
## from NelvarThreat.LATE_ROLES on, not on the run's first map.
@export_range(1, 4, 1) var min_threat: int = 1
## It has a tempered move (NelvarEnemy.tempered): on the later steps a share of it comes
## tempered. A kind without one never does.
@export var tempered_move := false
