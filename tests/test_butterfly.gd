extends "res://tests/support/enemy_test.gd"
## The Butterfly and the player's shove: a shove carries the player and a second one within
## a second does nothing; the windup shows a fan that locks before the flap; the flap hurts
## and shoves whoever is in the fan on the ground, not one behind it, in the air or one who
## stepped aside; near a brink it comes from the land side and shoves toward the brink; it
## dodges shots from afar, not close up or while stalled; a wave in the windup sends it
## tumbling and compression breaks the windup off; it sits on bushes; it flies over the
## sky past the brinks but keeps to the land when it can; it dies.
## Run: godot --headless --path . --script tests/test_butterfly.gd

const BUTTERFLY_SCENE := preload("res://enemies/butterfly/butterfly.tscn")
const SHOT_SCENE := preload("res://attacks/wind_projectile/wind_projectile.tscn")
const State := NelvarButterfly.State


## Land east of x = 0, sky west of it; bushes where asked.
class EdgeGround extends NelvarGround:
	var bushes := PackedVector2Array()

	func fall_at(point: Vector2) -> int:
		return NO_DROP if point.x >= 0.0 else 1

	func is_safe_landing(point: Vector2) -> bool:
		return point.x >= 0.0

	func can_spawn_at(point: Vector2, _radius: float) -> bool:
		return point.x >= 0.0

	func nearest_drop(point: Vector2, reach: float) -> Vector2:
		return Vector2(0.0, point.y) if point.x >= 0.0 and point.x <= reach else Vector2.INF

	func resting_spots(_point: Vector2, _radius: float) -> PackedVector2Array:
		return bushes


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_art()
	await _check_shove()
	await _check_signal()
	await _check_flap()
	await _check_out_of_fan()
	await _check_flying()
	await _check_step_aside()
	await _check_land_side()
	await _check_sky()
	await _check_dodge()
	await _check_wave()
	await _check_hold()
	await _check_perch()
	await _check_death()
	await _check_far_gust()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d butterfly checks; art, shove, signal, flap, fan, flight, step, land side, sky, dodge, wave, hold, bush, death, far gust." % _checks)


func _add_butterfly(at: Vector2, ground: NelvarGround = null) -> NelvarButterfly:
	var butterfly := BUTTERFLY_SCENE.instantiate() as NelvarButterfly
	butterfly.position = at
	butterfly.ground = ground
	butterfly.first_delay = Vector2(0.05, 0.05)
	_world.add_child(butterfly)
	return butterfly


func _windup_frames(butterfly: NelvarButterfly) -> int:
	return ceili(butterfly.windup_duration * 60.0) + 2


## A player at (130, 0) and a Butterfly at the origin, winding up toward them.
func _wound_up() -> Array:
	_fresh_world()
	var player := _add_player(Vector2(130, 0))
	var butterfly := _add_butterfly(Vector2.ZERO)
	butterfly.fly_speed = 0.0
	await _wait_frames(2)
	butterfly._start_windup()
	return [player, butterfly]


func _check_art() -> void:
	_fresh_world()
	var butterfly := _add_butterfly(Vector2.ZERO)
	var seen := {}
	var empty := 0
	for pose in NelvarButterfly.Pose.values():
		var image := NelvarButterflyArt.paint(butterfly, pose)
		if image.is_invisible():
			empty += 1
		seen[image.get_data()] = true
	_check(empty == 0 and seen.size() == NelvarButterfly.Pose.size(),
		"Poses: %d empty, %d unique of %d" % [empty, seen.size(), NelvarButterfly.Pose.size()])


func _check_shove() -> void:
	_fresh_world()
	var player := _add_player(Vector2.ZERO)
	await _wait_frames(2)
	_check(player.shove(Vector2.RIGHT * 650.0, 0.35), "A shove did not take")
	await _wait_frames(30)
	var moved := player.global_position.x
	_check(moved > 90.0 and moved < 140.0, "A shove carried the player %.0f" % moved)
	_check(not player.shove(Vector2.RIGHT * 650.0, 0.35), "A second shove within the guard took")
	await _wait_frames(40)
	_check(player.shove(Vector2.LEFT * 300.0, 0.2), "A shove after the guard did not take")
	await _wait_frames(20)
	player._try_speed_boost()
	await _wait_frames(70)
	_check(not player.shove(Vector2.RIGHT * 650.0, 0.35), "A flying player was shoved")


