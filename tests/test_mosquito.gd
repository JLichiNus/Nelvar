extends "res://tests/support/enemy_test.gd"
## The Mosquito: every pose painted; the windup shows a strip that locks before the stab;
## the stab hurts a player on the strip on the ground, not one off it or in flight; a step
## aside in the windup gets out of it at any range; a stab that drew blood leaves it sated
## (slow, no stabs), any hit bursts it into a splash that hurts enemies (and bursts sated
## ones in turn) but not the player, and it digests; a missed thorn grows into a spike
## that hurts a player on foot, waits for a standing player to step off, and breaks under
## a shot; a thorn on the player hurts and grows nothing; a wave and compression break the
## windup off; a hopper's gust sends it tumbling; it dies.
## Run: godot --headless --path . --script tests/test_mosquito.gd

const MOSQUITO_SCENE := preload("res://enemies/mosquito/mosquito.tscn")
const SHOT_SCENE := preload("res://attacks/wind_projectile/wind_projectile.tscn")
const State := NelvarMosquito.State


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_art()
	await _check_signal()
	await _check_stab()
	await _check_out_of_strip()
	await _check_flying()
	await _check_step_aside()
	await _check_sated()
	await _check_splash()
	await _check_digest()
	await _check_thorn_hit()
	await _check_spike()
	await _check_spike_waits()
	await _check_wave()
	await _check_hold()
	await _check_gust()
	await _check_death()
	await _check_fan()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d mosquito checks; art, signal, stab, strip, flight, step, sated, splash, digest, thorn, spike, wave, hold, gust, death, fan." % _checks)


func _add_mosquito(at: Vector2) -> NelvarMosquito:
	var mosquito := MOSQUITO_SCENE.instantiate() as NelvarMosquito
	mosquito.position = at
	_world.add_child(mosquito)
	return mosquito


## Frames from the start of the windup to just after the stab.
func _stab_frames(mosquito: NelvarMosquito) -> int:
	return ceili((mosquito.windup_duration + mosquito.stab_time) * 60.0) + 3


## A player `distance` east of a still Mosquito at the origin, winding up toward them.
func _wound_up(distance := 100.0) -> Array:
	_fresh_world()
	var player := _add_player(Vector2(distance, 0))
	var mosquito := _add_mosquito(Vector2.ZERO)
	mosquito.fly_speed = 0.0
	await _wait_frames(2)
	mosquito._start_windup()
	return [player, mosquito]


## A still Mosquito at `at`, sated (it has just drunk).
func _add_sated(at: Vector2) -> NelvarMosquito:
	var mosquito := _add_mosquito(at)
	mosquito.fly_speed = 0.0
	mosquito._start_drink()
	return mosquito


func _check_art() -> void:
	_fresh_world()
	var mosquito := _add_mosquito(Vector2.ZERO)
	var seen := {}
	var empty := 0
	for pose in NelvarMosquito.Pose.values():
		var image := NelvarMosquitoArt.paint(mosquito, pose)
		if image.is_invisible():
			empty += 1
		seen[image.get_data()] = true
	_check(empty == 0 and seen.size() == NelvarMosquito.Pose.size(),
		"Poses: %d empty, %d unique of %d" % [empty, seen.size(), NelvarMosquito.Pose.size()])


# The strip from the start of the windup, locked aim_lock_time before the stab, the stab
# not before windup_duration.
func _check_signal() -> void:
	var made: Array = await _wound_up()
	var player: NelvarPlayer = made[0]
	var mosquito: NelvarMosquito = made[1]
	await _wait_frames(1)
	var mark := mosquito.stab_mark()
	_check(mark.mode == NelvarMosquitoStabMark.Mode.STAB and not mark.is_locked(), "No strip at the start of the windup")
	var lock_frame := ceili((mosquito.windup_duration - mosquito.aim_lock_time) * 60.0) + 1
	await _wait_frames(lock_frame - 1)
	var aim := mosquito.aim_direction()
	player.global_position = Vector2(0, 100)
	await _wait_frames(int(mosquito.aim_lock_time * 60.0) - 3)
	_check(mosquito.state() == State.WINDUP and mark.is_locked(),
		"Stabbed before %.2f s or the strip did not lock (state %d)" % [mosquito.windup_duration, mosquito.state()])
	_check(mosquito.aim_direction().is_equal_approx(aim), "The strip kept turning after the lock")


