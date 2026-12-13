extends "res://tests/support/enemy_test.gd"
## The Pterodactyl and the player's grab: it circles before it stoops, the stoop lasts 0.8 s
## and its ring locks 0.3 s before the dive; a player who walks away from the start of the
## stoop is not taken, nor one who flies; a player who stands is taken up, carried and
## dropped (12 damage, under a second from the grab to the landing, no shove for a second
## after); it carries only over firm ground and does not grab by the very edge; high up
## no hit, push or hold reaches it; resting a hit hurts it; the pass bites a player in its
## lane, not one who stepped aside; resting it is on the ground, and pushed into the lava
## it is burnt and takes off; its death lets the player go and is counted. On a late map,
## circling, it drops a burning rock whose lava comes where the rock's shadow locked.
## Run: godot --headless --path . --script tests/test_pterodactyl.gd

const PTERO_SCENE := preload("res://enemies/pterodactyl/pterodactyl.tscn")
const State := NelvarPterodactyl.State


## Land east of x = 0, lava west of it.
class EdgeGround extends NelvarGround:
	func fall_at(point: Vector2) -> int:
		return NO_DROP if point.x >= 0.0 else 1

	func is_safe_landing(point: Vector2) -> bool:
		return point.x >= 22.0

	func can_spawn_at(point: Vector2, _radius: float) -> bool:
		return point.x >= 0.0

	func swim_depth(point: Vector2) -> float:
		return -point.x


## The crater's lava as the rock asks it (NelvarLavaSplashes.add_blot): it keeps the point.
class BlotHost extends RefCounted:
	var points: Array[Vector2] = []

	func can_add_blot() -> bool:
		return true

	func add_blot(point: Vector2, _radius: float, _warn: float, _by: Node, _damage: float = -1.0) -> Node2D:
		points.append(point)
		return null


## Firm ground everywhere, the crater's lava host on it.
class HostGround extends NelvarGround:
	func fall_at(_point: Vector2) -> int:
		return NO_DROP

	func can_spawn_at(_point: Vector2, _radius: float) -> bool:
		return true

	func is_safe_landing(_point: Vector2) -> bool:
		return true

	func is_firm_drop(_point: Vector2, _radius: float) -> bool:
		return true


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_art()
	await _check_signal()
	await _check_walk_away()
	await _check_grab()
	await _check_firm()
	await _check_hits()
	await _check_flying()
	await _check_bite()
	await _check_bite_dodged()
	await _check_rest()
	await _check_death()
	await _check_rock()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d pterodactyl checks; art, signal, walk away, grab, firm, out of reach, flight, bite, dodge, rest, death, rock." % _checks)


## A Pterodactyl already up and hunting at `at`, its grab ready (or not), its bite not.
func _add_ptero(at: Vector2, ground: NelvarGround = null, grab := true) -> NelvarPterodactyl:
	var ptero := PTERO_SCENE.instantiate() as NelvarPterodactyl
	ptero.position = at
	ptero.ground = ground
	_world.add_child(ptero)
	ptero._set_grounded(false)
	ptero._height = ptero.soar_height
	ptero._alerted = true
	ptero._grab_cooldown_left = 0.0 if grab else 100.0
	ptero._bite_cooldown_left = 100.0
	ptero._rest_gap_left = 100.0
	ptero._enter(State.CHASE)
	return ptero


## Waits until the Pterodactyl is in `state` (at most `frames`); false if it never is.
func _until(ptero: NelvarPterodactyl, state: State, frames: int) -> bool:
	for i in frames:
		if not is_instance_valid(ptero) or ptero.state() == state:
			break
		await _wait_frames(1)
	return is_instance_valid(ptero) and ptero.state() == state


## A player at the origin and a Pterodactyl above (120, 0), circling briefly.
func _hunting() -> Array:
	_fresh_world()
	var player := _add_player(Vector2.ZERO)
	var ptero := _add_ptero(Vector2(120, 0))
	ptero.circle_time = Vector2(0.3, 0.3)
	return [player, ptero]


## Until the player is in its claws (CARRY), at most 4 s.
func _carried() -> Array:
	var made: Array = _hunting()
	var ptero: NelvarPterodactyl = made[1]
	_check(await _until(ptero, State.CARRY, 240), "Never took the standing player up (state %d)" % ptero.state())
	return made


## Waits until the player is back on the ground (at most `frames`).
func _landed(player: NelvarPlayer, frames: int) -> void:
	for i in frames:
		if not player.is_grabbed():
			return
		await _wait_frames(1)


