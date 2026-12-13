class_name NelvarSnowBand
extends RefCounted
## The Snowballs that came together (NelvarSnowball): one crowd. It notices the player as
## one, hands each Snowball its place on a ring round the player (from different sides,
## like the ants' SLOTS), keeps the throws and the stabs in turn, and makes three of
## them huddle and stick into a clump now and then. On a late map it throws a volley now
## and then: every one ready on the ring at once (NelvarSnowball.start_volley).
##
## A band has no node of its own: its first living member ticks it every physics frame
## (tick()). Its numbers are that member's exports.

## The places round the player, radians from the way the band came from.
const SLOTS: Array[float] = [0.0, 0.8, -0.8, 1.6, -1.6, 2.4, -2.4]
## How often it looks for three to huddle, seconds.
const HUDDLE_CHECK := 1.0
## The ring's base angle turns after the player this fast (radians a second).
const BASE_TURN := 0.6

var members: Array[NelvarSnowball] = []
## The player is noticed: the band surrounds them (false: it rolls about its hall).
var alerted := false
## The clump made of three of it, or null. A band has one at most.
var clump: NelvarSnowball
## The three in a huddle (empty when none) and where they huddle.
var huddle: Array[NelvarSnowball] = []
var huddle_center := Vector2.ZERO
var huddle_left := 0.0
## No huddle before this runs out.
var huddle_cooldown := 0.0
## Where the patrol rolls to (Vector2.INF: none picked yet).
var patrol_target := Vector2.INF
## Three called together off their places to huddle (empty: none), and how long they
## have left to come together.
var gathering: Array[NelvarSnowball] = []
var _gather_left := 0.0

var _ticked_frame := -1
var _base_angle := 0.0
var _throw_gap := 0.0
var _check_left := HUDDLE_CHECK
var _patrol_wait := 0.0
var _roll_left := 0.0
var _mark: NelvarHuddleMark
## Seconds till the next volley may come (a late map).
var _volley_left := 0.0


func join(snowball: NelvarSnowball) -> void:
	if snowball.band != null and snowball.band != self:
		snowball.band.leave(snowball)
	snowball.band = self
	if not members.has(snowball):
		members.append(snowball)


func leave(snowball: NelvarSnowball) -> void:
	members.erase(snowball)
	gathering.erase(snowball)
	if huddle.has(snowball):
		cancel_huddle()
	if clump == snowball:
		clump = null
	if snowball.band == self:
		snowball.band = null


## The first living member: the one that ticks the band.
func leader() -> NelvarSnowball:
	for member in members:
		if is_instance_valid(member) and not member.is_dead():
			return member
	return null


## The player is seen by one of it: the whole band turns on them.
func alert() -> void:
	if alerted:
		return
	alerted = true
	var player := _player()
	if player != null:
		_base_angle = (_center() - player.global_position).angle()
	huddle_cooldown = maxf(huddle_cooldown, _numbers().huddle_after_notice)
	_volley_left = _numbers().volley_cooldown * 0.5
	for member in members:
		if is_instance_valid(member):
			member.wake()


# --- every frame ---------------------------------------------------------------

## Called by every member each physics frame; only the leader's call moves the band on.
func tick(snowball: NelvarSnowball, delta: float) -> void:
	if snowball != leader() or _ticked_frame == Engine.get_physics_frames():
		return
	_ticked_frame = Engine.get_physics_frames()
	_throw_gap -= delta
	huddle_cooldown -= delta
	_roll_sound(delta)
	var player := _player()
	if alerted:
		if player == null or _all_farther(player, snowball.forget_range):
			alerted = false
			cancel_huddle()
		else:
			var wanted := (_center() - player.global_position).angle()
			_base_angle = rotate_toward(_base_angle, wanted, BASE_TURN * delta)
	if not huddle.is_empty():
		huddle_left -= delta
		if _mark != null and is_instance_valid(_mark):
			_mark.progress = 1.0 - huddle_left / maxf(snowball.huddle_time, 0.01)
		if huddle_left <= 0.0:
			_stick()
		return
	if alerted:
		_volley_left -= delta
		if _volley_left <= 0.0:
			try_volley()
	if not gathering.is_empty():
		_gather_left -= delta
		if _gather_left <= 0.0:
			gathering = []
			huddle_cooldown = maxf(huddle_cooldown, HUDDLE_CHECK * 3.0)
	_check_left -= delta
	if _check_left <= 0.0:
		_check_left = HUDDLE_CHECK
		try_huddle()
	if not alerted:
		_update_patrol(snowball, delta)


## Where `snowball` holds the ring: its own side of the player, at its own distance.
## Three called together share one place: the middle of theirs.
func slot_point(snowball: NelvarSnowball, player: Node2D) -> Vector2:
	if gathering.has(snowball):
		var sum := Vector2.ZERO
		for member in gathering:
			sum += _slot_of(member, player) - player.global_position
		return player.global_position + sum.normalized() * snowball.ring_distance
	return _slot_of(snowball, player)


