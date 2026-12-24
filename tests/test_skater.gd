extends "res://tests/support/enemy_test.gd"
## The Skater (Конькобежец): it comes to the player and cuts a ring round them in ~1.85 s; the
## spikes come 0.6 s after it closes and hurt a player inside once, not one who walked out;
## a wave, its death or a hold breaks the ring up; where no ring fits it dashes along a strip
## shown 0.6 s ahead and fixed 0.25 s before, hurting a player on it and sparing one who
## steps aside; a wall stuns it, dashing or thrown into it; on a late map two cut one ring,
## which closes sooner; with a drop in the way of the ring it cuts none.
## The ring done, it glides off along it with no sudden stop.
## Run: godot --headless --path . --script tests/test_skater.gd

const SKATER_SCENE := preload("res://enemies/skater/skater.tscn")
const State := NelvarSkater.State
const Phase := NelvarSkaterRing.Phase


## Open ice with a chasm past x = 60.
class StubGround extends NelvarGround:
	func fall_at(point: Vector2) -> int:
		return 1 if point.x > 60.0 else NO_DROP

	func is_safe_landing(_point: Vector2) -> bool:
		return true

	func can_spawn_at(_point: Vector2, _radius: float) -> bool:
		return true


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_art()
	await _check_comes()
	await _check_ring()
	await _check_walk_out()
	await _check_broken()
	await _check_dash()
	await _check_dash_wall()
	await _check_thrown()
	await _check_pair()
	await _check_drop()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d skater checks; art, comes, ring, walk out, broken, dash, wall, thrown, pair, drop." % _checks)


## One ready to attack at once.
func _add_skater(at: Vector2) -> NelvarSkater:
	var skater := SKATER_SCENE.instantiate() as NelvarSkater
	skater.position = at
	skater.first_delay = Vector2.ZERO
	_world.add_child(skater)
	return skater


func _until(skater: NelvarSkater, state: State, frames: int) -> bool:
	for i in frames:
		if skater.state() == state:
			return true
		await _wait_frames(1)
	return skater.state() == state


## Frames until the ring is in `phase` (at most `frames`).
func _ring_until(ring: NelvarSkaterRing, phase: Phase, frames: int) -> int:
	for i in frames:
		if not is_instance_valid(ring) or ring.phase() == phase:
			return i
		await _wait_frames(1)
	return frames


func _add_wall(at: Vector2, size: Vector2) -> void:
	var wall := StaticBody2D.new()
	wall.collision_layer = 1
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = size
	shape.shape = box
	wall.add_child(shape)
	wall.position = at
	_world.add_child(wall)


## A passage along x, too narrow for a ring.
func _passage() -> void:
	_add_wall(Vector2(0, -80), Vector2(1600, 20))
	_add_wall(Vector2(0, 80), Vector2(1600, 20))


func _check_art() -> void:
	_fresh_world()
	var skater := _add_skater(Vector2.ZERO)
	var seen := {}
	var painted := 0
	for pose: NelvarSkater.Pose in NelvarSkater.Pose.values():
		for frame in NelvarSkaterArt.frames(pose):
			for heading: int in [0, 4, 8]:
				painted += 1
				seen[NelvarSkaterArt.paint(skater, pose, frame, heading).get_data()] = true
	_check(seen.size() == painted, "%d unique looks of %d" % [seen.size(), painted])


func _check_comes() -> void:
	_fresh_world()
	_add_player(Vector2.ZERO)
	var skater := _add_skater(Vector2(700, 0))
	var came := await _until(skater, State.CARVE, 240)
	_check(came, "From 700 away it cut no ring in 4 s (state %d, %.0f away)" % [skater.state(), skater.global_position.length()])


func _check_ring() -> void:
	_fresh_world()
	var player := _add_player(Vector2.ZERO)
	var skater := _add_skater(Vector2(120, 0))
	var began := await _until(skater, State.CARVE, 30)
	var ring := skater.ring()
	_check(began and ring != null, "No ring round a standing player (state %d)" % skater.state())
	if ring == null:
		return
	var cut := await _ring_until(ring, Phase.CRACK, 200)
	var wanted := TAU * skater.ring_radius / skater.carve_speed * 60.0
	var early := player.health < player.get_max_health()
	var glides := skater.velocity.length()
	_check(glides > skater.carve_speed * 0.8, "The ring closed, it stopped dead: %.0f a second" % glides)
	var warned := await _ring_until(ring, Phase.SPIKES, 60)
	await _wait_frames(20)
	var lost := player.get_max_health() - player.health
	_check(absf(cut - wanted) <= 4.0 and absi(warned - roundi(skater.crack_time * 60.0)) <= 2 and not early,
		"The ring closed in %d frames (%.0f), the spikes came %d later, hurt before them: %s" % [cut, wanted, warned, early])
	_check(is_equal_approx(lost, skater.spikes_damage), "Inside, the player lost %.1f" % lost)


