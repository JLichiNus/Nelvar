extends "res://tests/support/enemy_test.gd"
## The Cloud Ray over a bare edge (land east of x = 0, open sky west of it): under the
## clouds nothing reaches it; it stands 180–320 out in the sky and never comes up over
## land; it rises and charges 1.1 s before its first clot; a clot hurts a player standing
## still and misses one who walks aside; over the clouds a hit hurts it and compression
## still does not pick it; a wave drives it out (a push toward the land too) and it does
## not shoot for 3 s; a clot batted back hurts it; after two volleys it passes along the
## edge, every point of it in the sky close to the shore, compression holds it there; the
## spawner brings it only 180–600 out in the sky.
## Run: godot --headless --path . --script tests/test_cloud_ray.gd

const RAY_SCENE := preload("res://enemies/cloud_ray/cloud_ray.tscn")
const BOLT_SCENE := preload("res://enemies/cloud_ray/cloud_bolt.tscn")
const State := NelvarCloudRay.State
## The player at the edge.
const PLAYER_AT := Vector2(80, 0)


## Land east of x = 0, sky west of it.
class SkyGround extends NelvarGround:
	func fall_at(point: Vector2) -> int:
		return NO_DROP if point.x >= 0.0 else 1

	func is_safe_landing(point: Vector2) -> bool:
		return point.x >= 0.0

	func can_spawn_at(point: Vector2, _radius: float) -> bool:
		return point.x >= 0.0

	func nearest_drop(point: Vector2, reach: float) -> Vector2:
		return Vector2(0.0, point.y) if absf(point.x) <= reach else Vector2.INF

	func sky_gap(point: Vector2, reach: float) -> float:
		return clampf(-point.x, 0.0, reach)


var _bolts := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_art()
	await _check_hidden()
	await _check_stand()
	await _check_signal()
	await _check_bolt()
	await _check_vulnerable()
	await _check_wave()
	await _check_deflect()
	await _check_pass()
	await _check_lead()
	_check_spawner()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d cloud ray checks; art, hidden, stand, signal, clot, step aside, over the clouds, wave, batted back, pass, lead clot, spawner." % _checks)


## A fresh world counting the clots shot in it.
func _sky_world() -> void:
	_fresh_world()
	_bolts = 0
	_world.child_entered_tree.connect(func(node: Node) -> void:
		if node is NelvarCloudBolt:
			_bolts += 1)


func _add_ray(at: Vector2, first := 100.0) -> NelvarCloudRay:
	var ray := RAY_SCENE.instantiate() as NelvarCloudRay
	ray.position = at
	ray.ground = SkyGround.new()
	ray.first_volley = first
	_world.add_child(ray)
	return ray


## Waits until the ray is in `state` (at most `frames`); false if it never is.
func _until(ray: NelvarCloudRay, state: State, frames: int) -> bool:
	for i in frames:
		if not is_instance_valid(ray) or ray.state() == state:
			break
		await _wait_frames(1)
	return is_instance_valid(ray) and ray.state() == state


func _check_art() -> void:
	_fresh_world()
	var ray := _add_ray(Vector2(-240, 0))
	var seen := {}
	var empty := 0
	var count := 0
	for sector in NelvarCloudRay.SECTORS:
		for pose in NelvarCloudRay.Pose.values():
			var image := NelvarCloudRayArt.paint(ray, pose, sector)
			count += 1
			if image.is_invisible():
				empty += 1
			seen[image.get_data()] = true
		if NelvarCloudRayArt.paint_shadow(ray, sector).is_invisible():
			empty += 1
	_check(empty == 0 and seen.size() == count, "Art: %d empty, %d unique of %d" % [empty, seen.size(), count])