# The fan from the start of the windup, locked before the flap, the flap not before 0.7 s.
func _check_signal() -> void:
	var made: Array = await _wound_up()
	var player: NelvarPlayer = made[0]
	var butterfly: NelvarButterfly = made[1]
	await _wait_frames(1)
	_check(butterfly._gust.mode == NelvarButterflyGust.Mode.AIM, "No fan at the start of the windup")
	var lock_frame := ceili((butterfly.windup_duration - butterfly.aim_lock_time) * 60.0) + 1
	await _wait_frames(lock_frame - 1)
	var aim := butterfly.aim_direction()
	player.global_position = Vector2(0, 130)
	await _wait_frames(int(butterfly.aim_lock_time * 60.0) - 4)
	_check(butterfly.state() == State.WINDUP, "Flapped before %.2f s" % butterfly.windup_duration)
	_check(butterfly.aim_direction().is_equal_approx(aim), "The fan kept turning after the lock")


func _check_flap() -> void:
	var made: Array = await _wound_up()
	var player: NelvarPlayer = made[0]
	var butterfly: NelvarButterfly = made[1]
	var health := player.health
	await _wait_frames(_windup_frames(butterfly) + 24)
	_check(is_equal_approx(player.health, health - butterfly.flap_damage),
		"The flap took %.1f health" % (health - player.health))
	_check(player.global_position.x > 210.0, "The flap shoved the player only to x = %.0f" % player.global_position.x)
	_check(butterfly.state() == State.STALL, "No stall after the flap")


func _check_out_of_fan() -> void:
	var made: Array = await _wound_up()
	var player: NelvarPlayer = made[0]
	var butterfly: NelvarButterfly = made[1]
	await _place(player, Vector2(-120, 0))
	var health := player.health
	await _wait_frames(_windup_frames(butterfly) + 20)
	_check(player.health == health and player.global_position.distance_to(Vector2(-120, 0)) < 2.0,
		"A player behind the fan was hit or moved")


func _check_flying() -> void:
	var made: Array = await _wound_up()
	var player: NelvarPlayer = made[0]
	var butterfly: NelvarButterfly = made[1]
	player._try_speed_boost()
	var health := player.health
	await _wait_frames(_windup_frames(butterfly) + 20)
	_check(player.health == health and player.global_position.distance_to(Vector2(130, 0)) < 2.0,
		"A flying player was hit or shoved")


# A step aside from the start of the windup takes the player out of the fan.
func _check_step_aside() -> void:
	var made: Array = await _wound_up()
	var player: NelvarPlayer = made[0]
	var butterfly: NelvarButterfly = made[1]
	var health := player.health
	_press(Vector2.DOWN)
	await _wait_frames(_windup_frames(butterfly))
	_release()
	await _wait_frames(10)
	_check(player.health == health and not player.is_shoved(), "A step aside did not get out of the fan")


# A brink at x = 0, the player 60 east of it: the Butterfly comes in from the east and the
# flap shoves the player west, toward the brink.
func _check_land_side() -> void:
	_fresh_world()
	var player := _add_player(Vector2(60, 0))
	var butterfly := _add_butterfly(Vector2(260, 260), EdgeGround.new())
	var frames := 0
	while butterfly.state() != State.WINDUP and frames < 300:
		await _wait_frames(1)
		frames += 1
	_check(butterfly.state() == State.WINDUP and butterfly.global_position.x > player.global_position.x
		and butterfly.aim_direction().x < -0.5,
		"Did not wind up from the land side (state %d, at %s, aim %s)" % [
			butterfly.state(), butterfly.global_position.round(), butterfly.aim_direction()])
	await _wait_frames(_windup_frames(butterfly) + 24)
	_check(player.global_position.x < 0.0, "The flap did not shove the player over the brink: x = %.0f"
		% player.global_position.x)


# The brinks do not stop it and the sky does not take it; by a brink it turns along the
# land rather than over the sky, but with no land within NelvarLowFlight.LAND_DETOUR it goes straight on.
func _check_sky() -> void:
	_fresh_world()
	var ground := EdgeGround.new()
	var butterfly := _add_butterfly(Vector2(30, 0), ground)
	await _wait_frames(2)
	_check(butterfly.is_airborne() and butterfly.collision_mask & NelvarGround.EDGE_LAYER == 0,
		"The sky or the brinks stop the Butterfly")
	var along := butterfly._steer(Vector2.LEFT)
	butterfly.global_position = Vector2(5, 0)
	var across := butterfly._steer(Vector2.LEFT)
	_check(along.x > -0.9 and along.x < 0.0 and across.is_equal_approx(Vector2.LEFT),
		"Keeping to the land: along the brink %s, past it %s" % [along, across])


