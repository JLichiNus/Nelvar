class_name NelvarRejection
extends Node
## The Rejection on one map (GDD §1.2): the reality grows intolerant of the Wanderer —
## with every second there, every kill, every mutation — and at FULL it tears. For
## RUPTURE_TIME seconds rifts open around the Wanderer (NelvarRifts), the Void showing
## through them; then the reality throws them out (GameFlow.reject()).
##
## The level lives in the run (NelvarRejectionState): this node holds the rules. It stands
## still with the game (paused, the mutation choice) and stops when the player dies. The
## level below FULL changes nothing in the game (VISION.md §6.1).
##
## NelvarLocation makes one on a map whose catalog entry has `rejection` on.
##
## GameFlow and NelvarLocation are not named here (the map is untyped, GameFlow looked up):
## a script compiled before the autoloads exist (a test) can then use this class.

signal changed(level: float)
## The reality tears: the rifts begin to open.
signal rupture_started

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

enum Phase { GROWING, RUPTURE, REJECTED }

var state: NelvarRejectionState
var player: NelvarPlayer
## The NelvarLocation this runs on.
var map: Node2D
var phase := Phase.GROWING
## Seconds since the reality began to tear.
var rupture_time := 0.0
## The rifts on the map, from the rupture on.
var rifts: NelvarRifts

var _retry := 0.0


func setup(on_map: Node2D, run_state: NelvarRejectionState) -> void:
	map = on_map
	player = on_map.get(&"player")
	state = run_state


func _ready() -> void:
	name = "Rejection"
	player.enemy_killed.connect(add.bind(PER_KILL))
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


## The level straight to `value` while the reality still holds; FULL tears it.
func set_level(value: float) -> void:
	if phase != Phase.GROWING:
		return
	state.level = clampf(value, 0.0, FULL)
	changed.emit(state.level)
	if state.level >= FORESEE_LEVEL:
		_foresee()
	if state.level >= FULL:
		_rupture()


## The console (/rejection <percent>): the level straight to `value` at any time before
## the Rejection. FULL tears the reality (its rifts follow); less during the rupture heals
## it, the rifts close. False once the Rejection has begun.
func force_level(value: float) -> bool:
	match phase:
		Phase.REJECTED:
			return false
		Phase.RUPTURE:
			if value >= FULL:
				return true
			_heal()
	set_level(value)
	return true


## The console (/rejection): the reality throws the Wanderer out now, tear and all, with no
## rifts first. False if the Rejection has begun already or GameFlow refused it (another
## change going on: it is asked again, as after a rupture).
func reject_now() -> bool:
	if phase == Phase.REJECTED:
		return false
	if is_instance_valid(rifts):
		rupture_time = RUPTURE_TIME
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
	phase = Phase.RUPTURE
	rupture_time = 0.0
	rifts = NelvarRifts.new()
	rifts.setup(self)
	map.add_child(rifts)
	rupture_started.emit()


func _reject() -> bool:
	phase = Phase.REJECTED
	_retry = RETRY_TIME
	var flow := _flow()
	return flow != null and flow.call(&"reject", map)


## GameFlow makes the next map ahead (once a map: it knows what it has made).
func _foresee() -> void:
	var flow := _flow()
	if flow != null:
		flow.call(&"foresee", map)


## The rupture undone (the console): the rifts close, the reality holds again.
func _heal() -> void:
	phase = Phase.GROWING
	rupture_time = 0.0
	if is_instance_valid(rifts):
		rifts.queue_free()
	rifts = null


func _flow() -> Node:
	return get_tree().root.get_node_or_null(^"GameFlow") if is_inside_tree() else null