func _check_hidden() -> void:
	_sky_world()
	_add_player(PLAYER_AT)
	var ray := _add_ray(Vector2(-240, 0))
	await _wait_frames(6)
	ray.take_damage(20.0)
	_check(ray.state() == State.STALK and ray.is_hidden() and ray.collision_layer == 0
		and not ray.can_be_held() and ray.health == ray.max_health,
		"Under the clouds: state %s, hidden %s, layer %d, held %s, health %.0f"
			% [State.find_key(ray.state()), ray.is_hidden(), ray.collision_layer, ray.can_be_held(), ray.health])


func _check_stand() -> void:
	_sky_world()
	_add_player(PLAYER_AT)
	var ray := _add_ray(Vector2(-520, 220), 0.5)
	var over_land := 0
	for frame in 180:
		await _wait_frames(1)
		if not ray.is_hidden() and ray.global_position.x > -180.0:
			over_land += 1
	var x := ray.global_position.x
	_check(x >= -320.0 and x <= -180.0, "Stands at x = %.0f, not 180–320 out" % x)
	_check(over_land == 0, "Came up %d frames closer than 180 to the land" % over_land)


func _check_signal() -> void:
	_sky_world()
	_add_player(PLAYER_AT)
	var ray := _add_ray(Vector2(-240, 0), 0.05)
	_check(await _until(ray, State.RISE, 180), "Did not rise")
	var frames := 0
	while _bolts == 0 and frames < 180:
		await _wait_frames(1)
		frames += 1
	_check(frames >= 65, "The first clot came %d frames after the rise (needs 66)" % frames)


func _check_bolt() -> void:
	for walking in [false, true]:
		_sky_world()
		var player := _add_player(PLAYER_AT)
		await _wait_frames(2)
		var health := player.health
		var bolt := BOLT_SCENE.instantiate() as NelvarCloudBolt
		_world.add_child(bolt)
		bolt.launch(Vector2(-220, 0), PLAYER_AT - Vector2(-220, 0))
		var damage := bolt.damage
		if walking:
			_press(Vector2.DOWN)
		await _wait_frames(int(300.0 / bolt.speed * 60.0) + 20)
		_release()
		if walking:
			_check(player.health == health, "A clot hit a player walking aside (%.1f)" % (health - player.health))
		else:
			_check(is_equal_approx(health - player.health, damage),
				"A clot took %.1f from a player standing still" % (health - player.health))


func _check_vulnerable() -> void:
	_sky_world()
	var player := _add_player(PLAYER_AT)
	await _wait_frames(2)
	var ray := _add_ray(player.get_global_mouse_position())
	await _wait_frames(2)
	ray._enter(State.CHARGE, 100.0)
	await _wait_frames(3)
	ray.take_damage(10.0)
	var attacks := player.get_node(^"Attacks") as NelvarPlayerAttacks
	attacks.compression_max_range = 4000.0
	_check(ray.health == ray.max_health - 10.0 and ray.collision_layer == NelvarCloudRay.LAYER_ENEMIES
		and attacks._find_compression_target() == null,
		"Over the clouds: health %.0f, layer %d, compression picks %s" % [ray.health, ray.collision_layer,
			attacks._find_compression_target()])


func _check_wave() -> void:
	_sky_world()
	_add_player(PLAYER_AT)
	var ray := _add_ray(Vector2(-240, 0), 0.05)
	ray.volley_gap = Vector2(0.05, 0.05)
	await _wait_frames(2)
	ray._enter(State.CHARGE, ray.charge_time)
	await _wait_frames(3)
	var x := ray.global_position.x
	# A push toward the land: it is still driven out.
	ray.apply_knockback(Vector2(550, 0))
	await _wait_frames(30)
	_check(ray.state() == State.DIVE or ray.state() == State.SCARED,
		"A wave in the charge left it in %s" % State.find_key(ray.state()))
	_check(ray.global_position.x < x - 40.0, "Driven from x = %.0f to %.0f" % [x, ray.global_position.x])
	await _wait_frames(150)
	_check(_bolts == 0, "%d clots within 3 s of the wave" % _bolts)


