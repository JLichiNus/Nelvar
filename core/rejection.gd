class_name NelvarRejection
extends Node
## The Rejection on one map (GDD §1.2): the reality grows intolerant of the Wanderer —
## with every second there, every kill, every mutation — and at FULL it tears. For
## RUPTURE_TIME seconds the map's expulsion shows it (NelvarExpulsion: the map's own, or rifts
## opening around the Wanderer, NelvarRifts); then the reality throws them out
## (GameFlow.reject()).
##
## The level lives in the run (NelvarRejectionState): this node holds the rules. It stands
## still with the game (paused, the mutation choice) and stops when the player dies. The
## level below FULL changes nothing in the game (VISION.md §6.1).
##
## NelvarLocation makes one on a map whose catalog entry has `rejection` on.
##
## While the map's mini-boss lives the reality holds on to it: the level stops at the
## map's rejection_cap() (BOSS_CAP), and the boss's death gives the last BOSS_SHARE at once
## (boss_defeated()); killed at the cap, the reality tears BOSS_RUPTURE_DELAY after it.
##
## GameFlow and NelvarLocation are not named here (the map is untyped, GameFlow looked up):
## a script compiled before the autoloads exist (a test) can then use this class.

signal changed(level: float)
## The reality tears: its expulsion is on the map.
signal rupture_started
## The level reached the map's cap (a living mini-boss holds it): once a map.
signal capped

## Intolerance per second on the map, per kill, per mutation received (GDD §1.2).
const PER_SECOND := 0.14
const PER_KILL := 0.3
const PER_MUTATION := 2.0
## Seconds the reality tears before it throws the Wanderer out.
const RUPTURE_TIME := 10.0
const FULL := NelvarRejectionState.FULL
## Seconds before a refused Rejection is asked for again.
const RETRY_TIME := 1.0
## From this level on GameFlow makes the next map ahead (foresee()), to be seen through the
## Rejection's cracks.
const FORESEE_LEVEL := 90.0
## Where the level stops while the map's mini-boss lives, and what its death gives.
const BOSS_CAP := 90.0
const BOSS_SHARE := 10.0
## Killed with the level at the cap: the reality tears this long after its death.
const BOSS_RUPTURE_DELAY := 2.0

enum Phase { GROWING, RUPTURE, REJECTED }

var state: NelvarRejectionState
var player: NelvarPlayer
## The NelvarLocation this runs on.
var map: Node2D
var phase := Phase.GROWING
## Seconds since the reality began to tear.
var rupture_time := 0.0
## What throws the Wanderer out, on the map from the rupture on.
var expulsion: NelvarExpulsion

var _retry := 0.0
## >= 0 while the rupture waits after the mini-boss's death (BOSS_RUPTURE_DELAY).
var _rupture_in := -1.0
var _capped_once := false


func setup(on_map: Node2D, run_state: NelvarRejectionState) -> void:
	map = on_map
	player = on_map.get(&"player")
	state = run_state


func _ready() -> void:
	name = "Rejection"
	# A mini-boss's reward of kills does not count here: its share comes on its own.
	player.enemy_killed.connect(func() -> void:
		if player.kills_count_rejection:
			add(PER_KILL))
	var director := player.get_node_or_null(^"Mutations") as NelvarMutationDirector
	if director != null:
		director.mutation_applied.connect(func(_m: NelvarMutation, _s: int, _o: int, _i: bool) -> void:
			add(PER_MUTATION))
	if state.level >= FULL:
		_rupture()
	elif state.level >= FORESEE_LEVEL:
		_foresee.call_deferred()


func _process(delta: float) -> void:
	if not is_instance_valid(player) or player.is_dead():
		return
	match phase:
		Phase.GROWING:
			if _rupture_in >= 0.0:
				_rupture_in -= delta
				if _rupture_in < 0.0:
					_rupture()
				return
			add(PER_SECOND * delta)
		Phase.RUPTURE:
			_foresee()
			rupture_time += delta
			if rupture_time >= RUPTURE_TIME:
				_reject()
		Phase.REJECTED:
			# GameFlow refused (another change was going on): it is asked again.
			_retry -= delta
			var flow := _flow()
			if _retry <= 0.0 and flow != null and not flow.get(&"busy") and not player.rejected:
				_reject()


## The reality grows more intolerant by `amount` percent; at FULL it tears.
func add(amount: float) -> void:
	if phase != Phase.GROWING or amount <= 0.0:
		return
	set_level(state.level + amount)