func _check_art() -> void:
	_fresh_world()
	var ptero := _add_ptero(Vector2.ZERO)
	var seen := {}
	var empty := 0
	var directions := NelvarPterodactylArt.DIRECTIONS
	for pose in NelvarPterodactyl.Pose.values():
		for direction in directions:
			var image := NelvarPterodactylArt.paint(ptero, pose, direction)
			if image.is_invisible():
				empty += 1
			seen[image.get_data()] = true
	var count := NelvarPterodactyl.Pose.size() * directions
	_check(empty == 0 and seen.size() == count, "Poses: %d empty, %d unique of %d" % [empty, seen.size(), count])


# Circling first; the stoop no shorter than 0.8 s; the ring locks 0.3 s before the dive.
func _check_signal() -> void:
	_fresh_world()
	var player := _add_player(Vector2.ZERO)
	var ptero := _add_ptero(Vector2(120, 0))
	var circled := false
	var stoop_frames := 0
	var locked_frames := 0
	for i in 400:
		await _wait_frames(1)
		if ptero.state() == State.CIRCLE:
			circled = true
		elif ptero.state() == State.STOOP:
			stoop_frames += 1
			if ptero.is_locked():
				locked_frames += 1
		elif stoop_frames > 0:
			break
	_check(circled and stoop_frames > 0, "No circling before the stoop (stoop %d frames)" % stoop_frames)
	_check(stoop_frames >= roundi(ptero.stoop_time * 60.0) - 1, "The stoop lasted only %d frames" % stoop_frames)
	_check(absi(locked_frames - roundi(ptero.aim_lock_time * 60.0)) <= 1,
		"The ring locked %d frames before the dive" % locked_frames)
	_check(player.health == player.get_max_health() or player.is_grabbed() or ptero.state() == State.SWOOP,
		"The player was hurt before the dive")


# Walking away from the start of the stoop takes the player out of the ring.
func _check_walk_away() -> void:
	var made: Array = _hunting()
	var player: NelvarPlayer = made[0]
	var ptero: NelvarPterodactyl = made[1]
	_check(await _until(ptero, State.STOOP, 240), "No stoop to walk away from")
	var away := player.global_position - ptero.global_position
	_press(away.normalized() if away.length() > 1.0 else Vector2.LEFT)
	var taken := false
	for i in 90:
		await _wait_frames(1)
		taken = taken or player.is_grabbed()
		if ptero.state() != State.STOOP and ptero.state() != State.SWOOP:
			break
	_release()
	_check(not taken and ptero.state() == State.MISS,
		"A player walking away was taken: %s (state %d)" % [taken, ptero.state()])


# Taken up, carried, dropped: 12 damage, under a second from the grab to the landing, and
# no shove for a second after it.
func _check_grab() -> void:
	var made: Array = await _carried()
	var player: NelvarPlayer = made[0]
	var ptero: NelvarPterodactyl = made[1]
	var health := player.health
	var start := player.global_position
	var top := 0.0
	var frames := 0
	while player.is_grabbed() and frames < 120:
		top = maxf(top, player.grab_height())
		await _wait_frames(1)
		frames += 1
	_check(frames <= 60, "%d frames from the grab to the landing" % frames)
	_check(top >= ptero.carry_height - 1.0, "The player was lifted only %.0f" % top)
	_check(is_equal_approx(health - player.health, ptero.drop_damage),
		"The fall took %.1f health" % (health - player.health))
	_check(player.global_position.distance_to(start) > ptero.carry_distance * 0.9,
		"The player was carried only %.0f" % player.global_position.distance_to(start))
	await _wait_frames(30)
	_check(not player.shove(Vector2.RIGHT * 500.0, 0.3), "A shove took half a second after the fall")


# Lava west of x = 0: by it the player is carried along the land, never over the lava;
# by the very edge, not taken at all.
func _check_firm() -> void:
	_fresh_world()
	var ground := EdgeGround.new()
	var player := _add_player(Vector2(40, 0))
	var ptero := _add_ptero(Vector2(180, 0), ground)
	ptero.circle_time = Vector2(0.3, 0.3)
	_check(await _until(ptero, State.CARRY, 300), "Never took up a player 40 from the lava")
	var end := ptero.carry_end()
	await _landed(player, 90)
	_check(end.x > 0.0 and player.global_position.x > 0.0,
		"Carried toward the lava: end %s, landed at %s" % [end.round(), player.global_position.round()])
	_fresh_world()
	player = _add_player(Vector2(10, 0))
	ptero = _add_ptero(Vector2(180, 0), ground)
	ptero.circle_time = Vector2(0.3, 0.3)
	var stooped := false
	for i in 240:
		await _wait_frames(1)
		stooped = stooped or ptero.state() == State.STOOP or ptero.state() == State.CARRY
	_check(not stooped and not player.is_grabbed(), "Dove at a player 10 from the lava")


