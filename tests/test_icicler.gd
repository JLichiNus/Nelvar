extends "res://tests/support/enemy_test.gd"
## The Icicler (Сосульник): hidden on the ceiling; it crawls slower than a step and keeps to
## its ceiling; the fall shows at least 1.2 s ahead and fixes its ring 0.4 s before it;
## a standing player is hit, a flying one and one who walks off at the fix are not; an
## enemy in the ring is hit; it does not fall where the floor would not take it; stuck in
## the floor it is an obstacle, pushes do not move it, hits hurt it more, and it gets up
## after 3 s; the thrust shows 0.6 s ahead, fixes 0.25 s before it, hits a player on the
## line and spares one who steps aside; it backs off a player too near to thrust; a wave in the windup breaks it off; a wall catches
## its point; the spawner puts it only under a dark ceiling.
## Run: godot --headless --path . --script tests/test_icicler.gd

const ICICLER_SCENE := preload("res://enemies/icicler/icicler.tscn")
const HOPPER_SCENE := preload("res://enemies/hopper/hopper.tscn")
const State := NelvarIcicler.State


## A map whose dark ceiling ends at x = 300, with a patch of floor that takes no fall.
class StubGround extends NelvarGround:
	var soft := Rect2()

	func fall_at(_point: Vector2) -> int:
		return NO_DROP

	func is_safe_landing(_point: Vector2) -> bool:
		return true

	func can_spawn_at(_point: Vector2, _radius: float) -> bool:
		return true

	func ceiling_at(point: Vector2) -> int:
		return 0 if point.x < 300.0 else -1

	func is_firm_drop(point: Vector2, _radius: float) -> bool:
		return not soft.has_point(point)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_art()
	await _check_hidden()
	await _check_crawl()
	await _check_signal()
	await _check_impact()
	await _check_flying()
	await _check_walk_away()
	await _check_prey()
	await _check_firm()
	await _check_stuck()
	await _check_thrust()
	await _check_dodge()
	await _check_close()
	await _check_wave()
	await _check_wall()
	_check_spawner()
	await _check_cascade()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d icicler checks; art, hidden, crawl, signal, impact, flying, walk away, prey, firm, stuck, thrust, dodge, close, wave, wall, spawner, cascade." % _checks)


func _add_icicler(at: Vector2, ground: NelvarGround = null, delay := 0.2) -> NelvarIcicler:
	var icicler := ICICLER_SCENE.instantiate() as NelvarIcicler
	icicler.position = at
	icicler.ground = ground
	icicler.drop_delay = delay
	_world.add_child(icicler)
	return icicler


## One that has already fallen and stands on its feet.
func _on_foot(at: Vector2) -> NelvarIcicler:
	var icicler := _add_icicler(at)
	icicler._height = 0.0
	icicler._set_grounded(true)
	icicler._enter(State.CHASE)
	return icicler


## Waits until it is in `state` (at most `frames`); false if it never is.
func _until(icicler: NelvarIcicler, state: State, frames: int) -> bool:
	for i in frames:
		if not is_instance_valid(icicler) or icicler.state() == state:
			break
		await _wait_frames(1)
	return is_instance_valid(icicler) and icicler.state() == state


## Frames it stays in `state` from now (at most `frames`).
func _frames_in(icicler: NelvarIcicler, state: State, frames: int) -> int:
	var count := 0
	while count < frames and is_instance_valid(icicler) and icicler.state() == state:
		count += 1
		await _wait_frames(1)
	return count


func _check_art() -> void:
	_fresh_world()
	var icicler := _add_icicler(Vector2.ZERO)
	var seen := {}
	var empty := 0
	for pose in NelvarIcicler.Pose.values():
		var image := NelvarIciclerArt.paint(icicler, pose, 0)
		if image.is_invisible():
			empty += 1
		seen[image.get_data()] = true
	var cracked := NelvarIciclerArt.paint(icicler, NelvarIcicler.Pose.RUN_0, 3).get_data()
	_check(empty == 0 and seen.size() == NelvarIcicler.Pose.size() and not seen.has(cracked),
		"Poses: %d empty, %d unique of %d, cracks show %s" % [empty, seen.size(), NelvarIcicler.Pose.size(),
		not seen.has(cracked)])


