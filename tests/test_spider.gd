extends "res://tests/support/enemy_test.gd"
## The spider (Паук-тенётник) and its web: hidden in the crown; the web slows a player on
## foot (not a flying one) and catches an enemy for a while, then lets it walk out; the
## descent shows its shadow at least 1 s before the bite and fixes the ring 0.35 s before
## the drop; a standing player is bitten, one who walks off at the fix is not; it hangs low
## after the bite; a shot at the thread drops it stunned on the ground; a wave in the
## descent spares the player; the wave tears the web (a shot does not) and frees what it
## held; a torn web is mended while the player is far; a caught enemy is bitten; the map
## counts it as no spawner head, its death as one kill, and its web stays.
## Run: godot --headless --path . --script tests/test_spider.gd

const SPIDER_SCENE := preload("res://enemies/spider/spider.tscn")
const HOPPER_SCENE := preload("res://enemies/hopper/hopper.tscn")
const SHOT_SCENE := preload("res://attacks/wind_projectile/wind_projectile.tscn")
const State := NelvarSpider.State


## What NelvarWind.gusts_in takes for the wave: reach 40 x scale.
class FakeWave extends Area2D:
	var direction := Vector2.RIGHT
	var travel_distance := 200.0
	var duration := 0.3


## ... and for a shot: reach 34.
class FakeShot extends Area2D:
	var direction := Vector2.RIGHT
	var speed := 900.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_art()
	await _check_hidden()
	await _check_slow()
	await _check_catch()
	await _check_signal()
	await _check_bite()
	await _check_walk_away()
	await _check_hang()
	await _check_thread()
	await _check_wave()
	await _check_tear()
	await _check_mend()
	await _check_hunt()
	await _check_count()
	await _check_spit()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d spider checks; art, hidden, slow, catch, signal, bite, walk away, hang, thread, wave, tear, mend, hunt, count, spit." % _checks)


## A web of its own and the spider over it, at the origin (as the console puts them).
func _add_spider() -> NelvarSpider:
	return NelvarSpider.place_with_web(SPIDER_SCENE, _world, Vector2.ZERO, 7)


## A web alone at the origin (no spider).
func _add_web() -> NelvarSpiderWeb:
	var web := NelvarSpiderWeb.new()
	var hub := Vector2(0.0, -60.0)
	web.setup(PackedVector2Array([hub + Vector2(-18, 0), hub + Vector2(-80, 110), hub + Vector2(18, 0),
		hub + Vector2(80, 110)]), 3)
	_world.add_child(web)
	return web


func _add_hopper(at: Vector2) -> NelvarHopper:
	var hopper := HOPPER_SCENE.instantiate() as NelvarHopper
	hopper.position = at
	_world.add_child(hopper)
	return hopper


## Waits until the spider is in `state` (at most `frames`); false if it never is.
func _until(spider: NelvarSpider, state: State, frames: int) -> bool:
	for i in frames:
		if not is_instance_valid(spider) or spider.state() == state:
			break
		await _wait_frames(1)
	return is_instance_valid(spider) and spider.state() == state


func _check_art() -> void:
	_fresh_world()
	var spider := _add_spider()
	var seen := {}
	var empty := 0
	for pose in NelvarSpider.Pose.values():
		var image := NelvarSpiderArt.paint(spider, pose)
		if image.is_invisible():
			empty += 1
		seen[image.get_data()] = true
	_check(empty == 0 and seen.size() == NelvarSpider.Pose.size(),
		"Poses: %d empty, %d unique of %d" % [empty, seen.size(), NelvarSpider.Pose.size()])


func _check_hidden() -> void:
	_fresh_world()
	_add_player(Vector2(900, 0))
	var spider := _add_spider()
	await _wait_frames(3)
	_check(spider.state() == State.PERCH and spider.is_hidden() and spider.collision_layer == 0,
		"In the crown it is not hidden (state %d, layer %d)" % [spider.state(), spider.collision_layer])