# High up (carrying) nothing reaches it: no hit, push or hold, and it is off the Enemies layer.
func _check_hits() -> void:
	var made: Array = await _carried()
	var ptero: NelvarPterodactyl = made[1]
	await _wait_frames(6)
	ptero.take_damage(ptero.max_health)
	ptero.apply_knockback(Vector2(800, 0))
	ptero.apply_hold(1.0)
	await _wait_frames(2)
	_check(ptero.state() == State.CARRY and ptero.health == ptero.max_health and ptero.collision_layer == 0,
		"High up it was reached (state %d, health %.0f, layer %d)" % [ptero.state(), ptero.health, ptero.collision_layer])


# A player in the air is not taken.
func _check_flying() -> void:
	var made: Array = _hunting()
	var player: NelvarPlayer = made[0]
	var ptero: NelvarPterodactyl = made[1]
	_check(await _until(ptero, State.STOOP, 240), "No stoop to fly from")
	player._try_speed_boost()
	var taken := false
	for i in 60:
		await _wait_frames(1)
		taken = taken or player.is_grabbed()
	_check(not taken, "A flying player was taken")


## A player at (240, 0) and a Pterodactyl over the origin, its bite ready, its grab not.
func _passing() -> Array:
	_fresh_world()
	var player := _add_player(Vector2(240, 0))
	var ptero := _add_ptero(Vector2.ZERO, null, false)
	ptero._bite_cooldown_left = 0.0
	ptero.fly_speed = 0.0
	return [player, ptero]


func _check_bite() -> void:
	var made: Array = _passing()
	var player: NelvarPlayer = made[0]
	var ptero: NelvarPterodactyl = made[1]
	var health := player.health
	_check(await _until(ptero, State.PASS_DESCEND, 60), "No descent before the pass")
	_check(await _until(ptero, State.PULL_UP, 120), "No pass")
	_check(is_equal_approx(health - player.health, ptero.bite_damage),
		"The pass took %.1f health" % (health - player.health))


func _check_bite_dodged() -> void:
	var made: Array = _passing()
	var player: NelvarPlayer = made[0]
	var ptero: NelvarPterodactyl = made[1]
	var health := player.health
	_check(await _until(ptero, State.PASS_DESCEND, 60), "No descent to step aside from")
	_press(Vector2.DOWN)
	await _until(ptero, State.PULL_UP, 120)
	_release()
	_check(player.health == health, "A step aside did not get out of the lane")


# Resting it is on the ground; pushed into the lava it is burnt, lives and takes off.
func _check_rest() -> void:
	_fresh_world()
	var ptero := _add_ptero(Vector2(-10, 0), EdgeGround.new())
	ptero._set_grounded(true)
	ptero._height = ptero.ground_lift()
	ptero._enter(State.REST, 5.0)
	await _wait_frames(2)
	_check(not ptero.is_airborne() and ptero.is_resting(), "Resting, it is not on the ground")
	ptero.take_damage(1.0)
	_check(ptero.health == ptero.max_health - 1.0, "Resting, a hit did not hurt it")
	ptero.fall()
	_check(not ptero.is_dead() and ptero.health == ptero.max_health - 1.0 - ptero.lava_burn and ptero.is_airborne(),
		"Into the lava: dead %s, health %.0f, airborne %s" % [ptero.is_dead(), ptero.health, ptero.is_airborne()])


func _check_death() -> void:
	var made: Array = await _carried()
	var player: NelvarPlayer = made[0]
	var ptero: NelvarPterodactyl = made[1]
	var kills := player.level_kills
	await _wait_frames(6)
	ptero.take_damage(ptero.max_health)
	ptero.take_damage(NelvarEnemy.LETHAL_DAMAGE)
	_check(ptero.is_dead() and player.level_kills == kills + 1, "Its death was not counted")
	await _landed(player, 60)
	_check(not player.is_grabbed(), "Its death did not let the player go")


# Late, circling, it hangs and drops the rock: the lava comes where the shadow locked, by
# the player who stood still.
func _check_rock() -> void:
	_fresh_world()
	var ground := HostGround.new()
	var host := BlotHost.new()
	ground.landing_host = host
	var player := _add_player(Vector2.ZERO)
	var ptero := _add_ptero(Vector2(120, 0), ground)
	ptero.location_number = 3
	ptero.circle_time = Vector2(3.0, 3.0)
	ptero.rock_chance = 1.0
	ptero._rock_cooldown_left = 0.0
	var hung := await _until(ptero, State.ROCK, 120)
	var locked := Vector2.INF
	for i in 90:
		if ptero.state() == State.ROCK and is_instance_valid(ptero._rock_shadow):
			locked = ptero._rock_shadow.global_position
		await _wait_frames(1)
	_check(hung and host.points.size() == 1 and host.points[0].distance_to(locked) < 1.0
			and locked.distance_to(player.global_position) < ptero.rock_radius,
		"Rock: hung %s, lava at %s, shadow locked at %s" % [hung, host.points, locked])
