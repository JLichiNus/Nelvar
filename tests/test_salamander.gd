extends "res://tests/support/enemy_test.gd"
## The Salamander and the player's tether: the aim lasts 0.8 s and its lane locks 0.3 s
## before the shot; a player who steps aside after the lock is not caught, nor one who
## flies, nor one still standing firm after a shove; caught, the player is dragged toward
## it — across the lava, if it is there — and a fall into the lava takes them off the
## tongue; it picks a spot across the lava to shoot from (leaping a channel to get there);
## with no lava it pulls the player to its jaws and bites (14, then no shove for a second);
## 30 damage, a wave or compression tear the tongue off; a player close by is whipped by
## its tail (6) and shoved off; a miss leaves it standing for a second; pushed into the
## lava it dives and comes out on the shore; its death lets the player go and is counted.
## Run: godot --headless --path . --script tests/test_salamander.gd

const SALAMANDER_SCENE := preload("res://enemies/salamander/salamander.tscn")
const State := NelvarSalamander.State


## Land east of x = 0 and west of x = -width, lava between.
class ChannelGround extends NelvarGround:
	var width := 80.0

	func _init(channel := 80.0) -> void:
		width = channel

	func fall_at(point: Vector2) -> int:
		return 1 if point.x < -DROP_MARGIN and point.x > -width + DROP_MARGIN else NO_DROP

	func is_safe_landing(point: Vector2) -> bool:
		return point.x >= 22.0 or point.x <= -width - 22.0

	func can_spawn_at(point: Vector2, radius: float) -> bool:
		return point.x >= radius or point.x <= -width - radius

	func swim_depth(point: Vector2) -> float:
		return minf(-point.x, point.x + width)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_art()
	await _check_signal()
	await _check_step_aside()
	await _check_flying()
	await _check_guard()
	await _check_drag()
	await _check_place()
	await _check_bite()
	await _check_breaks()
	await _check_whip()
	await _check_stuck()
	await _check_lava()
	await _check_death()
	await _check_combo()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d salamander checks; art, signal, step aside, flight, guard, drag, place, bite, breaks, whip, miss, lava, death, tongue and tail."
		% _checks)


## A Salamander hunting at `at`, its tongue ready, shooting from anywhere at once when
## there is no lava (`bare`).
func _add_salamander(at: Vector2, ground: NelvarGround = null, bare := true) -> NelvarSalamander:
	var salamander := SALAMANDER_SCENE.instantiate() as NelvarSalamander
	salamander.position = at
	salamander.ground = ground
	if bare:
		salamander.stalk_give_up = 0.0
	_world.add_child(salamander)
	salamander._alerted = true
	salamander._tongue_cooldown_left = 0.0
	salamander._hunt()
	return salamander


## Waits until the Salamander is in `state` (at most `frames`); false if it never is.
func _until(salamander: NelvarSalamander, state: State, frames: int) -> bool:
	for i in frames:
		if not is_instance_valid(salamander) or salamander.state() == state:
			break
		await _wait_frames(1)
	return is_instance_valid(salamander) and salamander.state() == state


## A player at (150, 0) and a Salamander at the origin on open ground.
func _facing() -> Array:
	_fresh_world()
	var player := _add_player(Vector2(150, 0))
	var salamander := _add_salamander(Vector2.ZERO)
	return [player, salamander]


## Until the player is on its tongue being pulled (PULL), at most 3 s.
func _pulled() -> Array:
	var made: Array = _facing()
	var salamander: NelvarSalamander = made[1]
	_check(await _until(salamander, State.PULL, 180), "Never pulled the standing player (state %d)" % salamander.state())
	return made


func _check_art() -> void:
	_fresh_world()
	var salamander := _add_salamander(Vector2.ZERO)
	var seen := {}
	var empty := 0
	var directions := NelvarSalamanderArt.DIRECTIONS
	for pose in NelvarSalamander.Pose.values():
		for direction in directions:
			var image := NelvarSalamanderArt.paint(salamander, pose, direction)
			if image.is_invisible():
				empty += 1
			seen[image.get_data()] = true
	var count := NelvarSalamander.Pose.size() * directions
	_check(empty == 0 and seen.size() == count, "Poses: %d empty, %d unique of %d" % [empty, seen.size(), count])


