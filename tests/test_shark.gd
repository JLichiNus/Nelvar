extends "res://tests/support/enemy_test.gd"
## The Fire Shark on a bare shore (lava west of x = 0): under the lava a shot passes over
## it and compression does not pick it; the spit boils 0.8 s first, lands where the player
## stood (a step aside after the spit misses it) and the shark is hit while it is out; a
## wave turns the spit away; the bite boils, lunges and hurts a player by the lava, not one
## who stepped aside after the lock, and leaves the shark on the shore for a second before
## it slides back; compression keeps it out; pushed into the lava it dives unhurt; it never
## swims onto land and goes deep to get across it; with no player about it hunts a
## Pterodactyl resting by the lava; it dies.
## Run: godot --headless --path . --script tests/test_shark.gd

const SHARK_SCENE := preload("res://enemies/shark/shark.tscn")
const SHOT_SCENE := preload("res://attacks/wind_projectile/wind_projectile.tscn")
const PTERO_SCENE := preload("res://enemies/pterodactyl/pterodactyl.tscn")
const State := NelvarShark.State


## Land between `shore` and `far_shore`, lava on both sides of it.
class LavaGround extends NelvarGround:
	var shore := 0.0
	var far_shore := INF

	func swim_depth(point: Vector2) -> float:
		if point.x < shore:
			return shore - point.x
		if point.x > far_shore:
			return point.x - far_shore
		return -minf(point.x - shore, far_shore - point.x)

	func can_swim_at(point: Vector2, radius: float) -> bool:
		return swim_depth(point) >= radius

	func fall_at(point: Vector2) -> int:
		return NO_DROP if swim_depth(point) <= DROP_MARGIN else 2

	func is_safe_landing(point: Vector2) -> bool:
		return swim_depth(point) < -22.0

	func can_spawn_at(point: Vector2, radius: float) -> bool:
		return swim_depth(point) < -radius


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_art()
	await _check_hidden()
	await _check_spit()
	await _check_spit_dodged()
	await _check_deflect()
	await _check_bite()
	await _check_bite_dodged()
	await _check_hold()
	await _check_fall()
	await _check_swim()
	await _check_prey()
	await _check_death()
	await _check_leap()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d shark checks; art, hidden, spit, step aside, deflect, bite, dodge, hold, fall, swim, prey, death, leap." % _checks)


func _add_shark(at: Vector2, ground: NelvarGround, delay := 0.05) -> NelvarShark:
	var shark := SHARK_SCENE.instantiate() as NelvarShark
	shark.position = at
	shark.ground = ground
	shark.first_delay = Vector2(delay, delay)
	_world.add_child(shark)
	return shark


func _shoot(player: NelvarPlayer, at: Vector2) -> void:
	var shot := SHOT_SCENE.instantiate() as NelvarWindProjectile
	_world.add_child(shot)
	var from := player.get_aim_origin()
	shot.launch(from, at - from)


## Waits until the shark is in `state` (at most `frames`); false if it never is.
func _until(shark: NelvarShark, state: State, frames: int) -> bool:
	for i in frames:
		if not is_instance_valid(shark) or shark.state() == state:
			break
		await _wait_frames(1)
	return is_instance_valid(shark) and shark.state() == state


func _spit_in_world() -> NelvarMagmaSpit:
	for node in _world.get_children():
		if node is NelvarMagmaSpit:
			return node
	return null


func _check_art() -> void:
	_fresh_world()
	var shark := _add_shark(Vector2(-200, 0), LavaGround.new())
	var seen := {}
	var empty := 0
	for pose in NelvarShark.Pose.values():
		var image := NelvarSharkArt.paint(shark, pose)
		if image.is_invisible():
			empty += 1
		seen[image.get_data()] = true
	_check(empty == 0 and seen.size() == NelvarShark.Pose.size(),
		"Poses: %d empty, %d unique of %d" % [empty, seen.size(), NelvarShark.Pose.size()])


# A shot at the fin passes over it; compression picks it only once it is out.
func _check_hidden() -> void:
	_fresh_world()
	var player := _add_player(Vector2.ZERO)
	await _wait_frames(2)
	var cursor := player.get_global_mouse_position()
	var ground := LavaGround.new()
	ground.shore = minf(cursor.x + 120.0, -60.0)
	var at := Vector2(minf(cursor.x, ground.shore - 60.0), cursor.y)
	var shark := _add_shark(at, ground, 100.0)
	shark.swim_speed = 0.0
	shark.roam_speed = 0.0
	await _wait_frames(4)
	_shoot(player, shark.global_position + Vector2(0, -8))
	await _wait_frames(int(player.global_position.distance_to(at) / 900.0 * 60.0) + 20)
	_check(shark.is_hidden() and shark.health == shark.max_health, "A shot hurt the shark under the lava")
	var attacks := player.get_node(^"Attacks") as NelvarPlayerAttacks
	# The cursor of a headless run is at the view's corner: the reach is not what is checked.
	attacks.compression_max_range = 2000.0
	_check(attacks._find_compression_target() == null, "Compression picked a shark under the lava")
	shark._enter(State.OUT, 5.0)
	await _wait_frames(2)
	_check(attacks._find_compression_target() == shark,
		"Compression did not pick a shark out of the lava (cursor %s, shark %s)" % [cursor.round(), at.round()])


