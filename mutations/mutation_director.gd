class_name NelvarMutationDirector
extends Node
## Drives the player's mutations: the adaptation meter, whose turn the next
## mutation is, the player's own choice and its interception.
##
## Adaptation fills from what the body has to adapt to: lost health most of
## all, kills, and slowly with time. A full meter ripens a mutation. Every
## ripening belongs in advance to one of the four versions (or to none —
## a spontaneous one); the upcoming owners are known ahead (queue_length), so
## the player can plan around what the other versions will take.
##
## - The player's own: it waits (the meter stops) until the player opens the
##   choice of offer_count cards. Waited too long (pending_duration), another
##   version seizes it and picks from the same cards for itself.
## - Another version's: it picks the card that suits its element best.
## - Spontaneous: a random mutation.
##
## The player's share of ripenings goes from start_share to final_share as
## the mutations pile up: every mutation wakes the other versions more (LORE §4.4).
##
## Colorless mutations (NelvarMutation.colorless) suit no element: the other versions
## never pick them. Отвергнутое (stat "forsake") gives every ripening to the player, and
## the cards they pass over go to the enemies (enemy_factors()).
## Lives under the player (player.tscn) so every scene with a player has it. The
## numbers themselves are the run's (NelvarMutationState, attach()): the director
## holds only the rules, so a new location's director goes on where the last one
## stopped.

signal adaptation_changed(value: float, threshold: float)
## The upcoming owners changed (upcoming_owners()).
signal queue_changed
## The player's ripe mutation appeared (true) or was resolved (false).
signal pending_changed(pending: bool)
## A mutation took effect. owner: NelvarMutation.Version or SPONTANEOUS.
## intercepted: the player's mutation was seized by another version.
signal mutation_applied(mutation: NelvarMutation, stage: int, owner: int, intercepted: bool)
## A mutation was taken away (console).
signal mutation_removed(mutation: NelvarMutation)
## Линька took one stage of `mutation` away; `stage` is what is left (0: it is gone).
signal mutation_shed(mutation: NelvarMutation, stage: int)
## A Version Mark gave the next turn (upcoming_owners()[0]) to `version`.
signal turn_claimed(version: int)

## Nelvar's laws do not hold here (the Void, LORE §6): the meter stands still, nothing
## ripens. A mutation already waiting can still be chosen. The Void's map sets it.
var dormant := false

@export_category("Adaptation")
@export var first_threshold: float = 100.0
## Every ripening makes the next one need this many times more adaptation.
@export var threshold_growth: float = 1.18
@export var per_kill: float = 6.0
## Per point of health lost.
@export var per_health_lost: float = 1.5
@export var per_second: float = 0.3

@export_category("Versions")
@export var player_version: NelvarMutation.Version = NelvarMutation.Version.AIR
@export_range(0.0, 1.0) var start_share: float = 0.7
@export_range(0.0, 1.0) var final_share: float = 0.25
## After this many mutations the player's share reaches final_share.
@export var mutations_to_final_share: int = 12
## Share of ripenings that belong to no version at all.
@export_range(0.0, 1.0) var spontaneous_chance: float = 0.12
@export var queue_length: int = 3

@export_category("Choice")
@export var offer_count: int = 3
## Seconds the player's ripe mutation waits before another version seizes it.
@export var pending_duration: float = 40.0
## Developer key that fills the meter (debug builds only).
@export var debug_fill_key: Key = KEY_F4

## The run's mutations (attach()); an idle one of its own until the player attaches it.
var state := NelvarMutationState.new()
var adaptation: float:
	get:
		return state.adaptation
	set(value):
		state.adaptation = value
var threshold: float:
	get:
		return state.threshold
	set(value):
		state.threshold = value
## Mutations received so far, of any owner.
var mutation_count: int:
	get:
		return state.mutation_count
	set(value):
		state.mutation_count = value

var _player: NelvarPlayer
var _pool: Array[NelvarMutation] = []


func _ready() -> void:
	_pool = NelvarMutationCatalog.all()
	_player = get_parent() as NelvarPlayer
	if _player == null:
		push_warning("Директор мутаций должен быть дочерним узлом игрока.")
		set_process(false)
		return
	# Only cards that do something to this Wanderer (no flight for the Soul Devourer):
	# whatever a version picks, the same mutation grows on this body too.
	_pool.assign(_pool.filter(_player.can_mutate))
	_player.enemy_killed.connect(func() -> void: add_adaptation(per_kill))
	_player.damaged.connect(func(amount: float, _from: Vector2) -> void:
		add_adaptation(amount * per_health_lost))
	# The state is the run's: the player attaches it from its own _ready, which runs
	# right after this one.