func _check_hidden() -> void:
	_fresh_world()
	_add_player(Vector2(900, 0))
	var icicler := _add_icicler(Vector2.ZERO)
	await _wait_frames(3)
	_check(icicler.state() == State.CEILING and icicler.is_hidden() and icicler.is_airborne()
		and icicler.collision_layer == 0, "On the ceiling it is not hidden (state %d, layer %d)" % [
		icicler.state(), icicler.collision_layer])


# Slower than a step, and it waits at the edge of its ceiling (x 300).
func _check_crawl() -> void:
	_fresh_world()
	_add_player(Vector2(700, 0))
	var icicler := _add_icicler(Vector2.ZERO, StubGround.new())
	await _wait_frames(120)
	var moved := icicler.global_position.x
	_check(moved > 100.0 and moved <= icicler.crawl_speed * 2.0 + 1.0, "In 2 s it crawled %.0f" % moved)
	await _wait_frames(120)
	var x := icicler.global_position.x
	_check(x < 300.0 and x > 280.0 and icicler.state() == State.CEILING,
		"Past its ceiling: x %.0f, state %d" % [x, icicler.state()])


# From the start of the aim to the impact 1.2 s at least; the ring fixed 0.4 s before it.
func _check_signal() -> void:
	_fresh_world()
	var player := _add_player(Vector2.ZERO)
	var icicler := _add_icicler(Vector2(20, 0))
	_check(await _until(icicler, State.AIM, 120), "It never aimed (state %d)" % icicler.state())
	var aim := 0
	var locked := 0
	while icicler.state() == State.AIM and aim < 200:
		aim += 1
		if icicler.is_locked():
			locked += 1
		await _wait_frames(1)
	var hurt_early := player.health < player.get_max_health()
	var falling := await _frames_in(icicler, State.FALL, 30)
	_check(aim + falling >= roundi(icicler.aim_time * 60.0) - 1 and not hurt_early,
		"From the aim to the impact %d frames (hurt before it: %s)" % [aim + falling, hurt_early])
	_check(absi(locked + falling - roundi((icicler.aim_lock + icicler.fall_time) * 60.0)) <= 1,
		"The ring fixed %d frames before the impact" % (locked + falling))


func _check_impact() -> void:
	_fresh_world()
	var player := _add_player(Vector2.ZERO)
	var icicler := _add_icicler(Vector2(30, 10))
	_check(await _until(icicler, State.STUCK, 200), "It never fell (state %d)" % icicler.state())
	var lost := player.get_max_health() - player.health
	_check(is_equal_approx(lost, icicler.impact_damage), "The standing player lost %.1f" % lost)


func _check_flying() -> void:
	_fresh_world()
	var player := _add_player(Vector2.ZERO)
	var icicler := _add_icicler(Vector2.ZERO)
	await _until(icicler, State.AIM, 120)
	while icicler.state() == State.AIM and not icicler.is_locked():
		await _wait_frames(1)
	player._try_speed_boost()
	await _until(icicler, State.STUCK, 60)
	_check(player.is_airborne() and player.health == player.get_max_health(),
		"Flying, the player was hit (%.1f, airborne %s)" % [player.health, player.is_airborne()])


# Walking off as the ring fixes: not hit.
func _check_walk_away() -> void:
	_fresh_world()
	var player := _add_player(Vector2.ZERO)
	var icicler := _add_icicler(Vector2.ZERO)
	await _until(icicler, State.AIM, 120)
	while icicler.state() == State.AIM and not icicler.is_locked():
		await _wait_frames(1)
	_press(Vector2.RIGHT)
	await _until(icicler, State.STUCK, 60)
	_release()
	_check(player.health == player.get_max_health(), "Walking off it was hit (%.1f)" % player.health)