func _check_deflect() -> void:
	_sky_world()
	var ray := _add_ray(Vector2(-240, 0))
	await _wait_frames(2)
	ray._enter(State.HOVER, 100.0)
	await _wait_frames(3)
	var bolt := BOLT_SCENE.instantiate() as NelvarCloudBolt
	_world.add_child(bolt)
	bolt.launch(Vector2(-100, -10), Vector2.RIGHT)
	await _wait_frames(1)
	bolt.deflect(Vector2.LEFT)
	var damage := bolt.deflected_damage
	await _wait_frames(60)
	_check(is_equal_approx(ray.max_health - ray.health, damage),
		"A clot batted back took %.1f from the ray" % (ray.max_health - ray.health))


func _check_pass() -> void:
	_sky_world()
	_add_player(PLAYER_AT)
	var ray := _add_ray(Vector2(-240, 0), 0.05)
	ray.volley_gap = Vector2(0.05, 0.05)
	ray.bolt_damage = 0.01
	_check(await _until(ray, State.PASS, 900), "No pass (left in %s)" % State.find_key(ray.state()))
	_check(_bolts == ray.volleys_before_pass * ray.bolt_count, "%d clots before the pass" % _bolts)
	var off := 0
	for point in ray.pass_path():
		if point.x < -60.0 or point.x >= 0.0:
			off += 1
	_check(ray.pass_path().size() > 8 and off == 0 and ray.can_be_held(),
		"Pass: %d points, %d out of the strip, held %s" % [ray.pass_path().size(), off, ray.can_be_held()])
	ray.apply_hold(2.0)
	await _wait_frames(90)
	_check(ray.state() == State.PASS, "Compression did not keep it on its pass (%s)" % State.find_key(ray.state()))


func _check_spawner() -> void:
	_sky_world()
	var player := _add_player(PLAYER_AT)
	var kind := NelvarEnemyKind.new()
	kind.scene = RAY_SCENE
	kind.sky = true
	var spawner := NelvarEnemySpawner.new()
	spawner.enemy_kinds = [kind]
	spawner.player = player
	spawner.auto_start = false
	spawner.initial_count = 0
	spawner.max_alive = 30
	_world.add_child(spawner)
	_check(spawner._pick_spawn_point(kind) == null, "A sky kind came without a map")
	spawner.start(SkyGround.new())
	for i in 20:
		spawner._try_spawn()
	var outside := 0
	var count := 0
	for child in spawner.get_children():
		if child is NelvarCloudRay:
			count += 1
			if child.global_position.x < -600.0 or child.global_position.x > -180.0:
				outside += 1
	_check(count > 0 and outside == 0, "The spawner brought %d rays, %d off 180–600 in the sky" % [count, outside])


## On a late map the volley's last clot is aimed where a walking player will be in
## lead_time, a cross on the ground there; it is bigger than the others.
func _check_lead() -> void:
	_sky_world()
	var player := _add_player(PLAYER_AT)
	var ray := _add_ray(Vector2(-220, 0))
	ray.location_number = 3
	_press(Vector2.DOWN)
	await _wait_frames(30)
	var bolts: Array[NelvarCloudBolt] = []
	_world.child_entered_tree.connect(func(node: Node) -> void:
		if node is NelvarCloudBolt:
			bolts.append(node))
	ray._shots_left = 1
	ray._fire()
	var ahead := player.global_position + player.velocity * ray.lead_time
	_release()
	var bolt: NelvarCloudBolt = bolts.back() if not bolts.is_empty() else null
	var aimed := bolt != null and bolt.lead and bolt.mark_at.distance_to(ahead) < 4.0 \
		and bolt.direction.dot((ahead - ray.global_position).normalized()) > 0.999 \
		and ahead.y > player.global_position.y + 50.0 and bolt.radius > ray.bolt_radius
	_check(aimed, "Late volley's last clot not aimed ahead (bolt %s, ahead %s)" % [bolt, ahead])