## Takes the run's mutations (the player calls it from its _ready). A fresh state is
## set going: the meter at its first threshold, the owners' queue rolled. One that is
## already going puts every mutation received back onto the player's stats.
func attach(value: NelvarMutationState) -> void:
	state = value
	if not state.started:
		state.started = true
		state.threshold = first_threshold
		_refill_queue()
		return
	if _player == null:
		return
	for id in state.order:
		var mutation := _find(id)
		if mutation != null:
			_player.stats.set_source(_source(id), mutation.modifiers_at(state.stages[id]))


func _process(delta: float) -> void:
	if state.pending:
		state.pending_left -= delta
		if state.pending_left <= 0.0:
			_intercept()
		return
	add_adaptation(per_second * delta)


func _unhandled_input(event: InputEvent) -> void:
	# Only a modified run has the debug keys (GameMode).
	var mode := get_node_or_null(^"/root/GameMode")
	if mode == null or not mode.modified:
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == debug_fill_key:
		add_adaptation(threshold)
		get_viewport().set_input_as_handled()


## Restarts with a fixed seed. Only tests use it.
func set_seed(value: int) -> void:
	state.rng.seed = value
	state.queue.clear()
	_refill_queue()


## Grows the meter (scaled by the adaptation_gain stat). Nothing grows while
## the player's mutation waits, in the Void (dormant), nor from a killing blow:
## `damaged` comes before the player dies (health already 0), and a mutation must not
## ripen in the run's last moment.
func add_adaptation(amount: float) -> void:
	if state.pending or dormant or _player == null or _player.is_dead() or _player.health <= 0.0 or amount <= 0.0:
		return
	adaptation += amount * _player.stats.value(&"adaptation_gain")
	while adaptation >= threshold and not state.pending:
		adaptation -= threshold
		threshold *= threshold_growth
		_ripen()
	adaptation_changed.emit(adaptation, threshold)


## Owners of the next ripenings, [0] is the next one.
func upcoming_owners() -> Array[int]:
	return state.queue.duplicate()


## The player's share of ripenings right now (0..1); all of them under Отвергнутое.
func player_share() -> float:
	if forsaking():
		return 1.0
	var progress := clampf(float(mutation_count) / maxi(mutations_to_final_share, 1), 0.0, 1.0)
	return lerpf(start_share, final_share, progress)


func has_pending() -> bool:
	return state.pending


func pending_time_left() -> float:
	return maxf(state.pending_left, 0.0) if state.pending else 0.0


## The cards of the waiting mutation; empty when nothing waits.
func pending_offers() -> Array[NelvarMutation]:
	return _offers() if state.pending else []


## Takes card `index` of pending_offers().
func choose(index: int) -> void:
	if not state.pending or index < 0 or index >= state.offers.size():
		return
	var mutation := _find(state.offers[index])
	var passed := _offers()
	passed.remove_at(index)
	_resolve_pending()
	_apply(mutation, player_version, false)
	# Taking Отвергнутое itself already sends the other two cards away.
	if forsaking():
		for card in passed:
			give_enemies(card)


## Отвергнутое is received: every ripening is the player's, the cards passed over go to
## the enemies.
func forsaking() -> bool:
	return _player != null and _player.stats.flag(&"forsake")


## Отвергнутое: the enemies get `mutation` once more (NelvarEnemyMutations); the living
## ones take it at once, the next ones on appearing (NelvarEnemy._take_mutations()).
func give_enemies(mutation: NelvarMutation) -> void:
	if mutation == null:
		return
	state.enemy_cards[mutation.id] = int(state.enemy_cards.get(mutation.id, 0)) + 1
	var factors := enemy_factors()
	if is_inside_tree():
		for node in get_tree().get_nodes_in_group(&"enemies"):
			var enemy := node as NelvarEnemy
			if enemy != null:
				enemy.apply_mutations(factors)


## Multipliers of the enemies' health, damage and speed from the cards they got:
## {health, damage, speed}, all 1.0 without Отвергнутое.
func enemy_factors() -> Dictionary:
	var cards := {}
	for id: StringName in state.enemy_cards:
		var mutation := _find(id)
		if mutation != null:
			cards[mutation] = state.enemy_cards[id]
	return NelvarEnemyMutations.factors(cards)


## Stage reached for `id`, 0 if not received.
func stage_of(id: StringName) -> int:
	return int(state.stages.get(id, 0))