## A shark at (-200, 0) and a player on the shore at (200, 0), out of reach of a bite.
func _spitting() -> Array:
	_fresh_world()
	var player := _add_player(Vector2(200, 0))
	var shark := _add_shark(Vector2(-200, 0), LavaGround.new())
	return [player, shark]


func _check_spit() -> void:
	var made: Array = _spitting()
	var player: NelvarPlayer = made[0]
	var shark: NelvarShark = made[1]
	var health := player.health
	_check(await _until(shark, State.BOIL, 120), "No boil before the spit")
	var frames := 0
	while shark.state() == State.BOIL and frames < 120:
		await _wait_frames(1)
		frames += 1
	_check(frames >= int(shark.boil_time * 60.0) - 1, "Boiled only %d frames" % frames)
	_check(await _until(shark, State.OUT, 30), "Did not come out to spit")
	var spit := _spit_in_world()
	_check(spit != null and spit.target().distance_to(player.global_position) < 2.0,
		"The spit does not go where the player stands")
	_shoot(player, shark.global_position + Vector2(0, -8))
	await _wait_frames(int(shark.spit_flight * 60.0) + 6)
	_check(is_equal_approx(health - player.health, shark.spit_damage),
		"The spit took %.1f health" % (health - player.health))
	_check(shark.health < shark.max_health, "A shot missed the shark out of the lava")
	await _wait_frames(30)
	_check(shark.is_hidden(), "The shark did not dive after the spit")


func _check_spit_dodged() -> void:
	var made: Array = _spitting()
	var player: NelvarPlayer = made[0]
	var shark: NelvarShark = made[1]
	var health := player.health
	_check(await _until(shark, State.OUT, 200), "Did not come out to spit")
	await _place(player, Vector2(200, 60))
	await _wait_frames(int(shark.spit_flight * 60.0) + 6)
	_check(player.health == health, "A step aside after the spit did not get out of it")


func _check_deflect() -> void:
	var made: Array = _spitting()
	var player: NelvarPlayer = made[0]
	var shark: NelvarShark = made[1]
	var health := player.health
	_check(await _until(shark, State.OUT, 200), "Did not come out to spit")
	await _wait_frames(10)
	var spit := _spit_in_world()
	_check(spit != null, "No spit in the air")
	if spit == null:
		return
	spit.deflect(Vector2.UP)
	_check(spit.target().y < -150.0, "A deflected spit comes down at %s" % spit.target().round())
	await _wait_frames(int(shark.spit_flight * 60.0) + 6)
	_check(player.health == health, "A deflected spit hit the player")


## A player at the lava's edge (60, 0), a shark at (-200, 0) that only bites.
func _biting() -> Array:
	_fresh_world()
	var player := _add_player(Vector2(60, 0))
	var shark := _add_shark(Vector2(-200, 0), LavaGround.new())
	shark.spit_cooldown = Vector2(100, 100)
	await _wait_frames(1)
	shark._spit_cooldown_left = 100.0
	return [player, shark]


func _check_bite() -> void:
	var made: Array = await _biting()
	var player: NelvarPlayer = made[0]
	var shark: NelvarShark = made[1]
	var health := player.health
	_check(await _until(shark, State.BOIL, 240), "No ambush and boil at the player by the lava")
	var frames := 0
	while shark.state() == State.BOIL and frames < 120:
		await _wait_frames(1)
		frames += 1
	_check(frames >= int(shark.bite_boil_time * 60.0) - 1, "Boiled only %d frames before the bite" % frames)
	_check(await _until(shark, State.LINGER, 30), "Did not lunge onto the shore")
	_check(is_equal_approx(health - player.health, shark.bite_damage),
		"The bite took %.1f health" % (health - player.health))
	var ashore := 0
	while not shark.is_airborne() and ashore < 200:
		await _wait_frames(1)
		ashore += 1
	_check(ashore >= 60, "On the shore only %d frames" % ashore)
	await _wait_frames(40)
	_check(shark.is_hidden() and shark.ground.swim_depth(shark.global_position) > 0.0,
		"Not back under the lava after the bite (at %s)" % shark.global_position.round())


