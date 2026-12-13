class_name NelvarThreat
extends RefCounted
## Threat steps (GDD §6.2): how much harder the run's enemies get, by the number of the
## map in the run, 1 to 4. Not by time and not by the Rejection meter: the time on a map
## is bounded by the Rejection anyway, and the meter must not change the game
## (VISION §6.1).
##
## Step 2 is the map's own numbers as its scene sets them (the spawner's counts and
## interval, each kind's cap); the other steps scale them. Health grows slower than the
## Wanderer's damage (+1 per level, GDD §2.1), so the growth of power is still felt.

## The steps there are; a later visit (past the fourth) stays at the last.
const STEPS := 4
## Per step, from step 1: enemies at the start and at once, and each kind's own cap.
const COUNT: Array[float] = [0.8, 1.0, 1.2, 1.4]
## Seconds between new enemies, as a share of the map's own interval.
const INTERVAL: Array[float] = [1.2, 1.0, 0.84, 0.72]
## Enemy health.
const HEALTH: Array[float] = [1.0, 1.2, 1.45, 1.75]
## Share of the enemies of a kind with a tempered move that come tempered.
const TEMPERED: Array[float] = [0.0, 0.0, 0.25, 0.5]
## The first step heavies and pushers come at (NelvarEnemyKind.min_threat): the first
## map is for learning (VISION §4).
const LATE_ROLES := 2


## The step of `visit`: its number in the run (from 0) plus one, at most STEPS.
static func of_visit(visit: NelvarVisit) -> int:
	return clampi(visit.number + 1, 1, STEPS) if visit != null else 1


static func count(step: int, base: int) -> int:
	return maxi(roundi(base * COUNT[_at(step)]), mini(base, 1))


## A kind's own cap: rounded down, never below one; 0 (no cap) stays 0.
static func cap(step: int, base: int) -> int:
	return maxi(floori(base * COUNT[_at(step)]), 1) if base > 0 else 0


static func interval(step: int, base: float) -> float:
	return base * INTERVAL[_at(step)]


static func health(step: int) -> float:
	return HEALTH[_at(step)]


static func tempered_share(step: int) -> float:
	return TEMPERED[_at(step)]


static func _at(step: int) -> int:
	return clampi(step, 1, STEPS) - 1