# The aim no shorter than 0.8 s; the lane locks 0.3 s before the shot.
func _check_signal() -> void:
	var made: Array = _facing()
	var salamander: NelvarSalamander = made[1]
	var aim_frames := 0
	var locked_frames := 0
	for i in 240:
		await _wait_frames(1)
		if salamander.state() == State.AIM:
			aim_frames += 1
			if salamander.is_locked():
				locked_frames += 1
		elif aim_frames > 0:
			break
	_check(aim_frames >= roundi(salamander.aim_time * 60.0) - 1, "The aim lasted only %d frames" % aim_frames)
	_check(absi(locked_frames - roundi(salamander.aim_lock_time * 60.0)) <= 1,
		"The lane locked %d frames before the shot" % locked_frames)


# A step aside after the lock takes the player out of the lane.
func _check_step_aside() -> void:
	var made: Array = _facing()
	var player: NelvarPlayer = made[0]
	var salamander: NelvarSalamander = made[1]
	_check(await _until(salamander, State.AIM, 120), "No aim to step aside from")
	while salamander.state() == State.AIM and not salamander.is_locked():
		await _wait_frames(1)
	_press(Vector2.DOWN)
	var caught := false
	for i in 40:
		await _wait_frames(1)
		caught = caught or player.is_tethered()
	_release()
	_check(not caught, "A player stepping aside after the lock was caught")


# A player in the air is not caught.
func _check_flying() -> void:
	var made: Array = _facing()
	var player: NelvarPlayer = made[0]
	var salamander: NelvarSalamander = made[1]
	_check(await _until(salamander, State.AIM, 120), "No aim to fly from")
	player._try_speed_boost()
	var caught := false
	for i in 60:
		await _wait_frames(1)
		caught = caught or player.is_tethered()
	_check(not caught, "A flying player was caught")


# Rule 5: a player still standing firm after a shove is not caught.
func _check_guard() -> void:
	var made: Array = _facing()
	var player: NelvarPlayer = made[0]
	var salamander: NelvarSalamander = made[1]
	_check(await _until(salamander, State.AIM, 120), "No aim to shove under")
	player.shove(Vector2.UP, 0.05)
	var caught := false
	for i in 60:
		await _wait_frames(1)
		caught = caught or player.is_tethered()
	_check(not caught, "A player just shoved was caught")


# Across a channel of lava: the caught player is dragged toward it, over the lava; a fall
# into the lava takes them off the tongue.
func _check_drag() -> void:
	_fresh_world()
	var player := _add_player(Vector2(40, 0))
	var salamander := _add_salamander(Vector2(-160, 0), ChannelGround.new(), false)
	_check(await _until(salamander, State.PULL, 180), "Never pulled the player across the lava (state %d)" % salamander.state())
	var over_lava := false
	for i in 30:
		await _wait_frames(1)
		over_lava = over_lava or (player.global_position.x < 0.0 and player.global_position.x > -80.0)
		if over_lava:
			break
	_check(over_lava and player.is_tethered_by(salamander),
		"Not dragged over the lava: at %s, tethered %s" % [player.global_position.round(), player.is_tethered()])
	player.fall_into_abyss(0.5)
	await _wait_frames(2)
	_check(not player.is_tethered() and salamander.state() == State.RETRACT,
		"A fall did not take the player off the tongue (state %d)" % salamander.state())


# From the near bank it goes over the channel (a leap) to shoot across the lava.
func _check_place() -> void:
	_fresh_world()
	var ground := ChannelGround.new(64.0)
	_add_player(Vector2(40, 0))
	var salamander := _add_salamander(Vector2(100, 0), ground, false)
	salamander.stalk_give_up = 100.0
	salamander._whip_cooldown_left = 100.0
	var leapt := false
	for i in 360:
		await _wait_frames(1)
		leapt = leapt or salamander.state() == State.LEAP
		if salamander.state() == State.AIM:
			break
	_check(leapt and salamander.state() == State.AIM and salamander.global_position.x < -ground.width,
		"Did not shoot from across the lava: leapt %s, state %d, at %s"
		% [leapt, salamander.state(), salamander.global_position.round()])


# With no lava it pulls the player to its jaws: 14 damage, then no shove for a second.
func _check_bite() -> void:
	var made: Array = await _pulled()
	var player: NelvarPlayer = made[0]
	var salamander: NelvarSalamander = made[1]
	var health := player.health
	await _until(salamander, State.RECOIL, 90)
	_check(not player.is_tethered() and is_equal_approx(health - player.health, salamander.bite_damage),
		"The bite took %.1f health (tethered %s)" % [health - player.health, player.is_tethered()])
	await _wait_frames(30)
	_check(not player.shove(Vector2.RIGHT * 500.0, 0.3), "A shove took half a second after the bite")