func _slot_of(snowball: NelvarSnowball, player: Node2D) -> Vector2:
	var index := maxi(members.find(snowball), 0) % SLOTS.size()
	return player.global_position + Vector2.from_angle(_base_angle + SLOTS[index]) * snowball.ring_distance


# --- throws and stabs in turn ------------------------------------------------------

## Room for one more in a windup: fewer than max_aiming aiming and the last throw
## throw_gap ago.
func can_aim(snowball: NelvarSnowball) -> bool:
	if _throw_gap > 0.0:
		return false
	var aiming := 0
	for member in members:
		if is_instance_valid(member) and member != snowball and member.is_aiming():
			aiming += 1
	return aiming < _numbers().max_aiming


func thrown() -> void:
	_throw_gap = _numbers().throw_gap


## `snowball` may go in for a stab: fewer than max_stabbers do.
func claim_stab(snowball: NelvarSnowball) -> bool:
	var stabbing := 0
	for member in members:
		if is_instance_valid(member) and member != snowball and member.is_stabbing():
			stabbing += 1
	return stabbing < _numbers().max_stabbers


## A volley, on a late map: every one ready on the ring (NelvarSnowball.can_volley) aims at
## once, if there are volley_least of them; then not again for volley_cooldown. Too few:
## it asks again in a second.
func try_volley() -> bool:
	var numbers := _numbers()
	if numbers == null or not numbers.is_late():
		_volley_left = 1.0
		return false
	var ready: Array[NelvarSnowball] = []
	for member in members:
		if is_instance_valid(member) and not member.is_dead() and member.can_volley():
			ready.append(member)
	if ready.size() < numbers.volley_least:
		_volley_left = 1.0
		return false
	_volley_left = numbers.volley_cooldown
	for member in ready:
		member.start_volley()
	return true


# --- the huddle and the clump ----------------------------------------------------

## Three rolling near each other, the player noticed and neither too near nor too far,
## no clump and the cooldown run out: by chance (huddle_chance) they huddle. On the ring
## they are too far apart for that: then by the same chance the band calls three of them
## together (gathering), and once they are near each other they huddle.
func try_huddle(chance_roll := -1.0) -> bool:
	var numbers := _numbers()
	if numbers == null or not alerted or clump != null or not huddle.is_empty() or huddle_cooldown > 0.0:
		return false
	var player := _player()
	if player == null:
		return false
	var roll := randf() if chance_roll < 0.0 else chance_roll
	var called := not gathering.is_empty()
	var three := _three_near(numbers.huddle_radius)
	if three.is_empty():
		if not called and roll < numbers.huddle_chance:
			_gather(numbers, player)
		return false
	var center := (three[0].global_position + three[1].global_position + three[2].global_position) / 3.0
	var distance := center.distance_to(player.global_position)
	if distance < numbers.huddle_range.x or distance > numbers.huddle_range.y:
		return false
	var ground := numbers.ground
	if ground != null and not ground.can_spawn_at(center, numbers.clump_radius):
		return false
	if not called and roll >= numbers.huddle_chance:
		return false
	gathering = []
	start_huddle(three, center)
	return true


## Calls three neighbours on the ring to one place between them.
func _gather(numbers: NelvarSnowball, player: Node2D) -> void:
	var free: Array[NelvarSnowball] = []
	for member in members:
		if is_instance_valid(member) and member.can_huddle():
			free.append(member)
	if free.size() < 3:
		return
	var first := free.pick_random() as NelvarSnowball
	free.sort_custom(func(p: NelvarSnowball, q: NelvarSnowball) -> bool:
		return p.global_position.distance_squared_to(first.global_position) \
			< q.global_position.distance_squared_to(first.global_position))
	gathering = [free[0], free[1], free[2]]
	_gather_left = numbers.gather_time
	if player != null:
		for member in gathering:
			member.ring_distance = clampf(member.ring_distance, numbers.ring.x, (numbers.ring.x + numbers.ring.y) * 0.5)


func start_huddle(three: Array[NelvarSnowball], center: Vector2) -> void:
	gathering = []
	huddle = three.duplicate()
	huddle_center = center
	huddle_left = huddle[0].huddle_time
	for i in huddle.size():
		huddle[i].start_huddle(center, i)
	var parent := huddle[0].get_parent()
	if parent != null:
		_mark = NelvarHuddleMark.new()
		_mark.setup(huddle[0], center)
		parent.add_child(_mark)
	NelvarOneShotSound.play(parent, huddle[0].huddle_stream, center, -4.0, 1.0, 0.0)


## A wave, a geyser, compression or a death breaks the huddle up: they roll on.
func cancel_huddle() -> void:
	if huddle.is_empty():
		return
	var was := huddle
	huddle = []
	_clear_mark()
	var numbers := _numbers()
	huddle_cooldown = maxf(huddle_cooldown, numbers.huddle_after_cancel if numbers != null else 5.0)
	for member in was:
		if is_instance_valid(member) and not member.is_dead():
			member.end_huddle()


func is_huddling() -> bool:
	return not huddle.is_empty()