func _check_bite_dodged() -> void:
	var made: Array = await _biting()
	var player: NelvarPlayer = made[0]
	var shark: NelvarShark = made[1]
	var health := player.health
	_check(await _until(shark, State.BOIL, 240), "No ambush and boil at the player by the lava")
	while shark.state() == State.BOIL and shark._state_time > shark.aim_lock_time - 0.03:
		await _wait_frames(1)
	await _place(player, Vector2(60, 75))
	await _wait_frames(30)
	_check(player.health == health, "A step aside after the lock was bitten")


# Compression in OUT holds it out longer than OUT lasts, then it dives.
func _check_hold() -> void:
	_fresh_world()
	var shark := _add_shark(Vector2(-200, 0), LavaGround.new(), 100.0)
	await _wait_frames(2)
	shark._enter(State.OUT, shark.out_time)
	shark.apply_hold(1.5)
	await _wait_frames(70)
	_check(shark.state() == State.OUT and not shark.is_hidden(), "Compression did not keep it out")
	await _wait_frames(50)
	_check(shark.is_hidden(), "Did not dive after the hold")


func _check_fall() -> void:
	_fresh_world()
	var shark := _add_shark(Vector2(30, 0), LavaGround.new(), 100.0)
	await _wait_frames(2)
	shark._enter(State.LINGER, 5.0)
	shark.global_position = Vector2(-30, 0)
	shark.fall()
	_check(not shark.is_dead() and shark.is_hidden(), "Pushed into the lava, it did not dive unhurt")


# It roams in the lava without going ashore; a target across land it reaches by going deep.
func _check_swim() -> void:
	_fresh_world()
	var ground := LavaGround.new()
	ground.far_shore = 300.0
	var shark := _add_shark(Vector2(-150, 0), ground)
	var shallow := 0
	for i in 180:
		await _wait_frames(1)
		if shark.state() != State.DEEP and ground.swim_depth(shark.global_position) < shark.swim_margin:
			shallow += 1
	_check(shallow == 0, "Swam into shallow lava %d frames" % shallow)
	_fresh_world()
	shark = _add_shark(Vector2(500, 0), ground)
	await _wait_frames(2)
	shark._target = Vector2(-200, 0)
	var deep := false
	for i in 240:
		await _wait_frames(1)
		deep = deep or shark.state() == State.DEEP
		if shark.state() != State.DEEP and ground.swim_depth(shark.global_position) < shark.swim_margin:
			shallow += 1
	_check(deep and shark.global_position.x < 0.0 and shallow == 0,
		"Did not get across the land by going deep (at %s, deep %s)" % [shark.global_position.round(), deep])


# No player about: a Pterodactyl resting by the lava is its prey.
func _check_prey() -> void:
	_fresh_world()
	var ground := LavaGround.new()
	var ptero := PTERO_SCENE.instantiate() as NelvarPterodactyl
	ptero.position = Vector2(30, 0)
	ptero.ground = ground
	ptero.run_speed = 0.0
	_world.add_child(ptero)
	var shark := _add_shark(Vector2(-200, 0), ground)
	shark.hunt_chance = 1.0
	await _wait_frames(2)
	ptero._enter(NelvarPterodactyl.State.REST, 100.0)
	shark._hunt_left = 0.0
	shark._bite_cooldown_left = 0.0
	await _wait_frames(3)
	_check(shark.state() == State.AMBUSH and shark._victim == ptero,
		"Did not hunt the resting Pterodactyl (state %d)" % shark.state())


func _check_death() -> void:
	_fresh_world()
	var player := _add_player(Vector2(900, 0))
	var shark := _add_shark(Vector2(-200, 0), LavaGround.new(), 100.0)
	await _wait_frames(2)
	var kills := player.level_kills
	shark.take_damage(shark.max_health)
	_check(not shark.is_in_group(&"enemies") and player.level_kills == kills + 1,
		"A dead shark stays an enemy or is not counted")
	await _wait_frames(int(shark.death_duration * 60.0) + 10)
	_check(not is_instance_valid(shark), "A dead shark was not freed")


# Late, a player in the middle of a floe 100 wide: the shark leaps over it from one side,
# hurts the player in its strip and comes down in the lava on the other side.
func _check_leap() -> void:
	_fresh_world()
	var ground := LavaGround.new()
	ground.far_shore = 100.0
	var player := _add_player(Vector2(50, 0))
	var shark := _add_shark(Vector2(-200, 0), ground)
	shark.location_number = 3
	# No spit from afar on the way: only the leap hurts.
	shark._spit_cooldown_left = 100.0
	var health := player.health
	var leapt := await _until(shark, State.LEAP, 400)
	await _wait_frames(45)
	_check(leapt and is_equal_approx(health - player.health, shark.leap_damage)
			and shark.global_position.x > ground.far_shore and shark.is_hidden(),
		"Leap: leapt %s, took %.1f health, at %s (state %d)" % [leapt, health - player.health,
			shark.global_position.round(), shark.state()])