func _check_stab() -> void:
	var made: Array = await _wound_up()
	var player: NelvarPlayer = made[0]
	var mosquito: NelvarMosquito = made[1]
	var health := player.health
	await _wait_frames(_stab_frames(mosquito))
	_check(is_equal_approx(player.health, health - mosquito.stab_damage) and mosquito.is_sated(),
		"The stab took %.1f health, sated: %s" % [health - player.health, mosquito.is_sated()])


func _check_out_of_strip() -> void:
	var made: Array = await _wound_up()
	var player: NelvarPlayer = made[0]
	var mosquito: NelvarMosquito = made[1]
	await _place(player, Vector2(-100, 0))
	var health := player.health
	await _wait_frames(_stab_frames(mosquito) + 10)
	_check(player.health == health and not mosquito.is_sated(), "A player behind the strip was stabbed")


func _check_flying() -> void:
	var made: Array = await _wound_up()
	var player: NelvarPlayer = made[0]
	var mosquito: NelvarMosquito = made[1]
	player._try_speed_boost()
	var health := player.health
	await _wait_frames(_stab_frames(mosquito) + 10)
	_check(player.health == health, "A flying player was stabbed")


# A step aside 0.2 s into the windup takes the player out of the strip, at either end of
# the range and in the middle.
func _check_step_aside() -> void:
	var hit: Array[float] = []
	for distance in [60.0, 95.0, 130.0]:
		var made: Array = await _wound_up(distance)
		var player: NelvarPlayer = made[0]
		var mosquito: NelvarMosquito = made[1]
		var health := player.health
		await _wait_frames(12)
		_press(Vector2.DOWN)
		await _wait_frames(_stab_frames(mosquito) - 12)
		_release()
		await _wait_frames(4)
		if player.health < health:
			hit.append(distance)
	_check(hit.is_empty(), "A step aside did not get out of the strip from %s" % [hit])


# Sated: slow, and it does not stab a player standing near.
func _check_sated() -> void:
	_fresh_world()
	var player := _add_player(Vector2(500, 0))
	var mosquito := _add_mosquito(Vector2.ZERO)
	await _wait_frames(2)
	mosquito._start_drink()
	await _wait_frames(40)
	var top := 0.0
	for i in 30:
		await _wait_frames(1)
		top = maxf(top, mosquito._move_velocity.length())
	_check(mosquito.state() == State.BLOATED and top <= mosquito.fly_speed * mosquito.sated_speed_scale + 1.0,
		"Sated: state %d, speed up to %.0f" % [mosquito.state(), top])
	await _place(player, mosquito.global_position + Vector2(90, 0))
	var health := player.health
	await _wait_frames(150)
	_check(player.health == health and mosquito.state() == State.BLOATED, "A sated Mosquito stabbed")


# Any hit bursts a sated one: the splash hurts an enemy near, bursts another sated one in
# turn, spares the player; both count as kills.
func _check_splash() -> void:
	_fresh_world()
	var player := _add_player(Vector2(20, 40))
	var sated := _add_sated(Vector2.ZERO)
	var other := _add_sated(Vector2(-50, 0))
	var plain := _add_mosquito(Vector2(45, 0))
	plain.fly_speed = 0.0
	await _wait_frames(30)
	var health := player.health
	var kills := player.level_kills
	sated.take_damage(1.0)
	await _wait_frames(20)
	_check(not is_instance_valid(sated) or sated.is_dead(), "A hit did not burst a sated Mosquito")
	_check(not is_instance_valid(other) or other.is_dead(), "The splash did not burst the other sated one")
	_check(is_instance_valid(plain) and is_equal_approx(plain.health, plain.max_health - plain.splash_damage),
		"The splash took %.0f from the enemy near" % (plain.max_health - plain.health if is_instance_valid(plain) else -1.0))
	_check(player.health == health and player.level_kills == kills + 2,
		"The splash hurt the player (%.0f) or kills %d" % [health - player.health, player.level_kills - kills])