## Received mutations, in the order they first came: [{mutation, stage,
## owners}], owners[i] picked stage i + 1.
func owned() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id in state.order:
		result.append({"mutation": _find(id), "stage": state.stages[id], "owners": state.owners[id].duplicate()})
	return result


## The stage `mutation` would get if taken now.
func next_stage(mutation: NelvarMutation) -> int:
	return stage_of(mutation.id) + 1


## Every mutation that can come to this Wanderer.
func catalog() -> Array[NelvarMutation]:
	return _pool.duplicate()


## The catalog's mutation `id`, null if there is none.
func find(id: StringName) -> NelvarMutation:
	return _find(id)


## Console: `id` takes `stage` at once, as if `holder` picked every stage it
## gains. A lower stage than the current one takes the rest back. False for
## an unknown id or a stage outside 1..max_stage.
func grant(id: StringName, stage: int, holder: int = player_version) -> bool:
	var mutation := _find(id)
	if mutation == null or stage < 1 or stage > mutation.max_stage or _player == null:
		return false
	if not state.stages.has(id):
		state.order.append(id)
		state.owners[id] = [] as Array[int]
	var owners: Array[int] = state.owners[id]
	mutation_count += stage - stage_of(id)
	while owners.size() < stage:
		owners.append(holder)
	owners.resize(stage)
	state.stages[id] = stage
	_player.stats.set_source(_source(id), mutation.modifiers_at(stage))
	_claim_queue()
	mutation_applied.emit(mutation, stage, owners[stage - 1], false)
	return true


## Console: takes `id` away with all its stages. False if it is not received.
func remove(id: StringName) -> bool:
	if not state.stages.has(id) or _player == null:
		return false
	mutation_count -= int(state.stages[id])
	state.stages.erase(id)
	state.owners.erase(id)
	state.order.erase(id)
	_player.stats.set_source(_source(id), [])
	mutation_removed.emit(_find(id))
	return true


## Линька (GDD §3.6) may take `id` off: received, and not Отвергнутое (the cards it gave
## the enemies are theirs for the run).
func can_shed(id: StringName) -> bool:
	return state.stages.has(id) and id != &"forsaken" and _player != null


## Линька: one stage of `id` comes off, both its sides with it — stage II becomes stage I,
## stage I is gone and back in the draw. The count of mutations received stays (the
## player's share does not grow back). The stage left, or -1 if `id` cannot be shed.
func shed(id: StringName) -> int:
	if not can_shed(id):
		return -1
	var mutation := _find(id)
	var stage := int(state.stages[id]) - 1
	if stage <= 0:
		state.stages.erase(id)
		state.owners.erase(id)
		state.order.erase(id)
		_player.stats.set_source(_source(id), [])
	else:
		state.stages[id] = stage
		(state.owners[id] as Array[int]).resize(stage)
		_player.stats.set_source(_source(id), mutation.modifiers_at(stage))
	mutation_shed.emit(mutation, stage)
	return stage


## A Version Mark (GDD §3.7) may give the next turn to `version`: not while Отвергнутое
## silences the other versions (the player's own turn is every turn then anyway).
func can_claim_turn(version: int) -> bool:
	return _player != null and version >= 0 and version < NelvarMutation.Version.size() \
		and not forsaking()


## A Version Mark's reward: the first owner of the queue becomes `version`. Not a mutation:
## nothing ripens sooner. False if it cannot (can_claim_turn()).
func claim_turn(version: int) -> bool:
	if not can_claim_turn(version):
		return false
	state.queue[0] = version
	queue_changed.emit()
	turn_claimed.emit(version)
	return true


## Console: the next mutation ripens now, as if the meter filled. `holder`
## (a Version or SPONTANEOUS) takes the turn of the queued one; any other
## value keeps the queue. False while the player's mutation already waits.
func ripen_now(holder: int = -2) -> bool:
	if state.pending or _player == null or _player.is_dead():
		return false
	if holder == NelvarMutation.SPONTANEOUS or (holder >= 0 and holder < NelvarMutation.Version.size()):
		state.queue[0] = holder
	adaptation = 0.0
	threshold *= threshold_growth
	_ripen()
	adaptation_changed.emit(adaptation, threshold)
	return true


