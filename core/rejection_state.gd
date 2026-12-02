class_name NelvarRejectionState
extends RefCounted
## The Rejection's part of the run (NelvarRunState): how intolerant the reality being
## played is now and which realities have already thrown the Wanderer out. NelvarRejection
## holds the rules on a map and changes `level` in place; GameFlow.reject() moves the
## level into `passed` when it carries the Wanderer on.

const FULL := 100.0

## The intolerance of the reality played now, 0..FULL (percent, GDD §1.2).
var level := 0.0
## The realities the Wanderer was thrown out of, in order (their ids): one stripe each
## under the meter. The sum of the meters so far is passed.size() * FULL + level.
var passed: Array[StringName] = []
## The last Rejection has not been shown yet: the next map's meter greets its new stripe.
var fresh := false


## The run's whole intolerance, 0..400 (GDD §1.2: the sum of the meters).
func total() -> float:
	return passed.size() * FULL + level


## The reality `id` threw the Wanderer out: its meter goes into the sum, the next starts empty.
func pass_reality(id: StringName) -> void:
	passed.append(id)
	level = 0.0
	fresh = true