# 0.35 in the web, 0.6 for 0.4 s after stepping out, then 1; flying, 1.
func _check_slow() -> void:
	_fresh_world()
	var player := _add_player(Vector2.ZERO)
	var web := _add_web()
	await _wait_frames(3)
	var inside := player.move_scale
	player.global_position = Vector2(0, 300)
	await _wait_frames(6)
	var after := player.move_scale
	await _wait_frames(30)
	var later := player.move_scale
	player.global_position = Vector2.ZERO
	player._try_speed_boost()
	await _wait_frames(3)
	var flying := player.move_scale
	_check(is_equal_approx(inside, web.slow) and is_equal_approx(after, web.trail_slow) and later == 1.0
		and flying == 1.0, "Slow: in %.2f, out %.2f, later %.2f, flying %.2f" % [inside, after, later, flying])


# Caught and still; free after 2.5 s; not caught again for 3 s.
func _check_catch() -> void:
	_fresh_world()
	_add_player(Vector2(900, 0))
	_add_web()
	var hopper := _add_hopper(Vector2(0, -10))
	await _wait_frames(3)
	var caught := hopper.is_snared()
	var at := hopper.global_position
	await _wait_frames(110)
	var still := hopper.is_snared() and hopper.global_position.distance_to(at) < 1.0
	await _wait_frames(45)
	var freed := not hopper.is_snared()
	var again := false
	for i in 120:
		await _wait_frames(1)
		hopper.global_position = Vector2(0, -10)
		again = again or hopper.is_snared()
	_check(caught and still and freed and not again,
		"Catch: caught %s, still %s, freed %s, caught again %s" % [caught, still, freed, again])


# The shadow at least 1 s before the bite; the ring fixed 0.35 s before the drop.
func _check_signal() -> void:
	_fresh_world()
	var player := _add_player(Vector2.ZERO)
	var spider := _add_spider()
	var descend := 0
	var locked := 0
	var hurt_early := false
	for i in 200:
		await _wait_frames(1)
		if spider.state() == State.DESCEND:
			descend += 1
			if spider.is_locked():
				locked += 1
			hurt_early = hurt_early or player.health < player.get_max_health()
		elif descend > 0:
			break
	_check(descend >= roundi(spider.descend_time * 60.0) - 1 and not hurt_early,
		"The descent lasted %d frames (hurt before it ended: %s)" % [descend, hurt_early])
	_check(absi(locked - roundi(spider.aim_lock * 60.0)) <= 1, "The ring fixed %d frames before the drop" % locked)


func _check_bite() -> void:
	_fresh_world()
	var player := _add_player(Vector2.ZERO)
	var spider := _add_spider()
	_check(await _until(spider, State.HANG, 120), "No bite (state %d)" % spider.state())
	var lost := player.get_max_health() - player.health
	_check(is_equal_approx(lost, spider.bite_damage), "The standing player lost %.1f" % lost)


# Walking off in the web as the ring fixes: not bitten.
func _check_walk_away() -> void:
	_fresh_world()
	var player := _add_player(Vector2.ZERO)
	var spider := _add_spider()
	for i in 120:
		await _wait_frames(1)
		if spider.state() == State.DESCEND and spider._state_time <= spider.aim_lock + 0.1:
			break
	_press(Vector2.RIGHT)
	await _until(spider, State.HANG, 60)
	_release()
	_check(player.health == player.get_max_health(), "Walking off it was bitten (%.1f)" % player.health)


func _check_hang() -> void:
	_fresh_world()
	_add_player(Vector2.ZERO)
	var spider := _add_spider()
	_check(await _until(spider, State.HANG, 120), "It never hung")
	var low := 0
	while spider.state() == State.HANG and low < 300:
		if spider.height() <= 24.0:
			low += 1
		await _wait_frames(1)
	_check(low >= roundi(spider.hang_time * 60.0) - 2, "It hung low only %d frames" % low)


# A shot at the thread (not the body): down on the ground, stunned, and hit there. The
# wave does not cut it.
func _check_thread() -> void:
	_fresh_world()
	_add_player(Vector2.ZERO)
	var spider := _add_spider()
	await _until(spider, State.HANG, 120)
	spider.thread().deflect(Vector2.RIGHT)
	var kept := spider.state() == State.HANG
	# A real shot across the thread, 60 over the body.
	var shot := SHOT_SCENE.instantiate() as Node2D
	_world.add_child(shot)
	shot.call("setup", 1.0, 1.0, 0)
	shot.call("launch", spider.body_position() + Vector2(-160, -60), Vector2.RIGHT)
	var body_health := spider.health
	await _until(spider, State.STUNNED, 60)
	kept = kept and spider.health == body_health
	var health := spider.health
	spider.take_damage(5.0)
	_check(kept and spider.state() == State.STUNNED and not spider.is_airborne() and spider.health < health,
		"Thread: kept by the wave %s, state %d, airborne %s, hit %s" % [kept, spider.state(),
		spider.is_airborne(), spider.health < health])