func _check_digest() -> void:
	_fresh_world()
	_add_player(Vector2(600, 0))
	var mosquito := _add_mosquito(Vector2.ZERO)
	mosquito.sated_time = 0.5
	await _wait_frames(2)
	mosquito._start_drink()
	await _wait_frames(ceili((mosquito.drink_time + mosquito.sated_time) * 60.0) + 5)
	_check(not mosquito.is_sated(), "Did not digest (state %d)" % mosquito.state())


## A Mosquito at the origin aiming a thorn at a player 300 east.
func _aiming() -> Array:
	_fresh_world()
	var player := _add_player(Vector2(300, 0))
	var mosquito := _add_mosquito(Vector2.ZERO)
	mosquito.fly_speed = 0.0
	await _wait_frames(2)
	mosquito._start_shoot_aim()
	return [player, mosquito]


func _thorns() -> Array[NelvarMosquitoThorn]:
	var found: Array[NelvarMosquitoThorn] = []
	for child in _world.get_children():
		if child is NelvarMosquitoThorn and not child.is_queued_for_deletion():
			found.append(child)
	return found


func _check_thorn_hit() -> void:
	var made: Array = await _aiming()
	var player: NelvarPlayer = made[0]
	var mosquito: NelvarMosquito = made[1]
	var health := player.health
	await _wait_frames(ceili(mosquito.shoot_aim_time * 60.0) + 60)
	_check(is_equal_approx(player.health, health - mosquito.thorn_damage) and _thorns().is_empty(),
		"A thorn took %.0f and %d thorns are left" % [health - player.health, _thorns().size()])


# A missed thorn grows into a spike; the spike hurts a player on foot; a shot breaks it.
func _check_spike() -> void:
	var made: Array = await _aiming()
	var player: NelvarPlayer = made[0]
	var mosquito: NelvarMosquito = made[1]
	await _wait_frames(ceili(mosquito.shoot_aim_time * 60.0) + 2)
	await _place(player, Vector2(300, 200))
	await _wait_frames(90)
	var thorns := _thorns()
	var spike: NelvarMosquitoThorn = thorns[0] if thorns.size() == 1 else null
	_check(spike != null and spike.is_spike() and spike.is_in_group(&"mosquito_spikes"),
		"A missed thorn did not grow into a spike")
	if spike == null:
		return
	var health := player.health
	await _place(player, spike.global_position + Vector2(0, 24))
	await _wait_frames(2)
	_check(is_equal_approx(player.health, health - mosquito.spike_damage),
		"The spike took %.0f from a player on foot" % (health - player.health))
	await _place(player, spike.global_position + Vector2(-160, 0))
	await _wait_frames(70)
	var shot := SHOT_SCENE.instantiate() as NelvarWindProjectile
	_world.add_child(shot)
	shot.launch(player.global_position, Vector2.RIGHT)
	await _wait_frames(40)
	_check(not is_instance_valid(spike), "A shot did not break the spike")