# A shot from afar misses (it dodges), close up it hits; stalled, it is hit from afar too.
func _check_dodge() -> void:
	var cases := [["far", 400.0, false], ["near", 150.0, true], ["stalled", 400.0, true]]
	for case: Array in cases:
		_fresh_world()
		var player := _add_player(Vector2.ZERO)
		var butterfly := _add_butterfly(Vector2(case[1], 0))
		butterfly.fly_speed = 0.0
		butterfly._flap_cooldown_left = 100.0
		await _wait_frames(4)
		if case[0] == "stalled":
			butterfly._enter(State.STALL, 5.0)
		var shot := SHOT_SCENE.instantiate() as NelvarWindProjectile
		_world.add_child(shot)
		var from := player.get_aim_origin()
		var at := butterfly.global_position + butterfly.collision_shape.position
		shot.launch(from, at - from)
		await _wait_frames(45)
		var hit := butterfly.health < butterfly.max_health
		_check(hit == case[2], "A shot %s: %s" % [case[0], "hit" if hit else "missed"])


func _check_wave() -> void:
	var made: Array = await _wound_up()
	var player: NelvarPlayer = made[0]
	var butterfly: NelvarButterfly = made[1]
	var health := player.health
	await _wait_frames(10)
	butterfly.take_damage(1.0)
	butterfly.apply_knockback(Vector2.LEFT * 550.0)
	_check(butterfly.state() == State.TUMBLE, "A wave in the windup did not send it tumbling")
	await _wait_frames(_windup_frames(butterfly))
	_check(player.health == health, "Flapped after a wave")


func _check_hold() -> void:
	var made: Array = await _wound_up()
	var player: NelvarPlayer = made[0]
	var butterfly: NelvarButterfly = made[1]
	var health := player.health
	await _wait_frames(10)
	butterfly.apply_hold(1.0)
	await _wait_frames(_windup_frames(butterfly))
	_check(player.health == health and butterfly._gust.mode == NelvarButterflyGust.Mode.NONE,
		"Compression did not break the windup off")


# Without the player about it flies to a bush and sits on it; the player near wakes it.
func _check_perch() -> void:
	_fresh_world()
	var ground := EdgeGround.new()
	ground.bushes = PackedVector2Array([Vector2(180, 40)])
	var butterfly := _add_butterfly(Vector2(60, 0), ground)
	await _wait_frames(150)
	_check(butterfly._perched and butterfly.global_position.distance_to(Vector2(180, 43)) < 8.0,
		"Did not sit on the bush (at %s)" % butterfly.global_position.round())
	_add_player(Vector2(400, 40))
	await _wait_frames(4)
	_check(butterfly.state() == State.APPROACH and not butterfly._perched, "The player did not wake it")


func _check_death() -> void:
	_fresh_world()
	var player := _add_player(Vector2(900, 0))
	var butterfly := _add_butterfly(Vector2.ZERO)
	await _wait_frames(2)
	var kills := player.level_kills
	butterfly.take_damage(butterfly.max_health)
	_check(not butterfly.is_in_group(&"enemies") and player.level_kills == kills + 1,
		"A dead Butterfly stays an enemy or is not counted")
	await _wait_frames(int(butterfly.death_duration * 60.0) + 10)
	_check(not is_instance_valid(butterfly), "A dead Butterfly was not freed")


## On a late map, with the player at far_gust_range, it winds up long and sends an arc of
## wind along the ground that carries the player away from it.
func _check_far_gust() -> void:
	_fresh_world()
	var player := _add_player(Vector2(220, 0))
	var butterfly := _add_butterfly(Vector2.ZERO)
	butterfly.location_number = 3
	butterfly.fly_speed = 0.0
	butterfly._far_cooldown_left = 0.0
	await _wait_frames(2)
	butterfly._wake()
	var start := player.global_position.x
	await _wait_frames(ceili((butterfly.far_gust_windup + 200.0 / butterfly.far_gust_speed) * 60.0) + 40)
	var moved := player.global_position.x - start
	_check(moved > 30.0 and moved < 120.0, "Far gust moved the player %.0f away (want ~60)" % moved)