# Out of it by a walk once it has closed: 300 a second.
func _check_walk_out() -> void:
	_fresh_world()
	var player := _add_player(Vector2.ZERO)
	var skater := _add_skater(Vector2(120, 0))
	await _until(skater, State.CARVE, 30)
	var ring := skater.ring()
	await _ring_until(ring, Phase.CRACK, 200)
	for i in 32:
		player.global_position += Vector2(-5.0, 0.0)
		await _wait_frames(1)
	await _wait_frames(15)
	_check(player.health == player.get_max_health(), "Walked out, the player lost %.1f" % (player.get_max_health() - player.health))


func _check_broken() -> void:
	var left: Array[String] = []
	for by: String in ["wave", "hold", "death"]:
		_fresh_world()
		var player := _add_player(Vector2.ZERO)
		var skater := _add_skater(Vector2(120, 0))
		await _until(skater, State.CARVE, 30)
		var ring := skater.ring()
		await _wait_frames(40)
		match by:
			"wave":
				skater.apply_knockback(Vector2(500, 0))
			"hold":
				skater.apply_hold(1.0)
			"death":
				skater.take_damage(1000.0)
		await _wait_frames(2)
		if ring == null or is_instance_valid(ring) and ring.phase() != Phase.FADE or player.health < player.get_max_health():
			left.append(by)
	_check(left.is_empty(), "The ring went on after: %s" % ", ".join(left))


func _check_dash() -> void:
	for aside: bool in [false, true]:
		_fresh_world()
		_passage()
		var player := _add_player(Vector2.ZERO)
		var skater := _add_skater(Vector2(-200, 0))
		var began := await _until(skater, State.WINDUP, 150)
		var windup := 0
		var locked := 0
		while skater.state() == State.WINDUP and windup < 90:
			if skater.is_locked():
				locked += 1
				if aside and locked <= 9:
					player.global_position.y += 5.0
			windup += 1
			await _wait_frames(1)
		await _until(skater, State.RECOVER, 60)
		var lost := player.get_max_health() - player.health
		if aside:
			_check(began and lost == 0.0, "Stepped aside, the player lost %.1f" % lost)
		else:
			_check(began and absi(windup - roundi(skater.windup_time * 60.0)) <= 2
				and absi(locked - roundi(skater.dash_lock * 60.0)) <= 2 and is_equal_approx(lost, skater.dash_damage),
				"The dash: began %s, %d frames ahead, fixed %d before, the player lost %.1f" % [began, windup, locked, lost])


func _check_dash_wall() -> void:
	_fresh_world()
	_passage()
	_add_wall(Vector2(60, 0), Vector2(20, 200))
	_add_player(Vector2.ZERO)
	var skater := _add_skater(Vector2(-150, 0))
	var stunned := await _until(skater, State.STUNNED, 240)
	var frames := 0
	while skater.state() == State.STUNNED and frames < 120:
		frames += 1
		await _wait_frames(1)
	_check(stunned and absi(frames - roundi(skater.wall_stun * 60.0)) <= 2, "Dashed into a wall: stunned %s, %d frames" % [stunned, frames])


func _check_thrown() -> void:
	_fresh_world()
	_add_wall(Vector2(100, 0), Vector2(20, 400))
	var skater := _add_skater(Vector2(20, 0))
	await _wait_frames(2)
	skater.apply_knockback(Vector2(600, 0))
	_check(await _until(skater, State.STUNNED, 30), "Thrown into a wall it was not stunned (state %d)" % skater.state())


func _check_pair() -> void:
	_fresh_world()
	_add_player(Vector2.ZERO)
	var first := _add_skater(Vector2(120, 0))
	var second := _add_skater(Vector2(-190, 0))
	for skater: NelvarSkater in [first, second]:
		skater.location_number = 3
	for i in 60:
		if first.ring() != null or second.ring() != null:
			break
		await _wait_frames(1)
	var ring := first.ring() if first.ring() != null else second.ring()
	var cut := await _ring_until(ring, Phase.CRACK, 200)
	var alone := TAU * first.ring_radius / first.carve_speed * 60.0
	_check(ring != null and cut < alone * 0.8 and get_nodes_in_group(NelvarSkaterRing.GROUP).size() == 1,
		"Two closed the ring in %d frames, one alone takes %.0f" % [cut, alone])


func _check_drop() -> void:
	_fresh_world()
	_add_player(Vector2.ZERO)
	var skater := _add_skater(Vector2(-120, 0))
	skater.ground = StubGround.new()
	# Gliding only: a dash may well carry it over.
	skater.dash_range = Vector2.ZERO
	var cut := await _until(skater, State.CARVE, 120)
	_check(not cut and skater.global_position.x < 60.0, "By a chasm: cut a ring %s, at %s" % [cut, skater.global_position])