# A thorn stuck in under a standing player waits for them to step off.
func _check_spike_waits() -> void:
	_fresh_world()
	var player := _add_player(Vector2(200, 0))
	var mosquito := _add_mosquito(Vector2(-300, 0))
	mosquito.fly_speed = 0.0
	await _wait_frames(2)
	var thorn := NelvarMosquitoThorn.new()
	thorn.setup(mosquito)
	_world.add_child(thorn)
	thorn.launch(Vector2(200, 0), Vector2.RIGHT, 100.0)
	thorn._land()
	await _wait_frames(45)
	var waited := thorn.phase == NelvarMosquitoThorn.Phase.PLANTED
	await _place(player, Vector2(200, 80))
	await _wait_frames(4)
	_check(waited and is_instance_valid(thorn) and thorn.is_spike(),
		"Under a standing player: waited %s, then a spike %s" % [waited, is_instance_valid(thorn) and thorn.is_spike()])


func _check_wave() -> void:
	var made: Array = await _wound_up()
	var player: NelvarPlayer = made[0]
	var mosquito: NelvarMosquito = made[1]
	var health := player.health
	await _wait_frames(10)
	mosquito.take_damage(1.0)
	mosquito.apply_knockback(Vector2.LEFT * 550.0)
	_check(mosquito.state() == State.TUMBLE and not mosquito.stab_mark().is_shown(),
		"A wave in the windup did not send it tumbling")
	await _wait_frames(_stab_frames(mosquito))
	_check(player.health == health, "Stabbed after a wave")


func _check_hold() -> void:
	var made: Array = await _wound_up()
	var player: NelvarPlayer = made[0]
	var mosquito: NelvarMosquito = made[1]
	var health := player.health
	await _wait_frames(10)
	mosquito.apply_hold(1.0)
	await _wait_frames(_stab_frames(mosquito))
	_check(player.health == health and not mosquito.stab_mark().is_shown(), "Compression did not break the windup off")


func _check_gust() -> void:
	_fresh_world()
	var player := _add_player(Vector2(100, 0))
	var mosquito := _add_mosquito(Vector2.ZERO)
	mosquito.fly_speed = 0.0
	await _wait_frames(2)
	var gust := NelvarHopperGust.new()
	gust.speed = 0.0
	gust.position = Vector2(5, 0)
	gust.add_to_group(&"hopper_gusts")
	_world.add_child(gust)
	var health := player.health
	await _wait_frames(2)
	_check(mosquito.state() == State.TUMBLE, "A gust did not send it tumbling (state %d)" % mosquito.state())
	gust.queue_free()
	await _wait_frames(ceili((mosquito.gust_tumble_time + mosquito.lost_time) * 60.0) - 10)
	_check(player.health == health and mosquito.state() == State.LOST, "Attacked while lost (state %d)" % mosquito.state())


func _check_death() -> void:
	_fresh_world()
	var player := _add_player(Vector2(900, 0))
	var mosquito := _add_mosquito(Vector2.ZERO)
	await _wait_frames(2)
	var kills := player.level_kills
	mosquito.take_damage(mosquito.max_health)
	_check(not mosquito.is_in_group(&"enemies") and player.level_kills == kills + 1,
		"A dead Mosquito stays an enemy or is not counted")
	await _wait_frames(int(mosquito.death_duration * 60.0) + 10)
	_check(not is_instance_valid(mosquito), "A dead Mosquito was not freed")


# On a late map the shot is a fan: three thorns, their crosses fan_spacing apart.
func _check_fan() -> void:
	_fresh_world()
	_add_player(Vector2(300, 0))
	var mosquito := _add_mosquito(Vector2.ZERO)
	mosquito.fly_speed = 0.0
	mosquito.location_number = 3
	await _wait_frames(2)
	mosquito._start_shoot_aim()
	var ways := mosquito.shot_ways()
	var reach := mosquito._shot_distance + mosquito.thorn_overshoot
	var gap := (ways[0] * reach).distance_to(ways[1] * reach) if ways.size() == 3 else 0.0
	await _wait_frames(ceili((mosquito.shoot_aim_time + mosquito.fan_extra_aim) * 60.0) + 3)
	_check(_thorns().size() == 3 and absf(gap - mosquito.fan_spacing) < 2.0,
		"A late shot gave %d thorns, %.0f apart" % [_thorns().size(), gap])