## The clump broke back into three.
func clump_broken() -> void:
	clump = null
	var numbers := _numbers()
	huddle_cooldown = maxf(huddle_cooldown, numbers.huddle_after_break if numbers != null else 8.0)


# The huddle is over: the healthiest becomes the clump, the other two go into it.
func _stick() -> void:
	var three: Array[NelvarSnowball] = []
	for member in huddle:
		if is_instance_valid(member) and not member.is_dead():
			three.append(member)
	huddle = []
	_clear_mark()
	if three.size() < 3:
		for member in three:
			member.end_huddle()
		return
	var core := three[0]
	for member in three:
		if member.health > core.health:
			core = member
	var health := 0.0
	var share := 0.0
	for member in three:
		health += member.health
		share += member.kill_share
	for member in three:
		if member != core:
			leave(member)
			member.vanish()
	clump = core
	core.become_clump(huddle_center, health, share)


func _clear_mark() -> void:
	if _mark != null and is_instance_valid(_mark):
		_mark.queue_free()
	_mark = null


## Three rolling Snowballs all within `radius` of their middle (the tightest such three).
func _three_near(radius: float) -> Array[NelvarSnowball]:
	var free: Array[NelvarSnowball] = []
	for member in (gathering if not gathering.is_empty() else members):
		if is_instance_valid(member) and member.can_huddle():
			free.append(member)
	if free.size() < 3:
		return []
	var best: Array[NelvarSnowball] = []
	var best_spread := INF
	for a in free:
		var near := free.duplicate()
		near.erase(a)
		near.sort_custom(func(p: NelvarSnowball, q: NelvarSnowball) -> bool:
			return p.global_position.distance_squared_to(a.global_position) \
				< q.global_position.distance_squared_to(a.global_position))
		var three: Array[NelvarSnowball] = [a, near[0], near[1]]
		var center := (three[0].global_position + three[1].global_position + three[2].global_position) / 3.0
		var spread := 0.0
		for member in three:
			spread = maxf(spread, member.global_position.distance_to(center))
		if spread <= radius and spread < best_spread:
			best_spread = spread
			best = three
	return best


# --- without the player ----------------------------------------------------------

## The band rolls about its hall from point to point, better on the ice, and waits a
## little at each.
func _update_patrol(snowball: NelvarSnowball, delta: float) -> void:
	var center := _center()
	if patrol_target == Vector2.INF:
		_pick_patrol(snowball, center)
		return
	if center.distance_to(patrol_target) < 60.0:
		_patrol_wait -= delta
		if _patrol_wait <= 0.0:
			_pick_patrol(snowball, center)


func _pick_patrol(snowball: NelvarSnowball, center: Vector2) -> void:
	_patrol_wait = randf_range(snowball.patrol_pause.x, snowball.patrol_pause.y)
	var ground := snowball.ground
	var fallback := Vector2.INF
	for i in 12:
		var point := center + Vector2.from_angle(randf() * TAU) \
			* randf_range(snowball.patrol_reach.x, snowball.patrol_reach.y)
		if ground != null and not ground.can_spawn_at(point, snowball.clump_radius):
			continue
		if not snowball.clear_line(center, point):
			continue
		if ground == null or ground.grip_at(point) < 1.0:
			patrol_target = point
			return
		if fallback == Vector2.INF:
			fallback = point
	patrol_target = fallback if fallback != Vector2.INF else center


# --- shared ---------------------------------------------------------------------

## The member whose exports the band goes by.
func _numbers() -> NelvarSnowball:
	return leader()


func _player() -> Node2D:
	var first := leader()
	if first == null:
		return null
	var player := first.get_tree().get_first_node_in_group(&"player") as Node2D
	if player == null or (player.has_method("is_dead") and player.call("is_dead")):
		return null
	return player


func _center() -> Vector2:
	var sum := Vector2.ZERO
	var count := 0
	for member in members:
		if is_instance_valid(member) and not member.is_dead():
			sum += member.global_position
			count += 1
	return sum / count if count > 0 else Vector2.ZERO


func _all_farther(player: Node2D, distance: float) -> bool:
	for member in members:
		if is_instance_valid(member) and member.global_position.distance_to(player.global_position) < distance:
			return false
	return true


## A soft rustle of rolling snow from the rolling member nearest the player, not from
## every one: a band of six would hiss.
func _roll_sound(delta: float) -> void:
	_roll_left -= delta
	if _roll_left > 0.0:
		return
	var first := leader()
	if first == null or first.roll_stream == null:
		return
	_roll_left = randf_range(0.35, 0.55)
	var player := _player()
	if player == null:
		return
	var nearest: NelvarSnowball
	var best := first.roll_sound_range
	for member in members:
		if not is_instance_valid(member) or not member.is_rolling():
			continue
		var distance := member.global_position.distance_to(player.global_position)
		if distance < best:
			best = distance
			nearest = member
	if nearest != null:
		NelvarOneShotSound.play(nearest.get_parent(), first.roll_stream, nearest.global_position,
			first.roll_volume_db, randf_range(0.9, 1.1), 0.0)