# A wave in the descent: no bite.
func _check_wave() -> void:
	_fresh_world()
	var player := _add_player(Vector2.ZERO)
	var spider := _add_spider()
	await _until(spider, State.DESCEND, 30)
	await _wait_frames(20)
	spider.apply_knockback(Vector2(500, 0))
	var swung := spider.state() == State.SWING
	await _wait_frames(90)
	_check(swung and player.health == player.get_max_health(),
		"After the wave: swung %s, player %.1f" % [swung, player.health])


# A shot passes the web; the wave tears it and frees the caught.
func _check_tear() -> void:
	_fresh_world()
	_add_player(Vector2(900, 0))
	var web := _add_web()
	var hopper := _add_hopper(Vector2(0, -10))
	await _wait_frames(3)
	var shot := FakeShot.new()
	shot.position = web.middle()
	_world.add_child(shot)
	await _wait_frames(2)
	var after_shot := web.is_torn()
	shot.free()
	var wave := FakeWave.new()
	wave.position = web.middle()
	wave.scale = Vector2.ONE * 1.5
	_world.add_child(wave)
	await _wait_frames(2)
	wave.free()
	_check(not after_shot and web.is_torn() and not hopper.is_snared(),
		"Tear: by the shot %s, by the wave %s, hopper still held %s" % [after_shot, web.is_torn(), hopper.is_snared()])


func _check_mend() -> void:
	_fresh_world()
	_add_player(Vector2(700, 0))
	var spider := _add_spider()
	spider.regrow_delay = 2.0
	spider.spin_time = 1.0
	var web := spider.webs[0]
	await _wait_frames(2)
	web.tear()
	await _fast_wait(7.0)
	_check(not web.is_torn() and web.holds(), "The torn web was not mended (state %d)" % spider.state())


func _check_hunt() -> void:
	_fresh_world()
	_add_player(Vector2(900, 0))
	var spider := _add_spider()
	var hopper := _add_hopper(Vector2(0, -10))
	var health := hopper.health
	await _until(spider, State.HANG, 150)
	_check(is_instance_valid(hopper) and is_equal_approx(health - hopper.health, spider.prey_damage),
		"The caught hopper lost %.1f" % (health - hopper.health if is_instance_valid(hopper) else -1.0))


func _check_count() -> void:
	_fresh_world()
	var player := _add_player(Vector2(900, 0))
	var spider := _add_spider()
	var web := spider.webs[0]
	await _wait_frames(2)
	_check(spider.head_count() == 0, "It counts as a spawner head")
	var kills := player.level_kills
	spider.take_damage(spider.max_health)
	await _wait_frames(60)
	_check(player.level_kills == kills + 1 and is_instance_valid(web) and web.is_inside_tree(),
		"Death: kills %d -> %d, web left %s" % [kills, player.level_kills, is_instance_valid(web)])


## On a late map a player near the crown but away from its webs is spat at: halfway down,
## then a small web lies where they stood.
func _check_spit() -> void:
	_fresh_world()
	var player := _add_player(Vector2(0, 250))
	var spider := _add_spider()
	spider.location_number = 3
	spider._spit_left = 0.0
	var spat := await _until(spider, State.SPIT, 30)
	var laid: NelvarSpiderWeb = null
	for _i in 90:
		await _wait_frames(1)
		for child in _world.get_children():
			if child is NelvarSpiderWeb and (child as NelvarSpiderWeb).rootless:
				laid = child
		if laid != null:
			break
	_check(spat and laid != null and laid.contains(player.global_position),
		"Spit: spat %s, small web %s, under the player %s" % [spat, laid != null,
			laid != null and laid.contains(player.global_position)])