func _ripen() -> void:
	var holder: int = state.queue.pop_front()
	_refill_queue()
	queue_changed.emit()
	if holder == player_version:
		var offers := _draw_offers(offer_count)
		if offers.is_empty():
			return
		state.offers.assign(offers.map(func(mutation: NelvarMutation) -> StringName: return mutation.id))
		state.pending = true
		state.pending_left = pending_duration
		pending_changed.emit(true)
	elif holder == NelvarMutation.SPONTANEOUS:
		var drawn := _draw_offers(1)
		if not drawn.is_empty():
			_apply(drawn[0], holder, false)
	else:
		var choice := _pick_for(holder, _draw_offers(offer_count, false))
		if choice != null:
			_apply(choice, holder, false)


# Waited too long: one of the other versions seizes the player's cards.
func _intercept() -> void:
	# Отвергнутое silences the other versions: nobody seizes the cards, a random one is
	# taken for the player and the rest go to the enemies.
	if forsaking():
		choose(state.rng.randi_range(0, state.offers.size() - 1))
		return
	var others: Array[int] = []
	for version in NelvarMutation.Version.size():
		if version != player_version:
			others.append(version)
	var holder := others[state.rng.randi_range(0, others.size() - 1)]
	var choice := _pick_for(holder, _offers())
	_resolve_pending()
	if choice != null:
		_apply(choice, holder, true)


func _resolve_pending() -> void:
	state.pending = false
	state.pending_left = 0.0
	state.offers.clear()
	pending_changed.emit(false)


func _pick_for(version: int, offers: Array[NelvarMutation]) -> NelvarMutation:
	var best: NelvarMutation = null
	var best_score := -INF
	for mutation in offers:
		if mutation.colorless:
			continue
		# A little noise so a version is predictable, not mechanical.
		var score := mutation.score_for(version, next_stage(mutation)) + state.rng.randf_range(0.0, 8.0)
		if score > best_score:
			best_score = score
			best = mutation
	return best


func _apply(mutation: NelvarMutation, holder: int, intercepted: bool) -> void:
	var stage := next_stage(mutation)
	if not state.stages.has(mutation.id):
		state.order.append(mutation.id)
		state.owners[mutation.id] = [] as Array[int]
	state.stages[mutation.id] = stage
	state.owners[mutation.id].append(holder)
	mutation_count += 1
	_player.stats.set_source(_source(mutation.id), mutation.modifiers_at(stage))
	# The share changed: owners already queued keep their place, new ones
	# follow the new share. Отвергнутое takes the queued ones too.
	_claim_queue()
	mutation_applied.emit(mutation, stage, holder, intercepted)


# Distinct mutations that can still grow, weighted by their chance. Another version's
# draw (colorless false) never holds a colorless one.
func _draw_offers(count: int, colorless := true) -> Array[NelvarMutation]:
	var candidates: Array[NelvarMutation] = []
	for mutation in _pool:
		if stage_of(mutation.id) < mutation.max_stage and (colorless or not mutation.colorless):
			candidates.append(mutation)
	var result: Array[NelvarMutation] = []
	while result.size() < count and not candidates.is_empty():
		var total := 0.0
		for mutation in candidates:
			total += mutation.weight
		var roll := state.rng.randf() * total
		var picked := candidates.size() - 1
		for i in candidates.size():
			roll -= candidates[i].weight
			if roll <= 0.0:
				picked = i
				break
		result.append(candidates[picked])
		candidates.remove_at(picked)
	return result


func _refill_queue() -> void:
	while state.queue.size() < queue_length:
		state.queue.append(_roll_owner())


# Отвергнутое: the owners already queued become the player.
func _claim_queue() -> void:
	if not forsaking() or state.queue.all(func(version: int) -> bool: return version == player_version):
		return
	for i in state.queue.size():
		state.queue[i] = player_version
	queue_changed.emit()


func _roll_owner() -> int:
	if forsaking():
		return player_version
	if state.rng.randf() < spontaneous_chance:
		return NelvarMutation.SPONTANEOUS
	if state.rng.randf() < player_share():
		return player_version
	var others: Array[int] = []
	for version in NelvarMutation.Version.size():
		if version != player_version:
			others.append(version)
	return others[state.rng.randi_range(0, others.size() - 1)]


func _find(id: StringName) -> NelvarMutation:
	for mutation in _pool:
		if mutation.id == id:
			return mutation
	return null


## The waiting cards as mutations.
func _offers() -> Array[NelvarMutation]:
	var result: Array[NelvarMutation] = []
	for id in state.offers:
		result.append(_find(id))
	return result


## The stats source of mutation `id` (NelvarStats.set_source).
static func _source(id: StringName) -> StringName:
	return StringName("mutation:%s" % id)