## The level straight to `value` while the reality still holds; FULL tears it. It does
## not go past the map's cap (a living mini-boss) unless `past_cap` (the console); a level
## already over the cap is not pulled back.
func set_level(value: float, past_cap := false) -> void:
	if phase != Phase.GROWING or _rupture_in >= 0.0:
		return
	if not past_cap:
		value = minf(value, maxf(cap(), state.level))
	state.level = clampf(value, 0.0, FULL)
	changed.emit(state.level)
	if state.level >= FORESEE_LEVEL:
		_foresee()
	if state.level >= FULL:
		_rupture()
	elif is_capped() and not _capped_once:
		_capped_once = true
		capped.emit()


## Where the level may go now: the map's cap (rejection_cap(): BOSS_CAP while its
## mini-boss lives), FULL on a map without one.
func cap() -> float:
	if map != null and map.has_method(&"rejection_cap"):
		return map.call(&"rejection_cap")
	return FULL


## The level stands at a cap below FULL (the mini-boss holds the reality).
func is_capped() -> bool:
	var at := cap()
	return phase == Phase.GROWING and _rupture_in < 0.0 and at < FULL and state.level >= at - 0.001


## The map's mini-boss died (the cap is lifted already): BOSS_SHARE more at once. Reaching
## FULL the reality tears BOSS_RUPTURE_DELAY later (the death is seen first).
func boss_defeated() -> void:
	if phase != Phase.GROWING or _rupture_in >= 0.0:
		return
	var value := minf(state.level + BOSS_SHARE, FULL)
	if value < FULL:
		set_level(value)
		return
	state.level = FULL
	changed.emit(state.level)
	_foresee()
	_rupture_in = BOSS_RUPTURE_DELAY


## The reality has given in: full, tearing or gone (the objective is done).
func is_full() -> bool:
	return phase != Phase.GROWING or _rupture_in >= 0.0 or state.level >= FULL


## The console (/rejection <percent>): the level straight to `value` at any time before
## the Rejection. FULL tears the reality; less during the rupture heals it, its expulsion
## gone. False once the Rejection has begun.
func force_level(value: float) -> bool:
	match phase:
		Phase.REJECTED:
			return false
		Phase.RUPTURE:
			if value >= FULL:
				return true
			_heal()
	_rupture_in = -1.0
	set_level(value, true)
	return true


## The console (/rejection): the reality throws the Wanderer out now, tear and all, with no
## rupture first (the map's own expulsion still throws them). False if the Rejection has begun
## already or GameFlow refused it (another change going on: it is asked again, as after a
## rupture).
func reject_now() -> bool:
	if phase == Phase.REJECTED:
		return false
	if is_instance_valid(expulsion):
		rupture_time = RUPTURE_TIME
	elif _own_expulsion() != null:
		_begin_expulsion()
	_rupture_in = -1.0
	state.level = FULL
	changed.emit(state.level)
	return _reject()


## How far the reality has torn: 0 before the rupture, 1 when it throws the Wanderer out.
func rupture_progress() -> float:
	match phase:
		Phase.RUPTURE:
			return clampf(rupture_time / RUPTURE_TIME, 0.0, 1.0)
		Phase.REJECTED:
			return 1.0
	return 0.0


func _rupture() -> void:
	_rupture_in = -1.0
	phase = Phase.RUPTURE
	rupture_time = 0.0
	_begin_expulsion()
	rupture_started.emit()


## The map's own expulsion on the map, or the rifts.
func _begin_expulsion() -> void:
	var own := _own_expulsion()
	expulsion = own.new() if own != null else NelvarRifts.new()
	expulsion.setup(self)
	map.add_child(expulsion)


func _own_expulsion() -> GDScript:
	var visit: NelvarVisit = map.get(&"visit") if map != null else null
	return expulsion_of(visit) if visit != null else null


## The expulsion `visit`'s map has of its own; null if none, and on the way to the Void: there
## the reality always just tears, whichever it is.
static func expulsion_of(visit: NelvarVisit) -> GDScript:
	if visit.location == null or visit.location.expulsion == null:
		return null
	var next := visit.run.next_location(NelvarLocations.catalog())
	return visit.location.expulsion if next != null and next.rejection else null


func _reject() -> bool:
	phase = Phase.REJECTED
	_retry = RETRY_TIME
	var flow := _flow()
	return flow != null and flow.call(&"reject", map)


## GameFlow makes the next map ahead (once a map: it knows what it has made).
func _foresee() -> void:
	var flow := _flow()
	# Only the map being played (a test's stand-in map is no NelvarLocation).
	if flow != null and map != null and flow.get(&"location") == map:
		flow.call(&"foresee", map)


## The rupture undone (the console): the reality holds again.
func _heal() -> void:
	phase = Phase.GROWING
	rupture_time = 0.0
	if is_instance_valid(expulsion):
		expulsion.queue_free()
	expulsion = null


func _flow() -> Node:
	return get_tree().root.get_node_or_null(^"GameFlow") if is_inside_tree() else null