# A player standing close is whipped (after the windup) and shoved away.
func _check_whip() -> void:
	_fresh_world()
	var player := _add_player(Vector2(40, 0))
	var salamander := _add_salamander(Vector2.ZERO)
	salamander._tongue_cooldown_left = 100.0
	var health := player.health
	await _until(salamander, State.WHIP, 60)
	await _wait_frames(20)
	_check(is_equal_approx(health - player.health, salamander.whip_damage) and player.global_position.x > 90.0,
		"The whip took %.1f health and left the player at %s" % [health - player.health, player.global_position.round()])


# The break damage, a wave or compression tear the tongue off.
func _check_breaks() -> void:
	var made: Array = await _pulled()
	var player: NelvarPlayer = made[0]
	var salamander: NelvarSalamander = made[1]
	salamander.take_damage(salamander.break_damage * 0.5)
	var held := player.is_tethered()
	salamander.take_damage(salamander.break_damage * 0.5)
	_check(held and not player.is_tethered() and salamander.state() == State.STAGGER,
		"Half the break damage let go (%s) or all of it held on" % [not held])
	made = await _pulled()
	player = made[0]
	salamander = made[1]
	salamander.apply_knockback(Vector2.LEFT * 300.0)
	_check(not player.is_tethered(), "A wave did not tear the tongue off")
	made = await _pulled()
	player = made[0]
	salamander = made[1]
	salamander.apply_hold(1.0)
	_check(not player.is_tethered(), "Compression did not tear the tongue off")


# A miss sticks the tongue: it stands still for a second.
func _check_stuck() -> void:
	var made: Array = _facing()
	var salamander: NelvarSalamander = made[1]
	_check(await _until(salamander, State.AIM, 120), "No aim to miss")
	_press(Vector2.DOWN)
	_check(await _until(salamander, State.STUCK, 90), "No miss (state %d)" % salamander.state())
	_release()
	var at := salamander.global_position
	var frames := 0
	while salamander.state() == State.STUCK and frames < 120:
		await _wait_frames(1)
		frames += 1
	_check(absi(frames - roundi(salamander.stuck_time * 60.0)) <= 2 and salamander.global_position.distance_to(at) < 1.0,
		"Stuck %d frames, moved %.1f" % [frames, salamander.global_position.distance_to(at)])


# Into the lava: burnt, under for 1.2 s, then out on the shore.
func _check_lava() -> void:
	_fresh_world()
	var ground := ChannelGround.new()
	var salamander := _add_salamander(Vector2(-30, 0), ground)
	await _wait_frames(1)
	salamander.fall()
	_check(not salamander.is_dead() and salamander.health == salamander.max_health - salamander.lava_burn
		and salamander.is_hidden(), "Into the lava: dead %s, health %.0f, hidden %s"
		% [salamander.is_dead(), salamander.health, salamander.is_hidden()])
	await _wait_frames(roundi(salamander.dive_time * 60.0) + 3)
	_check(not salamander.is_hidden() and ground.can_spawn_at(salamander.global_position, 0.0),
		"Not out on the shore: hidden %s, at %s" % [salamander.is_hidden(), salamander.global_position.round()])


func _check_death() -> void:
	var made: Array = await _pulled()
	var player: NelvarPlayer = made[0]
	var salamander: NelvarSalamander = made[1]
	var kills := player.level_kills
	salamander.take_damage(salamander.max_health)
	_check(salamander.is_dead() and player.level_kills == kills + 1, "Its death was not counted")
	_check(not player.is_tethered(), "Its death did not let the player go")


# Late, the player dragged all the way takes the tail instead of the jaws, its sector shown
# from the pull: hurt, let go and thrown off.
func _check_combo() -> void:
	var made: Array = _facing()
	var player: NelvarPlayer = made[0]
	var salamander: NelvarSalamander = made[1]
	salamander.location_number = 3
	var pulled := await _until(salamander, State.PULL, 180)
	var warned := salamander._whip_mark._shown
	var health := player.health
	var whipped := await _until(salamander, State.WHIP, 90)
	var thrown := player.is_launched() and not player.is_tethered()
	_check(pulled and warned and whipped and thrown
			and is_equal_approx(health - player.health, salamander.combo_damage),
		"Tongue and tail: pulled %s, sector %s, strike %s, thrown %s, took %.1f health" % [pulled, warned,
			whipped, thrown, health - player.health])
