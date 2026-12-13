class_name NelvarEnemyKind
extends Resource
## One kind of enemy the spawner can bring: its scene, how often it is picked
## among the others and how many of it may be alive at once.

@export var scene: PackedScene
## Relative chance among the kinds that are not at their cap.
@export var weight: float = 1.0
## 0 — no cap of its own (the spawner's max_alive still applies).
@export var max_alive: int = 0
## The first threat step it comes at (NelvarThreat, GDD §6.2): heavies and pushers come
## from NelvarThreat.LATE_ROLES on, not on the run's first map.
@export_range(1, 4, 1) var min_threat: int = 1
## It has a tempered move (NelvarEnemy.tempered): on the later steps a share of it comes
## tempered. A kind without one never does.
@export var tempered_move := false