func _check_prey() -> void:
	_fresh_world()
	_add_player(Vector2.ZERO)
	var hopper := HOPPER_SCENE.instantiate() as NelvarHopper
	hopper.position = Vector2(16, 0)
	_world.add_child(hopper)
	hopper.apply_hold(10.0)
	var health := hopper.health
	var icicler := _add_icicler(Vector2.ZERO)
	await _until(icicler, State.STUCK, 200)
	var lost := health - hopper.health if is_instance_valid(hopper) else -1.0
	_check(is_equal_approx(lost, icicler.prey_damage), "The hopper in the ring lost %.1f" % lost)


# Over floor that takes no fall (a drop, melting ice) it does not aim.
func _check_firm() -> void:
	_fresh_world()
	_add_player(Vector2.ZERO)
	var ground := StubGround.new()
	ground.soft = Rect2(-200, -200, 400, 400)
	var icicler := _add_icicler(Vector2(30, 0), ground)
	await _wait_frames(120)
	_check(icicler.state() == State.CEILING, "It aimed over soft floor (state %d)" % icicler.state())


func _check_stuck() -> void:
	_fresh_world()
	_add_player(Vector2(-50, 0))
	var icicler := _add_icicler(Vector2(-50, 0))
	await _until(icicler, State.STUCK, 200)
	await _wait_frames(2)
	_check(icicler.collision_layer & NelvarIcicler.LAYER_WORLD != 0
		and icicler.collision_layer & NelvarIcicler.LAYER_ENEMIES != 0 and not icicler.is_airborne(),
		"Stuck it is no obstacle (layer %d)" % icicler.collision_layer)
	var at := icicler.global_position
	icicler.apply_knockback(Vector2(600, 0))
	await _wait_frames(10)
	_check(icicler.global_position.distance_to(at) < 0.5,
		"A push moved it out of the floor by %.1f" % icicler.global_position.distance_to(at))
	var health := icicler.health
	icicler.take_damage(10.0)
	_check(is_equal_approx(health - icicler.health, 10.0 * icicler.stuck_damage_scale),
		"Stuck it lost %.1f of 10" % (health - icicler.health))
	var stuck := 12 + await _frames_in(icicler, State.STUCK, 300)
	var rose := icicler.state() == State.RISE
	var rising := await _frames_in(icicler, State.RISE, 60)
	_check(absi(stuck - roundi(icicler.stuck_time * 60.0)) <= 2 and rose
		and absi(rising - roundi(icicler.rise_time * 60.0)) <= 1 and icicler.state() == State.CHASE,
		"Stuck %d frames, rose %s for %d, then state %d" % [stuck, rose, rising, icicler.state()])


# The windup 0.6 s, the strip fixed 0.25 s before the thrust; the player on the line is hit.
func _check_thrust() -> void:
	_fresh_world()
	var player := _add_player(Vector2(120, 0))
	var icicler := _on_foot(Vector2.ZERO)
	_check(await _until(icicler, State.WINDUP, 30), "No windup (state %d)" % icicler.state())
	var windup := 0
	var locked := 0
	var shown := true
	while icicler.state() == State.WINDUP and windup < 100:
		windup += 1
		if icicler.is_locked():
			locked += 1
		await _wait_frames(1)
		shown = shown and (icicler.state() != State.WINDUP or icicler.thrust_mark.is_shown())
	await _until(icicler, State.RECOVER, 30)
	var lost := player.get_max_health() - player.health
	_check(windup >= roundi(icicler.windup_time * 60.0) - 1 and shown,
		"The windup lasted %d frames (strip shown %s)" % [windup, shown])
	_check(absi(locked - roundi(icicler.thrust_lock * 60.0)) <= 1, "The strip fixed %d frames before" % locked)
	_check(is_equal_approx(lost, icicler.thrust_damage), "The player on the line lost %.1f" % lost)


# Stepping aside as the strip fixes: not hit.
func _check_dodge() -> void:
	_fresh_world()
	var player := _add_player(Vector2(120, 0))
	var icicler := _on_foot(Vector2.ZERO)
	await _until(icicler, State.WINDUP, 30)
	while icicler.state() == State.WINDUP and not icicler.is_locked():
		await _wait_frames(1)
	_press(Vector2.DOWN)
	await _until(icicler, State.RECOVER, 40)
	_release()
	_check(player.health == player.get_max_health(), "Stepping aside it was hit (%.1f)" % player.health)


# A player standing right by it: it steps back to its distance and thrusts.
func _check_close() -> void:
	_fresh_world()
	_add_player(Vector2(15, 0))
	var icicler := _on_foot(Vector2.ZERO)
	icicler._cooldown_left = 0.5
	_check(await _until(icicler, State.WINDUP, 180), "Right by the player it never thrust (state %d, %.0f away)" % [
		icicler.state(), icicler.global_position.x - 15.0])


# A wave in the windup: no thrust.
func _check_wave() -> void:
	_fresh_world()
	var player := _add_player(Vector2(120, 0))
	var icicler := _on_foot(Vector2.ZERO)
	await _until(icicler, State.WINDUP, 30)
	await _wait_frames(10)
	icicler.apply_knockback(Vector2(-400, 0))
	var staggered := icicler.state() == State.STAGGER
	await _wait_frames(60)
	_check(staggered and player.health == player.get_max_health(),
		"After the wave: staggered %s, player %.1f" % [staggered, player.health])


# Its point runs into a wall: caught there 1.2 s.
func _check_wall() -> void:
	_fresh_world()
	_add_player(Vector2(60, 0))
	var wall := StaticBody2D.new()
	wall.collision_layer = 1
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(20, 400)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector2(125, 0)
	_world.add_child(wall)
	var icicler := _on_foot(Vector2.ZERO)
	var caught := await _until(icicler, State.WALL_STUCK, 90)
	var held := await _frames_in(icicler, State.WALL_STUCK, 120)
	_check(caught and held >= roundi(icicler.wall_stuck * 60.0) - 1,
		"Into the wall: caught %s, held %d frames" % [caught, held])


# Only under the dark ceiling (x < 300) of the map.
func _check_spawner() -> void:
	_fresh_world()
	var spawner := NelvarEnemySpawner.new()
	spawner.auto_start = false
	spawner.initial_count = 12
	spawner.max_alive = 12
	var kind := NelvarEnemyKind.new()
	kind.scene = ICICLER_SCENE
	kind.ceiling = true
	spawner.enemy_kinds = [kind]
	_world.add_child(spawner)
	spawner.start(StubGround.new())
	var count := 0
	var outside := 0
	for node in spawner.get_children():
		if node is NelvarIcicler:
			count += 1
			if (node as Node2D).global_position.x >= 300.0:
				outside += 1
	_check(count > 0 and outside == 0, "The spawner put %d, %d of them off the ceiling" % [count, outside])


## On a late map the fall shakes 2–3 small icicles loose: each with its shadow on the
## floor from the impact, in a line going away from it, none down yet.
func _check_cascade() -> void:
	_fresh_world()
	_add_player(Vector2.ZERO)
	var icicler := _add_icicler(Vector2(30, 10))
	icicler.location_number = 3
	var fell := await _until(icicler, State.STUCK, 200)
	var at := icicler.global_position
	var made := get_nodes_in_group(&"icicler_cascade")
	var ordered := true
	var waiting := true
	var last := 0.0
	for icicle: Node2D in made:
		var distance := icicle.global_position.distance_to(at)
		ordered = ordered and distance > last
		last = distance
		waiting = waiting and not icicle.call("has_fallen")
	_check(fell and made.size() >= 2 and made.size() <= 3 and ordered and waiting,
		"Cascade: fell %s, %d icicles, in a line %s, waiting %s" % [fell, made.size(), ordered, waiting])
